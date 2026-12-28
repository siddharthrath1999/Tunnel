// The library's silent previews (D85): which films have one, making them one at a time while nothing else needs
// the Mac, and keeping them within bounds. PreviewMaker makes one; PreviewView plays it.
import AppKit
import IOKit.ps
import Observation

/// The one preview being made. Its film's file can be let go of from any thread.
final class PreviewWork: @unchecked Sendable {
    private let lock = NSLock()
    private var current: (maker: PreviewMaker, path: String)?
    private let queue = DispatchQueue(label: "app.tunnel.previews", qos: .utility)

    /// `gently`: whatever else reads the drive goes first.
    func start(_ path: String, duration: Double, at output: URL, gently: Bool, done: @escaping @Sendable (Preview?) -> Void) {
        let maker = PreviewMaker(path: path, duration: duration)
        lock.withLock { current = (maker, path) }
        queue.async { [self] in
            if gently { setiopolicy_np(IOPOL_TYPE_DISK, IOPOL_SCOPE_THREAD, IOPOL_THROTTLE) }
            defer { if gently { setiopolicy_np(IOPOL_TYPE_DISK, IOPOL_SCOPE_THREAD, IOPOL_DEFAULT) } }
            try? FileManager.default.createDirectory(at: output.deletingLastPathComponent(), withIntermediateDirectories: true)
            let preview = maker.make(at: output)
            if !maker.report.isEmpty { Trace.note("preview: \(URL(fileURLWithPath: path).lastPathComponent): \(maker.report)") }
            lock.withLock { if current?.maker === maker { current = nil } }
            done(preview)
        }
    }

    func stop() { lock.withLock { current?.maker }?.stop() }

    /// A drive is on its way out: its film's file is closed when this returns. (A network drive that has gone
    /// quiet could keep the eject waiting, so that one is only told.)
    func letGo(of volume: URL) {
        guard let current = lock.withLock({ current }), current.path.hasPrefix(volume.path == "/" ? "/" : volume.path + "/") else { return }
        current.maker.stop(andWait: NetworkDrive.holding(volume.path) == nil)
    }
}

@MainActor @Observable
final class Previews {
    /// One film's preview, and what it was made from.
    struct Kept: Codable, Equatable {
        var preview: Preview
        /// The film's file when it was made: another in its place gets its own.
        var name: String, size: Int64
        var bytes: Int
        var used: Date
    }

    /// Something to play: the small film, and how much of it.
    struct Clip: Equatable {
        let id: Int64
        let url: URL
        let length: Double
    }

    /// By the film's number in the library.
    private(set) var kept: [Int64: Kept] = [:]
    /// The Mac is saving its battery or too warm: nothing plays by itself, and nothing is made.
    private(set) var isResting = Previews.macNeedsRest
    /// A film is open: it has the Mac to itself.
    var filmOpen = false {
        didSet {
            guard filmOpen != oldValue else { return }
            if filmOpen { work.stop() } else { goOn(after: 5) }
        }
    }

    @ObservationIgnored let work = PreviewWork()
    /// The titles that would get one while there's nothing else to do, the first ones first.
    @ObservationIgnored var candidates: () -> [LibraryEntry] = { [] }
    @ObservationIgnored private var wanted: LibraryEntry?
    @ObservationIgnored private var wantedNext: LibraryEntry?
    @ObservationIgnored private(set) var making: Int64?
    /// Nobody asked for the one being made.
    @ObservationIgnored private var makingAhead = false
    /// Counts them, so that one stopped to be forgotten isn't taken for the next of the same film.
    @ObservationIgnored private var run = 0
    /// Films that gave none (this time the app runs), and those stopped midway a few times.
    @ObservationIgnored private var failures: [Int64: Int] = [:]
    @ObservationIgnored private var loaded = false
    @ObservationIgnored private var next: DispatchWorkItem?
    @ObservationIgnored private var observers: [NSObjectProtocol] = []
    @ObservationIgnored private var wasOn = Preferences.shared.previews

    /// All of them together take this much at most; what's made ahead of being asked for stops a little sooner.
    nonisolated static let most = 1_000_000_000, mostAhead = 800_000_000
    /// None is made when the Mac's disk has less room than this.
    nonisolated static let roomLeft: Int64 = 5_000_000_000

    nonisolated static let folder = CardPictures.folder.deletingLastPathComponent()
        .appendingPathComponent(CardPictures.folder.lastPathComponent.replacingOccurrences(of: "Pictures", with: "Previews"), isDirectory: true)
    nonisolated static func file(_ id: Int64) -> URL { folder.appendingPathComponent("\(id).mp4") }
    nonisolated private static var list: URL { folder.appendingPathComponent("previews.json") }

