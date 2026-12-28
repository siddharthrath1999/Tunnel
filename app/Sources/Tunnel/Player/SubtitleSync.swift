// Lining a subtitle file up with the film's speech (decision D20's subtitle workflow):
// where people speak, per 10 ms of the whole soundtrack, listened to once per film and
// kept; then the engine finds the frame-rate ratio and offset that best fit the file's
// lines to it (the method ffsubsync publishes, written afresh in tunnel-analysis).
import CTunnel
import Foundation

enum SubtitleSync {
    struct Fit: Equatable {
        /// True time = time in the file × scale + offset.
        let scale: Double
        let offset: Double
        /// How well the lines match the speech (−1 to 1), and the best any other frame rate managed.
        let score: Double
        let runnerUp: Double
        /// Whether the match is clear enough to use.
        var found: Bool { score >= 0.1 && score > runnerUp }
    }

    static let queue = DispatchQueue(label: "app.tunnel.subtitle-sync", qos: .userInitiated)

    /// Where a film's speech mask is kept.
    @MainActor static func keptFile(for film: URL) -> URL {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("app.tunnel.Tunnel", isDirectory: true)
            .appendingPathComponent(SelfTest.enabled ? "Speech (tests)" : "Speech", isDirectory: true)
            .appendingPathComponent(String(ViewerMemory.key(for: film).map { $0.isLetter || $0.isNumber ? $0 : "-" }) + ".speech")
    }

    /// Where people speak in the film, per 10 ms: from the kept copy, or by listening to the
    /// whole soundtrack once (seconds on a fast drive; the drive's speed sets the pace).
    /// Runs on `queue`; `progress` gets 0 to 1. Returns nil if cancelled.
    static func speech(for film: URL, kept: URL, isCancelled: () -> Bool, progress: (Double) -> Void) throws -> [UInt8]? {
        if let data = try? Data(contentsOf: kept), !data.isEmpty { return [UInt8](data) }
        let sampler = try AudioSampler(path: film.filmPath, rate: 16_000)
        let detector = tn_speech_detector_new()
        defer { tn_speech_detector_free(detector) }
        var lastReport = 0.0
        var stopped = false
        try sampler.readAll { block, seconds in
            tn_speech_detector_push(detector, block.floatChannelData![0], Int(block.frameLength))
            if seconds - lastReport > 20, sampler.duration > 0 {
                lastReport = seconds
                progress(min(0.99, seconds / sampler.duration))
            }
            if isCancelled() { stopped = true; return false }
            return true
        }
        if stopped { return nil }
        var mask = [UInt8](repeating: 0, count: tn_speech_detector_frames(detector))
        let count = mask.withUnsafeMutableBufferPointer { tn_speech_detector_finish(detector, $0.baseAddress, $0.count) }
        mask.removeSubrange(count...)
        try? FileManager.default.createDirectory(at: kept.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? Data(mask).write(to: kept)
        progress(1)
        return mask
    }

    /// The best fit of the lines (start and end in the file's own seconds) to the speech.
    static func fit(_ cues: [(Double, Double)], to speech: [UInt8], maxOffset: Double = 600) -> Fit {
        var flat = cues.flatMap { [$0.0, $0.1] }
        var alignment = TNAlignment()
        tn_align_cues(speech, speech.count, &flat, cues.count, maxOffset, &alignment)
        return Fit(scale: alignment.scale, offset: alignment.offset, score: alignment.score, runnerUp: alignment.runner_up)
    }

    /// "Moved 2.4 s later", "Moved 1.1 s earlier and adjusted for another frame rate".
    static func describe(_ fit: Fit) -> String {
        var parts: [String] = []
        if abs(fit.offset) >= 0.05 { parts.append(String(format: "moved %.1f s %@", abs(fit.offset), fit.offset > 0 ? "later" : "earlier")) }
        if abs(fit.scale - 1) > 0.0005 { parts.append("adjusted for another frame rate") }
        guard !parts.isEmpty else { return "Already in step with the speech" }
        let text = parts.joined(separator: " and ")
        return text.prefix(1).uppercased() + text.dropFirst()
    }
}
