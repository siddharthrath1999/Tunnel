// What Tunnel remembers between films, in the app's preferences: where each
// film stopped, what the viewer has watched, the volume and their subtitle habit.
// Tests get a store of their own, so they never touch the viewer's.
import Foundation

@MainActor
enum ViewerMemory {
    /// Lets several test copies run at once, each with settings, a library and pictures of its own.
    nonisolated static let testSpace = ProcessInfo.processInfo.environment["TUNNEL_TEST_SPACE"].map { "-" + $0 } ?? ""

    static let defaults: UserDefaults = {
        if ProcessInfo.processInfo.environment["TUNNEL_SELFTEST"] != nil,
           let tests = UserDefaults(suiteName: "app.tunnel.Tunnel.tests" + testSpace) {
            return tests
        }
        return .standard
    }()

    static var volume: Float {
        get { defaults.object(forKey: "volume") as? Float ?? 1 }
        set { defaults.set(newValue, forKey: "volume") }
    }

    /// "off", a language code such as "en", or nil until the viewer has chosen (also in Settings).
    static var subtitleLanguage: String? {
        get { Preferences.shared.subtitleLanguage }
        set { Preferences.shared.subtitleLanguage = newValue }
    }

    /// Whether the viewer picked subtitles for the deaf and hard of hearing (also in Settings).
    static var subtitleSDH: Bool {
        get { Preferences.shared.subtitleSDH }
        set { Preferences.shared.subtitleSDH = newValue }
    }
    /// Posters and details from TMDB (decision D30): off until the viewer switches it on.
    static var tmdbOn: Bool {
        get { defaults.bool(forKey: "tmdbOn") }
        set { defaults.set(newValue, forKey: "tmdbOn") }
    }

    /// Whether Tunnel has been opened before, and whether it has asked to keep itself up to date (Updates).
    static var openedBefore: Bool {
        get { defaults.bool(forKey: "openedBefore") }
        set { defaults.set(newValue, forKey: "openedBefore") }
    }
    static var askedAboutUpdates: Bool {
        get { defaults.bool(forKey: "askedAboutUpdates") }
        set { defaults.set(newValue, forKey: "askedAboutUpdates") }
    }

    /// The version whose news the viewer has seen, "1.4" (WhatsNew).
    static var newsSeen: String? {
        get { defaults.string(forKey: "newsSeen") }
        set { defaults.set(newValue, forKey: "newsSeen") }
    }
    /// Whether this Mac had Tunnel before it opened just now: 1.4 notes it, and older versions leave these behind.
    static var usedBefore: Bool {
        openedBefore || ["SUHasLaunchedBefore", "SUEnableAutomaticChecks", "positions", "watched", "volume", "tmdbOn"].contains { defaults.object(forKey: $0) != nil }
    }

    // MARK: Where each film stopped

