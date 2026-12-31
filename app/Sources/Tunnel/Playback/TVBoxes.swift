// The MP4 a TV gets (AirPlay, D129): a small header that describes the picture and the sound, then the
// film in pieces of a few seconds, each complete in itself (fragmented MP4, as HTTP Live Streaming wants
// it). Tunnel writes it itself: the film's own pictures and sound go in as they are, byte for byte.
import CoreMedia
import Foundation

/// One picture, or one packet of sound, on its way into a piece. Times in the track's own ticks.
struct TVSample {
    let data: Data
    let time: Int64
    var length: Int64
    var isWhole = true // a picture that needs no other
}

enum TVBoxes {
    /// Pictures are timed in these, sound in its own samples.
    static let pictureTicks: Int32 = 90_000

    struct Track {
        let id: UInt32, ticks: Int32
        let isPicture: Bool
        let entry: Data // how it's stored (the "sample entry")
        var width = 0, height = 0
    }

    // MARK: The header

    static func header(_ tracks: [Track]) -> Data {
        var movie = box("mvhd", version: 0, flags: 0, [zeros(8), be32(1000), be32(0), be32(0x10000), be16(0x100), zeros(10), matrix, zeros(24), be32(UInt32(tracks.count + 1))])
        for track in tracks {
            let head = box("tkhd", version: 0, flags: 3, [zeros(8), be32(track.id), zeros(8), zeros(8), be16(0), be16(0), be16(track.isPicture ? 0 : 0x100), zeros(2), matrix,
                                                          be32(UInt32(track.width) << 16), be32(UInt32(track.height) << 16)])
            let nothing = box("stts", version: 0, flags: 0, [be32(0)]) + box("stsc", version: 0, flags: 0, [be32(0)])
                + box("stsz", version: 0, flags: 0, [be32(0), be32(0)]) + box("stco", version: 0, flags: 0, [be32(0)])
            let table = box("stbl", [box("stsd", version: 0, flags: 0, [be32(1), track.entry]), nothing])
            let place = box("dinf", [box("dref", version: 0, flags: 0, [be32(1), box("url ", version: 0, flags: 1, [])])])
            let kind = track.isPicture ? box("vmhd", version: 0, flags: 1, [zeros(8)]) : box("smhd", version: 0, flags: 0, [zeros(4)])
            let media = box("mdia", [box("mdhd", version: 0, flags: 0, [zeros(8), be32(UInt32(track.ticks)), be32(0), be16(0x55C4), be16(0)]), // ("und": no language)
                                     box("hdlr", version: 0, flags: 0, [zeros(4), text(track.isPicture ? "vide" : "soun"), zeros(12), text("Tunnel"), zeros(1)]),
                                     box("minf", [kind, place, table])])
            movie += box("trak", [head, media])
        }
        let pieces = tracks.map { box("trex", version: 0, flags: 0, [be32($0.id), be32(1), zeros(12)]) }
        return box("ftyp", [text("iso6"), be32(0), text("iso6"), text("mp42"), text("dash")]) + box("moov", [movie, box("mvex", pieces)])
    }

    // MARK: A piece

    /// `samples` in the order they're stored; a picture's `time` is when it's shown, and `decodedFrom` when the
    /// first is decoded: the others follow in order, as the times they show at do when sorted.
    struct Part {
        let track: Track
        let samples: [TVSample]
        /// When each is decoded; the same as its time for sound.
        let decoded: [Int64]
    }

    static func piece(_ number: UInt32, _ parts: [Part]) -> Data {
        func fragment(_ offsets: [Int32]) -> Data {
            box("moof", [box("mfhd", version: 0, flags: 0, [be32(number)])] + parts.enumerated().map { index, part in
                let head = box("tfhd", version: 0, flags: 0x20000, [be32(part.track.id)]) // (its data counts from here)
                let time = box("tfdt", version: 1, flags: 0, [be64(UInt64(bitPattern: part.decoded.first ?? 0))])
                var run = Data(capacity: part.samples.count * 16 + 8)
                run += be32(UInt32(part.samples.count)) + be32(UInt32(bitPattern: offsets[index]))
                for (place, sample) in part.samples.enumerated() {
                    let next = place + 1 < part.decoded.count ? part.decoded[place + 1] - part.decoded[place] : sample.length
                    run += be32(UInt32(clamping: next)) + be32(UInt32(sample.data.count))
                    if part.track.isPicture {
                        run += be32(sample.isWhole ? 0x0200_0000 : 0x0101_0000)
                        run += be32(UInt32(bitPattern: Int32(clamping: sample.time - part.decoded[place])))
                    }
                }
                return box("traf", [head, time, box("trun", version: 1, flags: part.track.isPicture ? 0xF01 : 0x301, [run])])
            })
        }
        let size = fragment(Array(repeating: 0, count: parts.count)).count
        var offsets: [Int32] = [], at = size + 8
        for part in parts {
            offsets.append(Int32(clamping: at))
            at += part.samples.reduce(0) { $0 + $1.data.count }
        }
        var out = Data(capacity: at)
        out += fragment(offsets) + be32(UInt32(at - size)) + text("mdat")
        for part in parts { for sample in part.samples { out += sample.data } }
        return out
    }

