// A film's quality in the words people know: "1080p", "4K · Dolby Vision" (decision D105). The file itself says it, once
// Tunnel has read it. A film in the cloud or on a server is only read when it plays: until then its name says it, as names
// mostly do ("Harbour.2024.2160p.HDR.mkv"), and nothing is fetched for that.
import CTunnel
import Foundation

struct FilmQuality: Equatable, Sendable {
    /// "4K", "1080p", "480p".
    var resolution: String?
    /// "Dolby Vision", "HDR10" or "HLG"; a name may only say "HDR".
    var hdr: String?

    var text: String { [resolution, hdr].compactMap { $0 }.joined(separator: " · ") }

    init?(width: Int, height: Int, hdr: String?) {
        guard width > 0, height > 0 else { return nil }
        (resolution, self.hdr) = (Self.resolution(width, height) ?? "\(width) × \(height)", hdr)
    }

    /// What its name says, and where that says nothing, the folders it's in: "Harbour (2024) [1080p]/film.mkv".
    init?(path: String) {
        let parts = path.split(separator: "/").suffix(3).map(String.init)
        guard let file = parts.last else { return nil }
        let names = [(file as NSString).deletingPathExtension] + parts.dropLast().reversed()
        let said = names.map(Self.said)
        (resolution, hdr) = (said.lazy.compactMap(\.resolution).first, said.lazy.compactMap(\.hdr).first)
        if resolution == nil, hdr == nil { return nil }
    }

    /// The usual name for a picture's size. A wide film has fewer lines than its name says, and an old one is
    /// narrower: either side is enough.
    static func resolution(_ width: Int, _ height: Int) -> String? {
        let (long, short) = (max(width, height), min(width, height))
        return sizes.first { long >= $0.long || short >= $0.short }?.name
    }

    private static let sizes: [(long: Int, short: Int, name: String)] = [
        (7600, 4300, "8K"), (3800, 2100, "4K"), (2500, 1400, "1440p"), (1900, 1000, "1080p"), (1200, 700, "720p"),
        (1000, 560, "576p"), (940, 530, "540p"), (700, 460, "480p"), (600, 350, "360p"), (400, 230, "240p"),
    ]

    // MARK: Names

    private static func said(_ name: String) -> (resolution: String?, hdr: String?) {
        let text = name.replacingOccurrences(of: "[._]", with: " ", options: .regularExpression).lowercased()
        // The number of lines or the size, said once; else a word for it. A name that says two different ones says nothing.
        var found = Set(groups(lines, text).map { ["4320": "8K", "2160": "4K"][$0[0]] ?? $0[0] + "p" })
        found.formUnion(groups(size, text).compactMap { resolution(Int($0[0])!, Int($0[1])!) })
        if found.isEmpty {
            let plain = remastered.stringByReplacingMatches(in: text, range: NSRange(text.startIndex..., in: text), withTemplate: " ")
            found = Set(groups(word, plain).map { $0[0] == "8k" ? "8K" : $0[0].hasPrefix("f") ? "1080p" : "4K" })
        }
        let words = Set(groups(light, text).map { $0[0].filter { $0 != " " } })
        let hdr: String? = if words.contains(where: { ["dolbyvision", "dovi"].contains($0) }) || words.contains("dv") && (words.count > 1 || found == ["4K"]) {
            "Dolby Vision" // ("DV" alone may be the old camcorder tapes)
        } else if words.contains(where: { $0.hasPrefix("hdr10") }) { "HDR10" } else if words.contains("hdr") { "HDR" } else if words.contains("hlg") { "HLG" } else { nil }
        return (found.count == 1 ? found.first : nil, hdr)
    }

    private static func groups(_ regex: NSRegularExpression, _ text: String) -> [[String]] {
        regex.matches(in: text, range: NSRange(text.startIndex..., in: text)).map { match in
            (1..<match.numberOfRanges).map { Range(match.range(at: $0), in: text).map { String(text[$0]) } ?? "" }
        }
    }

    private static func regex(_ pattern: String) -> NSRegularExpression { try! NSRegularExpression(pattern: "(?<![a-z0-9])" + pattern + "(?![a-z0-9])") }
    // "1080p", "1080i", "2160p60", "1080p 10bit"
    private static let lines = regex(#"(4320|2160|1440|1080|720|576|540|480|360|240)[pi](?:\d{2,3}(?:fps|bit)?)?"#)
    private static let size = regex(#"(\d{3,4}) ?[x×] ?(\d{3,4})"#)
    private static let word = regex(#"(8k|4k|uhd|ultra ?hd|fhd|full ?hd)"#)
    // Made anew from the negative in 4K: that's the disc's, not this file's.
    private static let remastered = regex(#"4k (?:digital(?:ly)? )?(?:remaster(?:ed)?|restor(?:ed|ation)|scan(?:ned)?|transfer)"#)
    private static let light = regex(#"(dolby ?vision|do ?vi|dv|hdr10(?:\+|plus)?|hdr|hlg)"#)
}

extension LibraryEntry {
    /// As its file says; one that's only read when it plays, as its name says till then.
    var quality: FilmQuality? {
        if let facts { return facts.quality }
        return FilmQuality(path: path)
    }

    /// For its page. Where neither the file nor its name can say yet, that's said, so nobody looks for it in vain.
    var qualityText: String? { quality?.text ?? (facts == nil && isFar ? Self.qualityLater : nil) }
    static let qualityLater = "Shown once played"
}

extension LibraryShow {
    /// The quality of the episode that's next, or of others of its season while that one's isn't known.
    func qualityText(next: LibraryEntry?) -> String? {
        let next = next ?? episodes[0]
        let known = next.quality ?? episodes.lazy.filter { $0.episode?.season == next.episode?.season }.compactMap { $0.facts?.quality }.first
        return known?.text ?? next.qualityText
    }
}

extension Session {
    /// The film's that's playing, as its file says.
    var quality: FilmQuality? { video.flatMap { FilmQuality(width: Int($0.width), height: Int($0.height), hdr: FileFacts.hdr($0)) } }
}
