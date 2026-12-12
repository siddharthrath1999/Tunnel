// Prototype 7: the signature features on an 8 GB M1.
//
//   P7Features make-clips                     make the test season and film in testdata/p7 (FFmpeg needed)
//   P7Features intro <episode files...>       find each episode's intro and credits
//   P7Features sync <film> <subtitle.srt> [<true.srt>]   line a subtitle up with the film
//   P7Features transcribe <film> [<script.txt>]          generate subtitles on the Mac
//   P7Features read-speed <file>              how fast the engine reads a file's packets
//   P7Features bench                          all three on the test media, timed, while the
//                                             test player plays a film to check the Mac stays usable
import CTunnel
import Darwin
import Foundation

let repo = URL(fileURLWithPath: #filePath)
    .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    .deletingLastPathComponent().deletingLastPathComponent()
let media = repo.appendingPathComponent("testdata/p7")
let arguments = Array(CommandLine.arguments.dropFirst())

@discardableResult
func shell(_ tool: String, _ args: [String]) -> (status: Int32, output: String) {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: tool)
    process.arguments = args
    let pipe = Pipe()
    process.standardOutput = pipe
    process.standardError = pipe
    do { try process.run() } catch { return (-1, "\(error)") }
    let data = pipe.fileHandleForReading.readDataToEndOfFile()
    process.waitUntilExit()
    return (process.terminationStatus, String(decoding: data, as: UTF8.self))
}

func clock(_ t: Double) -> String { String(format: "%d:%04.1f", Int(t) / 60, t.truncatingRemainder(dividingBy: 60)) }

/// The whole Mac's processor use (all cores, 0-100%) between two readings.
struct CPULoad {
    let busy: UInt64, total: UInt64
    static func now() -> CPULoad {
        var info = host_cpu_load_info()
        var count = mach_msg_type_number_t(MemoryLayout<host_cpu_load_info>.size / MemoryLayout<integer_t>.size)
        _ = withUnsafeMutablePointer(to: &info) { $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { host_statistics(mach_host_self(), HOST_CPU_LOAD_INFO, $0, &count) } }
        let t = info.cpu_ticks
        let busy = UInt64(t.0) + UInt64(t.1) + UInt64(t.3) // user, system, nice
        return CPULoad(busy: busy, total: busy + UInt64(t.2))
    }
    func percent(since earlier: CPULoad) -> Double {
        let total = Double(self.total - earlier.total)
        return total > 0 ? 100 * Double(busy - earlier.busy) / total : 0
    }
}

func runIntro(_ paths: [String]) throws {
    let started = Date()
    let result = try findIntrosAndCredits(paths)
    let truths = (try? JSONDecoder().decode([EpisodeTruth].self, from: Data(contentsOf: media.appendingPathComponent("p7-episodes.json")))) ?? []
    for (i, path) in paths.enumerated() {
        let name = (path as NSString).lastPathComponent
        let truth = truths.first { $0.file == name }
        func describe(_ found: (Double, Double)?, _ real: [Double]?) -> String {
            guard let found else { return real == nil ? "none (right: there is none)" : "none found (MISSED)" }
            var text = "\(clock(found.0))–\(clock(found.1))"
            if let real { text += String(format: " (off by %.1f s and %.1f s)", found.0 - real[0], found.1 - real[1]) }
            else if truth != nil { text += " (WRONG: there is none)" }
            return text
        }
        print("\(name): intro \(describe(result.intros[i], truth?.intro)); credits \(describe(result.credits[i], truth?.credits))")
    }
    print(String(format: "timing: decoding %.1f s, fingerprinting %.1f s, matching %.1f s; %.1f s in all for %d episodes",
                 result.decoding, result.fingerprinting, result.matching, seconds(since: started), paths.count))
}

