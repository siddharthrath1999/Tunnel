// Pictures Apple can't decode on this Mac (VP9, VP8, AV1 before the M3, MPEG-2, Xvid, Windows
// Media, ProRes and more): the engine decodes them, and they go to Apple's renderer as finished
// frames, on the same clock as everything else.
import AVFoundation
import CoreMedia
import CTunnel
import CoreVideo
import QuartzCore

/// Not thread-safe: each belongs to the queue of whoever made it.
final class PictureDecoder {
    struct Frame {
        let image: CVPixelBuffer
        let pts: CMTime
        let duration: CMTime
    }

    enum Next {
        case frame(Frame)
        /// It needs more packets first (after `finish`: the film is over).
        case wantsPackets
        /// Time's up, with frames still to pass over: ask again.
        case later
    }

    private let decoder: OpaquePointer // TNVideoDecoder
    private let info: TNStreamInfo
    private var finishing = false
    /// The film has ended and every frame has been handed out.
    private(set) var isOver = false
    /// Damaged pictures left out, since the film opened.
    private(set) var failures = 0
    private var pool: CVPixelBufferPool?
    private var poolKey: (OSType, Int, Int) = (0, 0, 0)
    /// The size of the last frame handed out.
    private(set) var size: (width: Int, height: Int)?

    /// `single`: for one keyframe at a time, as previews need.
    init(_ demuxer: OpaquePointer, _ info: TNStreamInfo, single: Bool = false) throws {
        guard tn_video_frame_size() == MemoryLayout<TNVideoFrame>.size else {
            fatalError("tunnel.h and tunnel-capi disagree on TNVideoFrame's layout")
        }
        var handle: OpaquePointer?
        let rc = tn_video_decoder_open(demuxer, info.index, single, &handle)
        guard rc == 0, let handle else { throw PlayerError.open(rc) }
        decoder = handle
        self.info = info
    }

    deinit { tn_video_decoder_close(decoder) }

    /// How many packets wait, still compressed.
    var waiting: Int { Int(tn_video_decoder_waiting(decoder)) }

    /// Takes the packet `demuxer` just read.
    func send(from demuxer: OpaquePointer) {
        if tn_video_decoder_send(decoder, demuxer) < 0 { failures += 1 }
    }

    /// The film has no more packets.
    func finish() {
        finishing = true
        tn_video_decoder_finish(decoder)
    }

    /// Forgets every packet and frame, for a jump.
    func flush() {
        finishing = false
        isOver = false
        tn_video_decoder_flush(decoder)
    }

    /// The next frame to show. Those that end before `target` are only decoded, for the ones
    /// after them to build on; that stops at `deadline`, so a new jump never waits long.
    func next(after target: CMTime? = nil, until deadline: CFTimeInterval = .infinity) -> Next {
        var frame = TNVideoFrame()
        while true {
            let rc = tn_video_decoder_receive(decoder, &frame)
            if rc == 1 {
                if finishing { isOver = true }
                return .wantsPackets
            }
            if rc == 0 {
                let pts = streamTime(frame.pts, info)
                let duration = frame.duration > 0 ? streamTime(frame.duration, info) : CMTime.invalid
                // (A frame that's on screen as the jump lands is shown, however long it lasts.)
                let end = duration.isValid ? pts + duration : pts
                if target == nil || !pts.isValid || end > target! {
                    if let image = copy(frame) { return .frame(Frame(image: image, pts: pts, duration: duration)) }
                    failures += 1
                }
            } else {
                failures += 1
            }
            if CACurrentMediaTime() > deadline { return .later }
        }
    }

    // MARK: Pixels

    private func copy(_ frame: TNVideoFrame) -> CVPixelBuffer? {
        guard let buffer = makeBuffer(frame) else { return nil }
        CVPixelBufferLockBaseAddress(buffer, [])
        defer { CVPixelBufferUnlockBaseAddress(buffer, []) }
        guard let luma = CVPixelBufferGetBaseAddressOfPlane(buffer, 0),
              let chroma = CVPixelBufferGetBaseAddressOfPlane(buffer, 1) else { return nil }
        let strides = (CVPixelBufferGetBytesPerRowOfPlane(buffer, 0), CVPixelBufferGetBytesPerRowOfPlane(buffer, 1))
        guard tn_video_decoder_copy(
            decoder, luma.assumingMemoryBound(to: UInt8.self), strides.0, strides.0 * CVPixelBufferGetHeightOfPlane(buffer, 0),
            chroma.assumingMemoryBound(to: UInt8.self), strides.1, strides.1 * CVPixelBufferGetHeightOfPlane(buffer, 1)) == 0
        else { return nil }
        describe(frame, on: buffer)
        size = (Int(frame.width), Int(frame.height))
        return buffer
    }

