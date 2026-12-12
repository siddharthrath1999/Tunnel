// Makes prototype 7's test media on the Mac, with no downloads: a season of
// six 22-minute episodes that share a theme and an end song, and a two-hour
// "film" of dialogue with its true subtitles and two badly timed downloads.
// Voices come from macOS's `say`; music and noise are synthesised here; the
// files are encoded by FFmpeg (Homebrew's, used only as a tool) as 48 kHz
// stereo AAC, as real releases are.
import AVFAudio
import Foundation

let sentences = [
    "I told you we should have left before the storm.", "Nobody goes up to the lighthouse after dark.",
    "Where were you on the night of the fire?", "The train leaves at seven, with or without us.",
    "I found the letter under the floorboards.", "You never answer when I call you.",
    "We have three hours until the bridge closes.", "That is not what your brother said.",
    "Keep your voice down, they can hear us.", "The map ends at the edge of the forest.",
    "I can fix the engine if you give me a minute.", "She was here this morning, I am sure of it.",
    "Do you remember the song your mother used to sing?", "Somebody has been reading my notebooks.",
    "The museum closes at five on Sundays.", "We are not lost, we are simply taking the long way.",
    "Turn off the lights and wait by the window.", "There is a boat at the end of the pier.",
    "I have never seen snow fall this late in spring.", "The radio picked up a voice last night.",
    "You owe me an explanation and a new coat.", "Every clock in this house has stopped.",
    "If we hurry, we can still catch the ferry.", "My grandfather built this cabin with his own hands.",
    "Bring the lantern and the rope from the shed.", "I think the dog knows something we do not.",
    "The council meets again on Thursday.", "This is the last photograph of the old town.",
    "Why would anyone bury a piano in the garden?", "Pack light, the road is longer than it looks.",
    "We should call the doctor before it gets worse.", "The library has a room nobody is allowed into.",
    "Your coffee is getting cold again.", "I heard footsteps on the roof around midnight.",
    "Let me check the tide tables first.", "He promised he would be back by the harvest.",
    "The key fits, but the door still will not open.", "Tell them we need more time.",
    "That bakery has made the same bread for a hundred years.", "You can see the whole valley from the ridge.",
    "Somebody switched the labels on the bottles.", "I am not leaving until I hear the truth.",
    "The festival starts when the first lantern is lit.", "We counted the boxes twice and one is missing.",
    "The wind changes direction just before the rain.", "I never wanted to be the mayor of anything.",
    "Hold the ladder steady while I climb.", "There are seven names carved into the bell.",
    "The orchard was flooded the year you were born.", "I will drive, you read the directions.",
    "The painting was upside down the entire time.", "Our neighbour keeps bees on the roof.",
    "That road has been closed since the landslide.", "I made soup, there is plenty for everyone.",
    "Write down everything you remember about that day.", "The telescope is pointed at the wrong star.",
    "We will need a bigger boat for the island.", "Please stop feeding the seagulls.",
    "The station master knows every train by its whistle.", "I left the umbrella at the theatre again.",
    "Can you hear the river from your room?", "This town has a secret and I mean to find it.",
    "My sister writes to me every winter.", "The garden gate squeaks when anyone comes in.",
    "There is no signal past the second tunnel.", "I traded my bicycle for a crate of oranges.",
    "The ice is too thin to cross today.", "Who taught you to play chess like that?",
    "The candles burned all the way down overnight.", "We should split up and search the east wing.",
    "The fisherman says the storm will pass by noon.", "I keep dreaming about the same yellow door.",
    "The choir practises in the old church on Fridays.", "Nobody has lived in that house for years.",
    "My watch is fast, we still have ten minutes.", "Leave the porch light on for him.",
    "The market sells the best apples in the county.", "I can explain the broken window.",
    "There is something written on the back of the map.", "Let us wait until morning before we decide.",
    "The baker's son found a coin from the old empire.", "Your handwriting is impossible to read.",
    "The bridge was built by people who never crossed it.", "I have a bad feeling about the cellar.",
    "Every Tuesday the postman brings the wrong letters.", "The cliffs are beautiful but very dangerous.",
    "We should have brought warmer clothes.", "The children found a tunnel behind the school.",
    "I am going to need a lot more coffee.", "The ship's bell rang although nobody was aboard.",
    "We can talk about it on the way home.", "The mountain pass opens again in June.",
    "Somebody left flowers on the doorstep.", "I promise I will tell you everything tomorrow.",
    "The old mill still turns when the river is high.", "Do not open the box until I say so.",
    "Thank you for staying with me tonight.", "The fog rolls in faster than you would think.",
]