func runSync(_ film: String, _ subtitles: [String], truth: String?) throws {
    let listening = try listenForSpeech(film)
    let speech = listening.mask.reduce(0) { $0 + Int($1) }
    print(String(format: "listened to %@ of soundtrack in %.1f s (%.1f s of it finding speech); speech in %.0f%% of it",
                 clock(Double(listening.mask.count) / 100), listening.seconds, listening.detecting, 100 * Double(speech) / Double(max(1, listening.mask.count))))
    let truthCues = truth.flatMap { try? String(contentsOfFile: $0, encoding: .utf8) }.map(parseSRT)
    for path in subtitles {
        guard let text = try? String(contentsOfFile: path, encoding: .utf8) else { print("can't read \(path)"); continue }
        let cues = parseSRT(text)
        let started = Date()
        let (fit, fixed) = lineUp(cues, with: listening.mask)
        let took = seconds(since: started)
        var line = String(format: "%@: %d cues lined up in %.2f s: scale %.5f, offset %+.2f s (fit %.2f, next best ratio %.2f)",
                          (path as NSString).lastPathComponent, cues.count, took, fit.scale, fit.offset, fit.score, fit.runner_up)
        if let truthCues {
            let before = timingError(cues, truthCues), after = timingError(fixed, truthCues)
            line += String(format: "; cue starts were off by %.2f s on average (worst %.1f s), now %.2f s (worst %.2f s)", before.mean, before.worst, after.mean, after.worst)
        }
        print(line)
    }
}

func runTranscribe(_ film: String, script: String?) async throws {
    let transcript = try await transcribe(film)
    let words = transcript.cues.reduce(0) { $0 + $1.text.split(separator: " ").count }
    let duration = transcript.cues.last?.end ?? 0
    print(String(format: "transcribed %@ of audio in %.1f s (%.0fx real time): %d pieces, %d words",
                 clock(duration), transcript.seconds, duration / max(transcript.seconds, 0.001), transcript.cues.count, words))
    for cue in transcript.cues.prefix(3) { print("  · \(clock(cue.start))  \(cue.text)") }
    if let script, let reference = try? String(contentsOfFile: script, encoding: .utf8) {
        let started = Date()
        let rate = wordErrorRate(reference: reference, hypothesis: transcript.cues.map(\.text).joined(separator: " "))
        print(String(format: "word error rate %.1f%% against the script (checked in %.1f s)", 100 * rate, seconds(since: started)))
    }
    let srtPath = media.appendingPathComponent("p7-film-generated.srt")
    try? srt(transcript.cues).write(to: srtPath, atomically: true, encoding: .utf8)
    print("generated subtitles: \(srtPath.path)")
}

// MARK: The bench

/// Plays the test clip in the test player for `seconds`; returns frames, dropped frames and player CPU.
func playerCheck(seconds: Int) -> (frames: Int, dropped: Int, cpu: Double)? {
    let player = repo.appendingPathComponent("prototypes/p1-player/.build/release/P1Player").path
    let clip = repo.appendingPathComponent("testdata/p1-sdr-h264-aac-1080p24.mp4").path
    let output = shell(player, [clip, "--measure", "\(seconds)"]).output
    guard let line = output.split(separator: "\n").first(where: { $0.contains("measured") }) else { return nil }
    func number(after label: String) -> Double? {
        guard let range = line.range(of: label) else { return nil }
        return Double(line[range.upperBound...].prefix { "0123456789.".contains($0) })
    }
    guard let frames = number(after: "frames "), let dropped = number(after: "dropped ") else { return nil }
    return (Int(frames), Int(dropped), number(after: "player CPU ") ?? 0)
}

/// Runs this tool with `args` in its own process (so its memory can be
/// measured) while the test player keeps playing; reports both.
func benchJob(_ title: String, _ args: [String]) {
    print("\n\(title)")
    let process = Process()
    process.executableURL = URL(fileURLWithPath: "/usr/bin/time")
    process.arguments = ["-l", CommandLine.arguments[0]] + args
    let pipe = Pipe()
    process.standardOutput = pipe
    process.standardError = pipe
    var output = Data()
    let reader = Thread { output = pipe.fileHandleForReading.readDataToEndOfFile() }
    let load = CPULoad.now()
    let started = Date()
    do { try process.run() } catch { print("  can't start: \(error)"); return }
    reader.start()
    var checks: [(frames: Int, dropped: Int, cpu: Double)] = []
    while process.isRunning {
        if let check = playerCheck(seconds: 12) { checks.append(check) }
    }
    process.waitUntilExit()
    while !reader.isFinished { Thread.sleep(forTimeInterval: 0.05) }
    let wall = seconds(since: started), cpu = CPULoad.now().percent(since: load)
    let text = String(decoding: output, as: UTF8.self)
    // /usr/bin/time's own lines start with a number; everything else is the job's.
    let lines = text.split(separator: "\n")
    for line in lines where !(line.trimmingCharacters(in: .whitespaces).first?.isNumber ?? false) { print("  \(line)") }
    func measure(_ label: String) -> Double {
        lines.first { $0.contains(label) }.flatMap { Double($0.trimmingCharacters(in: .whitespaces).split(separator: " ").first ?? "") } ?? 0
    }
    let peak = measure("peak memory footprint") > 0 ? measure("peak memory footprint") : measure("maximum resident set size")
    if let times = lines.first(where: { $0.contains(" real") && $0.contains(" user") }) {
        let numbers = times.split(separator: " ").compactMap { Double($0) }
        if numbers.count >= 3 { print(String(format: "  → this job used %.0f s of processor time (%.0f s user, %.0f s system)", numbers[1] + numbers[2], numbers[1], numbers[2])) }
    }
    let frames = checks.reduce(0) { $0 + $1.frames }, dropped = checks.reduce(0) { $0 + $1.dropped }
    print(String(format: "  → %.0f s in all; the whole Mac averaged %.0f%% processor use; this job's peak memory %.0f MB", wall, cpu, peak / 1_048_576))
    print("  → meanwhile the test player showed \(frames) frames and dropped \(dropped), in \(checks.count) twelve-second checks")
}

