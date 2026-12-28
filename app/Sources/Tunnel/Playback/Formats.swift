// Turns the engine's stream descriptions into Core Media format descriptions.
import AudioToolbox
import CoreMedia
import CTunnel
import Foundation
import VideoToolbox

enum PlayerError: Error, CustomStringConvertible {
    case open(Int32)
    case unsupported(String)
    /// Neither its picture nor its sound can play yet: their formats' names.
    case unplayable([String])
    case coreMedia(String, OSStatus)
    /// The network drive it's on, by name.
    case notAnswering(String)
    /// The cloud service whose folder it's in, by name.
    case cloudNotAnswering(String)
    /// A cloud service that brings whole films, and a film this Mac has no room for: how big it is, and what's free.
    case noRoom(service: String, size: Int64, free: Int64)
    /// A film at the end of a web link, and why it doesn't open.
    case web(WebProblem)

    var description: String {
        switch self {
        case .open(let code): return "couldn't open the file: \(engineErrorText(code))"
        case .unsupported(let what): return "unsupported \(what)"
        case .unplayable(let formats): return "nothing in it can play yet (\(formats.joined(separator: ", ")))"
        case .coreMedia(let call, let status): return "\(call) failed (\(status))"
        case .notAnswering(let drive), .cloudNotAnswering(let drive): return "“\(drive)” isn't answering"
        case .noRoom: return "no room for it on this Mac"
        case .web(let problem): return problem.words
        }
    }

    /// What went wrong, for the viewer: plain words, and what to do where there's something to do.
    var forViewer: String {
        switch self {
        case .open(let code):
            switch code {
            case -1, -13: // EPERM, EACCES: macOS said no, as it does for a drive Tunnel wasn't allowed to use
                return "Tunnel isn't allowed to read it. If it's on an external drive, turn on Removable Volumes (or Network Volumes, for a network drive) for Tunnel in System Settings > Privacy & Security > Files and Folders."
            case -2: // ENOENT
                return "It isn't there any more: it may have been moved, renamed or deleted, or its drive unplugged."
            case -0x4144_4E49: // AVERROR_INVALIDDATA
                return "It doesn't look like a film Tunnel can read. It may be damaged, still downloading, or another kind of file."
            default:
                return "Tunnel couldn't read it (\(engineErrorText(code)))."
            }
        case .unsupported: return "Tunnel can't play this kind of file yet."
        case .unplayable(let formats):
            return formats.isEmpty ? "There's no picture or sound in it that Tunnel can find."
                : "Tunnel can't play \(formats.formatted(.list(type: .and))) yet, and there's nothing else in it to play."
        case .notAnswering(let drive):
            return "“\(drive)” isn't answering. Check that it's switched on, and that this Mac is on the same network, then try again."
        case .cloudNotAnswering(let service):
            return "\(service) isn't answering. Check that it's open, and that this Mac is online, then try again."
        case .noRoom(let service, let size, let free):
            return "\(service) brings a whole film to this Mac before it plays. This one is \(sizeText(size)), and the Mac has \(sizeText(free)) free. Make some room, then try again."
        case .web(let problem): return problem.words
        case .coreMedia: return "macOS couldn't set up playback for it (\(description))."
        }
    }
}

func engineErrorText(_ code: Int32) -> String {
    var buffer = [CChar](repeating: 0, count: 128)
    _ = tn_error_string(code, &buffer, Int32(buffer.count))
    return String(cString: buffer)
}

func fourCC(_ text: String) -> UInt32 {
    text.utf8.reduce(0) { ($0 << 8) | UInt32($1) }
}

func fourCCString(_ code: UInt32) -> String {
    String(decoding: [24, 16, 8, 0].map { UInt8((code >> UInt32($0)) & 0xFF) }, as: UTF8.self)
}

/// Reads a fixed-size C char array (imported as a tuple) as a String.
func cString<T>(_ tuple: T) -> String {
    withUnsafeBytes(of: tuple) { raw in
        String(decoding: raw.prefix { $0 != 0 }, as: UTF8.self)
    }
}

