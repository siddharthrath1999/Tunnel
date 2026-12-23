// Preview pictures for the timeline: the frame near the time under the
// pointer. A second reader fetches it, so playback never waits; VideoToolbox
// decodes it, and HDR is tone-mapped to standard range so previews of HDR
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
    /// Pictures are this wide, in pixels.
    static let width: CGFloat = 320

    private let path: String
    private let queue = DispatchQueue(label: "app.tunnel.thumbnails", qos: .userInitiated)
    private let lock = NSLock()
    private var latest = 0
    // Touched only on `queue`:
    private var demuxer: OpaquePointer?
    private var info: TNStreamInfo?
    private var format: CMVideoFormatDescription?
    private var decoder: VTDecompressionSession?
    private var cache: [Int: CGImage] = [:]
    private var order: [Int] = []
    private var idleClose: DispatchWorkItem?
    private var unusable = false
    /// The film's picture has a new setup since the file was opened (a TV recording that
    /// changes size, say): the next opening starts from the first one again.
    private var setupChanged = false
    /// One for every reader, made on first use off the main thread: making one takes a while.
    private static let context = CIContext(options: [.cacheIntermediates: false])

    init(path: String) { self.path = path }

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

    /// Lets go of the file at once, so its drive can be ejected.
    func letGo() { queue.sync { closeFile() } }

    private func make(_ slot: Int) -> CGImage? {
        guard openIfNeeded(), let demuxer, let index = info?.index else { return nil }
        scheduleClose()
        guard tn_demuxer_seek(demuxer, Double(slot) * Self.step) >= 0 else { return nil }
        var packet = TNPacket()
        for _ in 0..<5_000 { // to the first picture after the seek point, a keyframe
            guard tn_demuxer_read(demuxer, &packet) == 0 else { return nil }
            guard packet.stream_index == index else { continue }
            if packet.new_setup {
                forgetSetup()
                setupChanged = true
                guard openIfNeeded() else { return nil }
            }
            guard packet.keyframe, packet.size > 0, let bytes = packet.data, let info, let format, let decoder else { continue }
            guard let image = decode(bytes, Int(packet.size), packet.pts, info, format, decoder) else { return nil }
            cache[slot] = image
            order.append(slot)
            if order.count > 150 { cache[order.removeFirst()] = nil }
            return image
        }
        return nil
    }

    private func forgetSetup() {
        if let decoder { VTDecompressionSessionInvalidate(decoder) }
        (info, format, decoder) = (nil, nil, nil)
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
        if format == nil { format = try? makeVideoFormat(info, dolbyVision: .off) }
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

    private func render(_ picture: CVImageBuffer, _ info: TNStreamInfo) -> CGImage? {
        var image = CIImage(cvImageBuffer: picture)
        // HDR frames hold brighter-than-white values: roll them off into standard range.
        let transfer = CVBufferCopyAttachment(picture, kCVImageBufferTransferFunctionKey, nil) as? String
        if transfer == kCVImageBufferTransferFunction_SMPTE_ST_2084_PQ as String
            || transfer == kCVImageBufferTransferFunction_ITU_R_2100_HLG as String {
            let toneMap = CIFilter.toneMapHeadroom()
            toneMap.inputImage = image
            toneMap.sourceHeadroom = 4.9 // about 1,000 nits over a 203-nit white
            toneMap.targetHeadroom = 1
            image = toneMap.outputImage ?? image
        }
        let pixelAspect = info.sar_num > 0 && info.sar_den > 0 ? Double(info.sar_num) / Double(info.sar_den) : 1
        let scale = Self.width / (image.extent.width * pixelAspect)
        let resize = CIFilter.lanczosScaleTransform()
        resize.inputImage = image
        resize.scale = Float(scale)
        resize.aspectRatio = Float(pixelAspect)
        guard let small = resize.outputImage, let sRGB = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        return Self.context.createCGImage(small, from: small.extent.integral, format: .RGBA8, colorSpace: sRGB)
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