    init() {
        for name in [Notification.Name.NSProcessInfoPowerStateDidChange, ProcessInfo.thermalStateDidChangeNotification] {
            observers.append(NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.restOrNot() }
            })
        }
        observers.append(NotificationCenter.default.addObserver(forName: Preferences.changed, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.settingsChanged() }
        })
        DispatchQueue.global(qos: .utility).async { [weak self] in
            let known = (try? Data(contentsOf: Self.list)).flatMap { try? JSONDecoder().decode([Int64: Kept].self, from: $0) } ?? [:]
            let there = known.filter { $0.value.preview.version == Preview.version && ($0.value.preview.scenes.isEmpty || FileManager.default.fileExists(atPath: Self.file($0.key).path)) }
            // Whatever the list doesn't know, such as one cut short when Tunnel quit, goes.
            let names = Set(there.keys.map { "\($0).mp4" })
            for file in (try? FileManager.default.contentsOfDirectory(atPath: Self.folder.path)) ?? [] where file.hasSuffix(".mp4") && !names.contains(file) {
                try? FileManager.default.removeItem(at: Self.folder.appendingPathComponent(file))
            }
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard let self else { return }
                    self.kept = there
                    self.loaded = true
                    if self.wanted != nil { self.goOn(after: 0) } else { self.goOn(after: 8) }
                }
            }
        }
    }

    // MARK: Playing

    /// Whether one may play now, as far as the Mac and Settings go.
    var mayPlay: Bool { Preferences.shared.previews && !isResting && !filmOpen }

    /// The preview of a film or episode, if it has one and may show it. `seenUpTo`: how far the viewer is, in
    /// seconds; nil when they haven't started it, or have seen it all.
    func clip(for entry: LibraryEntry, seenUpTo place: Double?) -> Clip? {
        guard allowed(entry), let found = current(entry), let length = found.preview.length(seenUpTo: place) else { return nil }
        return Clip(id: entry.id, url: Self.file(entry.id), length: length)
    }

    func played(_ clip: Clip) {
        kept[clip.id]?.used = Date()
        save()
    }

    /// It wouldn't play: it's made again, once.
    func isBroken(_ clip: Clip) {
        failures[clip.id, default: 0] += 1
        forget([clip.id], andFailures: false)
    }

    /// Films for adults keep a still picture, unless the viewer wants them moving too.
    private func allowed(_ entry: LibraryEntry) -> Bool { entry.forAdults != true || Preferences.shared.adultPreviews }

    private func current(_ entry: LibraryEntry) -> Kept? {
        kept[entry.id].flatMap { $0.name == entry.url.lastPathComponent && $0.size == entry.size ? $0 : nil }
    }

    // MARK: Making

    /// The page or banner on screen would like this one's preview: it's next. A film on a network drive is read
    /// only when its own page is opened, not for Home's banner or an opened poster.
    /// One the pointer only rests on (`byPointer`) waits for the page's own.
    func want(_ entry: LibraryEntry, onHome: Bool = false, byPointer: Bool = false) {
        guard Preferences.shared.previews, canMake(entry), !onHome || NetworkDrive.holding(entry.url.path) == nil else { return }
        if byPointer, wanted != nil || (making != nil && !makingAhead) {
            wantedNext = entry
            return
        }
        wanted = entry
        if making != nil, making != entry.id { work.stop() } // (it's the one the viewer is looking at that counts)
        goOn(after: 0)
    }

    private func canMake(_ entry: LibraryEntry) -> Bool {
        entry.connected && !entry.missing && !entry.isAway && allowed(entry) && current(entry) == nil && failures[entry.id, default: 0] < 2 && (entry.duration ?? 0) > 0
    }

    /// Looks for something to make, a little later. Each film is followed by a pause, so the Mac is never kept busy.
    func goOn(after seconds: Double) {
        next?.cancel()
        let work = DispatchWorkItem { [weak self] in MainActor.assumeIsolated { self?.makeNext() } }
        next = work
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: work)
    }

    private func makeNext() {
        guard loaded, making == nil, mayPlay else { return }
        if let entry = wanted ?? wantedNext {
            if wanted == nil { wantedNext = nil } else { wanted = nil }
            if canMake(entry) { return make(entry, ahead: false) }
        }
        // Ahead of being asked for: only from drives of the Mac's own, and only on mains power.
        guard Self.onMainsPower, kept.values.reduce(0, { $0 + $1.bytes }) < Self.mostAhead else { return }
        guard let entry = candidates().first(where: { canMake($0) && NetworkDrive.holding($0.url.path) == nil }) else { return }
        make(entry, ahead: true)
    }

    private func make(_ entry: LibraryEntry, ahead: Bool) {
        making = entry.id
        makingAhead = ahead
        let id = entry.id, output = Self.file(id), name = entry.url.lastPathComponent, size = entry.size
        guard Self.hasRoom, !CloudFile.isAway(entry.url.path) else { making = nil; return }
        run += 1
        let run = run
        work.start(entry.url.path, duration: entry.duration ?? 0, at: output, gently: ahead) { preview in
            let bytes = (try? FileManager.default.attributesOfItem(atPath: output.path)[.size] as? Int) ?? 0
            DispatchQueue.main.async { [weak self] in
                MainActor.assumeIsolated {
                    guard let self else { return }
                    let forgotten = self.making != id || self.run != run // it left the library meanwhile, or previews were switched off
                    if !forgotten { self.making = nil }
                    if let preview, !forgotten {
                        self.kept[id] = Kept(preview: preview, name: name, size: size, bytes: preview.scenes.isEmpty ? 0 : bytes, used: Date())
                        self.keepWithinBounds()
                        self.save()
                    } else {
                        if self.making != id { try? FileManager.default.removeItem(at: output) }
                        if !self.filmOpen, self.wanted == nil, !forgotten { self.failures[id, default: 0] += 1 }
                    }
                    self.goOn(after: self.wanted == nil && self.wantedNext == nil ? 4 : 0)
                }
            }
        }
    }

    // MARK: Keeping

    /// The ones not played for longest make room.
    private func keepWithinBounds() {
        var total = kept.values.reduce(0) { $0 + $1.bytes }
        for (id, old) in kept.sorted(by: { $0.value.used < $1.value.used }) where total > Self.most && old.bytes > 0 {
            total -= old.bytes
            kept[id] = nil
            try? FileManager.default.removeItem(at: Self.file(id))
        }
    }

    /// Films that left the library: a new one may get the same number.
    func forget(_ ids: [Int64], andFailures: Bool = true) {
        guard !ids.isEmpty else { return }
        for id in ids {
            kept[id] = nil
            if andFailures { failures[id] = nil }
            if making == id { making = nil; work.stop() }
            if wanted?.id == id { wanted = nil }
            if wantedNext?.id == id { wantedNext = nil }
            try? FileManager.default.removeItem(at: Self.file(id))
        }
        save()
    }

    private func save() {
        guard loaded else { return }
        let kept = kept
        DispatchQueue.global(qos: .utility).async { Self.write(kept) }
    }

    nonisolated private static let writing = NSLock()
    nonisolated private static func write(_ kept: [Int64: Kept]) {
        writing.withLock {
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try? JSONEncoder().encode(kept).write(to: list, options: .atomic)
        }
    }

    private func settingsChanged() {
        let on = Preferences.shared.previews
        if wasOn, !on { forget(Array(kept.keys) + [making].compactMap { $0 }) } // switched off: nothing is kept either
        if on, !Preferences.shared.adultPreviews { // (nor for the ones that stay still)
            forget(candidates().filter { $0.forAdults == true && (kept[$0.id] != nil || making == $0.id) }.map(\.id))
        }
        wasOn = on
        if on { goOn(after: 2) }
    }

    // MARK: The Mac

    private func restOrNot() {
        isResting = Self.macNeedsRest
        if isResting { work.stop() } else { goOn(after: 10) }
    }

    private static var macNeedsRest: Bool {
        let info = ProcessInfo.processInfo
        return info.isLowPowerModeEnabled || info.thermalState == .serious || info.thermalState == .critical
    }

    private static var onMainsPower: Bool {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(), let source = IOPSGetProvidingPowerSourceType(info)?.takeUnretainedValue() else { return true }
        return source as String != kIOPSBatteryPowerValue
    }

    private static var hasRoom: Bool {
        let caches = folder.deletingLastPathComponent().deletingLastPathComponent()
        return (try? caches.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]))?.volumeAvailableCapacityForImportantUsage ?? .max > roomLeft
    }
}

extension LibraryModel {
    /// Whose preview stands for a title: a film's own; a show's episode under way, else the last one watched, else
    /// its first (never one the viewer has yet to reach).
    func previewed(_ entry: LibraryEntry) -> LibraryEntry {
        guard entry.episode != nil, let show = show(named: entry.title) else { return entry }
        if let next = nextUp(in: show), progress(next) != nil { return next }
        return show.episodes.last { isWatched($0) && $0.episode?.season != 0 } ?? show.episodes.first { $0.episode?.season != 0 } ?? show.episodes[0]
    }

    /// A title's preview, if it may play: no further than the viewer has watched, once they've started.
    func previewClip(_ entry: LibraryEntry) -> Previews.Clip? {
        previews.clip(for: entry, seenUpTo: isWatched(entry) ? nil : progress(entry).map { $0 * (entry.duration ?? 0) })
    }

    /// Everything that would have a preview, what Home shows first.
    func previewCandidates() -> [LibraryEntry] {
        var seen = Set<Int64>()
        return (continueWatching + recentlyAdded + films.sorted { $0.added > $1.added } + shows.map { $0.episodes[0] })
            .map(previewed).filter { seen.insert($0.id).inserted }
    }
}
