// What the library knows about a title beyond its poster and story (decision D75): the people who made
// it, its score, the series it belongs to, its own title artwork, and the picture and sound of its file.
// The viewer's own NFO files and artwork come first, then TMDB.
import CTunnel
import Foundation

/// Someone in a film's or show's credits, as it's kept.
struct Person: Codable, Equatable, Sendable {
    /// TMDB's number for them; nil when only an NFO file names them.
    var id: Int? = nil
    var name: String
    /// Who they play, or for a director nothing.
    var role: String? = nil
    /// Their photo: TMDB's path ("/abc.jpg"), or where it is inside the viewer's drive.
    var photo: String? = nil
}

/// The same, ready to show: with their picture's place on this Mac.
struct Credit: Identifiable, Hashable, Sendable {
    let name: String
    let role: String?
    let picture: URL?
    /// The same person in every title: TMDB's number, else the name.
    let id: String

    /// For someone without a photo.
    var initials: String {
        let words = name.split(separator: " ")
        return [words.first, words.count > 1 ? words.last : nil].compactMap { $0?.first.map(String.init) }.joined()
    }
}

/// One site's score: "IMDb 8.3".
struct Score: Codable, Equatable, Sendable, Identifiable {
    enum Site: String, Codable, Sendable, CaseIterable {
        case imdb, tomatoes, popcorn, metacritic, letterboxd, tmdb

        var name: String {
            switch self {
            case .imdb: "IMDb"
            case .tomatoes: "Rotten Tomatoes"
            case .popcorn: "Rotten Tomatoes audience"
            case .metacritic: "Metacritic"
            case .letterboxd: "Letterboxd"
            case .tmdb: "TMDB"
            }
        }
    }
    let site: Site
    /// Out of a hundred, whatever the site counts in.
    let hundredths: Double
    var id: Site { site }

    /// As the site itself writes it: 8.3, 94%, 79, 4.1.
    var text: String {
        switch site {
        case .imdb, .tmdb: String(format: "%.1f", hundredths / 10)
        case .tomatoes, .popcorn: "\(Int(hundredths.rounded()))%"
        case .metacritic: "\(Int(hundredths.rounded()))"
        case .letterboxd: String(format: "%.1f", hundredths / 20)
        }
    }
    /// For VoiceOver: "8.3 out of 10 on IMDb".
    var spoken: String {
        switch site {
        case .imdb, .tmdb: "\(text) out of 10 on \(site.name)"
        case .tomatoes, .popcorn: "\(text) on \(site.name)"
        case .metacritic: "\(text) out of 100 on \(site.name)"
        case .letterboxd: "\(text) out of 5 on \(site.name)"
        }
    }
}

struct TitleInfo: Equatable, Sendable {
    /// The scores known, the one to show first.
    var scores: [Score] = []
    /// A film's directors; a show's creators.
    var directors: [Credit] = []
    var cast: [Credit] = []
    /// The series a film belongs to ("Dune"), for the others of it the viewer has.
    var series: String?
    /// All the films of that series, once TMDB was asked (D126).
    var wholeSeries: TMDB.Series?
    /// The title as its own posters write it.
    var logo: URL?

    /// "Dune Collection" and an NFO file's "Dune" are the same series.
    static func seriesName(_ name: String) -> String {
        name.replacingOccurrences(of: #"\s+(collection|series|saga)$"#, with: "", options: [.regularExpression, .caseInsensitive])
    }
}

/// A file's picture, sound and subtitles, read when it joins the library.
struct FileFacts: Codable, Equatable, Sendable {
    struct Sound: Codable, Equatable, Sendable {
        /// "Dolby Atmos", "DTS-HD Master Audio", "Dolby Digital Plus"; nil for an ordinary one.
        var name: String?
        var channels: Int
        /// "en", "fra"… as the file says.
        var language: String?
        /// Not the film's own sound: someone describes the picture, or talks over it.
        var extra: Extra?
        enum Extra: String, Codable, Sendable { case described, commentary }

        var layout: String {
            switch channels {
            case ..<1: ""
            case 1: "Mono"
            case 2: "Stereo"
            case 6: "5.1"
            case 7: "6.1"
            case 8: "7.1"
            default: "\(channels) channels"
            }
        }
        /// "Dolby Atmos", "Dolby Digital Plus 5.1", "Stereo".
        var text: String { [name, name == "Dolby Atmos" ? nil : layout].compactMap { $0 }.joined(separator: " ") }
    }

