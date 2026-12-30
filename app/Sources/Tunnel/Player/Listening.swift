// Listening to an episode and its neighbours for the intro and the credits they share (IntroFinder): what's read
// when, and how that gives way to the film (D122).
//
// First, for the Skip Intro button: this episode's opening beside its nearest neighbour's, the first two and a half
// minutes of both, then five, then ten, until they share something. That's read as fast as the drive goes. Then the
// credits, and more neighbours until two agree, a third of the time at most. Then the next episode, so that its
// button is there from its first second.
//
// macOS has a gentler way to read, for work that can wait. It isn't used here: it waits for every other app too, and
// beside one that reads without a pause (a backup, a cloud service) it gets 0.2 MB a second where there'd be 36.
// Between two reads Tunnel looks instead whether its own film has enough in hand, and waits while it hasn't.
import CryptoKit
import Foundation

final class Listening: @unchecked Sendable {
    typealias Found = IntroFinder.Found

    /// How much of the openings is read before they're compared, in seconds.
    static let looks = [150.0, 300, 600]
    /// Its own: two films in two windows are listened to side by side.
    private static let queue = DispatchQueue(label: "app.tunnel.listening", attributes: .concurrent)

    private let url: URL
    /// Whether the film that's playing needs the drive for itself.
    private let filmIsShort: @Sendable () -> Bool
    private let lock = NSCondition()
    private var stopped = false
    private var busy = false
    // Only on `queue`, one step after the other:
    private var gently = false
    private var lastLook = 0.0
    private var sounds: [URL: EpisodeSound] = [:]

    init(url: URL, filmIsShort: @escaping @Sendable () -> Bool) {
        (self.url, self.filmIsShort) = (url, filmIsShort)
    }

    /// Finds them in the background, unless it's been stopped. `news` gets what's known as soon as it is: the intro
    /// once one other episode shares it, then what two agree on; `done` all of it. Then the next episode's are found.
    /// `inOpening`: the viewer is still where an intro can come.
    func start(inOpening: Bool, next: URL?, news: @escaping @Sendable (Found) -> Void, done: @escaping @Sendable (Found?) -> Void) {
        lock.withLock { busy = true }
        Self.queue.async(qos: .userInitiated, flags: .enforceQoS) { [self] in
            if inOpening, !isStopped, let intro = quickly() { news(Found(intro: intro)) }
            Self.queue.async(qos: .default, flags: .enforceQoS) { [self] in
                let found = isStopped ? nil : find(for: url, endingFirst: !inOpening, news: news)
                done(found)
                if let next, !isStopped { _ = find(for: next) }
                sounds = [:] // (their files are closed)
                lock.withLock { busy = false; lock.broadcast() }
            }
        }
    }

    /// The film was closed, or its drive is on its way out. `now`: comes back when the files are closed.
    func stop(now: Bool = false) {
        lock.withLock {
            stopped = true
            let latest = Date().addingTimeInterval(2)
            while now, busy, lock.wait(until: latest) {}
        }
    }

    private var isStopped: Bool { lock.withLock { stopped } }

    /// Between two reads: waits while the film needs the drive, and for the gentle part works a third of the time.
    private func mayGoOn() -> Bool {
        let now = ProcessInfo.processInfo.systemUptime, worked = now - lastLook
        guard worked > 0.02 else { return !isStopped }
        if gently { Thread.sleep(forTimeInterval: min(worked * 2, 0.5)) }
        let latest = now + 10
        while !isStopped, filmIsShort(), ProcessInfo.processInfo.systemUptime < latest { Thread.sleep(forTimeInterval: 0.05) }
        lastLook = ProcessInfo.processInfo.systemUptime
        return !isStopped
    }

    private func sound(of episode: URL) -> EpisodeSound {
        if let known = sounds[episode] { return known }
        let sound = EpisodeSound(episode) { [unowned self] in mayGoOn() }
        sounds[episode] = sound
        return sound
    }

    /// The others of its season, the ones whose sound is known first, then the nearest.
    private func neighbours(of url: URL, among season: [URL], part: EpisodeSound.Part) -> [URL] {
        guard let place = season.firstIndex(where: { IntroFinder.same($0, url) }) else { return [] }
        return season.indices.filter { $0 != place }.map { (known: sound(of: season[$0]).knows(part) ? 0 : 1, away: abs($0 - place), at: $0) }
            .sorted { ($0.known, $0.away, $0.at) < ($1.known, $1.away, $1.at) }.map { season[$0.at] }
    }

    // MARK: Soon

