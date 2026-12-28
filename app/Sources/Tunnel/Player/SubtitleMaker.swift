// Making subtitles on this Mac: Apple's SpeechAnalyzer transcribes the film's soundtrack,
// on the device, and its word timings are grouped into lines people can read (two lines
// of up to 42 characters, at most 6 seconds, broken at pauses and sentence ends). The
// result is saved as an SRT file for the film. From prototype 7's transcriber. Apple's
// newer speech model listens where it knows the language; its dictation model takes the
// other languages it knows (decision D35).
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
            case .language(let name): "Tunnel can’t listen to \(name) on this Mac yet."
            case .noFormat: "This Mac’s speech recognition couldn’t take the film’s sound."
            }
        }
    }

    /// The language to listen for: the soundtrack's, or the Mac's own.
    static func locale(forAudioLanguage code: String?) -> Locale {
        if let code, !code.isEmpty, code != "und" { return Locale(identifier: code) }
        return Locale.current
    }

    /// One of Apple's speech models, ready for a language.
    enum Listener {
        case speech(Locale)
        case dictation(Locale)
        var locale: Locale {
            switch self {
            case .speech(let locale), .dictation(let locale): locale
            }
        }
    }

    /// Which model can listen to `wanted`: the newer one where it knows the language, the
    /// dictation one for the others it knows. Nil when neither can.
    static func listener(for wanted: Locale) async -> Listener? {
        if let locale = await SpeechTranscriber.supportedLocale(equivalentTo: wanted) { return .speech(locale) }
        if let locale = await DictationTranscriber.supportedLocale(equivalentTo: wanted) { return .dictation(locale) }
        return nil
    }

    /// A speech model set up for a language, whether this Mac has it, and the lines it hears.
    private static func model(for listener: Listener) async -> (module: any SpeechModule, isHere: Bool, lines: () -> Task<[Cue], Error>) {
        let locale = listener.locale
        let limit = SubtitleText.rowLimit(for: locale.language.languageCode?.identifier ?? "")
        let module: any SpeechModule
        let installed: [Locale]
        let lines: () -> Task<[Cue], Error>
        switch listener {
        case .speech:
            let transcriber = SpeechTranscriber(locale: locale, transcriptionOptions: [], reportingOptions: [], attributeOptions: [.audioTimeRange])
            module = transcriber
            installed = await SpeechTranscriber.installedLocales
            lines = {
                Task {
                    var cues: [Cue] = []
                    for try await result in transcriber.results { cues.append(contentsOf: self.lines(from: words(in: result.text), limit: limit)) }
                    return cues
                }
            }
        case .dictation:
            let transcriber = DictationTranscriber(locale: locale, contentHints: [], transcriptionOptions: [.punctuation],
                                                   reportingOptions: [], attributeOptions: [.audioTimeRange])
            module = transcriber
            installed = await DictationTranscriber.installedLocales
            lines = {
                Task {
                    var cues: [Cue] = []
                    for try await result in transcriber.results { cues.append(contentsOf: self.lines(from: words(in: result.text), limit: limit)) }
                    return cues
                }
            }
        }
        return (module, installed.contains { $0.identifier(.bcp47) == locale.identifier(.bcp47) }, lines)
    }

    /// What's said between two moments of a film, in the film's time; nil when this Mac can't
    /// listen to the language, or hasn't got its speech model: nothing is downloaded for this.
    static func hear(_ film: URL, stream: Int32, locale wanted: Locale, from: Double, until: Double) async throws -> [Cue]? {
        guard let listener = await listener(for: wanted) else { return nil }
        let model = await model(for: listener)
        guard model.isHere, let format = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [model.module]) else { return nil }
        let sampler = try AudioSampler(path: film.filmPath, rate: format.sampleRate, stream: stream)
        let sound = try sampler.read(from: from, until: until)
        guard !sound.samples.isEmpty, let converter = AVAudioConverter(from: sampler.format, to: format),
              let block = AVAudioPCMBuffer(pcmFormat: sampler.format, frameCapacity: AVAudioFrameCount(sound.samples.count)),
              let converted = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(sound.samples.count)) else { return nil }
        sound.samples.withUnsafeBufferPointer { block.floatChannelData![0].update(from: $0.baseAddress!, count: $0.count) }
        block.frameLength = AVAudioFrameCount(sound.samples.count)
        try converter.convert(to: converted, from: block)
        let analyzer = SpeechAnalyzer(modules: [model.module], options: .init(priority: .userInitiated, modelRetention: .processLifetime))
        let collector = model.lines()
        let (input, feed) = AsyncStream.makeStream(of: AnalyzerInput.self)
        feed.yield(AnalyzerInput(buffer: converted))
        feed.finish()
        if let end = try await analyzer.analyzeSequence(input) {
            try await analyzer.finalizeAndFinish(through: end)
        } else {
            await analyzer.cancelAndFinishNow()
        }
        return try await collector.value.map { Cue(start: $0.start + sound.start, end: $0.end + sound.start, text: $0.text) }
    }

    /// Transcribes `film` and saves the lines beside its other made subtitles. `status`
    /// gets what's happening and how far along (0 to 1). `stream`: the sound to listen to, by
    /// its index. Returns the saved file.
    static func make(for film: URL, stream: Int32?, into folder: URL, locale wanted: Locale, status: @escaping @Sendable (String, Double) -> Void) async throws -> URL {
        let name = Locale.current.localizedString(forLanguageCode: wanted.language.languageCode?.identifier ?? "") ?? wanted.identifier
        guard let listener = await listener(for: wanted) else { throw Problem.language(name) }
        let locale = listener.locale
        let model = await model(for: listener)
        if !model.isHere, let request = try await AssetInventory.assetInstallationRequest(supporting: [model.module]) {
            status("Getting the \(name) speech model from Apple…", 0)
            try await request.downloadAndInstall()
        }
        let analyzer = SpeechAnalyzer(modules: [model.module], options: .init(priority: .userInitiated, modelRetention: .whileInUse))
        guard let format = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [model.module]) else { throw Problem.noFormat }
        let sampler = try AudioSampler(path: film.filmPath, rate: format.sampleRate, stream: stream)
        guard let converter = AVAudioConverter(from: sampler.format, to: format) else { throw Problem.noFormat }

        let collector = model.lines()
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
        let file = folder.appendingPathComponent(SubtitleFiles.madeName(language: locale.language.languageCode?.identifier ?? "subtitles"))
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

    /// Words grouped into lines people can read: two rows of up to `limit` characters
    /// (42, or 16 in Chinese and Japanese).
    static func lines(from words: [(text: String, start: Double, end: Double)], limit: Int = 42) -> [Cue] {
        var cues: [Cue] = []
        var current: [(text: String, start: Double, end: Double)] = []
        func flush() {
            guard let first = current.first, let last = current.last else { return }
            let text = current.map(\.text).joined().trimmingCharacters(in: .whitespacesAndNewlines)
            if !text.isEmpty { cues.append(Cue(start: first.start, end: max(last.end, first.start + 0.8), text: SubtitleText.wrap(text, limit: limit))) }
            current = []
        }
        for word in words {
            if let first = current.first, let last = current.last {
                let length = current.map(\.text).joined().count + word.text.count
                let ended = last.text.trimmingCharacters(in: .whitespaces).last.map { ".?!。？！".contains($0) } ?? false
                if length > 2 * limit || word.end - first.start > 6 || word.start - last.end > 0.9 || (ended && length > limit * 5 / 7) { flush() }
            }
            current.append(word)
        }
        flush()
        return cues
    }
}
