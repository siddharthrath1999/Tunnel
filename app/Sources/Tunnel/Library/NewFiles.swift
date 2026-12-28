// New films noticed by themselves. macOS says which of the library's folders changed; Tunnel
// looks at just those, compares what's there with what the library knows, and has the library
// read only the folders that differ. A film still being copied waits until it's whole. When
// Tunnel opens, everything is compared once, for what changed while it was closed. macOS says
// nothing of what others put on a network drive, so there everything is compared when Tunnel
// comes to the front, and every ten minutes, but never while a film plays from one (D69). A cloud
// folder gets both: its service may tell macOS late, or not at all (D88).
import AppKit
import CoreServices

/// macOS's word that something changed in one of these folders or inside them.
/// Made, called back and let go on the main thread.
@MainActor
final class FolderWatcher {
    private nonisolated(unsafe) var stream: FSEventStreamRef?
    private let changed: ([String]) -> Void

    init(paths: [String], changed: @escaping ([String]) -> Void) {
        self.changed = changed
        var context = FSEventStreamContext(version: 0, info: Unmanaged.passUnretained(self).toOpaque(), retain: nil, release: nil, copyDescription: nil)
        stream = FSEventStreamCreate(nil, { _, info, _, paths, _, _ in
            guard let info, let paths = Unmanaged<CFArray>.fromOpaque(paths).takeUnretainedValue() as? [String] else { return }
            MainActor.assumeIsolated { Unmanaged<FolderWatcher>.fromOpaque(info).takeUnretainedValue().changed(paths) }
        }, &context, paths as CFArray, FSEventStreamEventId(kFSEventStreamEventIdSinceNow), 1, FSEventStreamCreateFlags(kFSEventStreamCreateFlagUseCFTypes))
        guard let stream else { return }
        FSEventStreamSetDispatchQueue(stream, .main)
        FSEventStreamStart(stream)
    }

    deinit {
        guard let stream else { return }
        FSEventStreamStop(stream)
        FSEventStreamInvalidate(stream)
        FSEventStreamRelease(stream)
    }
}

/// A folder of the library's as the library last saw it.
struct KnownFolder: Sendable {
    struct File: Sendable { let size: Int64, missing: Bool }
    let id: Int64
    /// Where its drive is mounted, and where the folder is inside it ("" for the whole drive).
    let drive: String
    let path: String
    /// The library's films in it, by their place inside the drive.
    let files: [String: File]

    var root: String { place(path) }
    func place(_ inside: String) -> String { inside.isEmpty ? drive : (drive as NSString).appendingPathComponent(inside) }
    func inside(_ place: String) -> String {
        String(place.dropFirst(drive == "/" ? 1 : drive.count)).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
    }
}

/// What a look at a folder found: which of its folders to read again, and which films aren't whole yet.
struct FolderLook: Sendable {
    /// A film file as it is right now.
    struct Seen: Equatable, Sendable { let size: Int64, modified: Date, busy: Bool }
    var read: Set<String> = []
    /// Still being copied, by their place inside the drive.
    var waiting: [String: Seen] = [:]

    /// Compares `folder` with what's really there: at `places` (full paths) and inside them, or
    /// everywhere. Only names, sizes and dates are read, so it's quick.
    static func at(_ places: [String]?, in folder: KnownFolder, before: [String: Seen], now: Date = Date()) -> FolderLook {
        var look = FolderLook()
        let root = folder.root
        guard FileManager.default.fileExists(atPath: root) else { return look } // not there: nothing to conclude
        func holds(_ outer: String, _ inner: String) -> Bool { inner == outer || inner.hasPrefix(outer == "/" ? "/" : outer + "/") }
        let named = (places ?? [root]).compactMap { holds(root, $0) ? $0 : holds($0, root) ? root : nil }
        let tops = Set(named).filter { top in !named.contains { $0 != top && holds($0, top) } }
        var there = Set<String>()
        for top in tops where FileManager.default.fileExists(atPath: top) {
            guard let files = films(in: URL(fileURLWithPath: top)) else { return FolderLook() } // a drive pulled out midway, say
            for (path, seen) in files {
                let inside = folder.inside(path), home = (inside as NSString).deletingLastPathComponent
                there.insert(inside)
                if let known = folder.files[inside], known.size == seen.size, !known.missing {
                    // Known, but its folder changed: perhaps its NFO file or poster (a show's is a folder up).
                    if places != nil, named.contains(folder.place(home))
                        || named.contains(LocalDetails.showFolder(of: URL(fileURLWithPath: folder.place(home))).path) { look.read.insert(home) }
                } else if !seen.busy, before[inside] == seen || seen.modified < now.addingTimeInterval(-10) {
                    look.read.insert(home)
                } else {
                    look.waiting[inside] = seen
                }
            }
        }
        for (inside, known) in folder.files where !known.missing && !there.contains(inside) && tops.contains(where: { holds($0, folder.place(inside)) }) {
            look.read.insert((inside as NSString).deletingLastPathComponent) // gone, or moved
        }
        return look
    }

