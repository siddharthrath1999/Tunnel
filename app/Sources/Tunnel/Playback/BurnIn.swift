// Burned-in captions for picture in picture (prototype 3). Picture in picture
// shows only what's enqueued on the display layer, so while it's on (and the
// video isn't Dolby Vision, whose frames can't be drawn into) Tunnel decodes
// the video itself with VideoToolbox, draws the subtitles into each frame with
// Core Image, and enqueues the finished frames instead of the compressed ones.
import AVFoundation
import CoreImage
import CTunnel
import VideoToolbox

final class BurnIn {
    private var decoder: VTDecompressionSession
    /// What `decoder` was made for: a film can change its picture's setup partway.
    private var decoding: CMVideoFormatDescription
    private let attributes: CFDictionary
    private let subtitles: OpaquePointer
    private let context = CIContext(options: [.cacheIntermediates: false])
    private var pool: CVPixelBufferPool?
    private var poolKey: (OSType, Int, Int) = (0, 0, 0)
    private var format: CMVideoFormatDescription?
    private let lock = NSLock()
    private var decoded: [(image: CVImageBuffer, pts: CMTime, duration: CMTime)] = []
    private(set) var frames = 0
    private(set) var framesWithCaptions = 0
    /// How bright subtitle white comes out in these frames, measured once.
    private(set) var white: String?

    init?(format: CMVideoFormatDescription, tenBit: Bool, subtitles: OpaquePointer) {
        let pixelFormat = tenBit ? kCVPixelFormatType_420YpCbCr10BiPlanarVideoRange
            : kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange
        attributes = [
            kCVPixelBufferPixelFormatTypeKey: NSNumber(value: pixelFormat),
            kCVPixelBufferIOSurfacePropertiesKey: [:] as [CFString: Any],
            kCVPixelBufferMetalCompatibilityKey: true,
        ] as [CFString: Any] as CFDictionary
        guard let session = Self.makeDecoder(format, attributes) else { return nil }
        decoder = session
        decoding = format
        self.subtitles = subtitles
    }

    private static func makeDecoder(_ format: CMVideoFormatDescription, _ attributes: CFDictionary) -> VTDecompressionSession? {
        var session: VTDecompressionSession?
        let status = VTDecompressionSessionCreate(
            allocator: nil, formatDescription: format, decoderSpecification: nil,
            imageBufferAttributes: attributes, outputCallback: nil,
            decompressionSessionOut: &session)
        if status != noErr { log("burn-in: couldn't start the decoder (\(status))") }
        return session
    }

    /// A new decoder where the old one can't take the picture's new setup, once the old one
    /// has handed over every frame it held back.
    private func follow(_ format: CMVideoFormatDescription) {
        guard format !== decoding else { return }
        if !VTDecompressionSessionCanAcceptFormatDescription(decoder, formatDescription: format) {
            guard let next = Self.makeDecoder(format, attributes) else { return }
            VTDecompressionSessionFinishDelayedFrames(decoder)
            VTDecompressionSessionWaitForAsynchronousFrames(decoder)
            VTDecompressionSessionInvalidate(decoder)
            decoder = next
        }
        decoding = format
    }

    deinit { VTDecompressionSessionInvalidate(decoder) }

    /// Decodes one compressed frame. Returns the finished frames the decoder
    /// has released, in display order, dropping any before `from`.
    func decode(_ sample: CMSampleBuffer, from: CMTime?) -> [CMSampleBuffer] {
        if let format = CMSampleBufferGetFormatDescription(sample) { follow(format) }
        let status = VTDecompressionSessionDecodeFrame(
            decoder, sampleBuffer: sample, flags: [._EnableTemporalProcessing], infoFlagsOut: nil
        ) { [weak self] status, _, image, pts, duration in
            guard status == noErr, let image, let self else { return }
            self.lock.lock()
            self.decoded.append((image, pts, duration))
            self.lock.unlock()
        }
        if status != noErr { log("burn-in: decode failed (\(status))") }
        return collect(from: from)
    }

    /// At the end of the file: the frames the decoder held back for reordering.
    func finish(from: CMTime?) -> [CMSampleBuffer] {
        VTDecompressionSessionFinishDelayedFrames(decoder)
        VTDecompressionSessionWaitForAsynchronousFrames(decoder)
        return collect(from: from)
    }

    private func collect(from: CMTime?) -> [CMSampleBuffer] {
        lock.lock()
        let ready = decoded
        decoded.removeAll()
        lock.unlock()
        return ready.compactMap { frame in
            if let from, frame.pts.isValid, frame.pts < from { return nil }
            return makeSample(burn(frame.image, at: frame.pts), pts: frame.pts, duration: frame.duration)
        }
    }

