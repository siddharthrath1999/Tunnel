// Translating subtitles on this Mac (decision D35). Apple's on-device translation turns
// a film's subtitles, or what Tunnel heard it say, into the viewer's language. Lines that
// carry one sentence between them are translated together, so each sentence is translated
// whole; the translation is then shared back over those lines' own times, in proportion to
// their length, cut where words end. A line with two speakers ("- Hi." / "- Hello.") is
// translated row by row. Nothing leaves the Mac: macOS downloads each language once.
import CTunnel
import Foundation
import NaturalLanguage
import Translation

enum SubtitleTranslator {
    enum Problem: Error, CustomStringConvertible {
        case languages(String, String)
        case notGot(String, String)
        case nothing
        var description: String {
            switch self {
            case .nothing: "This film has no sound to listen to, and no subtitles Tunnel can translate."
            case .languages(let from, let to): "Tunnel can’t translate \(from) into \(to) on this Mac."
            case .notGot(let from, let to): "Translating needs \(from) and \(to) from Apple. If macOS is still downloading them, try again in a minute."
            }
        }
    }

    /// Whether this Mac can translate now, once macOS has downloaded the languages, or not at all.
    enum Readiness { case ready, needsLanguages, unsupported }

    static func readiness(from source: String, to target: String) async -> Readiness {
        switch await LanguageAvailability().status(from: Locale.Language(identifier: source), to: Locale.Language(identifier: target)) {
        case .installed: .ready
        case .supported: .needsLanguages
        default: .unsupported
        }
    }

    // MARK: Reading lines

    /// The lines of a subtitle file, as plain text.
    static func lines(inFile url: URL) -> [Cue] {
        guard let text = SubtitleFiles.read(url) else { return [] }
        let lines = tn_subtitle_lines_new()
        defer { tn_subtitle_lines_free(lines) }
        tn_subtitle_lines_add_file(lines, text)
        return collect(lines)
    }

    /// The lines of the film's own subtitle stream `index`, as plain text. They're spread
    /// through the whole file, so it's read once from end to end (the drive sets the pace).
    /// Runs off the main thread; `progress` gets 0 to 1. Nil if stopped.
    static func lines(inStream index: Int32, of film: URL, isCancelled: () -> Bool, progress: (Double) -> Void) throws -> [Cue]? {
        var handle: OpaquePointer?
        let rc = tn_demuxer_open(film.filmPath, &handle)
        guard rc == 0, let handle else { throw PlayerError.open(rc) }
        defer { tn_demuxer_close(handle) }
        let duration = tn_demuxer_duration(handle)
        var timeBases: [Int32: Double] = [:]
        for stream in 0..<tn_demuxer_stream_count(handle) {
            var info = TNStreamInfo()
            if tn_demuxer_stream_info(handle, stream, &info) == 0, info.time_base_den > 0 {
                timeBases[stream] = Double(info.time_base_num) / Double(info.time_base_den)
            }
        }
        let lines = tn_subtitle_lines_new()
        defer { tn_subtitle_lines_free(lines) }
        var packet = TNPacket()
        var reported = 0.0
        while tn_demuxer_read(handle, &packet) == 0 {
            tn_subtitle_lines_add_packet(lines, handle, index, &packet)
            if packet.pts != Int64.min, let base = timeBases[packet.stream_index], duration > 0 {
                let seconds = Double(packet.pts) * base
                if seconds - reported > 30 {
                    reported = seconds
                    progress(min(0.99, seconds / duration))
                }
            }
            if isCancelled() { return nil }
        }
        progress(1)
        return collect(lines)
    }

    private static func collect(_ lines: OpaquePointer?) -> [Cue] {
        (0..<tn_subtitle_lines_count(lines)).compactMap { index in
            var start = 0.0, end = 0.0
            guard let text = tn_subtitle_lines_get(lines, index, &start, &end) else { return nil }
            return Cue(start: start, end: end, text: String(cString: text))
        }
    }

