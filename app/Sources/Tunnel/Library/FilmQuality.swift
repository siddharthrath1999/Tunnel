// How good a film's file really is, and whether the connection it comes over is fast enough for it (decision D102).
// "4K" or "1080p" only says how many dots there are: how much of the film is left in them is said by how many bits
// the file spends on each second. Tunnel always plays the file as it is, so this is what the viewer sees.
import CTunnel
import SwiftUI

struct FilmQuality: Equatable, Sendable {
    enum Grade: Int, Comparable, CaseIterable, Sendable {
        case low = 1, fair, good, veryGood, excellent
        static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }

        var word: String {
            switch self {
            case .low: "Low"
            case .fair: "Fair"
            case .good: "Good"
            case .veryGood: "Very good"
            case .excellent: "Excellent"
            }
        }
        /// What that's like, in things people have seen.
        var like: String {
            switch self {
            case .low: "this file holds little detail"
            case .fair: "a little soft"
            case .good: "like most streaming"
            case .veryGood: "like the best streaming"
            case .excellent: "as good as a disc"
            }
        }
    }

    let grade: Grade
    /// The whole file's, for each second of the film.
    let bytesPerSecond: Double

    /// "12 Mbit/s", "0.9 Mbit/s", and never "0 Mbit/s".
    static func megabits(_ bytesPerSecond: Double) -> String {
        let rate = bytesPerSecond * 8 / 1_000_000
        guard rate >= 0.1 else { return "under \(0.1.formatted()) Mbit/s" }
        return "\(rate < 9.95 ? rate.formatted(.number.precision(.fractionLength(0...1))) : "\(Int(rate.rounded()))") Mbit/s"
    }

    /// "About 12 Mbit/s, like most streaming".
    var line: String { "About \(Self.megabits(bytesPerSecond)), \(grade.like)" }

    static let help = "How much detail the file itself holds, by its size, length and format. Tunnel always plays the file exactly as it is, and never makes it smaller."

    /// `codec` as the engine or `FileFacts` names it; `sounds` are megabits a second. Nil for less than sound alone
    /// takes: the file isn't all there, or its length is wrong.
    init?(width: Int, height: Int, codec: String?, bytesPerSecond: Double, sounds: Double) {
        guard width > 0, height > 0, bytesPerSecond >= 12_500 else { return nil }
        self.bytesPerSecond = bytesPerSecond
        let whole = bytesPerSecond * 8 / 1_000_000, picture = max(whole - sounds, whole * 0.4)
        // Newer ways of storing a picture need fewer bits for the same one.
        let worth: Double = switch codec?.lowercased() {
        case "hevc": 1.6
        case "av1": 1.9
        case "vp9": 1.5
        case "vc-1", "vc1", "vp8": 0.85
        case "mpeg-4", "mpeg4": 0.7
        case "mpeg-2", "mpeg2video": 0.5
        case "prores": 0.2
        default: 1
        }
        // As if it were 1080p H.264: four times the dots need not quite three times the bits.
        let dots = Double(width * height), detail = picture * worth / pow(dots / 2_073_600, 0.75)
        let grade: Grade = switch detail { case 16...: .excellent; case 8...: .veryGood; case 4...: .good; case 2...: .fair; default: .low }
        // A small picture stays a small one, however well it's stored.
        let most: Grade = width >= 1900 || height >= 1000 ? .excellent : width >= 1200 || height >= 700 ? .good : width >= 600 || height >= 400 ? .fair : .low
        self.grade = min(grade, most)
    }

    /// Roughly what one sound track takes, in megabits a second.
    static func sound(_ name: String?, channels: Int) -> Double {
        switch name {
        case "Dolby TrueHD", "truehd", "DTS-HD Master Audio", "DTS:X": 3.5
        case "DTS", "DTS-HD", "dts": 1.5
        case "FLAC", "Apple Lossless", "flac", "alac": channels > 2 ? 2.5 : 0.9
        case "Dolby Digital", "Dolby Digital Plus", "Dolby Atmos", "ac3", "eac3": channels > 2 ? 0.6 : 0.2
        default: channels > 2 ? 0.4 : 0.15
        }
    }
}

extension LibraryEntry {
    /// How much of the file a second of the film takes, once its length is known: from the file, or till then from TMDB.
    var bytesPerSecond: Double? { (duration ?? runtime).flatMap { $0 > 1 && size > 0 ? Double(size) / $0 : nil } }

