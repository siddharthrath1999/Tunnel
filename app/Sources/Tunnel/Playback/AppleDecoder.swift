// Apple's own decoder, on the Mac's video chip. Tunnel decodes H.264 and HEVC films with it and
// hands the screen finished pictures in the order they're shown (D80): given them compressed,
// AVSampleBufferDisplayLayer passes over whole groups of pictures stored out of order (seen on
// macOS 27.2), and says it dropped none. It also lets Tunnel draw captions into the pictures
// (picture in picture), and make whole ones of a TV recording's halves.
import AVFoundation
import CTunnel
import VideoToolbox

/// Whoever decodes a film's pictures here: the engine (`PictureDecoder`) or Apple's decoder.
protocol FrameSource: AnyObject {
    /// How many pictures wait, still compressed.
    var waiting: Int { get }
    /// The film has ended and every frame has been handed out.
    var isOver: Bool { get }
    /// Damaged pictures left out, since the film opened.
    var failures: Int { get }
    /// The film has no more packets.
    func finish()
    /// Forgets every packet and frame, for a jump.
    func flush()
    /// The next frame to show, passing over those that end before `target`; that stops at
    /// `deadline`, so a new jump never waits long.
    func next(after target: CMTime?, until deadline: CFTimeInterval) -> NextFrame
}

enum NextFrame {
    case frame(DecodedFrame)
    /// It needs more packets first (after `finish`: the film is over).
    case wantsPackets
    /// Time's up, with frames still to pass over: ask again.
    case later
}

/// Not thread-safe: it belongs to the queue of whoever made it.
final class AppleDecoder: FrameSource {
    /// Where decoding happens, while the pictures before are being finished: macOS decodes
    /// interlaced H.264 without the Mac's video chip, one picture at a time.
    private let work = DispatchQueue(label: "app.tunnel.decode", qos: .userInteractive)
    /// Made anew after every jump: pictures could otherwise be built on ones from before it.
    /// Touched only on `work`, as is `decoding`.
    private var decoder: VTDecompressionSession?
    /// What `decoder` was made for: a film can change its picture's setup partway.
    private var decoding: CMVideoFormatDescription?
    private let attributes: CFDictionary
    private var compressed: [(sample: CMSampleBuffer, fields: UInt8)] = []
    /// How many pictures can come before one that's shown ahead of them: so many wait for it. A film
    /// that says fewer than it has shows itself by one that comes too late.
    private var reorder: Int // guarded by `lock`
    private var lastHandedOut = CMTime.invalid // so is this
    private var finishing = false
    private(set) var isOver = false
    /// Where decoding starts in an HEVC film: pictures stored after the first full one can be built
    /// on others from before it, which aren't there after a jump.
    private var start = Start.next
    private enum Start { case next, open, past }

    /// Several pictures are decoded at once, each on its own time. Guarded by `lock`:
    private let lock = NSCondition()
    private var jumps = 0
    private var sent = 0
    private var arrived = 0 // so many of them are back, in the order they went in
    private var early: [Int: DecodedFrame?] = [:] // back before one that went in earlier
    private var decoded: [DecodedFrame] = [] // in the order they're shown
    private var failed = 0
    private var isLost = false
    private static let mostAtOnce = 4

    var failures: Int { lock.lock(); defer { lock.unlock() }; return failed }

    /// Whether macOS took the decoder away (it can, when the Mac sleeps or its video chip starts
    /// over): what follows is built on pictures that are gone, so the film has to start again from
    /// the last full one. Says so once.
    func wasLost() -> Bool { lock.lock(); defer { isLost = false; lock.unlock() }; return isLost }

    init(_ info: TNStreamInfo) {
        reorder = Int(info.reorder)
        let pixelFormat = info.bit_depth > 8 ? kCVPixelFormatType_420YpCbCr10BiPlanarVideoRange
            : kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange
        attributes = [
            kCVPixelBufferPixelFormatTypeKey: NSNumber(value: pixelFormat),
            kCVPixelBufferIOSurfacePropertiesKey: [:] as [CFString: Any],
            kCVPixelBufferMetalCompatibilityKey: true,
        ] as [CFString: Any] as CFDictionary
    }

    deinit { if let decoder { VTDecompressionSessionInvalidate(decoder) } } // (nothing's under way: `work` holds on to it)

    var waiting: Int { compressed.count }

    func send(_ sample: CMSampleBuffer, fields: UInt8) { compressed.append((sample, fields)) }

    func finish() { finishing = true }

    func flush() {
        compressed.removeAll()
        finishing = false
        isOver = false
        start = .next
        lock.lock(); jumps += 1; lock.unlock() // (what's still in line is passed over)
        work.sync {
            if let decoder {
                VTDecompressionSessionWaitForAsynchronousFrames(decoder)
                VTDecompressionSessionInvalidate(decoder)
            }
            decoder = nil
            decoding = nil
        }
        lock.lock(); defer { lock.unlock() }
        (sent, arrived) = (0, 0)
        early.removeAll()
        decoded.removeAll()
        lastHandedOut = .invalid
        isLost = false
    }

