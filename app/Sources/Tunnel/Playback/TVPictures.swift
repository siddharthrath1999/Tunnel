// Pictures a TV can't take as they are (AirPlay, D129): MPEG-2, VP9, AV1, a TV recording's halves, or any
// film whose subtitles have to be drawn into it. They're decoded as for the Mac's own screen, and Apple's
// encoder makes them H.264, or HEVC where they're deep, bright or bigger than HD.
import CTunnel
import VideoToolbox

final class TVPictures {
    let width: Int, height: Int
    /// How Apple's encoder describes what it makes: the same for every piece.
    let format: CMVideoFormatDescription
    var words: String { "made into \(isHEVC ? "HEVC" : "H.264") \(width)×\(height)" }

    private let isHEVC: Bool, isDeep: Bool, rate: Double, info: TNStreamInfo
    private var encoder: VTCompressionSession?
    private var mover: VTPixelTransferSession?
    private var pool: CVPixelBufferPool?
    private let lock = NSLock()
    private var made: [TVSample] = [] // guarded by `lock`
    private var failed: OSStatus = noErr // so is this

    /// `most`: how many lines at most, for a home network that isn't quick.
    init?(_ info: TNStreamInfo, most: Int = 2160) {
        self.info = info
        let shape = info.sar_num > 0 && info.sar_den > 0 ? Double(info.sar_num) / Double(info.sar_den) : 1
        // (Square pixels, and no more of them than 4K has.)
        let wide = Double(info.width) * max(1, shape), high = Double(info.height) / min(1, shape)
        let scale = min(1, Double(most) * 16 / 9 / max(1, wide), Double(most) / max(1, high))
        width = max(2, Int((wide * scale / 2).rounded()) * 2)
        height = max(2, Int((high * scale / 2).rounded()) * 2)
        isDeep = info.bit_depth > 8
        isHEVC = isDeep || width > 1920 || height > 1088
        let said = info.frame_rate_den > 0 ? Double(info.frame_rate_num) / Double(info.frame_rate_den) : 25
        rate = min(60, max(10, said) * (said <= 30 && (info.interlaced || cString(info.codec_name) == "mpeg2video") ? 2 : 1)) // (halves: two pictures for each)
        pool = makePixelBufferPool(isDeep ? kCVPixelFormatType_420YpCbCr10BiPlanarVideoRange : kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange, width: width, height: height)
        // What it makes is described by a first picture, which goes nowhere.
        guard let pool, let encoder = Self.encoder(width, height, isHEVC, isDeep, rate, info) else { return nil }
        nonisolated(unsafe) var described: CMVideoFormatDescription?
        var blank: CVPixelBuffer?
        CVPixelBufferPoolCreatePixelBuffer(nil, pool, &blank)
        guard let blank else { return nil }
        VTCompressionSessionEncodeFrame(encoder, imageBuffer: blank, presentationTimeStamp: .zero, duration: .invalid, frameProperties: nil, infoFlagsOut: nil) { _, _, sample in described = sample?.formatDescription }
        VTCompressionSessionCompleteFrames(encoder, untilPresentationTimeStamp: .invalid)
        VTCompressionSessionInvalidate(encoder)
        guard let described else { return nil }
        format = described
        VTPixelTransferSessionCreate(allocator: nil, pixelTransferSessionOut: &mover)
        if let mover { VTSessionSetProperty(mover, key: kVTPixelTransferPropertyKey_ScalingMode, value: kVTScalingMode_Normal) }
    }

    deinit { reset() }

    func reset() {
        if let encoder { VTCompressionSessionInvalidate(encoder) }
        encoder = nil
        lock.withLock { made.removeAll() }
    }

    /// A picture to be shown at `time` (ticks); `begins` a piece with it.
    func take(_ image: CVPixelBuffer, at time: Int64, begins: Bool) {
        if encoder == nil { encoder = Self.encoder(width, height, isHEVC, isDeep, rate, info) }
        guard let encoder, let picture = fitted(image) else { return }
        let how = begins ? [kVTEncodeFrameOptionKey_ForceKeyFrame: true] as CFDictionary : nil
        VTCompressionSessionEncodeFrame(encoder, imageBuffer: picture, presentationTimeStamp: CMTime(value: time, timescale: TVBoxes.pictureTicks), duration: .invalid, frameProperties: how, infoFlagsOut: nil) { [weak self] status, _, sample in
            guard let self else { return }
            guard status == noErr, let sample, let data = try? sample.dataBuffer?.dataBytes() else { return lock.withLock { self.failed = status } }
            let notWhole = (CMSampleBufferGetSampleAttachmentsArray(sample, createIfNecessary: false) as? [[CFString: Any]])?.first?[kCMSampleAttachmentKey_NotSync] as? Bool ?? false
            lock.withLock { self.made.append(TVSample(data: data, time: time, length: 0, isWhole: !notWhole)) }
        }
    }

