// Subtitle files beside a film, added by the viewer, or made on this Mac: finding
// them, reading them in whatever text encoding they were saved in, and keeping
// where each was lined up with the speech.
import Foundation

struct SubtitleFile: Equatable {
    /// Beside the film, added by the viewer, made on this Mac by listening, or translated on it.
    enum Origin: Equatable { case beside, added, made, translated }
    let id: Int32
    let url: URL
    /// A language code ("en", "fra") when the file's name says one.
    let language: String?
    let origin: Origin
    /// The language a translated file came from.
    var from: String? = nil

    var name: String {
        guard let language, let named = Locale.current.localizedString(forLanguageCode: language) else {
            return url.deletingPathExtension().lastPathComponent
        }
        return named
    }

    var detail: String {
        let kind = ["ass", "ssa"].contains(url.pathExtension.lowercased()) ? "Styled file" : "File"
        switch origin {
        case .made: return "Made on this Mac"
        case .translated:
            guard let from, let named = Locale.current.localizedString(forLanguageCode: from) else { return "Translated on this Mac" }
            return "Translated from \(named) on this Mac"
        case .added: return "\(kind) · \(url.lastPathComponent)"
        case .beside: return "\(kind) beside the film"
        }
    }
}

enum SubtitleFiles {
    /// Track ids for files start here; the film's own tracks use their stream numbers.
    static let firstID: Int32 = 10_000
    static let extensions: Set<String> = ["srt", "ass", "ssa", "vtt"]

    /// Files named after the film ("Film.srt", "Film.en.srt", "Film.English.forced.srt"),
    /// then subtitles made on this Mac for it.
    @MainActor static func find(for film: URL) -> [SubtitleFile] {
        let base = film.deletingPathExtension().lastPathComponent.lowercased()
        let folder = film.deletingLastPathComponent()
        var found: [(URL, String?, SubtitleFile.Origin)] = []
        let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
        for name in names.sorted() {
            let url = folder.appendingPathComponent(name)
            guard extensions.contains(url.pathExtension.lowercased()) else { continue }
            let stem = url.deletingPathExtension().lastPathComponent
            guard stem.lowercased() == base || stem.lowercased().hasPrefix(base + ".") else { continue }
            found.append((url, language(in: String(stem.dropFirst(base.count))), .beside))
        }
        var from: [URL: String] = [:]
        let made = madeFolder(for: film)
        for name in ((try? FileManager.default.contentsOfDirectory(atPath: made.path)) ?? []).sorted()
        where name.hasSuffix(".srt") {
            let url = made.appendingPathComponent(name), kind = madeKind(name)
            from[url] = kind.from
            found.append((url, kind.language, kind.from == nil ? .made : .translated))
        }
        return found.enumerated().map {
            SubtitleFile(id: firstID + Int32($0.offset), url: $0.element.0, language: $0.element.1, origin: $0.element.2, from: from[$0.element.0])
        }
    }

    /// What a made file's name says: "ja.srt" was heard in Japanese; "en.from-ja.srt" is
    /// English translated from Japanese.
    static func madeKind(_ name: String) -> (language: String, from: String?) {
        let parts = name.split(separator: ".").map(String.init)
        let from = parts.dropFirst().first { $0.hasPrefix("from-") }.map { String($0.dropFirst(5)) }
        return (parts.first ?? name, from)
    }

    /// The name a made file gets.
    static func madeName(language: String, from: String? = nil) -> String {
        from.map { "\(language).from-\($0).srt" } ?? "\(language).srt"
    }

    /// The language a name's middle part gives: ".en", ".eng", ".English", ".pt-BR.forced".
    static func language(in parts: String) -> String? {
        for part in parts.split(separator: ".").map({ String($0) }) {
            let lower = part.lowercased()
            if ["forced", "sdh", "cc", "hi", "default", "full"].contains(lower) { continue }
            let code = lower.split(separator: "-").first.map(String.init) ?? lower
            if (code.count == 2 || code.count == 3), Locale.current.localizedString(forLanguageCode: code) != nil { return code }
            for identifier in Locale.availableIdentifiers {
                let locale = Locale(identifier: identifier)
                if let code = locale.language.languageCode?.identifier,
                   Locale(identifier: "en").localizedString(forLanguageCode: code)?.lowercased() == lower { return code }
            }
        }
        return nil
    }

    /// A subtitle file's text, whatever encoding it was saved in.
    static func read(_ url: URL) -> String? {
        guard let data = try? Data(contentsOf: url), !data.isEmpty, data.count < 20_000_000 else { return nil }
        if data.starts(with: [0xFF, 0xFE]) || data.starts(with: [0xFE, 0xFF]) { return String(data: data, encoding: .utf16) }
        for encoding in [String.Encoding.utf8, .windowsCP1252, .isoLatin1] {
            if let text = String(data: data, encoding: encoding) { return text }
        }
        return nil
    }

    /// Where subtitles made on this Mac are kept for a film.
    @MainActor static func madeFolder(for film: URL) -> URL {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("app.tunnel.Tunnel", isDirectory: true)
            .appendingPathComponent(SelfTest.enabled ? "Subtitles (tests)" : "Subtitles", isDirectory: true)
        let key = ViewerMemory.key(for: film).map { $0.isLetter || $0.isNumber ? $0 : "-" }
        return support.appendingPathComponent(String(key), isDirectory: true)
    }
}

/// A line of subtitles.
struct Cue: Equatable {
    var start: Double
    var end: Double
    var text: String
}

extension Array where Element == Cue {
    /// As an SRT file.
    var srt: String {
        func stamp(_ seconds: Double) -> String {
            let ms = Int((Swift.max(0, seconds) * 1000).rounded())
            return String(format: "%02d:%02d:%02d,%03d", ms / 3_600_000, ms / 60_000 % 60, ms / 1000 % 60, ms % 1000)
        }
        return enumerated().map { "\($0.offset + 1)\n\(stamp($0.element.start)) --> \(stamp($0.element.end))\n\($0.element.text)\n" }
            .joined(separator: "\n")
    }
}