    // MARK: How pictures and sound are stored

    /// A picture's entry, from Apple's description of it: its setup (`avcC`, `hvcC`), Dolby Vision's record, its
    /// colours and the shape of its pixels.
    static func entry(for picture: CMVideoFormatDescription) -> Data {
        let size = CMVideoFormatDescriptionGetDimensions(picture)
        let extensions = CMFormatDescriptionGetExtensions(picture) as? [String: Any] ?? [:]
        let atoms = extensions[kCMFormatDescriptionExtension_SampleDescriptionExtensionAtoms as String] as? [String: Any] ?? [:]
        var parts = [zeros(6), be16(1), zeros(16), be16(UInt16(clamping: size.width)), be16(UInt16(clamping: size.height)), be32(0x480000), be32(0x480000), zeros(4), be16(1), zeros(32), be16(24), be16(0xFFFF)]
        for name in ["avcC", "hvcC", "dvcC", "dvvC", "dvwC"] { if let data = atoms[name] as? Data { parts.append(box(name, [data])) } }
        if let colours = colours(extensions) { parts.append(box("colr", [text("nclx"), colours])) }
        if let shape = extensions[kCMFormatDescriptionExtension_PixelAspectRatio as String] as? [String: Any],
           let across = shape[kCMFormatDescriptionKey_PixelAspectRatioHorizontalSpacing as String] as? Int, let down = shape[kCMFormatDescriptionKey_PixelAspectRatioVerticalSpacing as String] as? Int {
            parts.append(box("pasp", [be32(UInt32(clamping: across)), be32(UInt32(clamping: down))]))
        }
        if let screen = extensions[kCMFormatDescriptionExtension_MasteringDisplayColorVolume as String] as? Data, screen.count == 24 { parts.append(box("mdcv", [screen])) }
        if let light = extensions[kCMFormatDescriptionExtension_ContentLightLevelInfo as String] as? Data, light.count == 4 { parts.append(box("clli", [light])) }
        return box(fourCCString(CMFormatDescriptionGetMediaSubType(picture)), parts)
    }

    /// The colours, in the numbers of ITU-T H.273; nil when nobody said.
    private static func colours(_ extensions: [String: Any]) -> Data? {
        func code(_ key: CFString, _ codes: [(CFString, UInt16)]) -> UInt16? { (extensions[key as String] as? String).flatMap { name in codes.first { $0.0 as String == name }?.1 } }
        let primaries = code(kCMFormatDescriptionExtension_ColorPrimaries, [
            (kCMFormatDescriptionColorPrimaries_ITU_R_709_2, 1), (kCMFormatDescriptionColorPrimaries_EBU_3213, 5), (kCMFormatDescriptionColorPrimaries_SMPTE_C, 6),
            (kCMFormatDescriptionColorPrimaries_ITU_R_2020, 9), (kCMFormatDescriptionColorPrimaries_DCI_P3, 11), (kCMFormatDescriptionColorPrimaries_P3_D65, 12)])
        let transfer = code(kCMFormatDescriptionExtension_TransferFunction, [
            (kCMFormatDescriptionTransferFunction_ITU_R_709_2, 1), (kCMFormatDescriptionTransferFunction_SMPTE_240M_1995, 7), (kCMFormatDescriptionTransferFunction_Linear, 8),
            (kCMFormatDescriptionTransferFunction_SMPTE_ST_2084_PQ, 16), (kCMFormatDescriptionTransferFunction_ITU_R_2100_HLG, 18)])
        let matrix = code(kCMFormatDescriptionExtension_YCbCrMatrix, [
            (kCMFormatDescriptionYCbCrMatrix_ITU_R_709_2, 1), (kCMFormatDescriptionYCbCrMatrix_ITU_R_601_4, 6), (kCMFormatDescriptionYCbCrMatrix_SMPTE_240M_1995, 7), (kCMFormatDescriptionYCbCrMatrix_ITU_R_2020, 9)])
        guard primaries != nil || transfer != nil || matrix != nil else { return nil }
        let full = extensions[kCMFormatDescriptionExtension_FullRangeVideo as String] as? Bool ?? false
        return be16(primaries ?? 2) + be16(transfer ?? 2) + be16(matrix ?? 2) + Data([full ? 0x80 : 0])
    }

