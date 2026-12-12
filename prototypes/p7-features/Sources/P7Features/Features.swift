// The three signature features, each timed: finding a season's intro and
// credits, lining up a downloaded subtitle, and transcribing a film.
import AVFAudio
import CTunnel
import Foundation
import Speech

func seconds(since start: Date) -> Double { Date().timeIntervalSince(start) }

// MARK: Skip Intro and Up Next

let secondsPerPrint = 0.05

func fingerprint(_ samples: [Float], salt: UInt32) -> [UInt32] {
    var prints = [UInt32](repeating: 0, count: samples.count / 400 + 1)
    let count = samples.withUnsafeBufferPointer { s in
        prints.withUnsafeMutableBufferPointer { p in tn_fingerprint(s.baseAddress, s.count, salt, p.baseAddress, p.count) }
    }
    prints.removeSubrange(count...)
    return prints
}

/// For each episode, the stretch it shares with the others, in seconds from
/// the start of what was fingerprinted. Intros and credits last 15 s to 2 min.
func seasonShared(_ prints: [[UInt32]], shortest: Double = 15, longest: Double = 120) -> [(Double, Double)?] {
    let copies = prints.map { p -> UnsafeMutablePointer<UInt32> in
        let copy = UnsafeMutablePointer<UInt32>.allocate(capacity: max(1, p.count))
        copy.initialize(from: p, count: p.count)
        return copy
    }
    defer { copies.forEach { $0.deallocate() } }
    var pointers: [UnsafePointer<UInt32>?] = copies.map { UnsafePointer($0) }
    var lengths = prints.map(\.count)
    var found = [TNSegment](repeating: TNSegment(), count: prints.count)
    tn_season_shared(&pointers, &lengths, prints.count, Int(shortest / secondsPerPrint), Int(longest / secondsPerPrint), &found)
    return found.map { $0.found != 0 ? (Double($0.start) * secondsPerPrint, Double($0.start + $0.length) * secondsPerPrint) : nil }
}

struct SeasonResult {
    var intros: [(Double, Double)?] = []
    var credits: [(Double, Double)?] = []
    var decoding = 0.0, fingerprinting = 0.0, matching = 0.0
}

/// Reads each episode's opening (the first quarter, at most 10 minutes) and
/// ending (the last fifth, at most 10 minutes), then finds what they share.
func findIntrosAndCredits(_ paths: [String]) throws -> SeasonResult {
    var result = SeasonResult()
    var openings: [[UInt32]] = [], endings: [[UInt32]] = []
    var openingStarts: [Double] = [], endingStarts: [Double] = []
    for (i, path) in paths.enumerated() {
        var started = Date()
        let reader = try AudioReader(path: path, rate: 8_000)
        reader.stop(after: min(reader.duration * 0.25, 600))
        let opening = try reader.readAll()
        openingStarts.append(reader.startTime ?? 0)
        let endingFrom = reader.duration - min(reader.duration * 0.2, 600)
        reader.seek(to: endingFrom)
        let ending = try reader.readAll()
        endingStarts.append(reader.startTime ?? endingFrom)
        result.decoding += seconds(since: started)
        started = Date()
        openings.append(fingerprint(opening, salt: UInt32(2 * i)))
        endings.append(fingerprint(ending, salt: UInt32(2 * i + 1)))
        result.fingerprinting += seconds(since: started)
    }
    let started = Date()
    result.intros = zip(seasonShared(openings), openingStarts).map { found, base in found.map { ($0.0 + base, $0.1 + base) } }
    result.credits = zip(seasonShared(endings), endingStarts).map { found, base in found.map { ($0.0 + base, $0.1 + base) } }
    result.matching = seconds(since: started)
    return result
}

// MARK: Automatic subtitle sync

func parseSRT(_ text: String) -> [Cue] {
    func time(_ s: Substring) -> Double? {
        let parts = s.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".").split(separator: ":")
        guard parts.count == 3, let h = Double(parts[0]), let m = Double(parts[1]), let sec = Double(parts[2]) else { return nil }
        return h * 3600 + m * 60 + sec
    }
    var cues: [Cue] = []
    for block in text.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n\n") {
        let lines = block.split(separator: "\n", omittingEmptySubsequences: true)
        guard let timing = lines.firstIndex(where: { $0.contains("-->") }) else { continue }
        let ends = lines[timing].components(separatedBy: "-->")
        guard ends.count == 2, let start = time(Substring(ends[0])), let end = time(Substring(ends[1])) else { continue }
        cues.append(Cue(start: start, end: end, text: lines[(timing + 1)...].joined(separator: "\n")))
    }
    return cues
}

struct SpeechListening {
    var mask: [UInt8]
    var seconds: Double
    var detecting: Double
}

/// Where people speak in the whole soundtrack, per 10 ms: done once per film.
func listenForSpeech(_ path: String) throws -> SpeechListening {
    let started = Date()
    let reader = try AudioReader(path: path, rate: 16_000)
    let detector = tn_speech_detector_new()
    defer { tn_speech_detector_free(detector) }
    var detecting = 0.0
    while let block = try reader.next() {
        let pushed = Date()
        tn_speech_detector_push(detector, block.floatChannelData![0], Int(block.frameLength))
        detecting += seconds(since: pushed)
    }
    let finishing = Date()
    var mask = [UInt8](repeating: 0, count: tn_speech_detector_frames(detector))
    let count = mask.withUnsafeMutableBufferPointer { tn_speech_detector_finish(detector, $0.baseAddress, $0.count) }
    mask.removeSubrange(count...)
    detecting += seconds(since: finishing)
    return SpeechListening(mask: mask, seconds: seconds(since: started), detecting: detecting)
}