    private func makeBuffer(_ frame: TNVideoFrame) -> CVPixelBuffer? {
        let full = frame.full_range
        let format: OSType = switch (frame.chroma, frame.bit_depth > 8) {
        case (422, false): full ? kCVPixelFormatType_422YpCbCr8BiPlanarFullRange : kCVPixelFormatType_422YpCbCr8BiPlanarVideoRange
        case (422, true): full ? kCVPixelFormatType_422YpCbCr10BiPlanarFullRange : kCVPixelFormatType_422YpCbCr10BiPlanarVideoRange
        case (444, false): full ? kCVPixelFormatType_444YpCbCr8BiPlanarFullRange : kCVPixelFormatType_444YpCbCr8BiPlanarVideoRange
        case (444, true): full ? kCVPixelFormatType_444YpCbCr10BiPlanarFullRange : kCVPixelFormatType_444YpCbCr10BiPlanarVideoRange
        case (_, false): full ? kCVPixelFormatType_420YpCbCr8BiPlanarFullRange : kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange
        case (_, true): full ? kCVPixelFormatType_420YpCbCr10BiPlanarFullRange : kCVPixelFormatType_420YpCbCr10BiPlanarVideoRange
        }
        let key = (format, Int(frame.width), Int(frame.height))
        if pool == nil || poolKey != key {
            pool = makePixelBufferPool(format, width: key.1, height: key.2)
            poolKey = key
        }
        guard let pool else { return nil }
        var buffer: CVPixelBuffer?
        CVPixelBufferPoolCreatePixelBuffer(nil, pool, &buffer)
        return buffer
    }

    /// Tells Apple the frame's colours and its pixels' shape. Old films rarely say: as televisions
    /// do, those of standard definition are taken for BT.601, bigger ones for BT.709.
    private func describe(_ frame: TNVideoFrame, on buffer: CVPixelBuffer) {
        let standard = frame.width <= 1024 && frame.height <= 576
        let primaries = colorPrimaries(frame.color_primaries)
            ?? (standard ? (frame.height > 486 ? kCVImageBufferColorPrimaries_EBU_3213 : kCVImageBufferColorPrimaries_SMPTE_C)
                : kCVImageBufferColorPrimaries_ITU_R_709_2)
        let matrix = ycbcrMatrix(frame.color_matrix)
            ?? (standard ? kCVImageBufferYCbCrMatrix_ITU_R_601_4 : kCVImageBufferYCbCrMatrix_ITU_R_709_2)
        var notes: [CFString: Any] = [
            kCVImageBufferColorPrimariesKey: primaries,
            kCVImageBufferTransferFunctionKey: transferFunction(frame.color_transfer) ?? kCVImageBufferTransferFunction_ITU_R_709_2,
            kCVImageBufferYCbCrMatrixKey: matrix,
        ]
        if info.has_mastering_display { notes[kCVImageBufferMasteringDisplayColorVolumeKey] = masteringDisplayData(info) }
        if info.has_content_light { notes[kCVImageBufferContentLightLevelInfoKey] = contentLightData(info) }
        if frame.sar_num > 0, frame.sar_den > 0, frame.sar_num != frame.sar_den {
            notes[kCVImageBufferPixelAspectRatioKey] = [
                kCVImageBufferPixelAspectRatioHorizontalSpacingKey: frame.sar_num,
                kCVImageBufferPixelAspectRatioVerticalSpacingKey: frame.sar_den,
            ]
        }
        // The pool hands buffers out again with what was last said about them.
        CVBufferRemoveAllAttachments(buffer)
        CVBufferSetAttachments(buffer, notes as CFDictionary, .shouldPropagate)
    }
}

/// Buffers both Apple's renderer and Core Image can use without copying.
func makePixelBufferPool(_ format: OSType, width: Int, height: Int) -> CVPixelBufferPool? {
    let attributes: [CFString: Any] = [
        kCVPixelBufferPixelFormatTypeKey: NSNumber(value: format),
        kCVPixelBufferWidthKey: width,
        kCVPixelBufferHeightKey: height,
        kCVPixelBufferIOSurfacePropertiesKey: [:] as [CFString: Any],
        kCVPixelBufferMetalCompatibilityKey: true,
    ]
    var pool: CVPixelBufferPool?
    CVPixelBufferPoolCreate(nil, nil, attributes as CFDictionary, &pool)
    return pool
}

/// Wraps finished frames for Apple's renderer.
struct FrameWrapper {
    private var format: CMVideoFormatDescription?

    mutating func sample(_ image: CVImageBuffer, pts: CMTime, duration: CMTime) -> CMSampleBuffer? {
        if format.map({ !CMVideoFormatDescriptionMatchesImageBuffer($0, imageBuffer: image) }) ?? true {
            format = nil
            CMVideoFormatDescriptionCreateForImageBuffer(allocator: nil, imageBuffer: image, formatDescriptionOut: &format)
        }
        guard let format else { return nil }
        var timing = CMSampleTimingInfo(duration: duration, presentationTimeStamp: pts, decodeTimeStamp: .invalid)
        var sample: CMSampleBuffer?
        CMSampleBufferCreateReadyWithImageBuffer(
            allocator: nil, imageBuffer: image, formatDescription: format, sampleTiming: &timing, sampleBufferOut: &sample)
        return sample
    }
}