    /// Draws the subtitles showing at `pts` into a copy of the frame.
    private func burn(_ image: CVImageBuffer, at pts: CMTime) -> CVImageBuffer {
        frames += 1
        var caption = TNSubtitleImage()
        guard pts.isValid, tn_subtitles_render(subtitles, Int64(pts.seconds * 1000), &caption) == 1,
              let overlay = makeCaptionImage(caption),
              let attachments = CVBufferCopyAttachments(image, .shouldPropagate),
              let colorSpace = CVImageBufferCreateColorSpaceFromAttachments(attachments)?.takeRetainedValue(),
              let target = makeBuffer(like: image)
        else { return image }
        let base = CIImage(cvPixelBuffer: image)
        // Core Image counts from the bottom left; libass from the top left.
        let placed = CIImage(cgImage: overlay).transformed(by: CGAffineTransform(
            translationX: CGFloat(caption.x),
            y: base.extent.height - CGFloat(caption.y) - CGFloat(caption.height)))
        CVBufferPropagateAttachments(image, target)
        context.render(placed.composited(over: base), to: target, bounds: base.extent, colorSpace: colorSpace)
        framesWithCaptions += 1
        if white == nil { white = measureWhite(colorSpace, CVPixelBufferGetPixelFormatType(image)) }
        return target
    }

    private func makeBuffer(like image: CVImageBuffer) -> CVPixelBuffer? {
        let key = (CVPixelBufferGetPixelFormatType(image), CVPixelBufferGetWidth(image), CVPixelBufferGetHeight(image))
        if pool == nil || poolKey != key {
            let attributes: [CFString: Any] = [
                kCVPixelBufferPixelFormatTypeKey: NSNumber(value: key.0),
                kCVPixelBufferWidthKey: key.1,
                kCVPixelBufferHeightKey: key.2,
                kCVPixelBufferIOSurfacePropertiesKey: [:] as [CFString: Any],
                kCVPixelBufferMetalCompatibilityKey: true,
            ]
            pool = nil
            CVPixelBufferPoolCreate(nil, nil, attributes as CFDictionary, &pool)
            poolKey = key
        }
        guard let pool else { return nil }
        var buffer: CVPixelBuffer?
        CVPixelBufferPoolCreatePixelBuffer(nil, pool, &buffer)
        return buffer
    }

    private func makeSample(_ image: CVImageBuffer, pts: CMTime, duration: CMTime) -> CMSampleBuffer? {
        if format == nil || !CMVideoFormatDescriptionMatchesImageBuffer(format!, imageBuffer: image) {
            format = nil
            CMVideoFormatDescriptionCreateForImageBuffer(allocator: nil, imageBuffer: image, formatDescriptionOut: &format)
        }
        guard let format else { return nil }
        var timing = CMSampleTimingInfo(duration: duration, presentationTimeStamp: pts, decodeTimeStamp: .invalid)
        var sample: CMSampleBuffer?
        CMSampleBufferCreateReadyWithImageBuffer(
            allocator: nil, imageBuffer: image, formatDescription: format,
            sampleTiming: &timing, sampleBufferOut: &sample)
        return sample
    }

    /// Renders pure sRGB white the same way and reads it back: in PQ (HDR10)
    /// frames that gives the subtitle white's brightness in nits.
    private func measureWhite(_ colorSpace: CGColorSpace, _ pixelFormat: OSType) -> String {
        guard pixelFormat == kCVPixelFormatType_420YpCbCr10BiPlanarVideoRange,
              CGColorSpaceUsesITUR_2100TF(colorSpace) else {
            return "SDR frames: subtitle white is the picture's own white"
        }
        var buffer: CVPixelBuffer?
        CVPixelBufferCreate(nil, 16, 16, pixelFormat,
                            [kCVPixelBufferIOSurfacePropertiesKey: [:] as [CFString: Any]] as CFDictionary, &buffer)
        guard let buffer, let srgb = CGColorSpace(name: CGColorSpace.sRGB),
              let white = CIColor(red: 1, green: 1, blue: 1, colorSpace: srgb) else { return "not measured" }
        let patch = CIImage(color: white).cropped(to: CGRect(x: 0, y: 0, width: 16, height: 16))
        context.render(patch, to: buffer, bounds: patch.extent, colorSpace: colorSpace)
        CVPixelBufferLockBaseAddress(buffer, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }
        guard let luma = CVPixelBufferGetBaseAddressOfPlane(buffer, 0) else { return "not measured" }
        let code = Int(luma.load(as: UInt16.self) >> 6) // 10 bits, stored high
        let signal = max(0, min(1, (Double(code) - 64) / 876))
        let p = pow(signal, 1 / 78.84375)
        let nits = 10_000 * pow(max(p - 0.8359375, 0) / (18.8515625 - 18.6875 * p), 1 / 0.1593017578125)
        return String(format: "PQ frames: subtitle white is code %d of 1023, about %.0f nits", code, nits)
    }
}
