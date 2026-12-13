// What the library window shows and does: the items, drives and folders, read
// on the library's own queue; adding folders; playing an item, or saying which
// drive to connect; and the picture on each card.
import AppKit
import ImageIO
import Observation
import UniformTypeIdentifiers

/// The library and its queue: everything it touches happens on `queue`.
final class LibraryBox: @unchecked Sendable {
    private let queue = DispatchQueue(label: "app.tunnel.library", qos: .userInitiated)
    private var library: Library?

    init(path: String) {
        queue.async { self.library = try? Library(path: path) }
    }

    func run<T: Sendable>(_ work: @escaping @Sendable (Library) throws -> T, then: @escaping @MainActor (T?) -> Void) {
        queue.async {
            let value: T? = self.library.flatMap { library in
                do { return try work(library) } catch {
                    print("library: \(error)") // a failing read must never pass for an empty library
                    return nil
                }
            }
            DispatchQueue.main.async { MainActor.assumeIsolated { then(value) } }
        }
    }
}

/// What the library says instead of playing: which drive to connect, or that a file has gone.
struct LibraryMessage: Identifiable {
    let id = UUID()
    let title: String
    let detail: String
}

/// A film or episode whose drive is away: the page that says which drive to connect (design round 1).
struct AwayItem: Identifiable {
    let entry: LibraryEntry
    /// "Connect 'Films 2026' to play 'Film One'."
    let headline: String
    /// "Last connected on 12 December · 210 MB drive · Movies/Film One (2024)"
    let facts: String
    var id: Int64 { entry.id }
}

/// A show, from its episodes.
struct LibraryShow: Identifiable {
    let name: String
    let episodes: [LibraryEntry]
    var id: String { name }
    var seasons: [Int] { Array(Set(episodes.compactMap { $0.episode?.season })).sorted() }
}

@MainActor @Observable
final class LibraryModel {
    enum Section: Hashable { case home, films, shows, drive(Int64) }

    private(set) var entries: [LibraryEntry] = []
    private(set) var drives: [DriveSummary] = []
    private(set) var loaded = false
    /// What's being added right now, in a few words.
    private(set) var activity: String?
    var section: Section? = .home
    var message: LibraryMessage?
    var away: AwayItem?
    /// What the search field at the top of the sidebar holds.
    var searchText = ""
    @ObservationIgnored private var playWhenBack: Int64?
    let pictures = CardPictures()

    /// D30: TMDB fills in what the viewer's own files don't say, once they've switched it on.
    var tmdbOn = ViewerMemory.tmdbOn {
        didSet {
            guard tmdbOn != oldValue else { return }
            ViewerMemory.tmdbOn = tmdbOn
            Trace.note("TMDB switched \(tmdbOn ? "on" : "off")")
            if tmdbOn { fetchFromTMDB() } else { tmdbTask?.cancel(); tmdbTask = nil; tmdbActivity = nil }
        }
    }
    /// This build has a TMDB key (the build copies it in).
    var tmdbAvailable: Bool { TMDB.token != nil }
    private(set) var tmdbActivity: String?
    @ObservationIgnored private var tmdbTask: Task<Void, Never>?

    @ObservationIgnored var onPlay: ((URL) -> Void)?
    @ObservationIgnored private let box: LibraryBox
    @ObservationIgnored private var watcher: DriveWatcher?

    static var databaseURL: URL {
        if ProcessInfo.processInfo.environment["TUNNEL_SELFTEST"] != nil {
            return URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("tunnel-library-tests.sqlite")
        }
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("app.tunnel.Tunnel", isDirectory: true)
        try? FileManager.default.createDirectory(at: support, withIntermediateDirectories: true)
        return support.appendingPathComponent("Library.sqlite")
    }

    init() {
        box = LibraryBox(path: Self.databaseURL.path)
        // A drive coming or going changes what can play; a drive coming back is looked through again.
        watcher = DriveWatcher(mounted: { [weak self] _ in
            DispatchQueue.main.async { MainActor.assumeIsolated { self?.refresh() } }
        }, unmounting: { [weak self] _ in
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { MainActor.assumeIsolated { self?.reload() } }
        })
        // Nothing from TMDB is kept longer than six months (its terms); then the library shows.
        forgetOldTMDB()
    }