    /// The intro, from as little sound as shows it.
    private func quickly() -> ClosedRange<Double>? {
        let season = IntroFinder.season(around: url)
        guard season.count > 1 else { return nil }
        if let found = IntroFinder.read(Found.self, at: IntroFinder.keptAnswer(for: url, among: season, kind: "found")) { return found.intro }
        if let shared = IntroFinder.read(Shared.self, at: kept(.opening, of: url, among: season)) { return shared.range }
        (gently, lastLook) = (false, ProcessInfo.processInfo.systemUptime)
        let mine = sound(of: url), others = neighbours(of: url, among: season, part: .opening)
        for other in others.prefix(max(2, others.filter { sound(of: $0).knows(.opening) }.count)) {
            for look in Self.looks {
                guard let a = mine.prints(.opening, upTo: look), !isStopped else { return nil }
                guard let b = sound(of: other).prints(.opening, upTo: look), !isStopped else { break }
                // (One that runs on to where the reading stopped may be longer.)
                func isWhole(_ range: ClosedRange<Double>?, _ prints: IntroFinder.Prints, _ sound: EpisodeSound) -> Bool {
                    range.map { sound.knows(.opening) || prints.start + $0.upperBound < prints.end - 3 } ?? false
                }
                let both = IntroFinder.shared([a.values, b.values], shortest: EpisodeSound.Part.opening.shortest, longest: EpisodeSound.Part.opening.longest)
                if let found = both[0], isWhole(both[0], a, mine), isWhole(both[1], b, sound(of: other)) { return found.moved(by: a.start) }
                if mine.knows(.opening), sound(of: other).knows(.opening) { break }
            }
        }
        return nil
    }

    // MARK: The whole answer

    /// The episode's intro and credits, or nil when there's nothing to compare it with. What's read is kept as
    /// fingerprints, and the answer too: opening the episode again is instant, and the next one reads only itself.
    func find(for url: URL, endingFirst: Bool = false, news: (Found) -> Void = { _ in }) -> Found? {
        let season = IntroFinder.season(around: url)
        guard season.count > 1 else { return nil }
        if let found = IntroFinder.read(Found.self, at: IntroFinder.keptAnswer(for: url, among: season, kind: "found")) { return found }
        (gently, lastLook) = (true, ProcessInfo.processInfo.systemUptime)
        var found = Found()
        for part in endingFirst ? [EpisodeSound.Part.ending, .opening] : [.opening, .ending] {
            guard let shared = agreed(part, of: url, among: season) else { return nil }
            if part == .opening { found.intro = shared.range } else { found.credits = shared.range?.lowerBound }
            news(found)
        }
        IntroFinder.keep(found, at: IntroFinder.keptAnswer(for: url, among: season, kind: "found"))
        return found
    }

    /// What an episode shares with its neighbours, which may be nothing.
    struct Shared: Codable { var range: ClosedRange<Double>? }

    private func kept(_ part: EpisodeSound.Part, of url: URL, among season: [URL]) -> URL {
        IntroFinder.keptAnswer(for: url, among: season, kind: part.rawValue + "-found")
    }

    /// Compares one part of an episode with one neighbour after another, until two of them say the same. Nil when
    /// it was stopped, or there was nothing to compare.
    private func agreed(_ part: EpisodeSound.Part, of url: URL, among season: [URL]) -> Shared? {
        let kept = kept(part, of: url, among: season)
        if let shared = IntroFinder.read(Shared.self, at: kept) { return shared }
        guard let mine = sound(of: url).prints(part), !isStopped else { return nil }
        var ranges: [ClosedRange<Double>] = [], compared = 0
        for other in neighbours(of: url, among: season, part: part) {
            guard let theirs = sound(of: other).prints(part) else { if isStopped { return nil }; continue } // (no sound, or unreadable)
            compared += 1
            if let range = IntroFinder.shared([mine.values, theirs.values], shortest: part.shortest, longest: part.longest)[0] { ranges.append(range) }
            if Self.agree(ranges) { break }
        }
        guard compared > 0 else { return nil }
        let shared = Shared(range: Self.best(of: ranges)?.moved(by: mine.start))
        IntroFinder.keep(shared, at: kept)
        return shared
    }

    /// Two of them are the same stretch, to a second and a half.
    static func agree(_ ranges: [ClosedRange<Double>]) -> Bool {
        ranges.indices.contains { i in
            ranges[..<i].contains { abs($0.lowerBound - ranges[i].lowerBound) < 1.5 && abs($0.upperBound - ranges[i].upperBound) < 1.5 }
        }
    }