/// A small random number generator, so every run makes the same media.
struct Random {
    private var state: UInt64
    init(_ seed: UInt64) { state = seed &* 0x9E37_79B9_7F4A_7C15 &+ 1 }
    mutating func next() -> Double {
        state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
        return Double(state >> 11) / Double(1 << 53)
    }
    mutating func range(_ low: Double, _ high: Double) -> Double { low + (high - low) * next() }
    mutating func pick(_ count: Int) -> Int { min(count - 1, Int(next() * Double(count))) }
}

let workRate = 16_000.0

/// Synthesised music: a melody with harmonics over slow chords and a beat.
func music(seconds: Double, seed: UInt64, level: Float = 0.22) -> [Float] {
    var random = Random(seed)
    let count = Int(seconds * workRate)
    var out = [Float](repeating: 0, count: count)
    let scale = [0, 2, 4, 5, 7, 9, 11, 12, 14, 16]
    let root = 196.0 * pow(2, Double(random.pick(6)) / 12)
    var t = 0
    while t < count {
        let note = root * pow(2, Double(scale[random.pick(scale.count)]) / 12)
        let length = Int(workRate * [0.25, 0.5, 0.5, 0.75][random.pick(4)])
        for i in 0..<min(length, count - t) {
            let x = Double(i) / workRate
            let envelope = min(1, Double(i) / 160) * exp(-3 * Double(i) / Double(length))
            let v = sin(2 * .pi * note * x) + 0.4 * sin(4 * .pi * note * x) + 0.2 * sin(6 * .pi * note * x)
            out[t + i] += Float(envelope * v) * level
        }
        t += length
    }
    // Chords: two low notes changing every two seconds.
    var chord = 0
    while chord * 32_000 < count {
        let low = root / 2 * pow(2, Double(scale[random.pick(5)]) / 12)
        for i in 0..<min(32_000, count - chord * 32_000) {
            let x = Double(i) / workRate
            out[chord * 32_000 + i] += Float(0.5 * (sin(2 * .pi * low * x) + sin(2 * .pi * low * 1.5 * x))) * level * 0.5
        }
        chord += 1
    }
    // A beat: a short noise burst every half second.
    var noise = Random(seed &+ 1)
    for beat in stride(from: 0, to: count, by: 8_000) {
        for i in 0..<min(1_600, count - beat) {
            out[beat + i] += Float((noise.next() - 0.5) * exp(-Double(i) / 300)) * level * 0.8
        }
    }
    return out
}

/// Quiet background noise, different for every file.
func addNoise(_ samples: inout [Float], seed: UInt64, level: Float = 0.004) {
    var random = Random(seed)
    var smooth: Float = 0
    for i in samples.indices {
        smooth += (Float(random.next() - 0.5) - smooth) * 0.3
        samples[i] += smooth * level * 4
    }
}

func mix(_ source: [Float], into target: inout [Float], at start: Int, gain: Float = 1) {
    guard start < target.count else { return }
    let end = min(target.count, start + source.count)
    for i in max(0, start)..<end { target[i] += source[i - start] * gain }
}

/// Renders every sentence with the Mac's voices, trimmed of silence.
func renderVoices(work: URL) throws -> [[Float]] {
    let installed = shell("/usr/bin/say", ["-v", "?"]).output
    let wanted = ["Samantha", "Daniel", "Flo (English (UK))", "Eddy (English (US))", "Aman", "Fred", "Karen", "Moira", "Tessa"]
    let voices = wanted.filter { installed.contains($0 + " ") }
    guard !voices.isEmpty else { throw PlayerError.unsupported("system: no English voices for say") }
    print("voices: \(voices.joined(separator: ", "))")
    var rendered = [[Float]](repeating: [], count: sentences.count)
    let lock = NSLock()
    DispatchQueue.concurrentPerform(iterations: sentences.count) { i in
        let file = work.appendingPathComponent("line-\(i).wav")
        if !FileManager.default.fileExists(atPath: file.path) {
            shell("/usr/bin/say", ["-v", voices[i % voices.count], "-o", file.path, "--file-format=WAVE", "--data-format=LEF32@16000", sentences[i]])
        }
        guard let audio = try? AVAudioFile(forReading: file),
              let buffer = AVAudioPCMBuffer(pcmFormat: audio.processingFormat, frameCapacity: AVAudioFrameCount(audio.length)),
              (try? audio.read(into: buffer)) != nil else { return }
        var samples = Array(UnsafeBufferPointer(start: buffer.floatChannelData![0], count: Int(buffer.frameLength)))
        let loud = samples.indices.filter { abs(samples[$0]) > 0.01 }
        if let first = loud.first, let last = loud.last { samples = Array(samples[first...last]) }
        lock.lock(); rendered[i] = samples; lock.unlock()
    }
    return rendered
}