    /// The film files in a folder and inside it, by path; nil when some of it couldn't be read.
    private static func films(in folder: URL) -> [String: Seen]? {
        let keys: [URLResourceKey] = [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey, .contentModificationDateKey, .creationDateKey]
        var films: [String: Seen] = [:], whole = true
        let walker = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: keys,
                                                    options: [.skipsHiddenFiles, .skipsPackageDescendants]) { url, _ in
            if FileManager.default.fileExists(atPath: url.path) { whole = false } // (gone since: simply not there)
            return true
        }
        while let url = walker?.nextObject() as? URL {
            guard Library.mediaExtensions.contains(url.pathExtension.lowercased()), Library.isFile(url),
                  let values = try? url.resourceValues(forKeys: Set(keys)) else { continue }
            // Finder marks a file it's still copying with this date in 1984 (kMagicBusyCreationDate).
            let busy = values.creationDate == Date(timeIntervalSince1970: Double(0x4F3A_FDB0) - 2_082_844_800)
            // (Standardized as the library writes it: "/var", not "/private/var".)
            films[url.standardizedFileURL.path] = Seen(size: Int64(values.fileSize ?? 0), modified: values.contentModificationDate ?? .distantPast, busy: busy)
        }
        return whole ? films : nil
    }
}

@MainActor
final class NewFiles {
    private let box: LibraryBox
    private let found: @MainActor () -> Void
    private var watcher: FolderWatcher?
    private var folders: [String] = []
    /// Folders macOS named that haven't been looked at yet; `all`: every folder.
    private var changed: Set<String> = []
    private var all = false
    /// Films still being copied, by library folder, as they were at the last look; and since when.
    private var waiting: [Int64: [String: FolderLook.Seen]] = [:]
    private var waitingSince: Date?
    private var timer: DispatchWorkItem?
    private var looking = false
    private var on = false
    private var observer: NSObjectProtocol?
    /// Looks after the folders on network drives, or in the cloud, or all the others: a drive that
    /// doesn't answer holds up only its own kind.
    enum Kind: CaseIterable, Sendable {
        case here, network, cloud

        static func of(_ path: String) -> Kind {
            NetworkDrive.holding(path) != nil ? .network : CloudDrive.holding(path) != nil ? .cloud : .here
        }
        /// nil for a server, which has a look of its own (`ServerWatch`).
        static func of(_ drive: DriveSummary) -> Kind? { drive.isServer ? nil : drive.isNetwork ? .network : drive.isCloud ? .cloud : .here }
    }
    let kind: Kind
    private var lastLook = Date.distantPast
    private var frontObserver: NSObjectProtocol?
    private var clock: Timer?
    /// Coming to the front looks through network drives and cloud folders again after this long, in seconds.
    private static let rest = SelfTest.enabled ? 3.0 : 60

    /// A service that brings files down says so for every piece of them, a few times a second: cloud folders are
    /// looked at no more often than this, and not at all while a film plays from far away.
    private static let cloudRest = 10.0
    /// How often cloud folders were looked at, for self-tests.
    private(set) static var cloudLooks = 0