    /// The language most of the lines are in, when that's clear ("fr"), for a file whose
    /// name doesn't say.
    static func language(of cues: [Cue]) -> String? {
        let recognizer = NLLanguageRecognizer()
        recognizer.processString(cues.prefix(200).map(\.text).joined(separator: "\n"))
        guard let (language, likelihood) = recognizer.languageHypotheses(withMaximum: 1).first, likelihood > 0.8 else { return nil }
        return Locale.Language(identifier: language.rawValue).languageCode?.identifier(.alpha2)
    }

    // MARK: Translating

    /// Translates `cues` from `source` into `target`, with the languages already on this Mac.
    /// `progress` gets 0 to 1.
    static func translate(_ cues: [Cue], from source: String, to target: String,
                          progress: @escaping (Double) -> Void) async throws -> [Cue] {
        let session = TranslationSession(installedSource: Locale.Language(identifier: source), target: Locale.Language(identifier: target))
        let sentences = sentences(in: cues)
        var requests: [TranslationSession.Request] = []
        for (s, sentence) in sentences.enumerated() {
            for (p, piece) in sentence.pieces.enumerated() where piece.contains(where: \.isLetter) {
                requests.append(TranslationSession.Request(sourceText: piece, clientIdentifier: "\(s) \(p)"))
            }
        }
        var translated: [String: String] = [:]
        var done = 0
        for start in stride(from: 0, to: requests.count, by: 40) {
            try Task.checkCancellation()
            let batch = Array(requests[start..<min(start + 40, requests.count)])
            do {
                for response in try await session.translations(from: batch) {
                    if let id = response.clientIdentifier { translated[id] = response.targetText }
                }
            } catch {
                // A line it can't take spoils its batch: try them one at a time, keeping
                // any it still can't as they were (unless it can't take any at all).
                try Task.checkCancellation()
                var got = 0
                for request in batch {
                    guard let id = request.clientIdentifier, let response = try? await session.translate(request.sourceText) else { continue }
                    translated[id] = response.targetText
                    got += 1
                }
                if got == 0 { throw error }
            }
            done += batch.count
            progress(Double(done) / Double(max(1, requests.count)))
        }
        let limit = SubtitleText.rowLimit(for: target)
        return sentences.enumerated().flatMap { s, sentence in
            sentence.cues(translated: sentence.pieces.indices.map { translated["\(s) \($0)"] ?? sentence.pieces[$0] }, limit: limit)
        }
    }

    /// Lines translated together: one sentence spread over up to four lines, or one line
    /// with two speakers, translated row by row.
    struct Sentence {
        var lines: [Cue]
        var speakers: Bool

        /// What's sent to be translated.
        var pieces: [String] {
            if speakers { return lines[0].text.components(separatedBy: "\n") }
            return [lines.map { $0.text.replacingOccurrences(of: "\n", with: " ") }.joined(separator: " ")]
        }

        /// The translation, on the lines' own times.
        func cues(translated: [String], limit: Int) -> [Cue] {
            if speakers {
                return [Cue(start: lines[0].start, end: lines[0].end, text: translated.joined(separator: "\n"))]
            }
            let parts = SubtitleTranslator.share(translated.first ?? "", over: lines.map(\.text.count))
            var out: [Cue] = []
            var waiting: Double? // the start of lines the words didn't reach
            for (line, part) in zip(lines, parts) {
                guard !part.isEmpty else {
                    if let last = out.indices.last { out[last].end = line.end } else { waiting = waiting ?? line.start }
                    continue
                }
                out.append(Cue(start: waiting ?? line.start, end: line.end, text: SubtitleText.wrap(part, limit: limit)))
                waiting = nil
            }
            return out
        }
    }

    /// The lines as sentences: a line joins the one before when that one didn't end a
    /// sentence, follows it within a second and neither has two speakers.
    static func sentences(in cues: [Cue]) -> [Sentence] {
        var out: [Sentence] = []
        for cue in cues {
            let rows = cue.text.components(separatedBy: "\n")
            let speakers = rows.count > 1 && rows.allSatisfy(startsSpeaker)
            if !speakers, let last = out.last, !last.speakers, let previous = last.lines.last,
               !endsSentence(previous.text), !startsSpeaker(rows[0]),
               cue.start >= previous.end - 0.1, cue.start - previous.end <= 1,
               last.lines.count < 4, last.lines.reduce(cue.text.count, { $0 + $1.text.count }) <= 240 {
                out[out.count - 1].lines.append(cue)
            } else {
                out.append(Sentence(lines: [cue], speakers: speakers))
            }
        }
        return out
    }