/// Converts a time in a stream's time base to CMTime.
func streamTime(_ ticks: Int64, _ info: TNStreamInfo) -> CMTime {
    guard ticks != Int64.min, info.time_base_den > 0 else { return .invalid }
    return CMTime(value: ticks * Int64(info.time_base_num), timescale: info.time_base_den)
}

// MARK: - Video

func colorPrimaries(_ code: Int32) -> CFString? {
    switch code {
    case 1: return kCMFormatDescriptionColorPrimaries_ITU_R_709_2
    case 5: return kCMFormatDescriptionColorPrimaries_EBU_3213
    case 6, 7: return kCMFormatDescriptionColorPrimaries_SMPTE_C
    case 9: return kCMFormatDescriptionColorPrimaries_ITU_R_2020
    case 11: return kCMFormatDescriptionColorPrimaries_DCI_P3
    case 12: return kCMFormatDescriptionColorPrimaries_P3_D65
    default: return nil
    }
}

func transferFunction(_ code: Int32) -> CFString? {
    switch code {
    case 1, 6, 14, 15: return kCMFormatDescriptionTransferFunction_ITU_R_709_2
    case 7: return kCMFormatDescriptionTransferFunction_SMPTE_240M_1995
    case 8: return kCMFormatDescriptionTransferFunction_Linear
    case 16: return kCMFormatDescriptionTransferFunction_SMPTE_ST_2084_PQ
    case 18: return kCMFormatDescriptionTransferFunction_ITU_R_2100_HLG
    default: return nil
    }
}

func ycbcrMatrix(_ code: Int32) -> CFString? {
    switch code {
    case 1: return kCMFormatDescriptionYCbCrMatrix_ITU_R_709_2
    case 5, 6: return kCMFormatDescriptionYCbCrMatrix_ITU_R_601_4
    case 7: return kCMFormatDescriptionYCbCrMatrix_SMPTE_240M_1995
    case 9, 10: return kCMFormatDescriptionYCbCrMatrix_ITU_R_2020
    default: return nil
    }
}

private func appendBigEndian<T: FixedWidthInteger>(_ value: T, to data: inout Data) {
    withUnsafeBytes(of: value.bigEndian) { data.append(contentsOf: $0) }
}

/// SMPTE ST 2086 in the 24-byte 'mdcv' layout: primaries G, B, R, white point,
/// then max and min luminance.
func masteringDisplayData(_ info: TNStreamInfo) -> Data {
    var data = Data()
    let p = info.mastering_primaries // Rx, Ry, Gx, Gy, Bx, By
    for value in [p.2, p.3, p.4, p.5, p.0, p.1, info.mastering_white_point.0, info.mastering_white_point.1] {
        appendBigEndian(UInt16(clamping: Int((value * 50_000).rounded())), to: &data)
    }
    appendBigEndian(UInt32(clamping: Int((info.mastering_max_luminance * 10_000).rounded())), to: &data)
    appendBigEndian(UInt32(clamping: Int((info.mastering_min_luminance * 10_000).rounded())), to: &data)
    return data
}

func contentLightData(_ info: TNStreamInfo) -> Data {
    var data = Data()
    appendBigEndian(UInt16(clamping: info.max_cll), to: &data)
    appendBigEndian(UInt16(clamping: info.max_fall), to: &data)
    return data
}

/// How to describe a Dolby Vision stream to Apple's renderer.
/// - auto: profile 5 as `dvh1`, profiles 8.x as `hvc1`, both with the record
/// - off: ignore Dolby Vision (plain HEVC with its HDR10/HLG base)
/// - hvc1 / dvh1: force that codec type, with the record
enum DolbyVisionMode: String, CaseIterable {
    case auto, off, hvc1, dvh1
}