    var isEmpty: Bool { loaded && entries.isEmpty && drives.allSatisfy { $0.folders.isEmpty } }

    // MARK: Reading

    func reload(then done: (@MainActor () -> Void)? = nil) {
        box.run({ library in (try library.entries(), try library.drives()) }) { [weak self] result in
            guard let self else { return }
            if let result { (entries, drives) = result }
            loaded = true
            // "Play when it's connected": its drive is back.
            if let id = playWhenBack, let entry = entries.first(where: { $0.id == id }), entry.connected {
                playWhenBack = nil
                Trace.note("library: \(entry.title)'s drive is back; playing")
                play(entry)
            }
            done?()
            fetchFromTMDB()
        }
    }

    /// Every folder looked through again (drives that are away are left as they are).
    func refresh(then done: (@MainActor () -> Void)? = nil) {
        box.run({ library in try library.refresh().count }) { [weak self] _ in self?.reload(then: done) }
    }

    var films: [LibraryEntry] { entries.filter { $0.episode == nil }.sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending } }

    var shows: [LibraryShow] {
        Dictionary(grouping: entries.filter { $0.episode != nil }) { $0.title }
            .map { name, episodes in
                LibraryShow(name: name, episodes: episodes.sorted { ($0.episode!.season, $0.episode!.episode) < ($1.episode!.season, $1.episode!.episode) })
            }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    /// Newest first; a show appears once, as its first episode.
    var recentlyAdded: [LibraryEntry] {
        let firstEpisodes = Dictionary(uniqueKeysWithValues: shows.map { ($0.name, $0.episodes[0]) })
        var seenShows = Set<String>()
        var result: [LibraryEntry] = []
        for entry in entries where result.count < 18 {
            if entry.episode == nil { result.append(entry); continue }
            guard seenShows.insert(entry.title).inserted, let first = firstEpisodes[entry.title] else { continue }
            result.append(first)
        }
        return result
    }

    /// Started and not finished, most recently played first.
    var continueWatching: [LibraryEntry] {
        let recent = NSDocumentController.shared.recentDocumentURLs.map(\.path)
        return entries.filter { progress($0) != nil }
            .sorted { (recent.firstIndex(of: $0.url.path) ?? .max) < (recent.firstIndex(of: $1.url.path) ?? .max) }
    }

    /// How far the viewer got (0 to 1), while it's worth carrying on.
    func progress(_ entry: LibraryEntry) -> Double? {
        guard let place = ViewerMemory.place(for: entry.url), place.duration > 0,
              ViewerMemory.isWorthResuming(place.time, duration: place.duration) else { return nil }
        return place.time / place.duration
    }

    func entries(on drive: Int64) -> [LibraryEntry] {
        guard let name = drives.first(where: { $0.id == drive })?.name else { return [] }
        return entries.filter { $0.drive == name }
    }

    // MARK: Doing

    func play(_ entry: LibraryEntry, fromStart: Bool = false) {
        box.run({ library in try library.locate(entry.id) }) { [weak self] location in
            guard let self, let location else { return }
            switch location {
            case .ready(let url):
                if fromStart { ViewerMemory.remember(0, duration: entry.duration ?? 0, for: url) } // the place is set aside
                onPlay?(url)
            case .driveAway(let text):
                box.run({ library in try library.driveFacts(for: entry.id) }) { [weak self] facts in
                    self?.away = AwayItem(entry: entry, headline: text, facts: Self.describe(facts ?? nil))
                }
            case .missing(let text):
                message = LibraryMessage(title: text, detail: "It stays in your library. If you put it back, Tunnel finds it again.")
            }
        }
    }

    /// "Play when it's connected": plays as soon as the item's drive comes back.
    func playWhenConnected(_ entry: LibraryEntry) {
        playWhenBack = entry.id
        away = nil
    }

    /// "Last connected on 12 December · 210 MB drive · Movies/Film One (2024)".
    static func describe(_ facts: (lastSeen: Double, capacity: Int64, path: String)?) -> String {
        guard let facts else { return "" }
        var parts: [String] = []
        if facts.lastSeen > 0 {
            let date = Date(timeIntervalSince1970: facts.lastSeen)
            parts.append("Last connected on " + date.formatted(.dateTime.day().month(.wide)))
        }
        if facts.capacity > 0 { parts.append("\(sizeText(facts.capacity)) drive") }
        parts.append((facts.path as NSString).deletingLastPathComponent)
        return parts.filter { !$0.isEmpty }.joined(separator: " · ")
    }

    /// Films and shows whose title, story or genre has the search text.
    var searchResults: [LibraryEntry] {
        let text = searchText.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else { return [] }
        func matches(_ entry: LibraryEntry) -> Bool {
            entry.title.localizedStandardContains(text) || (entry.plot ?? "").localizedStandardContains(text)
                || (entry.showPlot ?? "").localizedStandardContains(text)
                || entry.genres.contains { $0.localizedStandardContains(text) }
        }
        return films.filter(matches) + shows.map { $0.episodes[0] }.filter(matches)
    }

    func addFolders(_ urls: [URL], then done: (@MainActor () -> Void)? = nil) {
        guard !urls.isEmpty else { return }
        activity = urls.count == 1 ? "Adding “\(urls[0].lastPathComponent)”…" : "Adding \(urls.count) folders…"
        box.run({ library in urls.map { url in (try? library.addFolder(url))?.description ?? "couldn't add \(url.path)" } }) { [weak self] reports in
            guard let self else { return }
            reports?.forEach { Trace.note("library: \($0)") }
            activity = nil
            reload(then: done)
        }
    }

    func chooseFolders(startingAt folder: URL? = nil) {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = true
        panel.directoryURL = folder
        panel.prompt = "Add"
        panel.message = "Choose folders with films or shows. Tunnel never moves or changes a file."
        if panel.runModal() == .OK { addFolders(panel.urls) }
    }

    /// Dropped onto the window: folders join the library, files play now.
    func drop(_ urls: [URL]) {
        let folders = urls.filter { (try? $0.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true }
        addFolders(folders)
        urls.filter { !folders.contains($0) }.forEach { onPlay?($0) }
    }

    // MARK: TMDB (D30)

    /// Asks TMDB about the films and shows whose own files leave out a poster or a story,
    /// one at a time, in the background; stops quietly when offline and tries again later.
    func fetchFromTMDB() {
        guard tmdbOn, tmdbAvailable, tmdbTask == nil else { return }
        var wanted: [String: (kind: TMDB.Kind, title: String, year: Int?, seasons: [Int])] = [:]
        for entry in entries where !entry.missing {
            let needs = entry.episode == nil ? entry.poster == nil || entry.plot == nil : entry.showPoster == nil || entry.showPlot == nil
            guard needs else { continue }
            let lookup = TMDB.lookup(for: entry)
            let key = TMDB.key(lookup.kind, title: lookup.title, year: lookup.year)
            var item = wanted[key] ?? (lookup.kind, lookup.title, lookup.year, [])
            if let season = entry.episode?.season, !item.seasons.contains(season) { item.seasons.append(season) }
            wanted[key] = item
        }
        guard !wanted.isEmpty else { return }
        box.run({ library in try library.tmdbAsked() }) { [weak self] asked in
            guard let self, tmdbOn, tmdbTask == nil, let asked else { return }
            let now = Date().timeIntervalSince1970
            let todo = wanted.filter { key, _ in
                guard let before = asked[key] else { return true }
                return now - before.fetched > (before.found ? TMDB.keepFor : TMDB.askAgainAfter)
            }
            guard !todo.isEmpty else { return }
            tmdbActivity = "Fetching posters and details…"
            tmdbTask = Task { [weak self] in
                for (key, item) in todo {
                    if Task.isCancelled { break }
                    do {
                        let details = try await TMDB.find(item.kind, title: item.title, year: item.year, seasons: item.seasons)
                        if let details { await Self.download(details) }
                        await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
                            guard let self else { return done.resume() }
                            self.box.run({ library in try library.keepTMDB(key, details) }) { _ in done.resume() }
                        }
                        Trace.note("TMDB: \(item.title): \(details == nil ? "no clear match" : "found")")
                    } catch {
                        Trace.note("TMDB: stopped (\(error.localizedDescription)); trying again later")
                        break
                    }
                }
                guard let self else { return }
                tmdbTask = nil
                tmdbActivity = nil
                reload()
            }
        }
    }

    /// A found film's or show's poster and backdrop, kept with the rest of what TMDB sent.
    private nonisolated static func download(_ details: TMDB.Details) async {
        try? FileManager.default.createDirectory(at: TMDB.pictures, withIntermediateDirectories: true)
        for (path, kind, width) in [(details.posterPath, "poster", "w500"), (details.backdropPath, "backdrop", "w1280")] {
            let file = TMDB.picture(details.id, kind)
            guard let path, !FileManager.default.fileExists(atPath: file.path),
                  let data = try? await TMDB.image(path, width: width) else { continue }
            try? data.write(to: file, options: .atomic)
        }
    }

    /// Forgets what TMDB sent more than six months ago, with its pictures, then shows the library.
    func forgetOldTMDB(then done: (@MainActor () -> Void)? = nil) {
        let before = Date().timeIntervalSince1970 - TMDB.keepFor
        box.run({ library in try library.forgetTMDB(before: before) }) { [weak self] forgotten in
            if let forgotten, forgotten > 0 {
                Trace.note("TMDB: forgot \(forgotten) older than six months")
                self?.pictures.forgetArt()
            }
            self?.reload(then: done)
        }
    }

    /// "Remove everything from TMDB": what it sent, and its pictures.
    func forgetTMDB(then done: (@MainActor () -> Void)? = nil) {
        tmdbTask?.cancel()
        tmdbTask = nil
        tmdbActivity = nil
        box.run({ library in try library.forgetTMDB(before: nil) }) { [weak self] _ in
            try? FileManager.default.removeItem(at: TMDB.pictures)
            self?.pictures.forgetArt()
            self?.reload(then: done)
        }
    }

    /// For the self-test: makes everything from TMDB look `seconds` older.
    func ageTMDBForTests(by seconds: Double, then done: @escaping @MainActor () -> Void) {
        box.run({ library in try library.store.run("UPDATE tmdb SET fetched = fetched - ?", seconds) }) { _ in done() }
    }

    /// For the self-test: (found, not found).
    func tmdbCounts(then done: @escaping @MainActor ((found: Int, unknown: Int)) -> Void) {
        box.run({ library in try library.tmdbAsked() }) { asked in
            let values = Array((asked ?? [:]).values)
            done((values.filter(\.found).count, values.filter { !$0.found }.count))
        }
    }

    /// External drives plugged in now, for the first-run screen (not the Mac's own
    /// hidden volumes, such as Recovery).
    var drivesConnectedNow: [Volume] {
        Volume.all().filter { volume in
            let values = try? volume.url.resourceValues(forKeys: [.volumeIsBrowsableKey, .volumeIsInternalKey, .volumeIsEjectableKey])
            return volume.url.path.hasPrefix("/Volumes/") && values?.volumeIsBrowsable == true
                && (values?.volumeIsInternal != true || values?.volumeIsEjectable == true)
        }
    }
}