func bench() async {
    let episodes = (1...6).map { media.appendingPathComponent(String(format: "p7-episode-%02d.mkv", $0)).path }
    let film = media.appendingPathComponent("p7-film.mkv").path
    guard (episodes + [film]).allSatisfy({ FileManager.default.fileExists(atPath: $0) }) else {
        print("test media missing: run `P7Features make-clips` first"); exit(1)
    }
    print("Baseline: the test player alone")
    let load = CPULoad.now()
    if let check = playerCheck(seconds: 12) {
        print(String(format: "  → %d frames, %d dropped; player %.1f%% of one core; the whole Mac %.0f%%", check.frames, check.dropped, check.cpu, CPULoad.now().percent(since: load)))
    }
    benchJob("1. Skip Intro and Up Next: six 22-minute episodes", ["intro"] + episodes)
    benchJob("2. Automatic sync: two badly timed subtitles for a two-hour film", ["sync", film,
              media.appendingPathComponent("p7-film-download-early.srt").path, media.appendingPathComponent("p7-film-download-25fps.srt").path,
              "--truth", media.appendingPathComponent("p7-film-true.srt").path])
    benchJob("3. Generated subtitles: transcribing the two-hour film on the Mac", ["transcribe", film, media.appendingPathComponent("p7-film-script.txt").path])
}

// MARK: Commands

do {
    switch arguments.first {
    case "make-clips":
        try FileManager.default.createDirectory(at: media, withIntermediateDirectories: true)
        try makeClips(into: media)
    case "downloads":
        // Remakes only the badly timed subtitles from the true ones.
        let truth = try String(contentsOf: media.appendingPathComponent("p7-film-true.srt"), encoding: .utf8)
        try writeDownloads(parseSRT(truth), to: media)
    case "intro" where arguments.count > 2:
        try runIntro(Array(arguments.dropFirst()))
    case "sync" where arguments.count >= 3:
        var rest = Array(arguments.dropFirst(2))
        var truth: String?
        if let i = rest.firstIndex(of: "--truth"), i + 1 < rest.count { truth = rest[i + 1]; rest.removeSubrange(i...(i + 1)) }
        try runSync(arguments[1], rest, truth: truth)
    case "transcribe" where arguments.count >= 2:
        try await runTranscribe(arguments[1], script: arguments.count > 2 ? arguments[2] : nil)
    case "bench":
        await bench()
    case "read-speed" where arguments.count == 2:
        // How fast the engine reads a file's packets (all streams), which bounds
        // any feature that has to listen to a whole film.
        var handle: OpaquePointer?
        guard tn_demuxer_open(arguments[1], &handle) == 0, let handle else { print("can't open \(arguments[1])"); exit(1) }
        var packet = TNPacket()
        var bytes = 0
        let started = Date()
        while tn_demuxer_read(handle, &packet) == 0 { bytes += Int(packet.size) }
        tn_demuxer_close(handle)
        let took = seconds(since: started)
        print(String(format: "read %.0f MB of packets in %.2f s: %.0f MB/s", Double(bytes) / 1e6, took, Double(bytes) / 1e6 / took))
    default:
        print("usage: P7Features make-clips | intro <episodes...> | sync <film> <srt...> [--truth <srt>] | transcribe <film> [<script>] | bench")
        exit(2)
    }
} catch {
    print("error: \(error)")
    exit(1)
}
