// Tunnel's own audio matching (decision D20's third layer, from prototype 7):
// an episode's intro and credits are the stretches of sound it shares with the
// other episodes of its season. The engine fingerprints the sound (one value per
// 50 ms) and finds what the episodes share; nothing leaves the Mac. Which episodes
// are read when, and how that gives way to the film playing: Listening, below (D122).
import CryptoKit
import CTunnel
import Darwin
import Foundation

enum IntroFinder {
    struct Found: Equatable, Sendable, Codable {
        var intro: ClosedRange<Double>?
        var credits: Double?
    }

    /// For looking at a film's last pictures (CreditsFinder), one film at a time.
    static let queue = DispatchQueue(label: "app.tunnel.intro-finder", qos: .utility)

    /// Where fingerprints are kept (the tests keep their own).
    static let cacheFolder: URL = {
        let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        let tests = ProcessInfo.processInfo.environment["TUNNEL_SELFTEST"] != nil
        return caches.appendingPathComponent("app.tunnel.Tunnel/\(tests ? "Fingerprints (tests)\(ViewerMemory.testSpace)" : "Fingerprints")", isDirectory: true)
    }()

    /// The episode and up to four others from its season in the same folder,
    /// the nearest in episode order.
    static func season(around url: URL) -> [URL] {
        guard url.isFileURL, let this = EpisodeNumber.parse(url),
              let names = try? FileManager.default.contentsOfDirectory(atPath: url.deletingLastPathComponent().path) else { return [] }
        let folder = url.deletingLastPathComponent()
        let episodes = names.compactMap { name -> (url: URL, episode: Int)? in
            let candidate = folder.appendingPathComponent(name)
            guard Episodes.videoExtensions.contains(candidate.pathExtension.lowercased()), !name.hasPrefix("."),
                  let number = EpisodeNumber.parse(candidate), number.show == this.show, number.season == this.season,
                  !CloudFile.isAway(candidate.path) else { return nil } // (listening to it would bring it down)
            return (candidate, number.episode)
        }
        // (One that's there twice counts once, or the two would share their whole sound.)
        .sorted { ($0.episode, same($0.url, url) ? 0 : 1, -Episodes.likeness($0.url, url), $0.url.path) < ($1.episode, same($1.url, url) ? 0 : 1, -Episodes.likeness($1.url, url), $1.url.path) }
        .reduce(into: [(url: URL, episode: Int)]()) { if $0.last?.episode != $1.episode { $0.append($1) } }
        guard episodes.count > 1, let index = episodes.firstIndex(where: { same($0.url, url) }) else { return [] }
        let lower = max(0, min(index - 2, episodes.count - 5))
        return episodes[lower..<min(episodes.count, lower + 5)].map(\.url)
    }

    /// The kept answer for an episode, by its file and the neighbours it was compared with.
    static func keptAnswer(for url: URL, among season: [URL], kind: String) -> URL {
        cacheFolder.appendingPathComponent(key(for: ([url] + season).map { identity(of: $0).text }.joined(separator: "\n")) + "." + kind)
    }

    static func read<T: Decodable>(_ type: T.Type, at file: URL) -> T? {
        (try? Data(contentsOf: file)).flatMap { try? PropertyListDecoder().decode(type, from: $0) }
    }

    // MARK: Fingerprints

    /// The fingerprints of a stretch of an episode, and where it starts.
    struct Prints: Codable {
        var start: Double
        var values: [UInt32]
        var end: Double { start + Double(values.count) * secondsPerPrint }
    }

    /// Both of an episode's, as Tunnel kept them before 1.10.
    struct EpisodePrints: Codable {
        var openingStart: Double
        var opening: [UInt32]
        var endingStart: Double
        var ending: [UInt32]
    }

    static let secondsPerPrint = 0.05

    /// A file as its real path, size and date: a changed file is read again.
    static func identity(of url: URL) -> (file: URL, text: String) {
        let file = url.resolvingSymlinksInPath()
        let values = try? file.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey])
        return (file, "\(file.path)|\(values?.fileSize ?? 0)|\(values?.contentModificationDate?.timeIntervalSince1970 ?? 0)")
    }

    static func key(for text: String) -> String {
        SHA256.hash(data: Data(text.utf8)).prefix(16).map { String(format: "%02x", $0) }.joined()
    }

    /// Where something found out about a film is kept: a changed file is looked at again.
    static func keptFile(for url: URL, kind: String) -> URL {
        cacheFolder.appendingPathComponent(key(for: identity(of: url).text) + "." + kind)
    }

    static func keep<T: Encodable>(_ value: T, at file: URL) {
        let encoder = PropertyListEncoder()
        encoder.outputFormat = .binary
        guard let data = try? encoder.encode(value) else { return }
        try? FileManager.default.createDirectory(at: cacheFolder, withIntermediateDirectories: true)
        try? data.write(to: file, options: .atomic)
    }

    static func fingerprint(_ samples: [Float], salt: UInt32) -> [UInt32] {
        var prints = [UInt32](repeating: 0, count: samples.count / 400 + 1)
        let count = samples.withUnsafeBufferPointer { s in
            prints.withUnsafeMutableBufferPointer { p in tn_fingerprint(s.baseAddress, s.count, salt, p.baseAddress, p.count) }
        }
        prints.removeSubrange(count...)
        return prints
    }

    /// For each episode, the stretch (in seconds from the start of its prints)
    /// it shares with the others, as long as an intro or credits can be.
    static func shared(_ prints: [[UInt32]], shortest: Double, longest: Double) -> [ClosedRange<Double>?] {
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
        return found.map { $0.found != 0 ? (Double($0.start) * secondsPerPrint)...(Double($0.start + $0.length) * secondsPerPrint) : nil }
    }

    static func same(_ a: URL, _ b: URL) -> Bool { a.standardizedFileURL.path == b.standardizedFileURL.path }
}