    /// The stretch most of them overlap with, from the middle one of their starts to the middle one of their ends.
    static func best(of ranges: [ClosedRange<Double>]) -> ClosedRange<Double>? {
        func overlap(_ x: ClosedRange<Double>, _ y: ClosedRange<Double>) -> Bool {
            min(x.upperBound, y.upperBound) - max(x.lowerBound, y.lowerBound) > 0.5 * min(x.length, y.length)
        }
        func votes(_ x: ClosedRange<Double>) -> Int { ranges.filter { overlap(x, $0) }.count }
        guard let best = ranges.max(by: { votes($0) < votes($1) }) else { return nil }
        let same = ranges.filter { overlap(best, $0) }
        func middle(_ values: [Double]) -> Double { values.sorted()[values.count / 2] }
        let start = middle(same.map(\.lowerBound))
        return start...max(start, middle(same.map(\.upperBound)))
    }
}

/// One episode's sound, as far as it's been read: fingerprints of its opening (the first quarter) and its ending (the
/// last fifth), each at most ten minutes. They're kept once they're whole.
private final class EpisodeSound {
    enum Part: String {
        case opening, ending
        var shortest: Double { 15 }
        var longest: Double { self == .opening ? 150 : 300 }
    }

    private let file: URL
    private let identity: String
    /// Keeps one file's silences from matching another's.
    private let salt: UInt32
    private let mayGoOn: () -> Bool
    private var whole: [Part: IntroFinder.Prints] = [:]
    private var sampler: AudioSampler?
    private var unreadable = false
    // The opening, while it's being read.
    private var samples: [Float] = []
    private var begun = false

    init(_ url: URL, mayGoOn: @escaping () -> Bool) {
        let (file, identity) = IntroFinder.identity(of: url)
        (self.file, self.identity, self.mayGoOn) = (file, identity, mayGoOn)
        salt = Array(SHA256.hash(data: Data(identity.utf8))).prefix(4).reduce(UInt32(0)) { $0 << 8 | UInt32($1) }
        if let old = IntroFinder.read(IntroFinder.EpisodePrints.self, at: kept("prints")) {
            whole = [.opening: .init(start: old.openingStart, values: old.opening), .ending: .init(start: old.endingStart, values: old.ending)]
        }
        for part in [Part.opening, .ending] where whole[part] == nil { whole[part] = IntroFinder.read(IntroFinder.Prints.self, at: kept(part.rawValue)) }
    }

    private func kept(_ kind: String) -> URL { IntroFinder.cacheFolder.appendingPathComponent(IntroFinder.key(for: identity) + "." + kind) }

    func knows(_ part: Part) -> Bool { whole[part] != nil }

    /// A part's fingerprints: all of them, or the opening's first `seconds`. Nil when it can't be read, or was stopped.
    func prints(_ part: Part, upTo seconds: Double = .infinity) -> IntroFinder.Prints? {
        if let known = whole[part] { return known }
        guard let sampler = open() else { return nil }
        let duration = sampler.duration
        do {
            if part == .ending {
                begun = false // (the opening would have to begin again)
                let length = min(duration * 0.2, 600), read = try sampler.read(from: duration - length, until: duration + 1)
                return keep(read.samples, of: length, salt: salt | 1, from: read.start, as: part)
            }
            if !begun {
                samples = []
                sampler.begin(from: 0, until: min(duration * 0.25, 600))
                begun = true
            }
            while Double(samples.count) < seconds * 8_000 {
                if try !sampler.more(&samples) {
                    return keep(samples, of: min(duration * 0.25, 600), salt: salt & ~1, from: sampler.startedAt ?? 0, as: part)
                }
            }
            return .init(start: sampler.startedAt ?? 0, values: IntroFinder.fingerprint(samples, salt: salt & ~1))
        } catch {
            unreadable = true
            return nil
        }
    }

    private func open() -> AudioSampler? {
        if let sampler { return sampler }
        guard !unreadable, mayGoOn(), let new = try? AudioSampler(path: file.path, rate: 8_000), new.duration > 60 else { unreadable = true; return nil }
        new.mayGoOn = mayGoOn
        sampler = new
        return new
    }

    /// Keeps a part that's been read to its end: not one that was stopped, or whose drive went away halfway.
    private func keep(_ read: [Float], of length: Double, salt: UInt32, from start: Double, as part: Part) -> IntroFinder.Prints? {
        guard mayGoOn() else { return nil }
        guard Double(read.count) > length * 8_000 * 0.8 else { unreadable = true; return nil }
        let prints = IntroFinder.Prints(start: start, values: IntroFinder.fingerprint(read, salt: salt))
        whole[part] = prints
        samples = []
        IntroFinder.keep(prints, at: kept(part.rawValue))
        return prints
    }
}

private extension ClosedRange<Double> {
    var length: Double { upperBound - lowerBound }
    func moved(by seconds: Double) -> ClosedRange<Double> { (lowerBound + seconds)...(upperBound + seconds) }
}
