// Apple's own decoder, for when Tunnel needs the finished pictures before the screen gets them: to
// draw captions into them (picture in picture), or to make whole pictures of a TV recording's
// halves. Everything else goes to the screen compressed, and Apple decodes it there.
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
    /// How many pictures can come before one that's shown ahead of them: so many wait for it.
    private let reorder: Int
    private var finishing = false
    private(set) var isOver = false

    /// Several pictures are decoded at once, each on its own time. Guarded by `lock`:
    private let lock = NSCondition()
    private var jumps = 0
    private var sent = 0
    private var arrived = 0 // so many of them are back, in the order they went in
    private var early: [Int: DecodedFrame?] = [:] // back before one that went in earlier
    private var decoded: [DecodedFrame] = [] // in the order they're shown
    private var failed = 0
    private static let mostAtOnce = 4

    var failures: Int { lock.lock(); defer { lock.unlock() }; return failed }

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
    }

    func next(after target: CMTime?, until deadline: CFTimeInterval = .infinity) -> NextFrame {
        while true {
            lock.lock()
            let underWay = sent - arrived
            let isLast = finishing && compressed.isEmpty && underWay == 0
            let frame = decoded.count > (isLast ? 0 : reorder) ? decoded.removeFirst() : nil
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

    /// Whether no other picture is built on this one, so that it needn't be decoded on the way to a
    /// later one: often two of three, which makes jumps in TV recordings that much quicker. H.264
    /// says so in the first byte of every slice; no, when in doubt.
    private static func isLeftAlone(_ sample: CMSampleBuffer) -> Bool {
        guard let format = CMSampleBufferGetFormatDescription(sample), format.mediaSubType == .h264, let block = CMSampleBufferGetDataBuffer(sample) else { return false }
        var prefix: Int32 = 0, length = 0, bytes: UnsafeMutablePointer<CChar>?
        guard CMVideoFormatDescriptionGetH264ParameterSetAtIndex(format, parameterSetIndex: 0, parameterSetPointerOut: nil, parameterSetSizeOut: nil,
                                                                 parameterSetCountOut: nil, nalUnitHeaderLengthOut: &prefix) == noErr, prefix > 0,
              CMBlockBufferGetDataPointer(block, atOffset: 0, lengthAtOffsetOut: &length, totalLengthOut: nil, dataPointerOut: &bytes) == noErr,
              length == CMBlockBufferGetDataLength(block), let bytes else { return false }
        var at = 0, slices = 0
        while at + Int(prefix) < length {
            let size = (0..<Int(prefix)).reduce(0) { $0 << 8 | Int(UInt8(bitPattern: bytes[at + $1])) }
            let head = UInt8(bitPattern: bytes[at + Int(prefix)])
            if (1...5).contains(head & 31) {
                guard head & 0x60 == 0 else { return false }
                slices += 1
            }
            at += Int(prefix) + size
        }
        return slices > 0
    }

    /// Picture `number` is back, or was left out. Called wherever Apple's decoder happens to be.
    private func take(_ number: Int, _ frame: DecodedFrame?, failed isFailure: Bool = false) {
        lock.lock(); defer { lock.unlock() }
        if isFailure { failed += 1 }
        early[number] = .some(frame)
        while let next = early.removeValue(forKey: arrived) {
            arrived += 1
            guard let next else { continue }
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

    private func decode(_ sample: CMSampleBuffer, fields: UInt8) {
        lock.lock(); let (number, jump) = (sent, jumps); sent += 1; lock.unlock()
        work.async { [self] in
            lock.lock(); let isWanted = jump == jumps; lock.unlock()
            guard isWanted else { return }
            if let format = CMSampleBufferGetFormatDescription(sample) { follow(format) }
            guard let decoder else { return take(number, nil, failed: true) }
            let status = VTDecompressionSessionDecodeFrame(
                decoder, sampleBuffer: sample, flags: [._EnableAsynchronousDecompression], infoFlagsOut: nil
            ) { [weak self] status, _, image, pts, duration in
                let frame = image.map { DecodedFrame(image: $0, pts: pts, duration: duration, fields: fields) }
                self?.take(number, status == noErr ? frame : nil, failed: status != noErr)
            }
            if status != noErr { take(number, nil, failed: true) } // (nothing comes back then)
        }
    }
}
