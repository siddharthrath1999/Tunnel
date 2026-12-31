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
    /// Which of the languages in a DVD's subtitle file this is.
    var stream: Int32 = 0

    /// A disc's subtitles, kept as pictures: no text to read or translate.
    var isPictures: Bool { SubtitleFiles.pictureExtensions.contains(url.pathExtension.lowercased()) }

    var name: String {
        guard let language, let named = Locale.current.localizedString(forLanguageCode: language) else {
            return url.deletingPathExtension().lastPathComponent
        }
        return named
    }

    var detail: String {
        let kind = switch url.pathExtension.lowercased() {
        case "ass", "ssa": "Styled file"
        case "sup": "Blu-ray file"
        case "idx": "DVD file"
        default: "File"
        }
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
    static let extensions: Set<String> = pictureExtensions.union(["srt", "ass", "ssa", "vtt"])
    /// A disc's subtitles: Blu-ray's, and the index of a DVD's (its pictures are in the .sub beside it).
    static let pictureExtensions: Set<String> = ["sup", "idx"]

    /// Files named after the film ("Film.srt", "Film.en.srt", "Film.English.forced.srt"),
    /// then subtitles made on this Mac for it, then the file the viewer added for it.
    @MainActor static func find(for film: URL) -> [SubtitleFile] {
        let base = film.deletingPathExtension().lastPathComponent.lowercased()
        // (From beside a film on a server they've been copied here as it opened, under their own names.)
        let folder = film.isFileURL ? film.deletingLastPathComponent() : ServerFiles.copies(of: film.deletingLastPathComponent())
        var found: [(url: URL, language: String?, origin: SubtitleFile.Origin, stream: Int32)] = []
        let names = folder.flatMap { try? FileManager.default.contentsOfDirectory(atPath: $0.path) } ?? []
        for name in names.sorted() {
            guard let url = folder?.appendingPathComponent(name) else { continue }
            guard extensions.contains(url.pathExtension.lowercased()) else { continue }
            let stem = url.deletingPathExtension().lastPathComponent
            guard stem.lowercased() == base || stem.lowercased().hasPrefix(base + ".") else { continue }
            for (stream, language) in languages(in: url, named: String(stem.dropFirst(base.count))) {
                found.append((url, language, .beside, stream))
            }
        }
        var from: [URL: String] = [:]
        let made = madeFolder(for: film)
        for name in ((try? FileManager.default.contentsOfDirectory(atPath: made.path)) ?? []).sorted()
        where name.hasSuffix(".srt") {
            let url = made.appendingPathComponent(name), kind = madeKind(name)
            from[url] = kind.from
            found.append((url, kind.language, kind.from == nil ? .made : .translated, 0))
        }
        if let url = ViewerMemory.addedSubtitles(for: film), !found.contains(where: { $0.url.standardizedFileURL == url.standardizedFileURL }) {
            let stem = url.deletingPathExtension().lastPathComponent
            for (stream, language) in languages(in: url, named: String(stem.drop { $0 != "." })) { found.append((url, language, .added, stream)) }
        }
        return found.enumerated().map {
            SubtitleFile(id: firstID + Int32($0.offset), url: $0.element.url, language: $0.element.language, origin: $0.element.origin,
                         from: from[$0.element.url], stream: $0.element.stream)
        }
    }

    /// The languages in a file, by their place in it: one, that the file's name may say, or as many
    /// as a DVD's index lists ("id: en, index: 0") with lines of their own.
    static func languages(in file: URL, named: String) -> [(stream: Int32, language: String?)] {
        let name = language(in: named)
        guard file.pathExtension.lowercased() == "idx", let text = read(file) else { return [(0, name)] }
        var listed: [(stream: Int32, language: String?)] = [], waiting: String?
        for line in text.split(whereSeparator: \.isNewline) {
            if line.hasPrefix("id:") {
                waiting = line.dropFirst(3).split(separator: ",").first.map { $0.trimmingCharacters(in: .whitespaces).lowercased() } ?? ""
            } else if line.hasPrefix("timestamp:"), let code = waiting { // FFmpeg counts only those with lines
                listed.append((Int32(listed.count), code.count == 2 || code.count == 3 ? code : nil))
                waiting = nil
            }
        }
        guard listed.count > 1 else { return [(0, name ?? listed.first?.language)] }
        return listed
    }

    /// What to show of a file; nil when it can't be read.
    static func content(of file: SubtitleFile) -> SubtitleContent? {
        if file.isPictures { return .pictures(path: file.url.path, stream: file.stream) }
        return read(file.url).map { .text($0) }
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
        // (Its size first: a huge file with a subtitle's name isn't read into memory to find that out.)
        guard let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize, size < 20_000_000,
              let data = try? Data(contentsOf: url), !data.isEmpty, data.count < 20_000_000 else { return nil }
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