    /// `found` runs after the library read something again.
    init(box: LibraryBox, kind: Kind, found: @escaping @MainActor () -> Void) {
        self.box = box
        self.kind = kind
        self.found = found
        if kind != .here {
            frontObserver = NotificationCenter.default.addObserver(forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.lookAround(after: Self.rest) }
            }
            clock = Timer.scheduledTimer(withTimeInterval: 600, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated { self?.lookAround(after: 300) }
            }
        }
        observer = NotificationCenter.default.addObserver(forName: Preferences.changed, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self.map { $0.follow($0.wanted) } }
        }
    }

    private func lookAround(after seconds: Double) {
        guard on, !looking, !NetworkReading.isPlaying, Date().timeIntervalSince(lastLook) > seconds else { return }
        all = true
        look(after: 0)
    }

    private var wanted: [String] = []

    /// The library's folders that are here now (called whenever it's been read).
    func follow(_ paths: [String]) {
        wanted = paths
        let paths = Preferences.shared.lookWhenConnected ? Set(paths).sorted() : []
        guard paths != folders else { return }
        folders = paths
        watcher = paths.isEmpty || kind == .network ? nil : FolderWatcher(paths: paths) { [weak self] in self?.heard($0) }
        // Tunnel has just opened, or the viewer switched this on: what came meanwhile?
        if !on, !paths.isEmpty { all = true; look(after: 2) }
        on = !paths.isEmpty
    }

    private func heard(_ paths: [String]) {
        for path in paths {
            // (macOS writes "/private/var" where the library says "/var".)
            let place = URL(fileURLWithPath: path).resolvingSymlinksInPath().path
            if !place.split(separator: "/").contains(where: { $0.hasPrefix(".") }) { changed.insert(place) } // hidden folders hold no films
        }
        if !changed.isEmpty { look(after: 1) }
    }

    private func look(after seconds: Double) {
        guard timer == nil, !looking else { return }
        let seconds = kind == .cloud ? max(seconds, Self.cloudRest - Date().timeIntervalSince(lastLook)) : seconds
        let work = DispatchWorkItem { [weak self] in MainActor.assumeIsolated { self?.timer = nil; self?.look() } }
        timer = work
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: work)
    }

    private func look() {
        guard on, !looking else { return }
        if kind == .cloud {
            if NetworkReading.isPlaying { return look(after: Self.cloudRest) } // (what changed waits till it's closed)
            Self.cloudLooks += 1
        }
        looking = true
        lastLook = Date()
        let places = all ? nil : Array(changed), before = waiting, started = Date(), kind = self.kind
        (all, changed) = (false, [])
        box.run({ library in try library.knownFolders() }) { [weak self] known in
            guard let self, let known else { self?.looking = false; return }
            // Away from the library's own queue: a big folder on a slow drive never holds the library up.
            DispatchQueue.global(qos: .utility).async {
                let looks = known.filter { Kind.of($0.drive) == kind }.map { folder in
                    (folder.id, FolderLook.at(places.map { $0 + (before[folder.id] ?? [:]).keys.map { folder.place(($0 as NSString).deletingLastPathComponent) } },
                                              in: folder, before: before[folder.id] ?? [:]))
                }
                DispatchQueue.main.async { MainActor.assumeIsolated { self.read(looks, started: started) } }
            }
        }
    }

    private func read(_ looks: [(Int64, FolderLook)], started: Date) {
        waiting = Dictionary(uniqueKeysWithValues: looks.filter { !$0.1.waiting.isEmpty }.map { ($0.0, $0.1.waiting) })
        let toRead = looks.filter { !$0.1.read.isEmpty }
        for (_, look) in looks where Trace.enabled && !(look.read.isEmpty && look.waiting.isEmpty) {
            Trace.note("library: folders to read \(look.read.sorted()), still being copied \(look.waiting.keys.sorted())")
        }
        box.run({ library in
            try toRead.map { id, look in try library.scan(folder: id, only: look.read, except: Set(look.waiting.keys)).description }
        }) { [weak self] reports in
            guard let self else { return }
            looking = false
            reports?.forEach { Trace.note("library, by itself: \($0)") }
            if !toRead.isEmpty { found() }
            // Again soon for films still being copied (less often the longer they take), and for what
            // changed meanwhile: never so often that a slow drive does nothing else.
            waitingSince = waiting.isEmpty ? nil : waitingSince ?? Date()
            let rest = 5 * Date().timeIntervalSince(started)
            if let waitingSince { look(after: max(3, min(15, Date().timeIntervalSince(waitingSince) / 10), rest)) }
            else if all || !changed.isEmpty { look(after: max(1, rest)) }
        }
    }
}