    var quality: FilmQuality? {
        guard let facts, let bytesPerSecond else { return nil }
        return FilmQuality(width: facts.width, height: facts.height, codec: facts.codec, bytesPerSecond: bytesPerSecond,
                           sounds: facts.sounds.reduce(0) { $0 + FilmQuality.sound($1.name, channels: $1.channels) })
    }
}

extension Session {
    /// "4K · Dolby Vision".
    var picture: String? { video.flatMap { FileFacts.picture(Int($0.width), Int($0.height), FileFacts.hdr($0)) } }

    /// How fast it comes in, beside what it needs: nil for a film that's on this Mac, and until that's known.
    var connection: ConnectionSpeed? {
        guard drive?.readsAhead == true, duration > 1, let fileSize, let incoming, ConnectionSpeed.isBelievable(incoming) else { return nil }
        return ConnectionSpeed(needs: Double(fileSize) / duration, gives: incoming)
    }

    /// The film's, as it's open now.
    var quality: FilmQuality? {
        guard let video, duration > 1, let size = fileSize, size > 0 else { return nil }
        return FilmQuality(width: Int(video.width), height: Int(video.height), codec: cString(video.codec_name), bytesPerSecond: Double(size) / duration,
                           sounds: audioTracks.reduce(0) { $0 + FilmQuality.sound(cString($1.codec_name), channels: Int($1.channels)) })
    }
}

// MARK: - Whether it comes in fast enough

/// A connection's speed beside what a film needs: measured while films play over it, never by asking for more.
struct ConnectionSpeed: Equatable, Sendable {
    enum Verdict: Equatable, Sendable { case fastEnough, justEnough, tooSlow }
    /// Both in bytes a second.
    let needs: Double, gives: Double

    var verdict: Verdict { gives >= needs * 1.3 ? .fastEnough : gives >= needs ? .justEnough : .tooSlow }

    /// Faster than any internet or home network: the film was here already, or a service kept a copy. That says
    /// nothing about the next one.
    static func isBelievable(_ bytesPerSecond: Double) -> Bool { bytesPerSecond > 1000 && bytesPerSecond < 250_000_000 }

    /// On a film's page: "Fast enough", and why.
    func words(from place: String) -> (word: String, line: String) {
        let word = switch verdict {
        case .fastEnough: "Fast enough"
        case .justEnough: "Only just fast enough"
        case .tooSlow: "May stop now and then"
        }
        return (word, "Needs \(FilmQuality.megabits(needs)), \(place) last gave \(FilmQuality.megabits(gives))")
    }
}

// MARK: - On a page

/// Five small bars, as many lit as the grade: quality at a glance.
struct QualityBars: View {
    let grade: FilmQuality.Grade
    var size: CGFloat = 1

    var body: some View {
        HStack(alignment: .bottom, spacing: 2.5 * size) {
            ForEach(FilmQuality.Grade.allCases, id: \.self) { step in
                Capsule().fill(.white.opacity(step <= grade ? 0.88 : 0.2)).frame(width: 3.5 * size, height: (4 + 1.8 * CGFloat(step.rawValue)) * size)
            }
        }
        .accessibilityHidden(true)
    }
}

/// What a film's page says of its file: its quality, and for a film that comes over a network, whether that's fast enough.
struct QualityFacts: View {
    let model: LibraryModel
    let entry: LibraryEntry

    var body: some View {
        if let quality = entry.quality {
            row("Quality", quality.grade.word, quality.line, bars: quality.grade, help: FilmQuality.help)
        }
        if let speed = model.speed(for: entry) {
            let words = speed.words(from: entry.kind == .network ? "“\(entry.drive)”" : entry.drive)
            row(entry.kind == .network ? "Network" : "Internet", words.word, words.line, warns: speed.verdict == .tooSlow,
                help: "Measured while films play from there, and never by asking for anything more.")
        }
    }

    private func row(_ name: String, _ word: String, _ line: String, bars: FilmQuality.Grade? = nil, warns: Bool = false, help: String) -> some View {
        GridRow {
            Text(name).foregroundStyle(.secondary).gridColumnAlignment(.leading)
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(word).foregroundStyle(warns ? Color.lamp : .white.opacity(0.88))
                    if let bars { QualityBars(grade: bars) }
                }
                Text(line).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            .help(help)
        }
        .font(.body)
        .accessibilityElement(children: .combine)
    }
}