    /// A film is known by its name and size, so a renamed or moved drive keeps its place.
    static func key(for url: URL) -> String {
        let size = FilmSizes.of(url.filmPath) ?? (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
        return key(name: url.filmName, size: Int64(size))
    }

    /// The same key from what the library already knows, without asking the drive.
    static func key(name: String, size: Int64) -> String { "\(name)|\(size)" }

    /// "Remove from Continue Watching".
    static func forgetPlace(name: String, size: Int64) {
        var all = positions
        all[key(name: name, size: size)] = nil
        positions = all
    }

    /// Where to carry on, if the film was left part-way through.
    static func resumePoint(for url: URL, duration: Double) -> Double? {
        guard let time = positions[key(for: url)]?["time"], isWorthResuming(time, duration: duration) else { return nil }
        return time
    }

    /// Not in the first half minute, and not once the credits are close.
    static func isWorthResuming(_ time: Double, duration: Double) -> Bool {
        time >= 30 && time < duration - max(120, duration * 0.05)
    }

    /// Watched: at the credits or later, and most of the way through (a short clip needs nine
    /// tenths of it). Between the end of resuming and this, nothing is kept: no place, no tick.
    static func isFinished(_ time: Double, duration: Double) -> Bool {
        duration > 0 && time >= max(duration - max(120, duration * 0.05), duration * 0.9)
    }

    /// Keeps `time` as the film's place, or forgets it once the film is finished (and ticks it).
    static func remember(_ time: Double, duration: Double, for url: URL) {
        let film = key(for: url)
        if isFinished(time, duration: duration) {
            var ticks = watched
            ticks[film] = Date().timeIntervalSince1970
            storeWatched(ticks)
        }
        var all = positions
        all[film] = isWorthResuming(time, duration: duration)
            ? ["time": time, "duration": duration, "saved": Date().timeIntervalSince1970] : nil
        if all.count > 500 { // forget the oldest
            for (old, _) in all.sorted(by: { ($0.value["saved"] ?? 0) < ($1.value["saved"] ?? 0) }).prefix(all.count - 500) {
                all[old] = nil
            }
        }
        positions = all
    }

    /// Ticks a film as watched wherever it was left, with nothing to resume: the viewer is done
    /// with it (Skip Credits, or closed during them).
    static func finish(_ url: URL) { remember(1, duration: 1, for: url) }

    /// Where `url` was left and how long it is, for "Continue watching" (without opening it).
    static func place(for url: URL) -> (time: Double, duration: Double)? {
        guard let entry = positions[key(for: url)], let time = entry["time"], let duration = entry["duration"],
              isWorthResuming(time, duration: duration) else { return nil }
        return (time, duration)
    }

    /// Every film left part-way, by key, with when it was last watched: the library reads them
    /// all at once instead of asking each drive about each file.
    static func places() -> [String: (time: Double, duration: Double, saved: Double)] {
        positions.compactMapValues { entry in
            guard let time = entry["time"], let duration = entry["duration"], isWorthResuming(time, duration: duration) else { return nil }
            return (time, duration, entry["saved"] ?? 0)
        }
    }

    /// Posted when a place is kept or forgotten (the library's Continue Watching follows).
    static let placesChanged = Notification.Name("app.tunnel.placesChanged")

    /// Read from the preferences once, then kept here: the library asks often.
    private static var cachedPositions: [String: [String: Double]]?

    private static var positions: [String: [String: Double]] {
        get {
            if let cachedPositions { return cachedPositions }
            let stored = defaults.dictionary(forKey: "positions") as? [String: [String: Double]] ?? [:]
            cachedPositions = stored
            return stored
        }
        set {
            cachedPositions = newValue
            defaults.set(newValue, forKey: "positions")
            NotificationCenter.default.post(name: placesChanged, object: nil)
        }
    }

    /// "Clear Continue Watching" in Settings: every place forgotten.
    static func forgetAllPlaces() { positions = [:] }

    // MARK: What the viewer has watched

    /// Films and episodes watched to the credits, or marked watched, by key, with when: the
    /// library's ticks, and how it knows which episode comes next.
    static var watched: [String: Double] {
        if let cachedWatched { return cachedWatched }
        let stored = defaults.dictionary(forKey: "watched") as? [String: Double] ?? [:]
        cachedWatched = stored
        return stored
    }

    static var cachedWatched: [String: Double]?
    static var cachedTracks: [String: KeptTracks]? // (TrackMemory.swift)

    private static func storeWatched(_ ticks: [String: Double]) {
        var ticks = ticks
        if ticks.count > 20_000 { // forget the oldest
            for (old, _) in ticks.sorted(by: { $0.value < $1.value }).prefix(ticks.count - 20_000) { ticks[old] = nil }
        }
        cachedWatched = ticks
        defaults.set(ticks, forKey: "watched")
    }

    /// "Mark as Watched" and "Mark as Unwatched", for one film or a whole show: either way, any
    /// place in them is forgotten (watched needs none; unwatched starts afresh).
    static func setWatched(_ isWatched: Bool, keys: [String]) {
        var ticks = watched, all = positions
        let now = Date().timeIntervalSince1970
        for key in keys {
            ticks[key] = isWatched ? now : nil
            all[key] = nil
        }
        storeWatched(ticks)
        positions = all // tells the library
    }

    /// When the viewer last set a show's next episode aside ("Remove from Continue Watching"):
    /// it comes back once they finish another episode.
    static var upNextSetAside: [String: Double] {
        defaults.dictionary(forKey: "upNextSetAside") as? [String: Double] ?? [:]
    }

    static func setUpNextAside(shows: [String]) {
        var all = upNextSetAside
        let now = Date().timeIntervalSince1970
        for show in shows { all[show] = now }
        defaults.set(all, forKey: "upNextSetAside")
        NotificationCenter.default.post(name: placesChanged, object: nil)
    }

    /// How a subtitle file was lined up with the speech: true time = its time × scale + offset.
    static func subtitleTiming(for file: URL) -> (scale: Double, offset: Double)? {
        guard let pair = (defaults.dictionary(forKey: "subtitleTimings") as? [String: [Double]])?[key(for: file)], pair.count == 2 else { return nil }
        return (pair[0], pair[1])
    }

    static func rememberSubtitleTiming(_ timing: (scale: Double, offset: Double), for file: URL) {
        var all = defaults.dictionary(forKey: "subtitleTimings") as? [String: [Double]] ?? [:]
        all[key(for: file)] = [timing.scale, timing.offset]
        defaults.set(all, forKey: "subtitleTimings")
    }

    /// Clears the test store, so every self-test starts from nothing.
    static func resetForTests() {
        guard defaults !== UserDefaults.standard else { return }
        for key in ["volume", "positions", "watched", "upNextSetAside", "subtitleTimings", "speakerMoves", "tracks", "myList", "versions", "versionKinds", "openedBefore", "askedAboutUpdates"] + Preferences.keys { defaults.removeObject(forKey: key) }
        cachedPositions = nil
        cachedWatched = nil
        cachedTracks = nil
        cachedList = nil
        Preferences.shared.load()
    }
}