    static func startsSpeaker(_ row: String) -> Bool {
        guard let first = row.trimmingCharacters(in: .whitespaces).first else { return false }
        return "-–—".contains(first)
    }

    static func endsSentence(_ text: String) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: "\"'”’»)]」』"))
        guard let last = trimmed.last else { return true }
        return ".!?…。！？♪".contains(last)
    }

    /// `text` cut into as many parts as `weights`, sized like them, where words start
    /// (just after a comma or full stop, when one is near).
    static func share(_ text: String, over weights: [Int]) -> [String] {
        let characters = Array(text)
        guard weights.count > 1 else { return [text.trimmingCharacters(in: .whitespaces)] }
        let starts = SubtitleText.wordStarts(in: text)
        let total = Double(max(1, weights.reduce(0, +)))
        func cost(_ cut: Int, _ goal: Double) -> Double {
            var before = cut - 1
            while before >= 0, characters[before] == " " { before -= 1 }
            let pause = before >= 0 && ",.;:!?…、。，！？".contains(characters[before])
            return abs(Double(cut) - goal) - (pause ? min(12, Double(characters.count) * 0.15) : 0)
        }
        var parts: [String] = []
        var from = 0
        var sum = 0
        for weight in weights.dropLast() {
            sum += weight
            let goal = Double(characters.count) * Double(sum) / total
            guard let cut = starts.filter({ $0 > from }).min(by: { cost($0, goal) < cost($1, goal) }) else {
                parts.append("")
                continue
            }
            parts.append(String(characters[from..<cut]).trimmingCharacters(in: .whitespaces))
            from = cut
        }
        parts.append(String(characters[from...]).trimmingCharacters(in: .whitespaces))
        return parts
    }
}

/// Subtitle text broken into rows people can read.
enum SubtitleText {
    /// About 42 characters a row, or 16 in Chinese and Japanese.
    static func rowLimit(for language: String) -> Int {
        ["zh", "ja", "yue"].contains(language) ? 16 : 42
    }

    /// Where words start, as character offsets, after the first word: the places a line
    /// may break, in any language (Chinese and Japanese have no spaces to go by).
    static func wordStarts(in text: String) -> [Int] {
        let tokenizer = NLTokenizer(unit: .word)
        tokenizer.string = text
        var starts: [Int] = []
        tokenizer.enumerateTokens(in: text.startIndex..<text.endIndex) { range, _ in
            if range.lowerBound > text.startIndex { starts.append(text.distance(from: text.startIndex, to: range.lowerBound)) }
            return true
        }
        return starts
    }

    /// Two rows when it's longer than `limit`, broken where a word starts nearest the middle:
    /// sooner just after a comma or full stop, and not after a little word ("the", "of"),
    /// which belongs with the next row, while both rows still fit.
    static func wrap(_ text: String, limit: Int = 42) -> String {
        guard text.count > limit, !text.contains("\n") else { return text }
        let characters = Array(text), middle = Double(characters.count) / 2
        func cost(_ cut: Int) -> Double {
            var before = cut - 1
            while before >= 0, characters[before] == " " { before -= 1 }
            let pause = before >= 0 && ",.;:!?…、。，！？".contains(characters[before])
            var start = before
            while start > 0, characters[start - 1].isLetter { start -= 1 }
            let little = characters[cut - 1] == " " && before >= 0 && characters[before].isLetter && before - start + 1 <= 3
            return abs(Double(cut) - middle) - (pause ? min(8, Double(characters.count) * 0.15) : 0) + (little ? 6 : 0)
        }
        let starts = wordStarts(in: text)
        let fitting = starts.filter { max($0, characters.count - $0) <= limit + 2 }
        guard let cut = (fitting.isEmpty ? starts : fitting).min(by: { cost($0) < cost($1) }) else { return text }
        let first = String(characters[..<cut]).trimmingCharacters(in: .whitespaces)
        let second = String(characters[cut...]).trimmingCharacters(in: .whitespaces)
        return first.isEmpty || second.isEmpty ? text : first + "\n" + second
    }
}