func writeWave(_ samples: [Float], to url: URL) throws {
    let format = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: workRate, channels: 1, interleaved: false)!
    let file = try AVAudioFile(forWriting: url, settings: format.settings, commonFormat: .pcmFormatFloat32, interleaved: false)
    var offset = 0
    while offset < samples.count {
        let count = min(1 << 20, samples.count - offset)
        let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(count))!
        samples.withUnsafeBufferPointer { buffer.floatChannelData![0].update(from: $0.baseAddress! + offset, count: count) }
        buffer.frameLength = AVAudioFrameCount(count)
        try file.write(from: buffer)
        offset += count
    }
}

func encode(audio wave: URL, to output: URL, video: [String]) throws {
    let ffmpeg = ["/opt/homebrew/bin/ffmpeg", "/usr/local/bin/ffmpeg"].first { FileManager.default.isExecutableFile(atPath: $0) }
    guard let ffmpeg else { throw PlayerError.unsupported("system: FFmpeg (brew install ffmpeg) is needed to make the clips") }
    let result = shell(ffmpeg, ["-y", "-v", "error", "-f", "lavfi", "-i", video.joined(separator: ":"), "-i", wave.path,
                                "-map", "0:v", "-map", "1:a", "-c:v", "libx264", "-preset", "ultrafast", "-crf", "34", "-pix_fmt", "yuv420p",
                                "-c:a", "aac", "-b:a", "128k", "-ar", "48000", "-ac", "2", "-shortest", output.path])
    guard result.status == 0 else { throw PlayerError.unsupported("encoding \(output.lastPathComponent): \(result.output)") }
}

struct Cue: Codable {
    var start: Double
    var end: Double
    var text: String
}

func srt(_ cues: [Cue]) -> String {
    func time(_ t: Double) -> String {
        let ms = Int((max(0, t) * 1000).rounded())
        return String(format: "%02d:%02d:%02d,%03d", ms / 3_600_000, ms / 60_000 % 60, ms / 1000 % 60, ms % 1000)
    }
    return cues.enumerated().map { "\($0.offset + 1)\n\(time($0.element.start)) --> \(time($0.element.end))\n\($0.element.text)\n" }.joined(separator: "\n")
}

/// Where each episode's theme and end song sit (seconds), for checking.
struct EpisodeTruth: Codable {
    var file: String
    var intro: [Double]?
    var credits: [Double]?
}