    /// Raised when there's more to say: files read before are read once more.
    static let version = 2
    var version = Self.version
    var width = 0, height = 0
    /// "Dolby Vision", "HDR10" or "HLG".
    var hdr: String?
    /// "HEVC", "H.264", "AV1".
    var codec: String?
    var sounds: [Sound] = []
    var subtitles: [String] = []
    /// What each of those is for, where it isn't simply the film's words (2, D113).
    var subtitleKinds: [SubtitleKind]?
    enum SubtitleKind: String, Codable, Sendable { case full, forDeaf, forced, commentary }

    /// "4K · Dolby Vision".
    var quality: FilmQuality? { FilmQuality(width: width, height: height, hdr: hdr) }

    /// "English (Dolby Atmos), French (Stereo)": each language once, by its fullest track.
    var soundText: String? {
        var best: [(language: String?, sound: Sound)] = []
        for sound in films {
            let language = Self.languageName(sound.language)
            if let i = best.firstIndex(where: { $0.language == language }) {
                if Self.weight(sound) > Self.weight(best[i].sound) { best[i].sound = sound }
            } else {
                best.append((language, sound))
            }
        }
        guard !best.isEmpty else { return nil }
        let words = best.map { item in item.language.map { "\($0) (\(item.sound.text))" } ?? item.sound.text }
        let described = Self.names(sounds.filter { $0.extra == .described }.map(\.language)).filter { $0 != "Unnamed" }
        return [Self.list(words, most: 4),
                isDescribed ? "Audio description" + (described.isEmpty ? "" : " in " + Self.list(described, most: 3)) : nil,
                hasCommentary ? "Commentary" : nil].compactMap { $0 }.joined(separator: " · ")
    }

    var subtitleText: String? {
        let names = Self.names(texts.filter { $0.kind == .full || $0.kind == .forDeaf }.map(\.language)), forDeaf = Self.names(texts.filter { $0.kind == .forDeaf }.map(\.language))
        // A language with only the odd line in another one's place has no subtitles for the whole film.
        let few = Self.names(texts.filter { $0.kind == .forced }.map(\.language)).filter { !names.contains($0) }.map { "\($0) (only for lines in other languages)" }
        let all = names + few
        guard !all.isEmpty else { return nil }
        return Self.list(all, most: 6) + (isForDeaf ? " · For the deaf and hard of hearing" + (forDeaf == ["Unnamed"] || names.count == 1 ? "" : " in " + Self.list(forDeaf, most: 3)) : "")
    }

    /// The film's own sound; or whatever there is, if that's all.
    var films: [Sound] { sounds.contains { $0.extra == nil } ? sounds.filter { $0.extra == nil } : sounds }
    /// Its subtitles, and what each is for.
    var texts: [(language: String, kind: SubtitleKind)] { subtitles.enumerated().map { place, language in (language, subtitleKinds.flatMap { $0.indices.contains(place) ? $0[place] : nil } ?? .full) } }
    var isDescribed: Bool { sounds.contains { $0.extra == .described } }
    var hasCommentary: Bool { sounds.contains { $0.extra == .commentary } }
    var isForDeaf: Bool { subtitleKinds?.contains(.forDeaf) == true }

    /// Each language once, as the file has them.
    static func names(_ codes: [String?]) -> [String] {
        codes.map { languageName($0) ?? "Unnamed" }.reduce(into: []) { if !$0.contains($1) { $0.append($1) } }
    }

    private static func weight(_ sound: Sound) -> Int { (sound.name == "Dolby Atmos" ? 100 : 0) + sound.channels }

    private static func list(_ words: [String], most: Int) -> String {
        words.count <= most ? words.joined(separator: ", ") : words.prefix(most).joined(separator: ", ") + " and \(words.count - most) more"
    }

    static func languageName(_ code: String?) -> String? {
        guard let code, !code.isEmpty, !["und", "zxx", "mis", "mul"].contains(code.lowercased()) else { return nil }
        return Locale.current.localizedString(forLanguageCode: code) ?? Locale.current.localizedString(forIdentifier: code)
    }