/// Describes what `makeVideoFormat` did with Dolby Vision, for logs and the stats overlay.
func dolbyVisionSummary(_ info: TNStreamInfo, _ mode: DolbyVisionMode) -> String? {
    guard info.has_dolby_vision else { return nil }
    let packets = "\(info.dv_profile).\(info.dv_bl_signal_compatibility_id)"
    // A profile 7 file arrives converted to 8.1 by the engine.
    let file = info.dv_source_profile == 0
        ? packets : "\(info.dv_source_profile).\(info.dv_source_bl_compatibility_id)"
    if mode == .off || info.dv_config_box == 0 || info.codec != fourCC("hvc1") {
        return "Dolby Vision \(file): ignored, playing the base layer"
    }
    let name = file == packets ? "Dolby Vision \(file)" : "Dolby Vision \(file), converted to \(packets)"
    let useDvh1 = mode == .dvh1 || (mode == .auto && info.dv_bl_signal_compatibility_id == 0)
    return "\(name): sent as \(useDvh1 ? "dvh1" : "hvc1") + \(fourCCString(info.dv_config_box))"
}

/// How Apple is to decode this picture itself; it throws for one it can't on this Mac, which the
/// engine may (`canDecodePicture`).
func makeVideoFormat(_ info: TNStreamInfo, dolbyVision mode: DolbyVisionMode = .auto) throws -> CMVideoFormatDescription {
    var codecType: CMVideoCodecType
    let atom: String
    switch info.codec {
    case fourCC("hvc1"): (codecType, atom) = (kCMVideoCodecType_HEVC, "hvcC")
    case fourCC("avc1"): (codecType, atom) = (kCMVideoCodecType_H264, "avcC")
    case fourCC("av01"): (codecType, atom) = (kCMVideoCodecType_AV1, "av1C")
    default: throw PlayerError.unsupported("video codec \(cString(info.codec_name))")
    }
    // Apple decodes AV1 only in hardware, from the M3 on, and only its Main profile.
    guard codecType != kCMVideoCodecType_AV1 || (VTIsHardwareDecodeSupported(codecType) && info.profile <= 0 && hasPlainColours(info)) else {
        throw PlayerError.unsupported("video codec av1 on this Mac")
    }
    // H.264 and HEVC can't be decoded without their setup.
    guard info.extradata_size > 0 || codecType == kCMVideoCodecType_AV1 else {
        throw PlayerError.unsupported("video: \(cString(info.codec_name)) without its setup")
    }

    var ext: [CFString: Any] = [:]
    var atoms: [String: Data] = [:]
    if info.extradata_size > 0, let bytes = info.extradata {
        atoms[atom] = Data(bytes: bytes, count: Int(info.extradata_size))
    }
    // Dolby Vision: add the configuration record next to hvcC; profile 5 (no
    // HDR10/HLG base) needs the Dolby Vision codec type.
    if info.has_dolby_vision, info.codec == fourCC("hvc1"), info.dv_config_box != 0, mode != .off {
        atoms[fourCCString(info.dv_config_box)] = withUnsafeBytes(of: info.dv_config) { Data($0) }
        if mode == .dvh1 || (mode == .auto && info.dv_bl_signal_compatibility_id == 0) {
            codecType = kCMVideoCodecType_DolbyVisionHEVC
        }
    }
    if !atoms.isEmpty { ext[kCMFormatDescriptionExtension_SampleDescriptionExtensionAtoms] = atoms }
    if let v = colorPrimaries(info.color_primaries) { ext[kCMFormatDescriptionExtension_ColorPrimaries] = v }
    if let v = transferFunction(info.color_transfer) { ext[kCMFormatDescriptionExtension_TransferFunction] = v }
    if let v = ycbcrMatrix(info.color_matrix) { ext[kCMFormatDescriptionExtension_YCbCrMatrix] = v }
    ext[kCMFormatDescriptionExtension_FullRangeVideo] = info.color_range == 2
    if info.has_mastering_display {
        ext[kCMFormatDescriptionExtension_MasteringDisplayColorVolume] = masteringDisplayData(info)
    }
    if info.has_content_light {
        ext[kCMFormatDescriptionExtension_ContentLightLevelInfo] = contentLightData(info)
    }
    if info.sar_num > 0, info.sar_den > 0, info.sar_num != info.sar_den {
        ext[kCMFormatDescriptionExtension_PixelAspectRatio] = [
            kCMFormatDescriptionKey_PixelAspectRatioHorizontalSpacing: info.sar_num,
            kCMFormatDescriptionKey_PixelAspectRatioVerticalSpacing: info.sar_den,
        ]
    }

    var format: CMVideoFormatDescription?
    let status = CMVideoFormatDescriptionCreate(
        allocator: kCFAllocatorDefault, codecType: codecType,
        width: info.width, height: info.height,
        extensions: ext as CFDictionary, formatDescriptionOut: &format)
    guard status == noErr, let format else { throw PlayerError.coreMedia("CMVideoFormatDescriptionCreate", status) }
    return format
}