    /// Sound's entry: `kind` is `mp4a`, `ac-3` or `ec-3`, and `setup` the box that goes with it.
    static func entry(for kind: String, channels: Int, rate: Int32, setup: Data) -> Data {
        box(kind, [zeros(6), be16(1), zeros(8), be16(UInt16(clamping: min(channels, 2))), be16(16), zeros(4), be32(UInt32(clamping: min(rate, 65535)) << 16), setup])
    }

    /// AAC's setup, wrapped as MP4 keeps it.
    static func esds(_ setup: Data) -> Data { box("esds", version: 0, flags: 0, [esdsCookie(audioSpecificConfig: setup)]) }

    /// Dolby Digital's, read from the first packet's head: its rate, speakers and how much there is of it.
    static func dac3(_ packet: Data) -> (box: Data, channels: Int, rate: Int32)? {
        let bytes = [UInt8](packet.prefix(8))
        guard bytes.count == 8, bytes[0] == 0x0B, bytes[1] == 0x77 else { return nil }
        var bits = BitReader(Data(bytes[4...]))
        guard let rate = bits.read(2), let size = bits.read(6), let version = bits.read(5), let mode = bits.read(3), let speakers = bits.read(3), rate < 3, version <= 10 else { return nil }
        if speakers & 1 != 0, speakers != 1 { _ = bits.read(2) }
        if speakers & 4 != 0 { _ = bits.read(2) }
        if speakers == 2 { _ = bits.read(2) }
        guard let bass = bits.read(1) else { return nil }
        let all = rate << 22 | version << 17 | mode << 14 | speakers << 11 | bass << 10 | (size >> 1) << 5
        return (box("dac3", [Data([UInt8(all >> 16), UInt8(all >> 8 & 255), UInt8(all & 255)])]), [2, 1, 2, 3, 3, 4, 4, 5][speakers] + bass, [48_000, 44_100, 32_000][rate])
    }

    // MARK: What the list calls them

    /// The picture's name for the list of streams, such as "hvc1.2.4.L153.B0".
    static func name(of picture: CMVideoFormatDescription) -> String? {
        let atoms = (CMFormatDescriptionGetExtensions(picture) as? [String: Any])?[kCMFormatDescriptionExtension_SampleDescriptionExtensionAtoms as String] as? [String: Any]
        if let setup = (atoms?["avcC"] as? Data).map({ [UInt8]($0) }), setup.count > 3 { return String(format: "avc1.%02X%02X%02X", setup[1], setup[2], setup[3]) }
        guard let setup = (atoms?["hvcC"] as? Data).map({ [UInt8]($0) }), setup.count > 12 else { return nil }
        let compatible = setup[2...5].reduce(UInt32(0)) { $0 << 8 | UInt32($1) }
        let mirrored = (0..<32).reduce(UInt32(0)) { $0 | (compatible >> $1 & 1) << (31 - $1) }
        var name = "hvc1.\(["", "A", "B", "C"][Int(setup[1] >> 6)])\(setup[1] & 31).\(String(mirrored, radix: 16, uppercase: true)).\(setup[1] & 32 != 0 ? "H" : "L")\(setup[12])"
        var limits = Array(setup[6...11])
        while limits.last == 0 { limits.removeLast() }
        for limit in limits { name += "." + String(limit, radix: 16, uppercase: true) }
        return name
    }

    // MARK: Bytes

    private static let matrix = be32(0x10000) + zeros(12) + be32(0x10000) + zeros(12) + be32(0x4000_0000)
    static func zeros(_ count: Int) -> Data { Data(count: count) }
    static func text(_ text: String) -> Data { Data(text.utf8) }
    static func be16(_ value: UInt16) -> Data { withUnsafeBytes(of: value.bigEndian) { Data($0) } }
    static func be32(_ value: UInt32) -> Data { withUnsafeBytes(of: value.bigEndian) { Data($0) } }
    static func be64(_ value: UInt64) -> Data { withUnsafeBytes(of: value.bigEndian) { Data($0) } }

    static func box(_ kind: String, _ parts: [Data]) -> Data {
        var out = Data(capacity: parts.reduce(8) { $0 + $1.count })
        out += be32(UInt32(parts.reduce(8) { $0 + $1.count })) + text(kind)
        for part in parts { out += part }
        return out
    }

    static func box(_ kind: String, version: UInt8, flags: UInt32, _ parts: [Data]) -> Data { box(kind, [be32(UInt32(version) << 24 | flags)] + parts) }
}