    /// What the engine says of an open file.
    init(_ handle: OpaquePointer) {
        /// Dolby's tracks, whose packets say whether they're Atmos: stream to its place in `sounds`.
        var dolby: [Int32: (sound: Int, trueHD: Bool)] = [:]
        for index in 0..<tn_demuxer_stream_count(handle) {
            var info = TNStreamInfo()
            guard tn_demuxer_stream_info(handle, index, &info) == 0 else { continue }
            switch info.kind {
            case 1 where width == 0:
                (width, height) = (Int(info.width), Int(info.height))
                hdr = Self.hdr(info)
                codec = Self.codecs[cString(info.codec_name)]
            case 2:
                let format = cString(info.codec_name)
                if format == "eac3" || (format == "truehd" && info.channels > 6) { dolby[info.index] = (sounds.count, format == "truehd") }
                sounds.append(Sound(name: Self.soundName(info), channels: Int(info.channels), language: Self.code(cString(info.language)),
                                    extra: info.isDescribed ? .described : info.isCommentary ? .commentary : nil))
            case 3:
                subtitles.append(Self.code(cString(info.language)) ?? "")
                subtitleKinds = (subtitleKinds ?? []) + [info.is_forced ? .forced : info.isCommentary ? .commentary : info.isForDeaf ? .forDeaf : .full]
            default: break
            }
        }
        lookForAtmos(handle, dolby)
    }

    /// Dolby Atmos is said in the sound's own packets, so the first ones are read.
    private mutating func lookForAtmos(_ handle: OpaquePointer, _ tracks: [Int32: (sound: Int, trueHD: Bool)]) {
        var left = tracks, packet = TNPacket(), decoders: [Int32: OpaquePointer] = [:]
        defer { decoders.values.forEach { tn_audio_decoder_close($0) } }
        for _ in 0..<600 {
            guard !left.isEmpty, tn_demuxer_read(handle, &packet) == 0 else { return }
            guard let track = left[packet.stream_index], packet.size > 0, let bytes = packet.data else { continue }
            if track.trueHD {
                if decoders[packet.stream_index] == nil {
                    var opened: OpaquePointer?
                    guard tn_audio_decoder_open(handle, packet.stream_index, &opened) == 0, let opened else { left[packet.stream_index] = nil; continue }
                    decoders[packet.stream_index] = opened
                }
                let decoder = decoders[packet.stream_index]!
                var frame = TNAudioFrame(), heard = false
                if tn_audio_decoder_send(decoder, handle) >= 0 { while tn_audio_decoder_receive(decoder, &frame) == 0 { heard = true } }
                if tn_audio_decoder_is_atmos(decoder) == 1 { sounds[track.sound].name = "Dolby Atmos" }
                if heard { left[packet.stream_index] = nil }
            } else {
                var described = TNEac3Info()
                guard tn_eac3_describe(bytes, packet.size, &described) == 1 else { continue }
                sounds[track.sound].channels = Int(described.channels)
                if described.atmos { sounds[track.sound].name = "Dolby Atmos" }
                left[packet.stream_index] = nil
            }
        }
    }

    static func hdr(_ info: TNStreamInfo) -> String? {
        info.has_dolby_vision ? "Dolby Vision" : info.color_transfer == 16 ? "HDR10" : info.color_transfer == 18 ? "HLG" : nil
    }

    private static func code(_ text: String) -> String? { text.isEmpty ? nil : text }

    private static let codecs = ["hevc": "HEVC", "h264": "H.264", "av1": "AV1", "vp9": "VP9", "vp8": "VP8", "mpeg2video": "MPEG-2",
                                 "mpeg4": "MPEG-4", "vc1": "VC-1", "prores": "ProRes"]

    private static func soundName(_ info: TNStreamInfo) -> String? {
        switch cString(info.codec_name) {
        case "eac3":
            return "Dolby Digital Plus"
        case "ac3": return "Dolby Digital"
        case "truehd": return "Dolby TrueHD"
        case "dts": return info.profile == 61 || info.profile == 62 ? "DTS:X" : info.profile == 60 ? "DTS-HD Master Audio" : info.profile == 50 ? "DTS-HD" : "DTS"
        case "flac": return "FLAC"
        case "alac": return "Apple Lossless"
        default: return nil
        }
    }
}
