// What Tunnel remembers between films, in the app's preferences: where each
// film stopped, the volume and the viewer's subtitle habit.
// Tests get a store of their own, so they never touch the viewer's.
import Foundation

@MainActor
enum ViewerMemory {
    static let defaults: UserDefaults = {
        if ProcessInfo.processInfo.environment["TUNNEL_SELFTEST"] != nil,
           let tests = UserDefaults(suiteName: "app.tunnel.Tunnel.tests") {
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

    // MARK: Where each film stopped

    /// A film is known by its name and size, so a renamed or moved drive keeps its place.
    static func key(for url: URL) -> String {
        let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
        return key(name: url.lastPathComponent, size: Int64(size))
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

    /// Keeps `time` as the film's place, or forgets it once the film is finished.
    static func remember(_ time: Double, duration: Double, for url: URL) {
        var all = positions
        all[key(for: url)] = isWorthResuming(time, duration: duration)
            ? ["time": time, "duration": duration, "saved": Date().timeIntervalSince1970] : nil
        if all.count > 500 { // forget the oldest
            for (old, _) in all.sorted(by: { ($0.value["saved"] ?? 0) < ($1.value["saved"] ?? 0) }).prefix(all.count - 500) {
                all[old] = nil
            }
        }
        positions = all
    }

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

    /// Clears the test store, so every self-test starts from nothing.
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

    static func resetForTests() {
        guard defaults !== UserDefaults.standard else { return }
        for key in ["volume", "positions", "subtitleTimings"] + Preferences.keys { defaults.removeObject(forKey: key) }
        cachedPositions = nil
        Preferences.shared.load()
    }
}