/// Whether the engine can decode this picture where Apple can't. Dolby Vision without ordinary
/// colours underneath (AV1's profile 10.0) needs Dolby's own decoder: it would come out purple and green.
func canDecodePicture(_ info: TNStreamInfo) -> Bool { info.decodable && hasPlainColours(info) }

private func hasPlainColours(_ info: TNStreamInfo) -> Bool {
    !(info.has_dolby_vision && info.dv_bl_signal_compatibility_id == 0)
}

// MARK: - Audio

/// Wraps an AAC AudioSpecificConfig in an MPEG-4 ES_Descriptor, the magic
/// cookie Core Audio expects for AAC.
func esdsCookie(audioSpecificConfig asc: Data) -> Data {
    func descriptor(_ tag: UInt8, _ body: Data) -> Data {
        let n = body.count
        var d = Data([tag, UInt8(0x80 | (n >> 21) & 0x7F), UInt8(0x80 | (n >> 14) & 0x7F),
                      UInt8(0x80 | (n >> 7) & 0x7F), UInt8(n & 0x7F)])
        d.append(body)
        return d
    }
    // objectType 0x40 (MPEG-4 audio), streamType 0x15, buffer size, max and average bitrate.
    var decoderConfig = Data([0x40, 0x15, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0])
    decoderConfig.append(descriptor(0x05, asc))
    var es = Data([0x00, 0x00, 0x00]) // ES_ID and flags
    es.append(descriptor(0x04, decoderConfig))
    es.append(descriptor(0x06, Data([0x02])))
    return descriptor(0x03, es)
}

/// Whether Tunnel can play this sound at all: Apple decodes the first group,
/// the engine the rest.
func canPlaySound(_ info: TNStreamInfo) -> Bool { appleDecodes(info) || info.decodable }

private func appleDecodes(_ info: TNStreamInfo) -> Bool {
    ["ec-3", "ac-3", "aac ", ".mp3", ".mp2"].map(fourCC).contains(info.codec)
}

/// Audio Apple can't decode from these containers: the engine decodes it to PCM.
func needsDecoding(_ info: TNStreamInfo) -> Bool { !appleDecodes(info) && info.decodable }

/// FFmpeg's default channel positions for a channel count, for PCM that comes
/// without any (Matroska PCM, say). The engine's decoder uses the same table.
func defaultChannelMask(_ channels: Int) -> UInt64 {
    switch channels {
    case 1: 0x4          // mono (centre)
    case 2: 0x3          // stereo
    case 3: 0xB          // 2.1
    case 4: 0x107        // 4.0
    case 5: 0x37         // 5.0
    case 6: 0x3F         // 5.1
    case 7: 0x70F        // 6.1
    case 8: 0x63F        // 7.1
    default: 0
    }
}

/// A plain name for a channel layout, for logs and the stats overlay.
func layoutName(_ mask: UInt64, _ channels: Int) -> String {
    switch mask {
    case 0x4: "mono"
    case 0x3: "stereo"
    case 0x3F: "5.1"
    case 0x60F: "5.1 (side)"
    case 0x63F: "7.1"
    case 0xFF: "7.1 (wide)"
    case 0x70F: "6.1"
    default: mask == 0 ? "\(channels) channels" : String(format: "%d channels (0x%llX)", channels, mask)
    }
}

/// Core Audio's description of where each channel goes: FFmpeg's channel bits
/// are the same as Core Audio's channel bitmap, and the samples come in bit
/// order, so the bitmap says it exactly.
func channelLayoutData(_ mask: UInt64, _ channels: Int) -> Data? {
    guard channels > 2, mask != 0, mask <= 0x3FFFF, mask.nonzeroBitCount == channels else { return nil }
    var layout = AudioChannelLayout()
    layout.mChannelLayoutTag = kAudioChannelLayoutTag_UseChannelBitmap
    layout.mChannelBitmap = AudioChannelBitmap(rawValue: UInt32(mask))
    return withUnsafeBytes(of: &layout) { Data($0) }
}

