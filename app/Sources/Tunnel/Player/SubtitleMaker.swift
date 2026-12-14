// Making subtitles on this Mac: Apple's SpeechAnalyzer transcribes the film's soundtrack,
// on the device, and its word timings are grouped into lines people can read (two lines
// of up to 42 characters, at most 6 seconds, broken at pauses and sentence ends). The
// result is saved as an SRT file for the film. From prototype 7's transcriber.
import AVFAudio
import CoreMedia
import Foundation
import Speech

enum SubtitleMaker {
    enum Problem: Error, CustomStringConvertible {
        case language(String)
        case noFormat
        var description: String {
            switch self {
            case .language(let name): "Tunnel can’t write subtitles in \(name) on this Mac yet."
            case .noFormat: "This Mac’s speech recognition couldn’t take the film’s sound."
            }
        }
    }

    /// The language to listen for: the soundtrack's, or the Mac's own.
    static func locale(forAudioLanguage code: String?) -> Locale {
        if let code, !code.isEmpty, code != "und" { return Locale(identifier: code) }
        return Locale.current
    }

    /// Transcribes `film` and saves the lines beside its other made subtitles. `status`
    /// gets what's happening and how far along (0 to 1). Returns the saved file.
    static func make(for film: URL, into folder: URL, locale wanted: Locale, status: @escaping @Sendable (String, Double) -> Void) async throws -> URL {
        let name = Locale.current.localizedString(forLanguageCode: wanted.language.languageCode?.identifier ?? "") ?? wanted.identifier
        guard let locale = await SpeechTranscriber.supportedLocale(equivalentTo: wanted) else { throw Problem.language(name) }
        let transcriber = SpeechTranscriber(locale: locale, transcriptionOptions: [], reportingOptions: [], attributeOptions: [.audioTimeRange])
        let installed = await SpeechTranscriber.installedLocales
        if !installed.contains(where: { $0.identifier(.bcp47) == locale.identifier(.bcp47) }),
           let request = try await AssetInventory.assetInstallationRequest(supporting: [transcriber]) {
            status("Getting the \(name) speech model from Apple…", 0)
            try await request.downloadAndInstall()
        }
        let analyzer = SpeechAnalyzer(modules: [transcriber], options: .init(priority: .userInitiated, modelRetention: .whileInUse))
        guard let format = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [transcriber]) else { throw Problem.noFormat }
        let sampler = try AudioSampler(path: film.path, rate: format.sampleRate)
        guard let converter = AVAudioConverter(from: sampler.format, to: format) else { throw Problem.noFormat }

        let collector = Task { () -> [Cue] in
            var cues: [Cue] = []
            for try await result in transcriber.results {
                cues.append(contentsOf: lines(from: words(in: result.text)))
            }
            return cues
        }
        let feed = Feed(sampler: sampler, converter: converter, format: format, duration: sampler.duration, status: status)
        status("Listening to the film…", 0)
        try await analyzer.prepareToAnalyze(in: format)
        if let end = try await analyzer.analyzeSequence(feed) {
            try await analyzer.finalizeAndFinish(through: end)
        } else {
            await analyzer.cancelAndFinishNow()
        }
        try Task.checkCancellation()
        let cues = try await collector.value.sorted { $0.start < $1.start }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let file = folder.appendingPathComponent((locale.language.languageCode?.identifier ?? "subtitles") + ".srt")
        try cues.srt.write(to: file, atomically: true, encoding: .utf8)
        status("Done", 1)
        return file
    }

    /// The film's sound, handed to the analyzer as it asks for it, so a two-hour film
    /// never sits in memory.
    struct Feed: AsyncSequence, @unchecked Sendable {
        typealias Element = AnalyzerInput
        let sampler: AudioSampler
        let converter: AVAudioConverter
        let format: AVAudioFormat
        let duration: Double
        let status: @Sendable (String, Double) -> Void

        struct Iterator: AsyncIteratorProtocol {
            let feed: Feed
            var read = 0.0
            var reported = 0.0
            mutating func next() async throws -> AnalyzerInput? {
                try Task.checkCancellation()
                guard let block = try feed.sampler.next() else { return nil }
                read += Double(block.frameLength) / feed.sampler.format.sampleRate
                if read - reported > 15, feed.duration > 0 {
                    reported = read
                    feed.status("Listening to the film…", Swift.min(0.99, read / feed.duration))
                }
                guard let converted = AVAudioPCMBuffer(pcmFormat: feed.format, frameCapacity: block.frameLength) else { return nil }
                try feed.converter.convert(to: converted, from: block)
                return AnalyzerInput(buffer: converted)
            }
        }
        func makeAsyncIterator() -> Iterator { Iterator(feed: self) }
    }

    /// The words of a result with their times; spaces and punctuation stay with the word before.
    static func words(in text: AttributedString) -> [(text: String, start: Double, end: Double)] {
        var words: [(text: String, start: Double, end: Double)] = []
        for run in text.runs {
            let piece = String(text[run.range].characters)
            if let range = run.audioTimeRange, range.duration.seconds.isFinite {
                words.append((piece, range.start.seconds, range.end.seconds))
            } else if !words.isEmpty {
                words[words.count - 1].text += piece
            } else if !piece.trimmingCharacters(in: .whitespaces).isEmpty {
                words.append((piece, 0, 0))
            }
        }
        return words.filter { $0.end > 0 || $0.start > 0 }
    }

    /// Words grouped into lines people can read.
    static func lines(from words: [(text: String, start: Double, end: Double)]) -> [Cue] {
        var cues: [Cue] = []
        var current: [(text: String, start: Double, end: Double)] = []
        func flush() {
            guard let first = current.first, let last = current.last else { return }
            let text = current.map(\.text).joined().trimmingCharacters(in: .whitespacesAndNewlines)
            if !text.isEmpty { cues.append(Cue(start: first.start, end: max(last.end, first.start + 0.8), text: wrap(text))) }
            current = []
        }
        for word in words {
            if let first = current.first, let last = current.last {
                let length = current.map(\.text).joined().count + word.text.count
                let ended = last.text.trimmingCharacters(in: .whitespaces).last.map { ".?!".contains($0) } ?? false
                if length > 84 || word.end - first.start > 6 || word.start - last.end > 0.9 || (ended && length > 30) { flush() }
            }
            current.append(word)
        }
        flush()
        return cues
    }

    /// Two lines when it's longer than 42 characters, broken at the space nearest the middle.
    static func wrap(_ text: String) -> String {
        guard text.count > 42 else { return text }
        let middle = text.count / 2
        let spaces = text.indices.filter { text[$0] == " " }
        guard let split = spaces.min(by: { abs(text.distance(from: text.startIndex, to: $0) - middle) < abs(text.distance(from: text.startIndex, to: $1) - middle) })
        else { return text }
        return text[..<split] + "\n" + text[text.index(after: split)...]
    }
}