/// The picture on each card: a frame from the film, made once and kept in the
/// caches folder, so a card keeps its picture while its drive is away.
@MainActor @Observable
final class CardPictures {
    private(set) var images: [Int64: NSImage] = [:]
    @ObservationIgnored private var queued: [LibraryEntry] = []
    @ObservationIgnored private var asked = Set<Int64>()
    @ObservationIgnored private var reader: Thumbnails?

    static let folder: URL = {
        let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        let tests = ProcessInfo.processInfo.environment["TUNNEL_SELFTEST"] != nil
        return caches.appendingPathComponent("app.tunnel.Tunnel/\(tests ? "Pictures (tests)" : "Pictures")", isDirectory: true)
    }()

    /// Asks for an entry's picture (from a card's task, never while drawing).
    func load(_ entry: LibraryEntry) {
        guard !asked.contains(entry.id) else { return }
        asked.insert(entry.id)
        if let image = NSImage(contentsOf: file(for: entry)) { images[entry.id] = image; return }
        guard entry.connected, !entry.missing else { return }
        queued.append(entry)
        next()
    }

    var waiting: Int { queued.count + (reader == nil ? 0 : 1) }

    func forgetArt() {
        art = [:]
        artAsked = []
    }

    /// The viewer's own posters and backdrops, by key ("12-poster", "show-Harbour Lights-backdrop").
    private(set) var art: [String: NSImage] = [:]
    @ObservationIgnored private var artAsked = Set<String>()