/// Interleaved 32-bit float PCM, labelled with its channel positions.
func makePCMFormat(channels: Int32, sampleRate: Int32, mask: UInt64) throws -> CMAudioFormatDescription {
    var asbd = AudioStreamBasicDescription(
        mSampleRate: Float64(sampleRate), mFormatID: kAudioFormatLinearPCM,
        mFormatFlags: kAudioFormatFlagIsFloat | kAudioFormatFlagIsPacked,
        mBytesPerPacket: UInt32(channels) * 4, mFramesPerPacket: 1, mBytesPerFrame: UInt32(channels) * 4,
        mChannelsPerFrame: UInt32(channels), mBitsPerChannel: 32, mReserved: 0)
    let layout = channelLayoutData(mask, Int(channels)) ?? Data()
    var format: CMAudioFormatDescription?
    let status = layout.withUnsafeBytes { raw in
        CMAudioFormatDescriptionCreate(
            allocator: kCFAllocatorDefault, asbd: &asbd, layoutSize: raw.count,
            layout: raw.count > 0 ? raw.baseAddress!.assumingMemoryBound(to: AudioChannelLayout.self) : nil,
            magicCookieSize: 0, magicCookie: nil, extensions: nil, formatDescriptionOut: &format)
    }
    guard status == noErr, let format else { throw PlayerError.coreMedia("CMAudioFormatDescriptionCreate", status) }
    return format
}

/// Dolby Digital Plus as its frame headers describe it, with a dec3 box as cookie.
func makeEAC3Format(sampleRate: Int32, channels: Int32, mask: UInt64, dec3: Data) throws -> CMAudioFormatDescription {
    var asbd = AudioStreamBasicDescription()
    asbd.mSampleRate = Float64(sampleRate)
    asbd.mFormatID = kAudioFormatEnhancedAC3
    asbd.mFramesPerPacket = 1536
    asbd.mChannelsPerFrame = UInt32(channels)
    let layout = channelLayoutData(mask, Int(channels)) ?? Data()
    var format: CMAudioFormatDescription?
    let status = dec3.withUnsafeBytes { rawCookie in
        layout.withUnsafeBytes { rawLayout in
            CMAudioFormatDescriptionCreate(
                allocator: kCFAllocatorDefault, asbd: &asbd, layoutSize: rawLayout.count,
                layout: rawLayout.count > 0 ? rawLayout.baseAddress!.assumingMemoryBound(to: AudioChannelLayout.self) : nil,
                magicCookieSize: rawCookie.count, magicCookie: rawCookie.count > 0 ? rawCookie.baseAddress : nil,
                extensions: nil, formatDescriptionOut: &format)
        }
    }
    guard status == noErr, let format else { throw PlayerError.coreMedia("CMAudioFormatDescriptionCreate", status) }
    return format
}