/// Lines `cues` up with the speech: returns the fit and the corrected cues.
func lineUp(_ cues: [Cue], with mask: [UInt8], maxOffset: Double = 600) -> (TNAlignment, [Cue]) {
    var flat = cues.flatMap { [$0.start, $0.end] }
    var alignment = TNAlignment()
    tn_align_cues(mask, mask.count, &flat, cues.count, maxOffset, &alignment)
    let fixed = cues.map { Cue(start: $0.start * alignment.scale + alignment.offset, end: $0.end * alignment.scale + alignment.offset, text: $0.text) }
    return (alignment, fixed)
}

/// How far cue starts are from the truth: mean and worst, in seconds.
func timingError(_ cues: [Cue], _ truth: [Cue]) -> (mean: Double, worst: Double) {
    let errors = zip(cues, truth).map { abs($0.start - $1.start) }
    guard !errors.isEmpty else { return (.infinity, .infinity) }
    return (errors.reduce(0, +) / Double(errors.count), errors.max()!)
}

// MARK: Generated subtitles

/// Feeds the analyzer decoded audio as it asks for it, so a two-hour film
/// never sits in memory.
struct AnalyzerFeed: AsyncSequence, @unchecked Sendable {
    typealias Element = AnalyzerInput
    let reader: AudioReader
    let converter: AVAudioConverter
    let format: AVAudioFormat

    struct Iterator: AsyncIteratorProtocol {
        let feed: AnalyzerFeed
        mutating func next() async throws -> AnalyzerInput? {
            guard let block = try feed.reader.next() else { return nil }
            guard let converted = AVAudioPCMBuffer(pcmFormat: feed.format, frameCapacity: block.frameLength) else { return nil }
            try feed.converter.convert(to: converted, from: block)
            return AnalyzerInput(buffer: converted)
        }
    }

    func makeAsyncIterator() -> Iterator { Iterator(feed: self) }
}

struct Transcript {
    var cues: [Cue]
    var seconds: Double
}

/// Transcribes the file's audio on the Mac with Apple's SpeechAnalyzer.
func transcribe(_ path: String, locale: Locale = Locale(identifier: "en_US")) async throws -> Transcript {
    let transcriber = SpeechTranscriber(locale: locale, transcriptionOptions: [], reportingOptions: [], attributeOptions: [.audioTimeRange])
    let analyzer = SpeechAnalyzer(modules: [transcriber], options: .init(priority: .utility, modelRetention: .whileInUse))
    guard let format = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [transcriber]) else {
        throw PlayerError.unsupported("speech: no audio format for \(locale.identifier)")
    }
    let reader = try AudioReader(path: path, rate: format.sampleRate)
    let floatFormat = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: format.sampleRate, channels: 1, interleaved: false)!
    guard let converter = AVAudioConverter(from: floatFormat, to: format) else { throw PlayerError.unsupported("speech: conversion to \(format)") }
    let collector = Task { () -> [Cue] in
        var cues: [Cue] = []
        for try await result in transcriber.results {
            cues.append(Cue(start: result.range.start.seconds, end: result.range.end.seconds, text: String(result.text.characters)))
        }
        return cues
    }
    let started = Date()
    try await analyzer.prepareToAnalyze(in: format)
    if let end = try await analyzer.analyzeSequence(AnalyzerFeed(reader: reader, converter: converter, format: format)) {
        try await analyzer.finalizeAndFinish(through: end)
    } else {
        await analyzer.cancelAndFinishNow()
    }
    let cues = try await collector.value
    return Transcript(cues: cues, seconds: seconds(since: started))
}

/// Word error rate: the share of words a transcript gets wrong (substituted,
/// missed or added) against what was said.
func wordErrorRate(reference: String, hypothesis: String) -> Double {
    var ids: [Substring: Int32] = [:]
    func words(_ text: String) -> [Int32] {
        text.lowercased().split { !$0.isLetter && !$0.isNumber && $0 != "'" }.map { word in
            if let id = ids[word] { return id }
            let id = Int32(ids.count)
            ids[word] = id
            return id
        }
    }
    let r = words(reference), h = words(hypothesis)
    guard !r.isEmpty else { return h.isEmpty ? 0 : 1 }
    var previous = [Int32](0...Int32(h.count)), current = [Int32](repeating: 0, count: h.count + 1)
    for i in 1...r.count {
        current[0] = Int32(i)
        let word = r[i - 1]
        for j in 1...max(1, h.count) where j <= h.count {
            let substitution = previous[j - 1] + (word == h[j - 1] ? 0 : 1)
            current[j] = min(substitution, previous[j] + 1, current[j - 1] + 1)
        }
        swap(&previous, &current)
    }
    return Double(previous[h.count]) / Double(r.count)
}
