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

    /// "off", a language code such as "en", or nil until the viewer has chosen.
    static var subtitleLanguage: String? {
        get { defaults.string(forKey: "subtitleLanguage") }
        set { defaults.set(newValue, forKey: "subtitleLanguage") }
    }

    /// Whether the viewer picked subtitles for the deaf and hard of hearing.
    static var subtitleSDH: Bool {
        get { defaults.bool(forKey: "subtitleSDH") }
        set { defaults.set(newValue, forKey: "subtitleSDH") }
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
        return "\(url.lastPathComponent)|\(size)"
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

    private static var positions: [String: [String: Double]] {
        get { defaults.dictionary(forKey: "positions") as? [String: [String: Double]] ?? [:] }
        set { defaults.set(newValue, forKey: "positions") }
    }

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
        for key in ["volume", "subtitleLanguage", "subtitleSDH", "positions", "subtitleTimings"] { defaults.removeObject(forKey: key) }
    }
}
