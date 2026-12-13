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
    let pictures = CardPictures()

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
        reload()
    }

    var isEmpty: Bool { loaded && entries.isEmpty && drives.allSatisfy { $0.folders.isEmpty } }

    // MARK: Reading

    func reload(then done: (@MainActor () -> Void)? = nil) {
        box.run({ library in (try library.entries(), try library.drives()) }) { [weak self] result in
            guard let self else { return }
            if let result { (entries, drives) = result }
            loaded = true
            done?()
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
                message = LibraryMessage(title: text, detail: "Your place, artwork and history stay here while the drive is away.")
            case .missing(let text):
                message = LibraryMessage(title: text, detail: "It stays in your library. If you put it back, Tunnel finds it again.")
            }
        }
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

    /// The viewer's own posters and backdrops, by key ("12-poster", "show-Harbour Lights-backdrop").
    private(set) var art: [String: NSImage] = [:]
    @ObservationIgnored private var artAsked = Set<String>()

    /// Loads one of the viewer's own pictures, scaled down and kept in the caches folder, so it
    /// stays while its drive is away. Read off the main thread: drives can be slow.
    func loadArt(_ key: String, from source: URL?, longestSide: Int) {
        guard !artAsked.contains(key) else { return }
        artAsked.insert(key)
        let folder = Self.folder
        let kept = folder.appendingPathComponent(key.replacingOccurrences(of: "/", with: "-") + ".jpg")
        DispatchQueue.global(qos: .utility).async {
            var picture: CGImage?
            if let source, let made = CGImageSourceCreateWithURL(source as CFURL, nil) {
                picture = CGImageSourceCreateThumbnailAtIndex(made, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true,
                                                                        kCGImageSourceThumbnailMaxPixelSize: longestSide,
                                                                        kCGImageSourceCreateThumbnailWithTransform: true] as CFDictionary)
                if let picture {
                    try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                    if let destination = CGImageDestinationCreateWithURL(kept as CFURL, UTType.jpeg.identifier as CFString, 1, nil) {
                        CGImageDestinationAddImage(destination, picture, [kCGImageDestinationLossyCompressionQuality: 0.88] as CFDictionary)
                        CGImageDestinationFinalize(destination)
                    }
                }
            }
            if picture == nil, let made = CGImageSourceCreateWithURL(kept as CFURL, nil) {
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