    func next(after target: CMTime?, until deadline: CFTimeInterval = .infinity) -> NextFrame {
        while true {
            lock.lock()
            let underWay = sent - arrived
            let isLast = finishing && compressed.isEmpty && underWay == 0
            let frame = decoded.count > (isLast ? 0 : reorder) ? decoded.removeFirst() : nil
            if let frame { lastHandedOut = frame.pts }
            lock.unlock()
            if let frame {
                // (One that's still on screen as a jump lands is shown.)
                let end = frame.duration.isValid ? frame.pts + frame.duration : frame.pts
                if let target, frame.pts.isValid, frame.pts < target, end <= target { continue }
                return .frame(frame)
            }
            if CACurrentMediaTime() > deadline { return .later }
            if !compressed.isEmpty, underWay < Self.mostAtOnce {
                let next = compressed.removeFirst()
                if hasNothingToBuildOn(next.sample) { continue }
                if let target, Self.isOver(next.sample, before: target), Self.isLeftAlone(next.sample) { continue }
                decode(next.sample, fields: next.fields)
            } else if isLast {
                isOver = true
                return .wantsPackets
            } else if compressed.isEmpty, !finishing {
                return .wantsPackets
            } else {
                lock.lock()
                if sent - arrived == underWay { lock.wait(until: Date(timeIntervalSinceNow: 0.05)) }
                lock.unlock()
            }
        }
    }

    private static func isOver(_ sample: CMSampleBuffer, before target: CMTime) -> Bool {
        let from = sample.presentationTimeStamp, length = sample.duration
        return from.isValid && length.isValid && from + length <= target
    }

    /// Whether the picture is built on ones from before the place decoding started at. HEVC marks
    /// them; the first full picture that starts afresh ends them.
    private func hasNothingToBuildOn(_ sample: CMSampleBuffer) -> Bool {
        guard start != .past else { return false }
        guard let slice = Self.slices(sample, first: true)?.first, Self.isHEVC(sample) else { start = .past; return false }
        switch (slice.0 >> 1) & 63 {
        case 16...21 where start == .next: start = .open
        case 8, 9: return true
        case 16...23: start = .past
        default: break
        }
        return false
    }

    /// Whether no other picture is built on this one, so that it needn't be decoded on the way to a
    /// later one: often half of them or more, which makes jumps that much quicker. Every slice says
    /// so at its start; no, when in doubt.
    private static func isLeftAlone(_ sample: CMSampleBuffer) -> Bool {
        guard let slices = slices(sample), !slices.isEmpty else { return false }
        guard isHEVC(sample) else { return slices.allSatisfy { $0.0 & 0x60 == 0 } }
        // (HEVC says it for the pictures of its own layer: it holds for all of them in the highest.)
        guard let format = CMSampleBufferGetFormatDescription(sample), let highest = highestLayer(format) else { return false }
        return slices.allSatisfy { ($0.0 >> 1) & 63 < 16 && ($0.0 >> 1) & 1 == 0 && $0.1 & 7 == highest + 1 }
    }

    private static func isHEVC(_ sample: CMSampleBuffer) -> Bool {
        let type = CMSampleBufferGetFormatDescription(sample)?.mediaSubType
        return type?.rawValue == kCMVideoCodecType_HEVC || type?.rawValue == kCMVideoCodecType_DolbyVisionHEVC
    }

    /// The highest layer an HEVC film's pictures are stored in, from its setup.
    private static func highestLayer(_ format: CMVideoFormatDescription) -> UInt8? {
        var index = 0, count = 1
        while index < count {
            var bytes: UnsafePointer<UInt8>?, size = 0
            guard CMVideoFormatDescriptionGetHEVCParameterSetAtIndex(format, parameterSetIndex: index, parameterSetPointerOut: &bytes, parameterSetSizeOut: &size,
                                                                     parameterSetCountOut: &count, nalUnitHeaderLengthOut: nil) == noErr, let bytes else { return nil }
            if size > 2, (bytes[0] >> 1) & 63 == 33 { return (bytes[2] >> 1) & 7 }
            index += 1
        }
        return nil
    }

