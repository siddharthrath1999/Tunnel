// Tunnel's own audio matching (decision D20's third layer, from prototype 7):
// an episode's intro and credits are the stretches of sound it shares with the
// other episodes of its season. The engine fingerprints the sound (one value per
// 50 ms) and finds what the episodes share; nothing leaves the Mac.
import CryptoKit
import CTunnel
import Darwin
import Foundation

enum IntroFinder {
    struct Found: Equatable, Sendable, Codable {
        var intro: ClosedRange<Double>?
        var credits: Double?
    }

    /// One episode at a time. Its disk reads are throttled (find), so playback's come first;
    /// the matching itself runs at utility priority, so it doesn't crawl.
    static let queue = DispatchQueue(label: "app.tunnel.intro-finder", qos: .utility)

    /// Where fingerprints are kept (the tests keep their own).
    static let cacheFolder: URL = {
        let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        let tests = ProcessInfo.processInfo.environment["TUNNEL_SELFTEST"] != nil
        return caches.appendingPathComponent("app.tunnel.Tunnel/\(tests ? "Fingerprints (tests)" : "Fingerprints")", isDirectory: true)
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
        .sorted { $0.episode < $1.episode }
        guard episodes.count > 1, let index = episodes.firstIndex(where: { same($0.url, url) }) else { return [] }
        let lower = max(0, min(index - 2, episodes.count - 5))
        return episodes[lower..<min(episodes.count, lower + 5)].map(\.url)
    }

    /// The episode's intro and credits, or nil when there's nothing to compare
    /// it with. The first time, it reads part of each episode (the first quarter
    /// and the last fifth, each at most ten minutes); their fingerprints are kept,
    /// so the next episode of the season reads only itself. Call it on `queue`:
    /// its disk reads give way to playback's.
    static func find(for url: URL) -> Found? {
        let season = season(around: url)
        guard season.count > 1 else { return nil }
        // Kept per episode and the neighbours it was compared with: opening it again is instant.
        let resultKey = key(for: ([url] + season).map { identity(of: $0).text }.joined(separator: "\n")) + ".found"
        let keptResult = cacheFolder.appendingPathComponent(resultKey)
        if let data = try? Data(contentsOf: keptResult), let found = try? PropertyListDecoder().decode(Found.self, from: data) {
            return found
        }
        // From here on films are read, which gives way to everyone else's reading. (What's kept is a few small
        // looks: giving way with those too made Skip Intro late on a busy drive, for nothing.)
        setiopolicy_np(IOPOL_TYPE_DISK, IOPOL_SCOPE_THREAD, IOPOL_THROTTLE)
        defer { setiopolicy_np(IOPOL_TYPE_DISK, IOPOL_SCOPE_THREAD, IOPOL_DEFAULT) }
        var openings: [[UInt32]] = [], endings: [[UInt32]] = []
        var openingStarts: [Double] = [], endingStarts: [Double] = []
        var me: Int?
        for episode in season {
            guard let prints = prints(for: episode) else { continue } // no sound, or unreadable: compare the rest
            if same(episode, url) { me = openings.count }
            openings.append(prints.opening)
            endings.append(prints.ending)
            openingStarts.append(prints.openingStart)
            endingStarts.append(prints.endingStart)
        }
        guard let me, openings.count > 1 else { return nil }
        let intro = shared(openings, shortest: 15, longest: 150)[me]
        let credits = shared(endings, shortest: 15, longest: 300)[me]
        let found = Found(intro: intro.map { ($0.lowerBound + openingStarts[me])...($0.upperBound + openingStarts[me]) },
                          credits: credits.map { $0.lowerBound + endingStarts[me] })
        keep(found, at: keptResult)
        return found
    }

    // MARK: Fingerprints

    /// One episode's fingerprints: its opening and its ending, each with where it starts.
    struct EpisodePrints: Codable {
        var openingStart: Double
        var opening: [UInt32]
        var endingStart: Double
        var ending: [UInt32]
    }

    private static let secondsPerPrint = 0.05

    /// A file as its real path, size and date: a changed file is read again.
    private static func identity(of url: URL) -> (file: URL, text: String) {
        let file = url.resolvingSymlinksInPath()
        let values = try? file.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey])
        return (file, "\(file.path)|\(values?.fileSize ?? 0)|\(values?.contentModificationDate?.timeIntervalSince1970 ?? 0)")
    }

    private static func key(for text: String) -> String {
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

    static func prints(for url: URL) -> EpisodePrints? {
        let (file, identity) = identity(of: url)
        let digest = Array(SHA256.hash(data: Data(identity.utf8)))
        let kept = cacheFolder.appendingPathComponent(key(for: identity) + ".prints")
        if let data = try? Data(contentsOf: kept), let prints = try? PropertyListDecoder().decode(EpisodePrints.self, from: data) {
            return prints
        }
        guard let sampler = try? AudioSampler(path: file.path, rate: 8_000), sampler.duration > 60 else { return nil }
        let duration = sampler.duration
        // A salt per file (and per part) keeps one file's silences from matching another's.
        let salt = digest.prefix(4).reduce(UInt32(0)) { $0 << 8 | UInt32($1) }
        guard let opening = try? sampler.read(from: 0, until: min(duration * 0.25, 600)),
              let ending = try? sampler.read(from: duration - min(duration * 0.2, 600), until: duration + 1) else { return nil }
        let prints = EpisodePrints(openingStart: opening.start, opening: fingerprint(opening.samples, salt: salt & ~1),
                                   endingStart: ending.start, ending: fingerprint(ending.samples, salt: salt | 1))
        keep(prints, at: kept)
        return prints
    }

    private static func fingerprint(_ samples: [Float], salt: UInt32) -> [UInt32] {
        var prints = [UInt32](repeating: 0, count: samples.count / 400 + 1)
        let count = samples.withUnsafeBufferPointer { s in
            prints.withUnsafeMutableBufferPointer { p in tn_fingerprint(s.baseAddress, s.count, salt, p.baseAddress, p.count) }
        }
        prints.removeSubrange(count...)
        return prints
    }

    /// For each episode, the stretch (in seconds from the start of its prints)
    /// it shares with the others, as long as an intro or credits can be.
    private static func shared(_ prints: [[UInt32]], shortest: Double, longest: Double) -> [ClosedRange<Double>?] {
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

    private static func same(_ a: URL, _ b: URL) -> Bool { a.standardizedFileURL.path == b.standardizedFileURL.path }
}