func makeAudioFormat(_ info: TNStreamInfo) throws -> CMAudioFormatDescription {
    var asbd = AudioStreamBasicDescription()
    asbd.mSampleRate = Float64(info.sample_rate)
    asbd.mChannelsPerFrame = UInt32(max(info.channels, 1))
    var cookie = Data()
    switch info.codec {
    case fourCC("ec-3"):
        asbd.mFormatID = kAudioFormatEnhancedAC3
        asbd.mFramesPerPacket = 1536
        // From MP4, FFmpeg keeps the whole dec3 box, which also signals Atmos (JOC).
        if info.extradata_size > 0, let bytes = info.extradata {
            cookie = Data(bytes: bytes, count: Int(info.extradata_size))
        }
    case fourCC("ac-3"):
        asbd.mFormatID = kAudioFormatAC3
        asbd.mFramesPerPacket = 1536
    case fourCC("aac "):
        asbd.mFormatID = kAudioFormatMPEG4AAC
        asbd.mFramesPerPacket = info.frame_size > 0 ? UInt32(info.frame_size) : 1024
        if info.extradata_size > 0, let bytes = info.extradata {
            let asc = Data(bytes: bytes, count: Int(info.extradata_size))
            cookie = esdsCookie(audioSpecificConfig: asc)
            // The setup bytes say how long each packet really is: high-efficiency
            // AAC doubles the sample rate and the samples in every packet.
            if let config = AACConfig(asc), config.sampleRate > 0 {
                asbd.mSampleRate = Float64(config.sbr ? config.outputRate : config.sampleRate)
                asbd.mFramesPerPacket = UInt32(config.frameLength * (config.sbr ? 2 : 1))
                if config.sbr {
                    asbd.mFormatID = config.ps ? kAudioFormatMPEG4AAC_HE_V2 : kAudioFormatMPEG4AAC_HE
                    if config.ps { asbd.mChannelsPerFrame = 2 }
                }
            }
        }
    case fourCC(".mp3"):
        asbd.mFormatID = kAudioFormatMPEGLayer3
        asbd.mFramesPerPacket = info.sample_rate >= 32_000 ? 1152 : 576
    case fourCC(".mp2"):
        asbd.mFormatID = kAudioFormatMPEGLayer2
        asbd.mFramesPerPacket = 1152
    default:
        throw PlayerError.unsupported("audio codec \(cString(info.codec_name))")
    }

    let layout = channelLayoutData(info.channel_mask, Int(info.channels)) ?? Data()
    var format: CMAudioFormatDescription?
    let status = cookie.withUnsafeBytes { rawCookie in
        layout.withUnsafeBytes { rawLayout in
            CMAudioFormatDescriptionCreate(
                allocator: kCFAllocatorDefault, asbd: &asbd, layoutSize: rawLayout.count,
                layout: rawLayout.count > 0 ? rawLayout.baseAddress!.assumingMemoryBound(to: AudioChannelLayout.self) : nil,
                magicCookieSize: rawCookie.count, magicCookie: rawCookie.count > 0 ? rawCookie.baseAddress : nil,
                extensions: nil, formatDescriptionOut: &format)
        }
    }
    guard status == noErr, let format else { throw PlayerError.coreMedia("CMAudioFormatDescriptionCreate", status) }
    return format
}

/// Copies packet bytes into a new Core Media block buffer.
func makeBlockBuffer(_ bytes: UnsafePointer<UInt8>, _ size: Int) -> CMBlockBuffer? {
    var block: CMBlockBuffer?
    guard CMBlockBufferCreateWithMemoryBlock(
        allocator: kCFAllocatorDefault, memoryBlock: nil, blockLength: size,
        blockAllocator: kCFAllocatorDefault, customBlockSource: nil, offsetToData: 0,
        dataLength: size, flags: kCMBlockBufferAssureMemoryNowFlag, blockBufferOut: &block) == noErr,
        let block,
        CMBlockBufferReplaceDataBytes(with: bytes, blockBuffer: block, offsetIntoDestination: 0, dataLength: size) == noErr
    else { return nil }
    return block
}

/// What an AAC stream's setup bytes (its AudioSpecificConfig) say: the core
/// sample rate, whether spectral band replication doubles it (high-efficiency
/// AAC) or parametric stereo adds a channel, and the samples in each frame.
struct AACConfig {
    var objectType = 2
    var sampleRate = 0
    var outputRate = 0
    var channelConfig = 0
    var frameLength = 1024
    var sbr = false
    var ps = false