    /// Loads one of the viewer's own pictures, scaled down and kept in the caches folder, so it
    /// stays while its drive is away. Read off the main thread: drives can be slow.
    func loadArt(_ key: String, from source: URL?, longestSide: Int) {
        let ask = key + "|" + (source?.path ?? "-")
        guard !artAsked.contains(ask) else { return }
        artAsked.insert(ask)
        // TMDB's pictures live in its own six-month store; only the viewer's own art gets a kept copy.
        let keepCopy = !(source?.path.hasPrefix(TMDB.pictures.path) ?? false)
        let folder = Self.folder
        let kept = folder.appendingPathComponent(key.replacingOccurrences(of: "/", with: "-") + ".jpg")
        DispatchQueue.global(qos: .utility).async {
            var picture: CGImage?
            if let source, let made = CGImageSourceCreateWithURL(source as CFURL, nil) {
                picture = CGImageSourceCreateThumbnailAtIndex(made, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true,
                                                                        kCGImageSourceThumbnailMaxPixelSize: longestSide,
                                                                        kCGImageSourceCreateThumbnailWithTransform: true] as CFDictionary)
                if let picture, keepCopy {
                    try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                    if let destination = CGImageDestinationCreateWithURL(kept as CFURL, UTType.jpeg.identifier as CFString, 1, nil) {
                        CGImageDestinationAddImage(destination, picture, [kCGImageDestinationLossyCompressionQuality: 0.88] as CFDictionary)
                        CGImageDestinationFinalize(destination)
                    }
                }
            }
            // The kept copy stands in while a drive is away (never for TMDB's own pictures).
            if picture == nil, keepCopy, let made = CGImageSourceCreateWithURL(kept as CFURL, nil) {
                picture = CGImageSourceCreateImageAtIndex(made, 0, nil)
            }
            guard let picture else { return }
            DispatchQueue.main.async { MainActor.assumeIsolated { self.art[key] = NSImage(cgImage: picture, size: .zero) } }
        }
    }

    private func file(for entry: LibraryEntry) -> URL { Self.folder.appendingPathComponent("\(entry.id).jpg") }

    /// One at a time, so a big library doesn't open hundreds of files at once.
    private func next() {
        guard reader == nil, !queued.isEmpty else { return }
        let entry = queued.removeFirst()
        let reader = Thumbnails(path: entry.url.path)
        self.reader = reader
        reader.picture(at: (entry.duration ?? 600) * 0.15) { [weak self] picture in
            guard let self else { return }
            if let picture {
                images[entry.id] = NSImage(cgImage: picture, size: .zero)
                try? FileManager.default.createDirectory(at: Self.folder, withIntermediateDirectories: true)
                if let destination = CGImageDestinationCreateWithURL(file(for: entry) as CFURL, UTType.jpeg.identifier as CFString, 1, nil) {
                    CGImageDestinationAddImage(destination, picture, [kCGImageDestinationLossyCompressionQuality: 0.85] as CFDictionary)
                    CGImageDestinationFinalize(destination)
                }
            }
            self.reader = nil
            next()
        }
    }
}
