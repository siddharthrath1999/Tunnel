// Preview pictures for the timeline: the frame near the time under the
// pointer. A second reader fetches it, so playback never waits; VideoToolbox
// decodes it (or the engine, where Apple can't), and HDR is tone-mapped to standard range so previews of HDR
// films look right. Pictures are kept for every few seconds of the film.
import CoreImage
import CoreImage.CIFilterBuiltins
import CoreMedia
import CTunnel
import Foundation
import VideoToolbox

final class Thumbnails: @unchecked Sendable {
    /// One picture stands for this many seconds.
    static let step = 4.0
    private let path: String
    /// Pictures are this wide, in pixels.
    private let width: CGFloat
    private let queue = DispatchQueue(label: "app.tunnel.thumbnails", qos: .userInitiated)
    private let lock = NSLock()
    private var latest = 0
    // Touched only on `queue`:
    private var demuxer: OpaquePointer?
    private var info: TNStreamInfo?
    private var format: CMVideoFormatDescription?
    private var decoder: VTDecompressionSession?
    private var pictures: PictureDecoder?
    private var cache: [Int: CGImage] = [:]
    private var order: [Int] = []
    private var idleClose: DispatchWorkItem?
    private var unusable = false
    /// The film's picture has a new setup since the file was opened (a TV recording that
    /// changes size, say): the next opening starts from the first one again.
    private var setupChanged = false
    /// One for every reader, made on first use off the main thread: making one takes a while.
    private static let context = CIContext(options: [.cacheIntermediates: false])

    init(path: String, width: CGFloat = 320) {
        self.path = path
        self.width = width
    }

    deinit {
        if let demuxer { tn_demuxer_close(demuxer) }
        if let decoder { VTDecompressionSessionInvalidate(decoder) }
    }

    /// The picture for `seconds`, delivered on the main thread; skipped if a
    /// newer request arrives first (the pointer moved on).
    func picture(at seconds: Double, _ deliver: @escaping @MainActor (CGImage?) -> Void) {
        let slot = Int((max(0, seconds) / Self.step).rounded())
        lock.lock(); latest += 1; let mine = latest; lock.unlock()
        queue.async { [self] in
            lock.lock(); let newest = mine == latest; lock.unlock()
            guard newest else { return }
            let image = cache[slot] ?? make(slot)
            DispatchQueue.main.async { MainActor.assumeIsolated { deliver(image) } }
        }
    }

    /// The full picture at `seconds` or just before, right away and not kept (CreditsFinder).
    func look(at seconds: Double) -> (picture: CGImage, time: Double)? { queue.sync { picture(near: seconds) } }

    /// Lets go of the file at once, so its drive can be ejected. `forGood`: no more pictures after this.
    func letGo(forGood: Bool = false, now: Bool = true) {
        let close = { [self] in
            closeFile()
            if forGood { unusable = true }
        }
        if now { queue.sync(execute: close) } else { queue.async(execute: close) }
    }

    private func make(_ slot: Int) -> CGImage? {
        // (A film from the web comes first: pictures for the timeline wait until it's well ahead.)
        if WebLink.isLink(path), NetworkReading.isBehind { return nil }
        guard let image = picture(near: Double(slot) * Self.step)?.picture else { return nil }
        cache[slot] = image
        order.append(slot)
        if order.count > 150 { cache[order.removeFirst()] = nil }
        return image
    }

    private func picture(near seconds: Double) -> (picture: CGImage, time: Double)? {
        guard openIfNeeded(), let demuxer, let index = info?.index else { return nil }
        scheduleClose()
        guard tn_demuxer_seek(demuxer, seconds) >= 0 else { return nil }
        var packet = TNPacket()
        for _ in 0..<5_000 { // to the first picture after the seek point, a keyframe
            guard tn_demuxer_read(demuxer, &packet) == 0 else { return nil }
            guard packet.stream_index == index else { continue }
            if packet.new_setup {
                forgetSetup()
                setupChanged = true
                guard openIfNeeded() else { return nil }
            }
            guard packet.keyframe, packet.size > 0, let bytes = packet.data, let info else { continue }
            var image: CGImage?
            if let pictures {
                pictures.flush()
                pictures.send(from: demuxer)
                pictures.finish()
                if case .frame(let frame) = pictures.next() { image = render(frame.image, info) }
            } else if let format, let decoder {
                image = decode(bytes, Int(packet.size), packet.pts, info, format, decoder)
            }
            let time = streamTime(packet.pts, info).seconds
            return image.map { ($0, time) }
        }
        return nil
    }

    private func forgetSetup() {
        if let decoder { VTDecompressionSessionInvalidate(decoder) }
        (info, format, decoder, pictures) = (nil, nil, nil, nil)
        setupChanged = false
    }