    init?(_ data: Data) {
        var bits = BitReader(data)
        func readObjectType() -> Int? {
            guard let type = bits.read(5) else { return nil }
            return type == 31 ? bits.read(6).map { 32 + $0 } : type
        }
        func rate() -> Int? {
            guard let index = bits.read(4) else { return nil }
            if index == 15 { return bits.read(24) }
            let rates = [96000, 88200, 64000, 48000, 44100, 32000, 24000, 22050, 16000, 12000, 11025, 8000, 7350]
            return index < rates.count ? rates[index] : nil
        }
        guard var type = readObjectType(), let core = rate(), let channels = bits.read(4) else { return nil }
        sampleRate = core
        outputRate = core
        channelConfig = channels
        if type == 5 || type == 29 { // signalled up front: SBR, with parametric stereo for 29
            sbr = true
            ps = type == 29
            guard let extended = rate(), let underlying = readObjectType() else { return nil }
            outputRate = extended
            type = underlying
        }
        objectType = type
        if [1, 2, 3, 4, 6, 7, 17, 19, 20, 21, 22, 23].contains(type) { // GASpecificConfig
            guard let shortFrames = bits.read(1) else { return }
            frameLength = shortFrames == 1 ? 960 : 1024
            guard let dependsOnCore = bits.read(1) else { return }
            if dependsOnCore == 1 { _ = bits.read(14) }
            guard let extensionFlag = bits.read(1) else { return }
            if channels == 0 { return } // a program config element follows: not needed here
            if type == 6 || type == 20 { _ = bits.read(3) }
            if extensionFlag == 1 {
                if type == 22 { _ = bits.read(16) }
                if [17, 19, 20, 23].contains(type) { _ = bits.read(3) }
                _ = bits.read(1)
            }
        }
        // Signalled backward-compatibly: a sync extension after the config.
        if !sbr, bits.remaining >= 16, bits.peek(11) == 0x2B7 {
            _ = bits.read(11)
            if readObjectType() == 5, bits.read(1) == 1 {
                sbr = true
                if let extended = rate() { outputRate = extended }
                if bits.remaining >= 12, bits.peek(11) == 0x548 {
                    _ = bits.read(11)
                    ps = bits.read(1) == 1
                }
            }
        }
    }
}

/// Reads big-endian bit fields.
struct BitReader {
    private let bytes: [UInt8]
    private var position = 0
    init(_ data: Data) { bytes = [UInt8](data) }
    var remaining: Int { bytes.count * 8 - position }

    func peek(_ count: Int) -> Int? {
        guard count <= remaining else { return nil }
        var value = 0
        for i in 0..<count {
            let bit = position + i
            value = value << 1 | Int(bytes[bit >> 3] >> (7 - UInt8(bit & 7)) & 1)
        }
        return value
    }

    mutating func read(_ count: Int) -> Int? {
        guard let value = peek(count) else { return nil }
        position += count
        return value
    }
}

/// A picture format's everyday name, from FFmpeg's codec name.
func pictureName(_ codecName: String) -> String {
    switch codecName {
    case "h264": "H.264"
    case "hevc": "HEVC"
    case "vvc": "H.266"
    case "av1": "AV1"
    case "vp8": "VP8"
    case "vp9": "VP9"
    case "mpeg1video": "MPEG-1"
    case "mpeg2video": "MPEG-2"
    case "mpeg4": "MPEG-4 (Xvid or DivX)"
    case "msmpeg4v1", "msmpeg4v2", "msmpeg4v3": "early DivX"
    case "wmv1", "wmv2", "wmv3", "vc1": "Windows Media Video"
    case "prores": "ProRes"
    case "dnxhd": "DNxHD"
    case "mjpeg": "Motion JPEG"
    case "dvvideo": "DV"
    case "theora": "Theora"
    case "flv1", "vp6", "vp6f", "vp6a": "Flash video"
    case "h263", "h263i": "H.263"
    case let name: name.uppercased()
    }
}

/// A sound format's everyday name, from FFmpeg's codec name.
func soundName(_ codecName: String) -> String {
    switch codecName {
    case "eac3": "Dolby Digital Plus"
    case "ac3": "Dolby Digital"
    case "aac": "AAC"
    case "truehd", "mlp": "TrueHD"
    case "dts", "dca": "DTS"
    case "flac": "FLAC"
    case "opus": "Opus"
    case "vorbis": "Vorbis"
    case "mp3", "mp3float": "MP3"
    case "mp2": "MP2"
    case "alac": "Apple Lossless"
    case "wmav1", "wmav2", "wmapro", "wmalossless", "wmavoice": "Windows Media Audio"
    case let name where name.hasPrefix("pcm"): "PCM"
    case let name: name.uppercased()
    }
}

/// A four-character code as text ("aach").
func fourCCText(_ code: UInt32) -> String {
    String(bytes: [24, 16, 8, 0].map { UInt8(truncatingIfNeeded: code >> $0) }, encoding: .ascii) ?? "\(code)"
}