func makeClips(into folder: URL) throws {
    let work = folder.appendingPathComponent("work")
    try FileManager.default.createDirectory(at: work, withIntermediateDirectories: true)
    let started = Date()
    let lines = try renderVoices(work: work)
    print(String(format: "rendered %d lines of dialogue in %.0f s", lines.count, Date().timeIntervalSince(started)))
    let theme = music(seconds: 60, seed: 1_000)
    let endSong = music(seconds: 45, seed: 2_000)

    // The season: theme at a different point in each episode (none in the
    // special), the end song 20 s before the end, dialogue over the end of
    // one episode's theme.
    let episodeSeconds = 22.0 * 60
    let introAt: [Double?] = [0, 95, 140, 30, 210, nil]
    var truths: [EpisodeTruth] = []
    for (n, intro) in introAt.enumerated() {
        var random = Random(UInt64(100 + n))
        var audio = [Float](repeating: 0, count: Int(episodeSeconds * workRate))
        let creditsAt = episodeSeconds - 20 - 45
        func dialogue(from: Double, to: Double, gain: Float = 0.8) {
            var t = from
            while true {
                let line = lines[random.pick(lines.count)]
                let length = Double(line.count) / workRate
                if t + length > to { break }
                mix(line, into: &audio, at: Int(t * workRate), gain: gain)
                t += length + random.range(0.3, 1.8)
            }
        }
        if let intro {
            dialogue(from: 0.5, to: intro - 0.5)
            mix(theme, into: &audio, at: Int(intro * workRate))
            if n == 2 { dialogue(from: intro + 52, to: intro + 60) } // talking over the end of the theme
        }
        let bodyStart = (intro ?? 0) + 61
        var t = bodyStart
        while t < creditsAt - 30 {
            let stretch = random.range(60, 150)
            dialogue(from: t, to: min(t + stretch, creditsAt - 1))
            t += stretch
            if random.next() < 0.5, t + 40 < creditsAt {
                let cue = music(seconds: random.range(20, 40), seed: UInt64(5_000 + n * 100 + Int(t)))
                mix(cue, into: &audio, at: Int(t * workRate), gain: 0.8)
                dialogue(from: t + 2, to: t + Double(cue.count) / workRate - 2, gain: 0.9)
                t += Double(cue.count) / workRate
            }
        }
        mix(endSong, into: &audio, at: Int(creditsAt * workRate))
        dialogue(from: creditsAt + 46, to: episodeSeconds - 0.5) // next time on...
        addNoise(&audio, seed: UInt64(900 + n))
        let name = String(format: "p7-episode-%02d.mkv", n + 1)
        let wave = work.appendingPathComponent("episode.wav")
        try writeWave(audio, to: wave)
        try encode(audio: wave, to: folder.appendingPathComponent(name), video: ["testsrc2=size=320x180", "rate=24"])
        truths.append(EpisodeTruth(file: name, intro: intro.map { [$0, $0 + 60] }, credits: [creditsAt, creditsAt + 45]))
        print("made \(name)")
    }
    try JSONEncoder().encode(truths).write(to: folder.appendingPathComponent("p7-episodes.json"))

    // The film: two hours of dialogue with music between scenes, written in
    // one-minute pieces to keep memory low.
    let filmSeconds = 2.0 * 3600
    var random = Random(42)
    var cues: [Cue] = []
    var musicCues: [(start: Double, samples: [Float])] = []
    var t = 3.0
    while t < filmSeconds - 10 {
        if random.next() < 0.012 {
            let length = random.range(30, 90)
            musicCues.append((t, music(seconds: length, seed: UInt64(7_000 + cues.count), level: 0.18)))
            t += length + 1
            continue
        }
        let index = random.pick(lines.count)
        let length = Double(lines[index].count) / workRate
        cues.append(Cue(start: t, end: t + length, text: sentences[index]))
        t += length + random.range(0.4, 3.5)
    }
    let wave = work.appendingPathComponent("film.wav")
    let format = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: workRate, channels: 1, interleaved: false)!
    do {
        let file = try AVAudioFile(forWriting: wave, settings: format.settings, commonFormat: .pcmFormatFloat32, interleaved: false)
        let piece = Int(60 * workRate)
        var cueIndex = 0
        for minute in 0..<Int(filmSeconds / 60) {
            let start = minute * piece
            var audio = [Float](repeating: 0, count: piece)
            while cueIndex < cues.count, Int(cues[cueIndex].end * workRate) < start { cueIndex += 1 }
            var i = cueIndex
            while i < cues.count, Int(cues[i].start * workRate) < start + piece {
                let line = lines[sentences.firstIndex(of: cues[i].text)!]
                mix(line, into: &audio, at: Int(cues[i].start * workRate) - start, gain: 0.8)
                i += 1
            }
            for cue in musicCues where Int(cue.start * workRate) < start + piece && Int(cue.start * workRate) + cue.samples.count > start {
                mix(cue.samples, into: &audio, at: Int(cue.start * workRate) - start)
            }
            addNoise(&audio, seed: UInt64(3_000 + minute))
            let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(piece))!
            audio.withUnsafeBufferPointer { buffer.floatChannelData![0].update(from: $0.baseAddress!, count: piece) }
            buffer.frameLength = AVAudioFrameCount(piece)
            try file.write(from: buffer)
        }
    }
    try encode(audio: wave, to: folder.appendingPathComponent("p7-film.mkv"), video: ["color=c=black", "size=320x180", "rate=4"])
    try srt(cues).write(to: folder.appendingPathComponent("p7-film-true.srt"), atomically: true, encoding: .utf8)
    try cues.map(\.text).joined(separator: " ").write(to: folder.appendingPathComponent("p7-film-script.txt"), atomically: true, encoding: .utf8)
    try writeDownloads(cues, to: folder)
    try? FileManager.default.removeItem(at: wave)
    try? FileManager.default.removeItem(at: work.appendingPathComponent("episode.wav"))
    print(String(format: "made the film: %d lines of dialogue, %d music cues; all clips in %.0f s", cues.count, musicCues.count, Date().timeIntervalSince(started)))
}

/// Two badly timed "downloads" of the film's subtitles: one 2.4 s early, and
/// one timed for a 25 fps release (4% fast) that also starts 7.3 s late.
func writeDownloads(_ cues: [Cue], to folder: URL) throws {
    let early = cues.map { Cue(start: $0.start - 2.4, end: $0.end - 2.4, text: $0.text) }
    let pal = cues.map { Cue(start: ($0.start + 7.3) * 23.976 / 25, end: ($0.end + 7.3) * 23.976 / 25, text: $0.text) }
    try srt(early).write(to: folder.appendingPathComponent("p7-film-download-early.srt"), atomically: true, encoding: .utf8)
    try srt(pal).write(to: folder.appendingPathComponent("p7-film-download-25fps.srt"), atomically: true, encoding: .utf8)
}