    /// The first two bytes of each of the picture's slices, or of the first alone.
    private static func slices(_ sample: CMSampleBuffer, first: Bool = false) -> [(UInt8, UInt8)]? {
        guard let format = CMSampleBufferGetFormatDescription(sample), let block = CMSampleBufferGetDataBuffer(sample) else { return nil }
        let hevc = isHEVC(sample)
        var prefix: Int32 = 0, length = 0, bytes: UnsafeMutablePointer<CChar>?
        let known = hevc
            ? CMVideoFormatDescriptionGetHEVCParameterSetAtIndex(format, parameterSetIndex: 0, parameterSetPointerOut: nil, parameterSetSizeOut: nil,
                                                                 parameterSetCountOut: nil, nalUnitHeaderLengthOut: &prefix)
            : format.mediaSubType == .h264
            ? CMVideoFormatDescriptionGetH264ParameterSetAtIndex(format, parameterSetIndex: 0, parameterSetPointerOut: nil, parameterSetSizeOut: nil,
                                                                 parameterSetCountOut: nil, nalUnitHeaderLengthOut: &prefix)
            : kCMFormatDescriptionError_InvalidParameter
        guard known == noErr, prefix > 0,
              CMBlockBufferGetDataPointer(block, atOffset: 0, lengthAtOffsetOut: &length, totalLengthOut: nil, dataPointerOut: &bytes) == noErr,
              length == CMBlockBufferGetDataLength(block), let bytes else { return nil }
        var at = 0, slices: [(UInt8, UInt8)] = []
        while at + Int(prefix) + 1 < length {
            let size = (0..<Int(prefix)).reduce(0) { $0 << 8 | Int(UInt8(bitPattern: bytes[at + $1])) }
            let head = (UInt8(bitPattern: bytes[at + Int(prefix)]), UInt8(bitPattern: bytes[at + Int(prefix) + 1]))
            if hevc ? (head.0 >> 1) & 63 < 32 : (1...5).contains(head.0 & 31) {
                slices.append(head)
                if first { break }
            }
            at += Int(prefix) + size
        }
        return slices
    }

    /// Picture `number` is back, or was left out. Called wherever Apple's decoder happens to be.
    private func take(_ number: Int, _ frame: DecodedFrame?, _ status: OSStatus) {
        lock.lock(); defer { lock.unlock() }
        if status != noErr { failed += 1 }
        if [kVTInvalidSessionErr, kVTVideoDecoderMalfunctionErr, kVTVideoDecoderRemovedErr].contains(status) { isLost = true }
        early[number] = .some(frame)
        while let next = early.removeValue(forKey: arrived) {
            arrived += 1
            guard let next else { continue }
            if lastHandedOut.isValid, next.pts < lastHandedOut { reorder = min(16, reorder + 1) }
            let place = decoded.lastIndex { !($0.pts > next.pts) }.map { $0 + 1 } ?? 0
            decoded.insert(next, at: place)
        }
        lock.broadcast()
    }

    /// A new decoder where there's none, or where the old one can't take the picture's new setup,
    /// once the old one has handed over every frame it held back.
    private func follow(_ format: CMVideoFormatDescription) {
        guard format !== decoding else { return }
        if let decoder {
            decoding = format
            if VTDecompressionSessionCanAcceptFormatDescription(decoder, formatDescription: format) { return }
            VTDecompressionSessionWaitForAsynchronousFrames(decoder)
            VTDecompressionSessionInvalidate(decoder)
            self.decoder = nil
        }
        let status = VTDecompressionSessionCreate(
            allocator: nil, formatDescription: format, decoderSpecification: nil,
            imageBufferAttributes: attributes, outputCallback: nil,
            decompressionSessionOut: &decoder)
        if status != noErr { log("Apple's decoder didn't start (\(status))") }
        decoding = format
    }

    /// For a test: the decoder is taken away once, at this picture after the start or a jump.
    nonisolated(unsafe) private static var lostForTest: Int? = {
        let environment = ProcessInfo.processInfo.environment
        return environment["TUNNEL_SELFTEST"] == nil ? nil : environment["TUNNEL_LOSE_DECODER"].flatMap(Int.init)
    }()

    private func decode(_ sample: CMSampleBuffer, fields: UInt8) {
        lock.lock(); let (number, jump) = (sent, jumps); sent += 1; lock.unlock()
        work.async { [self] in
            lock.lock(); let isWanted = jump == jumps; lock.unlock()
            guard isWanted else { return }
            if let format = CMSampleBufferGetFormatDescription(sample) { follow(format) }
            guard let decoder else { return take(number, nil, kVTCouldNotFindVideoDecoderErr) }
            if number == Self.lostForTest { Self.lostForTest = nil; VTDecompressionSessionInvalidate(decoder) }
            let status = VTDecompressionSessionDecodeFrame(
                decoder, sampleBuffer: sample, flags: [._EnableAsynchronousDecompression], infoFlagsOut: nil
            ) { [weak self] status, _, image, pts, duration in
                let frame = image.map { DecodedFrame(image: $0, pts: pts, duration: duration, fields: fields) }
                self?.take(number, status == noErr ? frame : nil, status)
            }
            if status != noErr { take(number, nil, status) } // (nothing comes back then)
        }
    }
}
