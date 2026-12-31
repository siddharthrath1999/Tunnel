// Burned-in captions for picture in picture (prototype 3). Picture in picture
// shows only what's enqueued on the display layer, so while it's on (and the
// video isn't Dolby Vision, whose frames can't be drawn into) Tunnel decodes
// the video itself (`AppleDecoder`, or the engine's `PictureDecoder`), draws the
// subtitles into each frame with Core Image, and enqueues the finished frames
// instead of the compressed ones.
import AVFoundation
import CoreImage
import CTunnel

final class BurnIn {
    private let subtitles: OpaquePointer
    private let context = CIContext(options: [.cacheIntermediates: false])
    private var pool: CVPixelBufferPool?
    private var poolKey: (OSType, Int, Int) = (0, 0, 0)
    private var wrapper = FrameWrapper()
    /// The picture's size the captions were last laid out for.
    private var captionSize = (0, 0)
    private(set) var frames = 0
    private(set) var framesWithCaptions = 0
    /// How bright subtitle white comes out in these frames, measured once.
    private(set) var white: String?

    init(subtitles: OpaquePointer) { self.subtitles = subtitles }

    /// A decoded frame with its captions drawn in, ready to show.
    func finished(_ image: CVImageBuffer, pts: CMTime, duration: CMTime) -> CMSampleBuffer? {
        wrapper.sample(burn(image, at: pts), pts: pts, duration: duration)
    }

    /// The same without the wrapping, for an encoder (AirPlay).
    func drawn(_ image: CVImageBuffer, at pts: CMTime) -> CVPixelBuffer { burn(image, at: pts) }

    /// Draws the subtitles showing at `pts` into a copy of the frame.
    private func burn(_ image: CVImageBuffer, at pts: CMTime) -> CVImageBuffer {
        frames += 1
        // Captions are drawn at the picture's own size, then scaled with it.
        let size = (CVPixelBufferGetWidth(image), CVPixelBufferGetHeight(image))
        if size != captionSize {
            captionSize = size
            tn_subtitles_set_size(subtitles, Int32(size.0), Int32(size.1), Int32(size.0), Int32(size.1))
        }
        var caption = TNSubtitleImage()
        guard pts.isValid, tn_subtitles_render(subtitles, Int64(pts.seconds * 1000), &caption) == 1,
              let overlay = makeCaptionImage(caption),
              let attachments = CVBufferCopyAttachments(image, .shouldPropagate),
              let colorSpace = CVImageBufferCreateColorSpaceFromAttachments(attachments)?.takeRetainedValue(),
              let target = makeBuffer(like: image)
        else { return image }
        let base = CIImage(cvPixelBuffer: image)
        // Core Image counts from the bottom left; the engine from the top left. A disc's subtitles
        // are drawn at another size than they were made in.
        let placed = CIImage(cgImage: overlay)
            .transformed(by: CGAffineTransform(scaleX: CGFloat(caption.width) / CGFloat(overlay.width),
                                               y: CGFloat(caption.height) / CGFloat(overlay.height)))
            .transformed(by: CGAffineTransform(
                translationX: CGFloat(caption.x),
                y: base.extent.height - CGFloat(caption.y) - CGFloat(caption.height)))
        CVBufferPropagateAttachments(image, target)
        context.render(placed.composited(over: base), to: target, bounds: base.extent, colorSpace: colorSpace)
        framesWithCaptions += 1
        if white == nil { white = measureWhite(colorSpace, CVPixelBufferGetPixelFormatType(target)) }
        return target
    }

    private func makeBuffer(like image: CVImageBuffer) -> CVPixelBuffer? {
        // Core Image draws into the usual kind of frame: half the colour detail, 8 or 10 bits.
        let deep = [kCVPixelFormatType_420YpCbCr10BiPlanarVideoRange, kCVPixelFormatType_420YpCbCr10BiPlanarFullRange,
                    kCVPixelFormatType_422YpCbCr10BiPlanarVideoRange, kCVPixelFormatType_422YpCbCr10BiPlanarFullRange,
                    kCVPixelFormatType_444YpCbCr10BiPlanarVideoRange, kCVPixelFormatType_444YpCbCr10BiPlanarFullRange]
            .contains(CVPixelBufferGetPixelFormatType(image))
        let key = (deep ? kCVPixelFormatType_420YpCbCr10BiPlanarVideoRange : kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange,
                   CVPixelBufferGetWidth(image), CVPixelBufferGetHeight(image))
        if pool == nil || poolKey != key {
            pool = makePixelBufferPool(key.0, width: key.1, height: key.2)
            poolKey = key
        }
        guard let pool else { return nil }
        var buffer: CVPixelBuffer?
        CVPixelBufferPoolCreatePixelBuffer(nil, pool, &buffer)
        return buffer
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