    /// Everything it was given, made. The encoder keeps nothing back after this.
    func finish() -> [TVSample] {
        if let encoder { VTCompressionSessionCompleteFrames(encoder, untilPresentationTimeStamp: .invalid) }
        return lock.withLock { defer { made.removeAll() }; return made }
    }

    /// Whether the encoder gave up (macOS can take it away, as when the Mac sleeps); says so once.
    func hasFailed() -> Bool { lock.withLock { defer { failed = noErr }; return failed != noErr } }

    /// The picture in the size and kind the encoder was made for.
    private func fitted(_ image: CVPixelBuffer) -> CVPixelBuffer? {
        let kind = CVPixelBufferGetPixelFormatType(image)
        if CVPixelBufferGetWidth(image) == width, CVPixelBufferGetHeight(image) == height,
           kind == (isDeep ? kCVPixelFormatType_420YpCbCr10BiPlanarVideoRange : kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange) { return image }
        var fitted: CVPixelBuffer?
        guard let pool, let mover, CVPixelBufferPoolCreatePixelBuffer(nil, pool, &fitted) == kCVReturnSuccess, let fitted,
              VTPixelTransferSessionTransferImage(mover, from: image, to: fitted) == noErr else { return nil }
        return fitted
    }

    private static func encoder(_ width: Int, _ height: Int, _ isHEVC: Bool, _ isDeep: Bool, _ rate: Double, _ info: TNStreamInfo) -> VTCompressionSession? {
        var made: VTCompressionSession?
        guard VTCompressionSessionCreate(allocator: nil, width: Int32(width), height: Int32(height), codecType: isHEVC ? kCMVideoCodecType_HEVC : kCMVideoCodecType_H264,
                                         encoderSpecification: nil, imageBufferAttributes: nil, compressedDataAllocator: nil, outputCallback: nil, refcon: nil, compressionSessionOut: &made) == noErr, let made else { return nil }
        func set(_ key: CFString, _ value: Any) { VTSessionSetProperty(made, key: key, value: value as CFTypeRef) }
        let size = width * height, base = size > 1920 * 1088 ? 32_000_000 : size > 1280 * 720 ? 14_000_000 : size > 1024 * 576 ? 9_000_000 : 5_000_000
        set(kVTCompressionPropertyKey_ProfileLevel, isDeep ? kVTProfileLevel_HEVC_Main10_AutoLevel : isHEVC ? kVTProfileLevel_HEVC_Main_AutoLevel : kVTProfileLevel_H264_High_AutoLevel)
        set(kVTCompressionPropertyKey_RealTime, false)
        set(kVTCompressionPropertyKey_AllowFrameReordering, false)
        set(kVTCompressionPropertyKey_ExpectedFrameRate, rate)
        set(kVTCompressionPropertyKey_AverageBitRate, rate > 35 ? base * 3 / 2 : base)
        set(kVTCompressionPropertyKey_MaxKeyFrameInterval, 100_000)
        // Colours, said to the encoder (never written onto a picture), as the player says them to the screen.
        let small = info.width <= 1024 && info.height <= 576
        set(kVTCompressionPropertyKey_ColorPrimaries, colorPrimaries(info.color_primaries) ?? (small ? (info.height > 486 ? kCMFormatDescriptionColorPrimaries_EBU_3213 : kCMFormatDescriptionColorPrimaries_SMPTE_C) : kCMFormatDescriptionColorPrimaries_ITU_R_709_2))
        set(kVTCompressionPropertyKey_TransferFunction, transferFunction(info.color_transfer) ?? kCMFormatDescriptionTransferFunction_ITU_R_709_2)
        set(kVTCompressionPropertyKey_YCbCrMatrix, ycbcrMatrix(info.color_matrix) ?? (small ? kCMFormatDescriptionYCbCrMatrix_ITU_R_601_4 : kCMFormatDescriptionYCbCrMatrix_ITU_R_709_2))
        if isDeep {
            set(kVTCompressionPropertyKey_PreserveDynamicHDRMetadata, false)
            if info.has_mastering_display { set(kVTCompressionPropertyKey_MasteringDisplayColorVolume, masteringDisplayData(info)) }
            if info.has_content_light { set(kVTCompressionPropertyKey_ContentLightLevelInfo, contentLightData(info)) }
        }
        return made
    }
}