    private func openIfNeeded() -> Bool {
        guard !unusable else { return false }
        if demuxer == nil {
            var handle: OpaquePointer?
            guard tn_demuxer_open(path, &handle) == 0, let handle else { return false }
            demuxer = handle
        }
        if info == nil, let demuxer {
            for index in 0..<tn_demuxer_stream_count(demuxer) {
                var stream = TNStreamInfo()
                if tn_demuxer_stream_info(demuxer, index, &stream) == 0, stream.kind == 1 { info = stream; break }
            }
        }
        // Dolby Vision 5 has no standard picture underneath: its previews would come out in the wrong colours.
        guard let info, !(info.has_dolby_vision && info.dv_bl_signal_compatibility_id == 0) else {
            unusable = true
            return false
        }
        if pictures != nil { return true }
        if format == nil { format = try? makeVideoFormat(info, dolbyVision: .off) }
        if format == nil, let demuxer, canDecodePicture(info) {
            pictures = try? PictureDecoder(demuxer, info, single: true)
            if pictures != nil { return true }
        }
        if decoder == nil, let format {
            var session: VTDecompressionSession?
            let attributes = [kCVPixelBufferIOSurfacePropertiesKey: [String: Any]()] as CFDictionary
            VTDecompressionSessionCreate(allocator: nil, formatDescription: format, decoderSpecification: nil,
                                         imageBufferAttributes: attributes, outputCallback: nil, decompressionSessionOut: &session)
            decoder = session
        }
        if format == nil || decoder == nil { unusable = true }
        return !unusable
    }

    private func decode(_ bytes: UnsafePointer<UInt8>, _ size: Int, _ pts: Int64, _ info: TNStreamInfo,
                        _ format: CMVideoFormatDescription, _ decoder: VTDecompressionSession) -> CGImage? {
        guard let block = makeBlockBuffer(bytes, size) else { return nil }
        var timing = CMSampleTimingInfo(duration: .invalid, presentationTimeStamp: streamTime(pts, info), decodeTimeStamp: .invalid)
        var sampleSize = size
        var sample: CMSampleBuffer?
        guard CMSampleBufferCreateReady(allocator: kCFAllocatorDefault, dataBuffer: block, formatDescription: format,
                                        sampleCount: 1, sampleTimingEntryCount: 1, sampleTimingArray: &timing,
                                        sampleSizeEntryCount: 1, sampleSizeArray: &sampleSize, sampleBufferOut: &sample) == noErr,
              let sample else { return nil }
        final class Box: @unchecked Sendable { var picture: CVImageBuffer? }
        let box = Box()
        let status = VTDecompressionSessionDecodeFrame(decoder, sampleBuffer: sample, flags: [], infoFlagsOut: nil) { status, _, buffer, _, _ in
            if status == noErr { box.picture = buffer }
        }
        VTDecompressionSessionWaitForAsynchronousFrames(decoder)
        guard status == noErr, let picture = box.picture else { return nil }
        return render(picture, info)
    }

    /// How wide one of the picture's pixels is for its height, as the picture says: 1 for nearly all.
    static func pixelShape(_ picture: CVImageBuffer) -> Double {
        let shape = CVBufferCopyAttachment(picture, kCVImageBufferPixelAspectRatioKey, nil) as? [CFString: Any]
        guard let across = shape?[kCVImageBufferPixelAspectRatioHorizontalSpacingKey] as? Double, across > 0,
              let down = shape?[kCVImageBufferPixelAspectRatioVerticalSpacingKey] as? Double, down > 0 else { return 1 }
        return across / down
    }

    /// HDR frames hold brighter-than-white values: they're rolled off into standard range.
    static func standardRange(_ picture: CVImageBuffer) -> CIImage {
        let image = CIImage(cvImageBuffer: picture)
        let transfer = CVBufferCopyAttachment(picture, kCVImageBufferTransferFunctionKey, nil) as? String
        if transfer == kCVImageBufferTransferFunction_SMPTE_ST_2084_PQ as String
            || transfer == kCVImageBufferTransferFunction_ITU_R_2100_HLG as String {
            let toneMap = CIFilter.toneMapHeadroom()
            toneMap.inputImage = image
            toneMap.sourceHeadroom = 4.9 // about 1,000 nits over a 203-nit white
            toneMap.targetHeadroom = 1
            return toneMap.outputImage ?? image
        }
        return image
    }

    private func render(_ picture: CVImageBuffer, _ info: TNStreamInfo) -> CGImage? {
        Self.render(picture, width: width, pixelAspect: info.sar_num > 0 && info.sar_den > 0 ? Double(info.sar_num) / Double(info.sar_den) : 1)
    }

    /// A small copy of a picture, in standard range.
    static func render(_ picture: CVImageBuffer, width: CGFloat, pixelAspect: Double) -> CGImage? {
        let image = standardRange(picture)
        let scale = width / (image.extent.width * pixelAspect)
        let resize = CIFilter.lanczosScaleTransform()
        resize.inputImage = image
        resize.scale = Float(scale)
        resize.aspectRatio = Float(pixelAspect)
        guard let small = resize.outputImage, let sRGB = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        return context.createCGImage(small, from: small.extent.integral, format: .RGBA8, colorSpace: sRGB)
    }

    private func scheduleClose() {
        idleClose?.cancel()
        let item = DispatchWorkItem { [weak self] in self?.closeFile() }
        idleClose = item
        queue.asyncAfter(deadline: .now() + 4, execute: item)
    }

    private func closeFile() {
        idleClose?.cancel()
        if let demuxer { tn_demuxer_close(demuxer) }
        demuxer = nil
        if setupChanged { forgetSetup() }
    }
}
