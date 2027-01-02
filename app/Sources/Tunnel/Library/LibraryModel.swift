// What the library window shows and does: the items, drives and folders, read
// on the library's own queue; adding folders; playing an item, or saying which
// drive to connect; and the picture on each card.
import AppKit
import ImageIO
import Observation
import UniformTypeIdentifiers

/// The library and its queue: everything it touches happens on `queue`.
final class LibraryBox: @unchecked Sendable {
    /// What went wrong with the library's file, to tell the viewer.
    enum Trouble: Equatable, Sendable {
        /// It was damaged. It's back as it was that day, or, without a spare copy, there's a new, empty one. And the
        /// number of its last film.
        case damaged(back: Date?, last: Int64)
        /// It can't be opened at all: no room on the disk, or macOS won't let Tunnel write there.
        case shut
    }

    private let queue = DispatchQueue(label: "app.tunnel.library", qos: .userInitiated)
    private let path: String
    private var library: Library? // on `queue`
    private var wasMended = false // (once is enough: a disk that damages it again needs more than this)
    @MainActor var onTrouble: ((Trouble) -> Void)?

    init(path: String, spareAfter: Double = 25) {
        self.path = path
        queue.async {
            do { self.library = try Library(path: path) } catch {
                print("library: can't be opened: \(error)")
                if !self.mend(after: error) { self.tell(.shut) }
            }
        }
        keepSpare(after: spareAfter)
    }

    func run<T: Sendable>(_ work: @escaping @Sendable (Library) throws -> T, then: @escaping @MainActor (T?) -> Void) {
        queue.async {
            let value: T? = self.library.flatMap { library in
                do { return try work(library) } catch {
                    print("library: \(error)") // a failing read must never pass for an empty library
                    guard self.mend(after: error) else { return nil }
                    return self.library.flatMap { try? work($0) }
                }
            }
            DispatchQueue.main.async { MainActor.assumeIsolated { then(value) } }
        }
    }

    /// Looks every few hours whether the spare copy has got old (LibrarySpare.swift).
    private func keepSpare(after seconds: Double) {
        queue.asyncAfter(deadline: .now() + seconds) { [weak self] in
            guard let self else { return }
            spare()
            keepSpare(after: 6 * 3600)
        }
    }

    /// The viewer had something forgotten: the spare copy forgets it too.
    func forgetInSpare() { queue.async { self.spare(afresh: true) } }

    private func spare(afresh: Bool = false) {
        guard let library else { return }
        do { try LibrarySpare.keep(library.store, path, afresh: afresh) } catch {
            print("library: no spare copy: \(error)")
            _ = mend(after: error)
        }
    }

    /// Puts the spare copy in the place of a library that's damaged; false when that isn't what went wrong.
    private func mend(after error: any Error) -> Bool {
        guard Store.isDamage(error), !wasMended else { return false }
        wasMended = true
        library?.store.close()
        library = nil
        let back = LibrarySpare.putBack(path)
        library = try? Library(path: path)
        guard let library else { tell(.shut); return true }
        let last = (try? library.store.rows("SELECT MAX(id) FROM items").first?.first as? Int64) ?? 0
        LibrarySpare.clearPictures(after: last)
        tell(.damaged(back: back, last: last))
        return true
    }

    private func tell(_ trouble: Trouble) {
        DispatchQueue.main.async { MainActor.assumeIsolated { self.onTrouble?(trouble) } }
    }
}

/// What the library says instead of playing: which drive to connect, or that a file has gone.
struct LibraryMessage: Identifiable {
    let id = UUID()
    let title: String
    let detail: String
}

extension LibraryMessage {
    init(_ trouble: LibraryBox.Trouble) {
        switch trouble {
        case .damaged(let back?, _):
            self.init(title: "Your library was damaged, and is back", detail: "Its file couldn’t be read any more, so Tunnel uses the copy it made on \(back.formatted(.dateTime.day().month(.wide))). What came since is looked for in your folders now. Your films were never touched.")
        case .damaged(nil, _):
            self.init(title: "Your library was damaged", detail: "Its file couldn’t be read any more, and there was no copy yet, so Tunnel has started a new one. Add your folders again and your films are back. They were never touched, and Tunnel still knows where you stopped in them.")
        case .shut:
            self.init(title: "Tunnel can’t open its library", detail: "Your Mac’s disk may be full, or Tunnel may not be allowed to write in its own folder. Your films are safe. Make some room, then quit Tunnel and open it again.")
        }
    }
}

/// Someone in the library's credits, with their films and shows, newest first.
struct PersonInLibrary {
    var credit: Credit
    var titles: [(entry: LibraryEntry, role: String?)] = []
}

/// A film or episode whose drive is away: the page that says which drive to connect (design round 1).
struct AwayItem: Identifiable {
    let entry: LibraryEntry
    /// "Connect 'Films 2026' to play 'Film One'.": the film or show by the title the library shows, not its file's name.
    let headline: String
    /// "Last connected on 12 December · 210 MB drive · Movies/Film One (2024)"
    let facts: String
    /// A network drive, which Tunnel can connect to: its address and its name.
    var network: (link: String, drive: String)?
    /// A cloud service, whose app has to be open.
    var cloud: CloudDrive?
    /// A server Tunnel connects to by itself, and why it couldn't.
    var server: (address: ServerAddress, why: String)?
    var id: Int64 { entry.id }
}

/// A show, from its episodes.
struct LibraryShow: Identifiable, Equatable {
    let name: String
    let episodes: [LibraryEntry]
    var id: String { name }
    /// What its files call it: its name until its details were found.
    var nameInFiles: String { episodes.first?.lookup.title ?? name }
    /// In order, with the specials (season 0) last.
    var seasons: [Int] { Set(episodes.compactMap { $0.episode?.season }).sorted { ($0 == 0 ? .max : $0) < ($1 == 0 ? .max : $1) } }
}

@MainActor @Observable
final class LibraryModel {
    enum Section: Hashable { case home, films, shows, mine, genres, needsALook, addFilms, drive(Int64), folder(Int64) }
    /// A page opened from a card: a film's, a show's, a person's, a genre's, or that of a series of films.
    enum Page: Hashable { case film(Int64), show(String), person(String), genre(String), series(String) }

    private(set) var entries: [LibraryEntry] = [] { didSet { organise() } }
    private(set) var drives: [DriveSummary] = []
    private(set) var loaded = false
    /// Films and episodes the viewer removed from the library, which Settings can put back.
    private(set) var hiddenCount = 0
    /// What's being added right now, in a few words.
    private(set) var activity: String?
    /// The sidebar's choice; choosing anything goes back to the top of it.
    var section: Section? = .home {
        didSet {
            guard section != oldValue else { return }
            pages = []
            live.clear()
            keys.startOver()
            menus.close()
            (answers, leftTogether) = ([:], [])
        }
    }
    /// The pages opened on top of the section (a film, a show).
    var pages: [Page] = [] {
        didSet {
            if pages.count < oldValue.count { keys.forget(but: pages) }
            guard pages != oldValue else { return }
            live.clear()
            menus.close()
            flights.turned(from: oldValue, to: pages, self)
        }
    }
    var message: LibraryMessage?
    var away: AwayItem?
    /// The page for adding films from a server, or signing in to one.
    var visiting: ServerVisit?

    /// The arrow keys' ring on the pages.
    let keys = PageKeys()
    /// The poster that has opened under the pointer, and the one flying between two pages.
    let live = LivePosters()
    let flights = Flights()
    /// The Films and Shows pages and My List: their order and filters, and which of their menus is open.
    let filmList = TitleList(.films, "Films"), showList = TitleList(.shows, "Shows"), myTitles = TitleList(.mine, "My List")
    /// The same for each genre's page that was opened.
    @ObservationIgnored private var genreLists: [String: TitleList] = [:]
    let menus = ListMenus()
    /// Counted up to put the cursor in the search field.
    var keysToSearch = 0

    /// A click or an arrow key in the sidebar: that section from its top, whatever page or search was on.
    func choose(_ section: Section) {
        if !searchText.isEmpty { searchText = "" }
        if self.section == section { pages = [] } else { self.section = section }
    }

    var canGoBack: Bool { !pages.isEmpty || !searchText.isEmpty }

    /// Back a page, or out of a search: false when there's nowhere to go back to.
    @discardableResult
    func back() -> Bool {
        if !pages.isEmpty {
            pages.removeLast()
        } else if !searchText.isEmpty {
            searchText = ""
        } else {
            return false
        }
        return true
    }
    /// The film, or a show's episode, whose match the viewer is putting right.
    var fixing: LibraryEntry?
    /// The page for choosing its poster and wide picture (ArtworkView.swift), and a title to go on to Fix the Match with.
    var artwork: ArtworkPage?
    @ObservationIgnored var fixNext: LibraryEntry?
    /// What the search field at the top of the sidebar holds.
    var searchText = "" {
        didSet {
            guard searchText != oldValue else { return }
            if searchText.isEmpty != oldValue.isEmpty { pages = [] }
            live.clear()
            keys.startOver()
            menus.close()
        }
    }

    // Worked out once each time the library changes, not each time the window draws.
    /// Films, by title: of several files of one film, the one Play starts (Versions.swift). So it is everywhere below.
    private(set) var films: [LibraryEntry] = []
    /// Shows, by name, each with its episodes in order.
    private(set) var shows: [LibraryShow] = []
    /// Newest first; a show appears once, as its first episode.
    private(set) var recentlyAdded: [LibraryEntry] = []
    /// Started and not finished, and each show's next episode once one is finished: most recently watched first.
    private(set) var continueWatching: [LibraryEntry] = []
    /// What the viewer put aside (MyList.swift), the latest first; a show as its first episode. And their pages, for the bookmarks.
    private(set) var myList: [LibraryEntry] = []
    private(set) var listed: Set<Page> = []
    /// My List as Home shows it: its row neither comes nor goes while a card further down is open, or everything would move under the pointer.
    private(set) var myListOnHome: [LibraryEntry] = []
    /// Every genre in the library, those with most titles first.
    private(set) var genres: [GenreShelf] = []
    /// Home's rows that Tunnel thinks of (Suggestions.swift): worked out when the library changes or the viewer comes to
    /// Home, not under their pointer as they tick something off.
    private(set) var suggested: [HomeRow] = []
    @ObservationIgnored private(set) var finishedAt: [Int64: Double] = [:]
    private struct SuggestionBasis: Equatable { let day: Int, films: [LibraryEntry], shows: [LibraryShow], finished: [Int64: Double], underWay: Set<Int64>, onShow: [[Int64]] }
    @ObservationIgnored private var suggestedFrom: SuggestionBasis?
    /// How far the viewer got in each film or episode they left part-way (0 to 1).
    private(set) var progressByID: [Int64: Double] = [:]
    /// Films and episodes watched to the credits, or marked watched: their ticks.
    private(set) var watchedIDs: Set<Int64> = []
    /// For each show, the episode its page and menu offer: the one under way, else the one after the
    /// last finished, else the first not watched.
    private(set) var nextUpByShow: [String: Int64] = [:]
    /// The cards in Continue Watching that are a show's next episode, not one under way.
    private(set) var upNextIDs: Set<Int64> = []
    @ObservationIgnored private var showsByName: [String: LibraryShow] = [:]
    @ObservationIgnored private var entriesByID: [Int64: LibraryEntry] = [:]
    /// The titles with more than one file, by `titleID`: all of them, the best first, and the one that stands for them.
    private(set) var versionsByTitle: [Int64: [LibraryEntry]] = [:]
    private var picks: [Int64: LibraryEntry] = [:] // (pages look at it: they change with it)
    /// Where a file carries on from another one of the same length, whose drive is away.
    @ObservationIgnored private var carried: [Int64: (time: Double, duration: Double)] = [:]
    /// What comes with a film or a show.
    private(set) var extrasByOwner: [Extra.Owner: [LibraryEntry]] = [:]
    /// The series that have a page, and which of them each film is in (by its `titleID`).
    private(set) var seriesByID: [String: LibrarySeries] = [:]
    private(set) var seriesOfFilm: [Int64: String] = [:]
    /// Everyone in the library's credits, by `Credit.id`, with their films and shows: made when first asked for.
    @ObservationIgnored private var peopleByID: [String: PersonInLibrary]?
    @ObservationIgnored private var playWhenBack: Int64?
    let pictures = CardPictures()
    let previews = Previews()

    /// D30: TMDB fills in what the viewer's own files don't say, once they've switched it on.
    var tmdbOn = ViewerMemory.tmdbOn {
        didSet {
            guard tmdbOn != oldValue else { return }
            ViewerMemory.tmdbOn = tmdbOn
            Trace.note("TMDB switched \(tmdbOn ? "on" : "off")")
            askNoSooner = .distantPast
            if tmdbOn { fetchFromTMDB() } else { tmdbRun += 1; tmdbTask?.cancel(); tmdbTask = nil; tmdbActivity = nil }
            sortSeries()
            leaveSectionIfGone()
        }
    }
    /// This build has a TMDB key (the build copies it in).
    var tmdbAvailable: Bool { TMDB.token != nil || TMDB.standIn != nil }
    private(set) var tmdbActivity: String?
    @ObservationIgnored private var tmdbTask: Task<Void, Never>?

    @ObservationIgnored var onPlay: ((URL, PlayStart) -> Void)?
    /// Play was clicked: the film's window can come while the film is looked for (D138). And it wasn't there after all.
    @ObservationIgnored var onAsked: ((URL) -> Void)?
    @ObservationIgnored var onNotThere: ((URL) -> Void)?
    @ObservationIgnored private var asked: Set<Int64> = []
    @ObservationIgnored private let box: LibraryBox
    @ObservationIgnored private var watcher: DriveWatcher?
    /// Films copied into the library's folders, noticed by themselves.
    @ObservationIgnored private var newFiles: [NewFiles] = []
    @ObservationIgnored private var servers: ServerWatch?
    @ObservationIgnored private var serverObserver: NSObjectProtocol?

    nonisolated static var databaseURL: URL {
        if ProcessInfo.processInfo.environment["TUNNEL_SELFTEST"] != nil {
            return URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("tunnel-library-tests\(ViewerMemory.testSpace).sqlite")
        }
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("app.tunnel.Tunnel", isDirectory: true)
        try? FileManager.default.createDirectory(at: support, withIntermediateDirectories: true)
        return support.appendingPathComponent("Library.sqlite")
    }

    init() {
        box = LibraryBox(path: Self.databaseURL.path)
        box.onTrouble = { [weak self] trouble in
            guard let self else { return }
            message = LibraryMessage(trouble)
            guard case .damaged(_, let last) = trouble else { return }
            previews.forget(after: last)
            refresh() // (what came since the spare copy was made)
        }
        PlayerModel.chosenTitle = { [weak self] url in
            guard let entry = self?.entry(at: url) else { return nil }
            if let extra = entry.extra { // "The Making of", and whose it is
                switch extra.owner {
                case .film(let id): return (entry.title, self?.film(id)?.title)
                case .show(let name): return (entry.title, name)
                }
            }
            guard entry.tmdbID != nil else { return nil }
            return (entry.title, entry.episode == nil ? entry.year.map(String.init) : nil)
        }
        // A drive coming or going changes what can play; a drive of the library's coming back is
        // looked through again (only that drive: other disks, such as disk images, change nothing).
        watcher = DriveWatcher(mounted: { [weak self] volume in
            DispatchQueue.main.async { MainActor.assumeIsolated { self?.driveAppeared(volume) } }
        }, unmounting: { [weak self, work = previews.work] volume in
            work.letGo(of: volume)
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { MainActor.assumeIsolated { self?.reload() } }
        }, gone: { [weak self] in
            DispatchQueue.main.async { MainActor.assumeIsolated { self?.reload() } }
        })
        previews.candidates = { [weak self] in self?.previewCandidates() ?? [] }
        previews.isUnderWay = { [weak self] entry in self?.progress(entry) != nil }
        previews.learned = { [weak self] contents, entry in self?.learn(contents, at: entry.url) }
        newFiles = NewFiles.Kind.allCases.map { NewFiles(box: box, kind: $0) { [weak self] in self?.reload() } }
        watchClouds()
        servers = ServerWatch(box: box) { [weak self] in self?.reload() }
        serverObserver = NotificationCenter.default.addObserver(forName: FilmServer.changed, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, self.drives.contains(where: \.isServer) else { return }
                self.servers?.serversChanged()
                self.reload()
            }
        }
        box.run({ library in try library.refreshDrives() }) { [weak self] _ in self?.reload() }
        // Where the viewer stopped changes as they watch: Continue Watching follows, a moment later.
        placesObserver = NotificationCenter.default.addObserver(forName: ViewerMemory.placesChanged, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.placesChanged() }
        }
        // Nothing from TMDB is kept longer than six months (its terms); then the library shows.
        forgetOldTMDB()
        if ViewerMemory.defaults.integer(forKey: "onlineMatcher") < MediaName.version { readNamesAfresh() }
    }

    /// A Tunnel that reads names better (MediaName.version) asks again about every title missed before, and
    /// what the viewer chose by hand follows its title.
    func readNamesAfresh(then done: (@MainActor () -> Void)? = nil) {
        box.run({ library in
            try library.matchesFollowNames()
            try library.forgetMisses()
        }) { finished in
            if finished != nil { ViewerMemory.defaults.set(MediaName.version, forKey: "onlineMatcher") }
            done?()
        }
    }

    /// The film or episode at a place on disk. (Finder and the library can write the same place two ways.)
    func entry(at url: URL) -> LibraryEntry? { Self.entry(at: url, in: entries) }
    nonisolated static func entry(at url: URL, in entries: [LibraryEntry]) -> LibraryEntry? {
        guard url.isFileURL else {
            guard let address = ServerAddress(url) else { return nil } // (the library knows no films from the web)
            let path = ServerAddress.path(url)
            return entries.first { $0.kind == .server && ServerAddress.path($0.url) == path && ServerAddress($0.url) == address }
        }
        let entries = entries.lazy.filter { $0.kind != .server }
        let path = url.standardizedFileURL.path
        return entries.first { $0.url.path == path } ?? entries.first { $0.url.standardizedFileURL.path == path }
    }

    @ObservationIgnored private var placesObserver: NSObjectProtocol?
    @ObservationIgnored private var placesPending = false
    @ObservationIgnored private var lookAgainSoon: [String: DispatchWorkItem] = [:]

    private func placesChanged() {
        guard !placesPending else { return }
        placesPending = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.placesPending = false
                self.updateProgress()
            }
        }
    }

    /// A disk was mounted (or renamed). One of the library's drives: it can play again at once, and
    /// its folders are looked through for new films, if the viewer wants that. Anything else: nothing to do.
    private func driveAppeared(_ url: URL) {
        guard let uuid = Volume(url: url)?.uuid else { return }
        lookAgainSoon[uuid]?.cancel() // macOS can say so more than once
        let work = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.lookAgainSoon[uuid] = nil
                let scan = Preferences.shared.lookWhenConnected
                self.box.run({ library -> Int64? in
                    try library.refreshDrives() // a new name is noticed
                    return try library.driveID(uuid: uuid)
                }) { [weak self] found in
                    guard let self, let id = found ?? nil else { return }
                    reload() // its films can play now ("Play when it's connected" too)
                    guard scan else { return }
                    listed(CloudDrive.holding(url.path) == nil ? [] : drives.first { $0.id == id }?.folders.compactMap(\.url) ?? []) { [weak self] _ in
                        self?.box.run({ library in try library.refresh(drive: id).map(\.description) }) { [weak self] reports in
                            reports?.forEach { Trace.note("library: \($0)") }
                            self?.reload()
                        }
                    }
                }
            }
        }
        lookAgainSoon[uuid] = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1, execute: work)
    }

    var isEmpty: Bool { loaded && entries.isEmpty && drives.allSatisfy { $0.folders.isEmpty } }

    // MARK: Reading

    func reload(then done: (@MainActor () -> Void)? = nil) {
        box.run({ library in (try library.entries(), try library.drives(), try library.hiddenCount()) }) { [weak self] result in
            guard let self else { return }
            // Only what changed is replaced, so the window redraws only what changed.
            if let result {
                if result.0 != entries { entries = result.0 } else { updateProgress() }
                if result.1 != drives { drives = result.1 }
                if result.2 != hiddenCount { hiddenCount = result.2 }
            }
            if !loaded { loaded = true }
            leaveSectionIfGone()
            for looker in newFiles {
                looker.follow(drives.filter { NewFiles.Kind.of($0) == looker.kind }.flatMap(\.folders).compactMap(\.url?.path))
            }
            servers?.follow(drives)
            // "Play when it's connected": its drive is back.
            if let id = playWhenBack {
                if let entry = entries.first(where: { $0.id == id }) {
                    if entry.connected {
                        playWhenBack = nil
                        Trace.note("library: \(entry.title)'s drive is back; playing")
                        play(entry)
                    }
                } else {
                    playWhenBack = nil // the viewer removed it from the library meanwhile
                }
            }
            done?()
            bringNotes()
            fetchFromTMDB()
            previews.goOn(after: 6)
        }
    }

    /// Every folder looked through again (drives that are away are left as they are).
    func refresh(then done: (@MainActor () -> Void)? = nil) {
        listed(drives.flatMap(\.folders).compactMap { $0.address ?? $0.url }) { [weak self] _ in
            self?.box.run({ library in try library.refresh().count }) { [weak self] _ in
                self?.reload(then: done)
                self?.lookAtOldFiles()
            }
        }
    }

    @ObservationIgnored private var oldFilesTask: Task<Void, Never>?

    /// A library from before 1.4 learns what each file holds: one file at a time, with a rest between
    /// them, so nothing waits. Files on a network drive are left until their page opens, and those only in the
    /// cloud until they play.
    private func lookAtOldFiles() {
        guard oldFilesTask == nil else { return }
        box.run({ library in try library.withoutFacts() }) { [weak self] ids in
            guard let self, let ids, !ids.isEmpty, oldFilesTask == nil else { return }
            let network = Set(drives.filter(\.isNetwork).map(\.id))
            let todo = entries.filter { ids.contains($0.id) && $0.connected && !$0.isFar && !network.contains($0.driveID) }.map(\.id)
            guard !todo.isEmpty else { return }
            oldFilesTask = Task { [weak self] in
                for id in todo {
                    guard let box = self?.box, !Task.isCancelled else { return }
                    await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
                        box.run({ library in try library.lookAtFacts(id) }) { _ in done.resume() }
                    }
                    try? await Task.sleep(for: .milliseconds(200))
                }
                Trace.note("library: \(todo.count) files looked at for their picture and sound")
                self?.oldFilesTask = nil
                self?.reload()
            }
        }
    }

    /// Films, shows and Recently Added, worked out again when the library changes.
    private func organise() {
        let byTitle = { (a: LibraryEntry, b: LibraryEntry) in a.title.localizedStandardCompare(b.title) == .orderedAscending }
        // Each title once, by the file that stands for it.
        let versions = Dictionary(grouping: entries.filter { $0.group != nil }, by: \.titleID).mapValues(Versions.ordered)
        let newVersions = versions != versionsByTitle
        if newVersions { versionsByTitle = versions }
        let newPicks = pickVersions()
        if newPicks != picks { picks = newPicks }
        let extras = Dictionary(grouping: entries.filter { $0.extra != nil }) { $0.extra!.owner }.mapValues(Self.arranged)
        if extras != extrasByOwner { extrasByOwner = extras }
        let own = entries.filter { $0.extra == nil }, cards = own.filter { $0.group == nil || picks[$0.titleID]?.id == $0.id }
        let newFilms = cards.filter { $0.episode == nil }.sorted(by: byTitle)
        let newShows = Dictionary(grouping: cards.filter { $0.episode != nil }) { $0.title }
            .map { name, episodes in
                LibraryShow(name: name, episodes: episodes.sorted { $0.episode!.place < $1.episode!.place })
            }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        showsByName = Dictionary(newShows.map { ($0.name, $0) }, uniquingKeysWith: { first, _ in first })
        entriesByID = Dictionary(entries.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        peopleByID = nil
        var seenShows = Set<String>(), seenFilms = Set<Int64>()
        var recent: [LibraryEntry] = []
        for entry in own where recent.count < 18 {
            if entry.episode == nil { if seenFilms.insert(entry.titleID).inserted { recent.append(shown(entry)) }; continue }
            guard seenShows.insert(entry.title).inserted, let first = showsByName[entry.title]?.episodes.first else { continue }
            recent.append(first)
        }
        let changed = newFilms != films || newShows != shows
        if newFilms != films || newVersions { films = newFilms; filmList.take(newFilms.map(listed)) }
        if newShows != shows { shows = newShows; showList.take(newShows.map(ListedTitle.init(show:))) }
        if recent != recentlyAdded { recentlyAdded = recent }
        if changed {
            let shelves = GenreShelf.all(in: filmList.all + showList.all)
            if shelves != genres { genres = shelves }
            for (name, list) in genreLists { list.take(titles(ofGenre: name)) }
            updateMyList()
        }
        let lost = unplacedForTests?(entries) ?? Unplaced.all(in: entries)
        if lost != unplaced { unplaced = lost }
        if changed { sortSeries() }
        updateProgress()
        if changed { suggest() }
    }

    private func sortSeries() {
        let all = LibrarySeries.all(in: films, online: tmdbOn), byID = Dictionary(uniqueKeysWithValues: all.map { ($0.id, $0) })
        guard byID != seriesByID else { return }
        seriesByID = byID
        seriesOfFilm = Dictionary(all.flatMap { series in series.films.map { ($0.titleID, series.id) } }, uniquingKeysWith: { first, _ in first })
    }

    /// What's on My List and in the library, worked out again when either changes.
    func updateMyList() {
        let kept = ViewerMemory.myList, finder = kept.isEmpty ? nil : listedFinder
        var seen = Set<Page>(), titles: [ListedTitle] = []
        for item in kept.reversed() {
            guard let entry = finder?.find(item), seen.insert(page(of: entry)).inserted else { continue }
            var title = entry.episode == nil ? listed(entry) : ListedTitle(show: show(named: entry.title) ?? LibraryShow(name: entry.title, episodes: [entry]))
            title.added = item.added
            titles.append(title)
        }
        let entries = titles.map(\.entry)
        if seen != listed { listed = seen }
        if entries != myList { myList = entries }
        settleHome()
        myTitles.take(titles.sorted { $0.entry.title.localizedStandardCompare($1.entry.title) == .orderedAscending })
        myTitles.arrange()
    }

    func settleHome() {
        guard myListOnHome != myList, live.open == nil || myListOnHome.isEmpty == myList.isEmpty else { return }
        myListOnHome = myList
    }

    /// Home's rows that aren't simply there.
    func suggest(day: Int? = nil) {
        let today = day ?? Int((Date().timeIntervalSince1970 + Double(TimeZone.current.secondsFromGMT())) / 86_400)
        let underWay = Set(continueWatching.map(\.id)).union(progressByID.keys)
        let basis = SuggestionBasis(day: today, films: films, shows: shows, finished: finishedAt, underWay: underWay, onShow: [continueWatching, myList, recentlyAdded].map { $0.map(\.id) })
        guard basis != suggestedFrom else { return } // (a window that only came to the front)
        suggestedFrom = basis
        let titles = (filmList.all + showList.all).map { Suggestions.Title($0, finished: finishedAt, underWay: underWay) }
        let rows = Suggestions.rows(titles, onShow: [continueWatching, myList, recentlyAdded], day: today)
        if rows != suggested { suggested = rows }
    }

    /// The page of a genre: from its start whenever it's opened anew.
    func list(ofGenre name: String) -> TitleList {
        if let known = genreLists[name] { return known }
        let list = TitleList(.genre, name)
        list.take(titles(ofGenre: name))
        genreLists[name] = list
        arrange([list])
        return list
    }
    func forgetList(ofGenre name: String) { genreLists[name] = nil }

    /// The page of titles that's on screen, whose line and menus those are.
    var listOnShow: TitleList {
        if case .genre(let name)? = pages.last { return list(ofGenre: name) }
        return switch section { case .shows: showList; case .mine: myTitles; default: filmList }
    }

    private func arrange(_ lists: [TitleList]) {
        for list in lists { list.arrange(watched: watchedIDs, underWay: Set(progressByID.keys), lastWatched: lastSeen) }
    }
    @ObservationIgnored private(set) var lastSeen: [Int64: Double] = [:]

    /// Continue Watching, each card's progress line and tick, and each show's next episode, from
    /// where the viewer stopped and what they finished: read from what Tunnel kept, by each file's
    /// name and size, without asking any drive.
    private func updateProgress() {
        // Another file stands for its title now: the viewer began with it, or chose it.
        if pickVersions().mapValues(\.id) != picks.mapValues(\.id) { return organise() }
        let places = ViewerMemory.places(), ticks = ViewerMemory.watched
        var progress: [Int64: Double] = [:]
        var lastWatched: [Int64: Double] = [:] // when, for Continue Watching's order
        var finished: [Int64: Double] = [:]
        for entry in entries {
            let key = Self.memoryKey(entry)
            if let when = ticks[key] { finished[entry.id] = when }
            guard let place = places[key], place.duration > 0 else { continue }
            progress[entry.id] = place.time / place.duration
            lastWatched[entry.id] = place.saved
        }
        // A film is watched whichever of its files was, and a place in another from before that is over.
        var carried: [Int64: (time: Double, duration: Double)] = [:]
        for (number, files) in versionsByTitle {
            let done = files.compactMap { finished[$0.id] }.max()
            if let done { for file in files { finished[file.id] = done; if lastWatched[file.id] ?? .infinity < done { (progress[file.id], lastWatched[file.id]) = (nil, nil) } } }
            guard let pick = picks[number], let last = files.filter({ progress[$0.id] != nil }).max(by: { lastWatched[$0.id]! < lastWatched[$1.id]! }),
                  last.id != pick.id, lastWatched[last.id]! > lastWatched[pick.id] ?? 0, Versions.isSameLength(last, pick), let place = places[Self.memoryKey(last)] else { continue }
            (progress[pick.id], lastWatched[pick.id], carried[pick.id]) = (progress[last.id], lastWatched[last.id], (place.time, place.duration))
        }
        self.carried = carried
        // Each show's next episode. It waits in Continue Watching when nothing of the show is under
        // way and the viewer finished an episode since they last set it aside.
        let setAside = ViewerMemory.upNextSetAside
        var nextUp: [String: Int64] = [:]
        var upNext = Set<Int64>()
        for show in shows {
            let episodes = show.episodes
            if let current = episodes.filter({ progress[$0.id] != nil }).max(by: { lastWatched[$0.id] ?? 0 < lastWatched[$1.id] ?? 0 }) {
                nextUp[show.name] = current.id
                continue
            }
            let latest = episodes.indices.filter { finished[episodes[$0].id] != nil }
                .max { finished[episodes[$0].id] ?? 0 < finished[episodes[$1].id] ?? 0 }
            // (The specials aren't what comes after the last season, unless the viewer is watching them.)
            let inSpecials = latest.map { episodes[$0].episode?.season == 0 } ?? false
            if let latest, let next = episodes[(latest + 1)...].first(where: { finished[$0.id] == nil && ($0.episode?.season != 0 || inSpecials) }) {
                nextUp[show.name] = next.id
                let when = finished[episodes[latest].id] ?? 0
                if when > max(setAside[show.name] ?? 0, setAside[show.nameInFiles] ?? 0) {
                    upNext.insert(next.id)
                    lastWatched[next.id] = when
                }
            } else {
                nextUp[show.name] = (episodes.first { finished[$0.id] == nil } ?? episodes.first)?.id
            }
        }
        // The next film of a series waits there too, for a while after the one before it.
        for series in seriesByID.values {
            let next = series.next(finished: finished, lastSeen: lastWatched) { progress[$0.id] != nil }
            guard let when = series.suggests(next, finished: finished, setAside: setAside[series.memoryKey] ?? 0) else { continue }
            upNext.insert(next.film.id)
            lastWatched[next.film.id] = when
        }
        let carryOn = (films + shows.flatMap(\.episodes)).filter { progress[$0.id] != nil || upNext.contains($0.id) }
            .sorted { (lastWatched[$0.id] ?? 0, $1.id) > (lastWatched[$1.id] ?? 0, $0.id) } // most recently watched first
        let watched = Set(finished.keys)
        if progress != progressByID { progressByID = progress }
        if watched != watchedIDs { watchedIDs = watched }
        if nextUp != nextUpByShow { nextUpByShow = nextUp }
        if upNext != upNextIDs { upNextIDs = upNext }
        if carryOn != continueWatching { continueWatching = carryOn }
        finishedAt = finished
        lastSeen = finished.merging(lastWatched) { max($0, $1) }
        arrange([filmList, showList, myTitles] + genreLists.values)
    }

    /// How Tunnel's memory knows a film: by its file's name and size.
    private static func memoryKey(_ entry: LibraryEntry) -> String {
        ViewerMemory.key(name: entry.url.lastPathComponent, size: entry.size)
    }

    /// A show by its name, or by the one its files have: its name changes once its details are found.
    func show(named name: String) -> LibraryShow? { showsByName[name] ?? shows.first { $0.episodes.contains { $0.lookup.title == name } } }
    func entry(_ id: Int64) -> LibraryEntry? { entriesByID[id] }

    // MARK: Versions and extras

    /// The file that stands for a title, whichever of its files is asked about.
    func shown(_ entry: LibraryEntry) -> LibraryEntry { picks[entry.titleID] ?? entry }
    /// The film a page shows.
    func film(_ id: Int64) -> LibraryEntry? { entriesByID[id].flatMap { $0.extra == nil ? shown($0) : nil } }
    /// All the files of a title, the best first: mostly one.
    func versions(of entry: LibraryEntry) -> [LibraryEntry] { versionsByTitle[entry.titleID] ?? [entry] }
    func listed(_ film: LibraryEntry) -> ListedTitle { ListedTitle(film: film, files: versions(of: film)) }
    var listedFinder: ListedFinder { ListedFinder(films: films, shows: shows, files: versions(of:)) }

    private func pickVersions() -> [Int64: LibraryEntry] {
        guard !versionsByTitle.isEmpty else { return [:] }
        let places = ViewerMemory.places(), ticks = ViewerMemory.watched, liked = ViewerMemory.likedVersions
        var memory = Versions.Memory(chosen: ViewerMemory.chosenVersions)
        return versionsByTitle.mapValues { files in
            (memory.left, memory.finished) = ([:], [:])
            for file in files {
                let key = Self.memoryKey(file)
                (memory.left[file.id], memory.finished[file.id]) = (places[key]?.saved, ticks[key])
            }
            memory.liked = files[0].episode == nil ? nil : liked[files[0].lookup.key]
            return Versions.pick(files, memory)
        }
    }

    /// The Version menu: Play starts this one from now on.
    func choose(version file: LibraryEntry) {
        ViewerMemory.chooseVersion(file, among: versions(of: file))
        Trace.note("library: another version of “\(file.title)” chosen")
        updateProgress()
        lookAtFacts(file)
    }

    func extras(of entry: LibraryEntry) -> [LibraryEntry] { extrasByOwner[entry.episode == nil ? .film(entry.titleID) : .show(entry.title)] ?? [] }

    /// By what they are, then by name; one that lies beside two versions of its film once, where it can play.
    private static func arranged(_ extras: [LibraryEntry]) -> [LibraryEntry] {
        var seen = Set<String>()
        return extras.sorted { a, b in
            if a.extra!.kind != b.extra!.kind { return a.extra!.kind.rawValue < b.extra!.kind.rawValue }
            let order = a.title.localizedStandardCompare(b.title)
            return order == .orderedSame ? (a.canPlay ? 0 : 1, a.id) < (b.canPlay ? 0 : 1, b.id) : order == .orderedAscending
        }.filter { extra in
            seen.insert("\(extra.extra!.kind)|\(TMDB.normalized(extra.title))|\(extra.duration.map { Int($0 / 4) } ?? 0)").inserted
        }
    }

    /// How far the viewer got (0 to 1), while it's worth carrying on.
    func progress(_ entry: LibraryEntry) -> Double? { progressByID[entry.id] }

    /// Watched to the credits, or marked watched.
    func isWatched(_ entry: LibraryEntry) -> Bool { watchedIDs.contains(entry.id) }

    /// A card in Continue Watching that is a show's next episode, not one under way.
    func isUpNext(_ entry: LibraryEntry) -> Bool { upNextIDs.contains(entry.id) }

    /// The episode a show's page and menu offer to play.
    func nextUp(in show: LibraryShow) -> LibraryEntry? {
        nextUpByShow[show.name].flatMap { id in show.episodes.first { $0.id == id } } ?? show.episodes.first
    }

    /// The other films the viewer has of a film's series, in the order they came out.
    func series(of film: LibraryEntry) -> [LibraryEntry] {
        series(with: film)?.films.filter { $0.titleID != film.titleID && $0.lookup.key != film.lookup.key } ?? []
    }

    /// Someone in the credits, and their films and shows here.
    func person(_ id: String) -> PersonInLibrary? { people[id] }

    /// People whose name holds these words, those in most titles first.
    func people(named text: String) -> [PersonInLibrary] {
        people.values.filter { $0.credit.name.localizedStandardContains(text) }
            .sorted { ($0.titles.count, $1.credit.name) > ($1.titles.count, $0.credit.name) }
    }

    private var people: [String: PersonInLibrary] {
        if let peopleByID { return peopleByID }
        var found: [String: PersonInLibrary] = [:]
        for title in films + shows.map({ $0.episodes[0] }) {
            func note(_ credit: Credit, _ role: String?) {
                var person = found[credit.id] ?? PersonInLibrary(credit: credit)
                if person.credit.picture == nil, credit.picture != nil { person.credit = credit }
                if let i = person.titles.firstIndex(where: { $0.entry.id == title.id }) {
                    if let role { person.titles[i].role = [person.titles[i].role, role].compactMap { $0 }.joined(separator: ", ") }
                } else {
                    person.titles.append((title, role))
                }
                found[credit.id] = person
            }
            for credit in title.info.directors { note(credit, title.episode == nil ? "Director" : "Creator") }
            for credit in title.info.cast { note(credit, credit.role) }
        }
        for id in found.keys { found[id]!.titles.sort { ($0.entry.year ?? 0, $1.entry.title) > ($1.entry.year ?? 0, $0.entry.title) } }
        peopleByID = found
        return found
    }

    /// A page is open: its file's picture and sound are read now, if they never were.
    func lookAtFacts(_ entry: LibraryEntry) {
        guard entry.facts?.version != FileFacts.version, entry.connected, !entry.missing, !entry.isFar else { return }
        box.run({ library in try library.lookAtFacts(entry.id) }) { [weak self] new in if new == true { self?.reload() } }
    }

    func entries(on drive: Int64) -> [LibraryEntry] {
        entries.filter { $0.driveID == drive }
    }

    func entries(inFolder id: Int64) -> [LibraryEntry] {
        guard let folder = folder(id) else { return [] }
        return entries.filter { $0.driveID == folder.driveID && folder.holds($0.path) }
    }

    /// What a drive's or a folder's page shows: its films by title, then one card for each show.
    func cards(for items: [LibraryEntry]) -> [LibraryEntry] {
        // (Of a film with two files here, the one that stands for it, or the better one.)
        let own = items.filter { $0.extra == nil }, here = Set(own.map(\.id))
        let films = own.filter { $0.episode == nil && ($0.group == nil || $0.id == (here.contains(shown($0).id) ? shown($0) : versions(of: $0).first { here.contains($0.id) })?.id) }
            .sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
        var seen = Set<String>()
        let shows = own.filter { $0.episode != nil }
            .sorted { a, b in
                if a.title != b.title { return a.title.localizedStandardCompare(b.title) == .orderedAscending }
                return a.episode!.place < b.episode!.place
            }
            .filter { seen.insert($0.title).inserted }
        return films + shows
    }

    func folder(_ id: Int64) -> FolderSummary? {
        drives.lazy.flatMap(\.folders).first { $0.id == id }
    }

    @ObservationIgnored private var titlesBefore: [Int64: [Int64]] = [:]

    /// The sidebar's drive or folder is gone (the viewer removed it): back to Home.
    private func leaveSectionIfGone() {
        switch section {
        case .drive(let id)? where !drives.contains(where: { $0.id == id && !$0.folders.isEmpty }): section = .home
        case .folder(let id)? where folder(id) == nil: section = .home
        default: break
        }
        // The page of something that has left the library closes. (A film's stays while another file of it is there.)
        let left = pages.compactMap { page in
            switch page {
            case .film(let id): (film(id) ?? titlesBefore[id]?.lazy.compactMap { self.film($0) }.first).map { Page.film($0.titleID) }
            case .show(let name): show(named: name) == nil ? nil : page
            case .person(let id): person(id) == nil ? nil : page
            case .genre: page
            case .series(let id): series(id).map { .series($0.id) }
            }
        }
        if left != pages { pages = left }
        titlesBefore = versionsByTitle.mapValues { $0.map(\.id) }
    }

    // MARK: Doing

    /// Plays a film or episode: `start` says whether it carries on where the viewer stopped (as their
    /// setting says, always for Resume, or never for Start Over).
    func play(_ entry: LibraryEntry, start: PlayStart = .usual) {
        if start != .beginning, entry.canPlay, let place = carried[entry.id] { ViewerMemory.remember(place.time, duration: place.duration, for: entry.url) }
        // The usual case: its drive is here and the file is where it was. Play at once, without
        // waiting for the library (which may be busy looking through a drive).
        // (A network drive is only asked away from the main thread, as the film opens.)
        // (Nor is any drive, D138: one that was asleep kept everything waiting. The film's window is there meanwhile.)
        guard entry.connected, entry.kind != .server || !entry.missing else { return look(for: entry, start: start) }
        guard asked.insert(entry.id).inserted else { return } // a second click, while it's being looked for
        let url = entry.url
        onAsked?(url)
        DispatchQueue.global(qos: .userInitiated).async {
            let isThere = NetworkOpening.isNeeded(url) || FileManager.default.fileExists(atPath: url.path)
            DispatchQueue.main.async { MainActor.assumeIsolated { [weak self] in
                self?.asked.remove(entry.id)
                if isThere { self?.onPlay?(url, start) } else { self?.look(for: entry, start: start) }
            } }
        }
    }

    /// A film that isn't where it was: where it is now, or what the viewer can do about it.
    private func look(for entry: LibraryEntry, start: PlayStart) {
        box.run({ library in try library.locate(entry.id) }) { [weak self] location in
            guard let self else { return }
            if case .ready(entry.url)? = location {} else { onNotThere?(entry.url) }
            guard let location else { return }
            switch location {
            case .ready(let url):
                onPlay?(url, start)
            case .driveAway(let drive):
                let title = entry.episode.map { "\(entry.title), \($0.code)" } ?? entry.title
                box.run({ library in (try library.driveFacts(for: entry.id), try library.link(for: entry.id)) }) { [weak self] found in
                    guard let self else { return }
                    connectProblem = nil
                    if entry.kind == .cloud, let cloud = CloudDrive.holding(entry.url.path) {
                        away = AwayItem(entry: entry, headline: "\(cloud.service == "iCloud Drive" ? "Turn on" : "Open") \(cloud.name) to play '\(title)'.",
                                        facts: Self.describe(found?.0, network: false), cloud: cloud)
                        return
                    }
                    if let address = ServerAddress(entry.url) {
                        away = AwayItem(entry: entry, headline: "'\(entry.drive)' isn’t answering, so '\(title)' can’t play yet.", facts: Self.describe(found?.0),
                                        server: (address, FilmServer.at(address).trouble?.words ?? "Check that it’s switched on, and that this Mac is online."))
                        return
                    }
                    away = AwayItem(entry: entry, headline: "Connect \(drive) to play '\(title)'.",
                                    facts: Self.describe(found?.0, network: found?.1 != nil), network: found?.1)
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

    /// Connecting to a network drive for the away page, and why it didn't work.
    private(set) var connecting = false
    private(set) var connectProblem: String?
    /// The page for connecting to a NAS or a shared folder is open.
    var askingForServer = false
    /// What it does there, for self-tests.
    @ObservationIgnored weak var connector: ServerConnector?
    /// What films can be added from now (D103): cloud services' folders and apps, and drives. (Their names; nothing looks inside.)
    var sourcesHere = SourcesHere()
    /// The page that says how to add a service this Mac doesn't have.
    var addingService: CloudService?
    @ObservationIgnored var servicePictures: [String: NSImage] = [:]

    /// Connected to a NAS: the viewer says which folder has their films.
    func connected(at places: [String]) {
        askingForServer = false
        let start = places.count == 1 ? places[0] : "/Volumes", known = start != "/Volumes"
        Task {
            try? await Task.sleep(for: .seconds(0.4)) // (its page closes first)
            chooseFolders(startingAt: URL(filePath: start, directoryHint: .isDirectory),
                          message: known ? "“\((start as NSString).lastPathComponent)” is connected. Choose the folder with your films, or press Add for all of it." : nil)
        }
    }

    // MARK: Servers (D97)

    /// "Server (SFTP or FTP)…": films from one the library may not know yet.
    func addFromServer(_ typed: String = "") { visit(ServerVisit(typed: typed)) }

    /// Another folder on a server of the library's, or one in place of `folder`.
    func chooseFolder(on server: ServerAddress, insteadOf folder: FolderSummary? = nil) {
        guard let folder, let address = folder.address else { return visit(ServerVisit(.add, on: server)) }
        visit(ServerVisit(.change(folder), on: server, from: folder.path.isEmpty ? address : address.deletingLastPathComponent()))
    }

    /// Asks for what a server wants the viewer to say, then goes on.
    func signIn(to server: ServerAddress, because why: WebProblem?, then: @escaping @MainActor () -> Void = {}) {
        let page = ServerVisit(.signIn, on: server, because: why)
        page.onSignedIn = { [weak self] in
            self?.visiting = nil
            self?.servers?.lookSoon()
            self?.reload()
            then()
        }
        visit(page)
    }

    private func visit(_ page: ServerVisit) {
        let wasOpen = away != nil || askingForServer || visiting != nil || addingService != nil
        (away, askingForServer, visiting, addingService) = (nil, false, nil, nil)
        page.onChosen = { [weak self, weak page] folder in
            self?.visiting = nil
            if case .change(let old)? = page?.purpose { self?.changeFolder(old.id, to: folder) } else { self?.addFolders([folder]) }
        }
        page.onNotKept = { [weak self] in
            self?.message = LibraryMessage(title: "macOS’s keychain didn’t take the password", detail: "Tunnel remembers it until you close it, and asks again next time.")
        }
        guard wasOpen else { visiting = page; return }
        Task { // (one page closes before the next opens)
            try? await Task.sleep(for: .seconds(0.4))
            visiting = page
        }
    }

    /// "Try Again" on the page that says a server isn't answering.
    private func connect(_ item: AwayItem, to server: ServerAddress) {
        (connecting, connectProblem) = (true, nil)
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let result = Result<Void, WebProblem> { () throws(WebProblem) in try FilmServer.at(server).asViewer { () throws(WebProblem) in try FilmServer.at(server).meet() } }
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard let self else { return }
                    self.connecting = false
                    guard self.away?.id == item.id else { return } // (the viewer closed the page meanwhile)
                    switch result {
                    case .success:
                        self.playWhenConnected(item.entry)
                        self.reload()
                    case .failure(let why) where why.needsViewer:
                        self.signIn(to: server, because: why) { [weak self] in self?.play(item.entry) }
                    case .failure(let why): self.connectProblem = why.words
                    }
                }
            }
        }
    }

    /// "Connect" on that page: macOS connects to the network drive, and the film plays.
    func connect(_ item: AwayItem) {
        if let server = item.server?.address, !connecting { return connect(item, to: server) }
        guard let network = item.network, !connecting else { return }
        (connecting, connectProblem) = (true, nil)
        NetworkConnection.connect(to: network.link, name: network.drive) { [weak self] problem in
            guard let self else { return }
            (connecting, connectProblem) = (false, problem)
            guard problem == nil, away?.id == item.id else { return } // (or the viewer closed the page meanwhile)
            box.run({ library in library.volume(forDrive: item.entry.driveID) != nil }) { [weak self] there in
                guard let self, there == true else { return } // Cancel in macOS's own window
                playWhenConnected(item.entry)
                reload()
            }
        }
    }

    /// "Last connected on 12 December · 210 MB drive · Movies/Film One (2024)".
    static func describe(_ facts: (lastSeen: Double, capacity: Int64, path: String)?, network: Bool = false) -> String {
        guard let facts else { return "" }
        var parts: [String] = []
        if facts.lastSeen > 0 {
            let date = Date(timeIntervalSince1970: facts.lastSeen)
            parts.append("Last connected on " + date.formatted(.dateTime.day().month(.wide)))
        }
        if facts.capacity > 0 || network { parts.append((facts.capacity > 0 ? sizeText(facts.capacity) + " " : "") + (network ? "network drive" : "drive")) }
        parts.append((facts.path as NSString).deletingLastPathComponent)
        return parts.filter { !$0.isEmpty }.joined(separator: " · ")
    }

    /// Films and shows whose title, story or genre has the search text.
    var searchResults: [LibraryEntry] {
        let text = searchText.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else { return [] }
        func matches(_ entry: LibraryEntry) -> Bool {
            entry.title.localizedStandardContains(text) || (entry.info.series ?? "").localizedStandardContains(text) || (entry.plot ?? "").localizedStandardContains(text)
                || (entry.showPlot ?? "").localizedStandardContains(text)
                || entry.genres.contains { $0.localizedStandardContains(text) }
                || (entry.info.directors + entry.info.cast).contains { $0.name.localizedStandardContains(text) }
        }
        let found = films.filter(matches) + shows.map { $0.episodes[0] }.filter(matches)
        return found.filter { $0.title.localizedStandardContains(text) } + found.filter { !$0.title.localizedStandardContains(text) }
    }

    func addFolders(_ urls: [URL], then done: (@MainActor () -> Void)? = nil) {
        guard !urls.isEmpty else { return }
        activity = urls.count == 1 ? "Adding “\(FolderSummary.name(of: urls[0]))”…" : "Adding \(urls.count) folders…"
        listed(urls, joining: true) { [weak self] troubles in
            let urls = urls.filter { troubles[$0] == nil } // (a server's folder that can't be seen doesn't join)
            self?.tell(of: troubles)
            self?.box.run({ library in urls.map { url in (try? library.addFolder(url))?.description ?? "couldn't add \(url.path)" } }) { [weak self] reports in
                guard let self else { return }
                reports?.forEach { Trace.note("library: \($0)") }
                activity = nil
                reload(then: done)
            }
        }
    }

    // MARK: Cloud folders (D88)

    /// Runs `then` once the folders among these that are in the cloud or on a server have been gone through: a service
    /// brings in each list of files the first time it's asked for, and the library's queue mustn't wait for that.
    private func listed(_ folders: [URL], joining: Bool = false, then: @escaping @MainActor ([URL: WebProblem]) -> Void) {
        let clouds = folders.filter(\.isFileURL).map { $0.resolvingSymlinksInPath() }.filter { CloudDrive.holding($0.path) != nil }
        let servers = folders.filter { !$0.isFileURL }
        guard !clouds.isEmpty || !servers.isEmpty else { return then([:]) }
        DispatchQueue.global(qos: .userInitiated).async {
            clouds.forEach(CloudDrive.list)
            let troubles = servers.reduce(into: [URL: WebProblem]()) { $0[$1] = ServerDrive.look(through: $1, joining: joining) }
            DispatchQueue.main.async { MainActor.assumeIsolated { then(troubles) } }
        }
    }

    /// The viewer asked for a server's folder, and it couldn't be looked through.
    private func tell(of troubles: [URL: WebProblem]) {
        guard let (folder, why) = troubles.first else { return }
        if why.needsViewer, let server = ServerAddress(folder) {
            return signIn(to: server, because: why) { [weak self] in self?.servers?.lookSoon() }
        }
        message = LibraryMessage(title: "“\(FolderSummary.name(of: folder))” couldn’t be looked through", detail: why.words)
    }

    /// The viewer opened a film that was only in the cloud: what's in it is known now.
    func learn(_ contents: Library.Contents, at url: URL) {
        guard let entry = entry(at: url), entry.facts?.version != FileFacts.version else { return }
        box.run({ library in try library.learn(contents, of: entry.id) }) { [weak self] new in if new == true { self?.reload() } }
    }

    /// The viewer's own NFO files that are only in the cloud are brought in (they're small), and read then.
    private func bringNotes() {
        guard drives.contains(where: \.isCloud) else { return }
        box.run({ library in library.takeNotesAway() }) { [weak self] files in
            guard let self else { return }
            let files = (files ?? []).filter { self.notesTried.insert($0).inserted }
            guard !files.isEmpty else { return }
            Task { [weak self] in
                let here = await withTaskGroup(of: String?.self) { group in
                    for file in files { group.addTask { await CloudFile.bring(file) ? file : nil } }
                    return await group.reduce(into: [String]()) { if let file = $1 { $0.append(file) } }
                }
                Trace.note("library: \(here.count) of \(files.count) NFO files brought in from the cloud")
                guard !here.isEmpty else { return }
                self?.box.run({ library in try library.lookBeside(here) }) { [weak self] _ in self?.reload() }
            }
        }
    }
    @ObservationIgnored private var notesTried = Set<String>()

    /// The cloud folders whose files could be seen at the last look.
    @ObservationIgnored private var cloudsHere: Set<String>?
    /// Set while a look is under way: one service that doesn't answer mustn't pile them up.
    @ObservationIgnored private var lookingAtClouds = false
    @ObservationIgnored private var cloudClock: Timer?
    @ObservationIgnored private var cloudsUntil = Date.distantPast
    @ObservationIgnored private var cloudObservers: [NSObjectProtocol] = []

    /// A cloud service's app opening or closing brings its files, or takes them away, a few seconds later.
    private func watchClouds() {
        for name in [NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification] {
            cloudObservers.append(NSWorkspace.shared.notificationCenter.addObserver(forName: name, object: nil, queue: .main) { [weak self] note in
                let app = (note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)?.bundleIdentifier
                guard CloudDrive.isServiceApp(app) else { return }
                MainActor.assumeIsolated { self?.lookForClouds() }
            })
        }
        cloudObservers.append(NotificationCenter.default.addObserver(forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.lookForClouds(for: 1)
                Task { await self?.lookForSources() }
            }
        })
        Task { await lookForSources() }
    }

    /// Looks every second, for so long, whether a cloud folder's files have come or gone.
    func lookForClouds(for seconds: Double = 120) {
        guard drives.contains(where: { $0.isCloud && !$0.folders.isEmpty }) else { return }
        cloudsUntil = max(cloudsUntil, Date().addingTimeInterval(seconds))
        seeClouds()
        guard cloudClock == nil else { return }
        cloudClock = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.seeClouds()
                guard Date() > self.cloudsUntil else { return }
                self.cloudClock?.invalidate()
                self.cloudClock = nil
                self.stopWaitingForCloud()
            }
        }
    }

    private func stopWaitingForCloud() {
        guard waitingForCloud != nil else { return }
        waitingForCloud = nil
        activity = nil
    }

    private func seeClouds() {
        guard !lookingAtClouds else { return }
        lookingAtClouds = true
        let before = cloudsHere ?? Set(drives.filter { $0.isCloud && $0.connected }.compactMap(\.url?.path))
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in // (one that's just opening may be slow to answer)
            let here = Set(CloudDrive.inUse().map(\.path))
            DispatchQueue.main.async { [weak self] in
                MainActor.assumeIsolated {
                    guard let self else { return }
                    self.lookingAtClouds = false
                    self.cloudsHere = here
                    guard here != before else { return }
                    Trace.note("library: cloud folders here now: \(here.count), before: \(before.count)")
                    if let waiting = self.waitingForCloud, here.contains(waiting) { self.stopWaitingForCloud() }
                    here.subtracting(before).forEach { self.driveAppeared(URL(filePath: $0, directoryHint: .isDirectory)) }
                    if !before.isSubset(of: here) { self.reload() }
                }
            }
        }
    }

    /// "Open Google Drive" on the away page: opens the service's app, and plays the film once its files are there.
    @ObservationIgnored private var waitingForCloud: String?
    func openCloud(_ item: AwayItem) {
        guard let cloud = item.cloud else { return }
        cloud.openApp()
        playWhenConnected(item.entry)
        waitingForCloud = cloud.path
        activity = "Waiting for \(cloud.name)…"
        lookForClouds()
    }

    /// For self-tests, instead of macOS's window for choosing folders.
    static var chooserStandIn: ((URL?) -> [URL])?

    func chooseFolders(startingAt folder: URL? = nil, message: String? = nil) {
        if let server = folder.flatMap(ServerAddress.init) { return chooseFolder(on: server) }
        if let choose = Self.chooserStandIn { return addFolders(choose(folder)) }
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = true
        panel.directoryURL = folder
        panel.prompt = "Add"
        panel.message = message ?? "Choose folders with films or shows. Tunnel never moves or changes a file."
        if panel.runModal() == .OK { addFolders(panel.urls) }
    }

    /// Dropped onto the window: folders join the library, files play now.
    func drop(_ urls: [URL]) {
        let folders = urls.filter { (try? $0.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true }
        addFolders(folders)
        urls.filter { !folders.contains($0) }.forEach { onPlay?($0, .usual) }
    }

    // MARK: Drives and folders (the viewer's choice; Tunnel never touches a file)

    /// Looks through a drive's folders again.
    func lookAgain(_ drive: DriveSummary, then done: (@MainActor () -> Void)? = nil) {
        activity = "Looking through “\(drive.name)”…"
        listed(drive.folders.compactMap { $0.address ?? $0.url }) { [weak self] troubles in
            self?.tell(of: troubles)
            self?.box.run({ library in try library.refresh(drive: drive.id).map(\.description) }) { [weak self] reports in
                guard let self else { return }
                reports?.forEach { Trace.note("library: \($0)") }
                activity = nil
                reload(then: done)
            }
        }
    }

    /// Looks through one folder again.
    func lookAgain(_ folder: FolderSummary, then done: (@MainActor () -> Void)? = nil) {
        activity = "Looking through “\(folder.name)”…"
        listed([folder.address ?? folder.url].compactMap { $0 }) { [weak self] troubles in
            self?.tell(of: troubles)
            self?.box.run({ library in try library.scan(folder: folder.id).description }) { [weak self] report in
                guard let self else { return }
                if let report { Trace.note("library: \(report)") }
                activity = nil
                reload(then: done)
            }
        }
    }

    /// Asks first, then takes the folder and its films out of the library (the files stay).
    func askToRemove(_ folder: FolderSummary) {
        let drive = drives.first { $0.id == folder.driveID }
        let what = Self.describe(entries(inFolder: folder.id))
        confirm("Remove “\(folder.name)” from your library?",
                (what.isEmpty ? "Nothing from it is in your library yet." : "\(what) from it will leave Tunnel.")
                + " The files stay \(drive?.isThisMac == true ? "on your Mac" : drive?.isCloud == true ? "in \(drive!.name)" : "on “\(drive?.name ?? "the drive")”"). Tunnel never deletes anything.",
                button: "Remove") { [weak self] in self?.removeFolder(folder.id) }
    }

    /// Asks first, then takes the drive, its folders and their films out of the library.
    func askToRemove(_ drive: DriveSummary) {
        let what = Self.describe(entries(on: drive.id))
        confirm("Remove “\(drive.name)” from your library?",
                (what.isEmpty ? "Its folders will leave Tunnel." : "Its folders and the \(what) from them will leave Tunnel.")
                + " Nothing \(drive.isCloud ? "in \(drive.name)" : drive.isServer ? "on the server" : "on the drive") is deleted. If you add it again, Tunnel remembers where you stopped.",
                button: "Remove") { [weak self] in self?.removeDrive(drive.id) }
    }

    /// Items that left the library take their pictures and previews with them.
    private func forgetPictures(_ ids: [Int64]) {
        pictures.forget(ids)
        previews.forget(ids)
    }

    func removeFolder(_ id: Int64, then done: (@MainActor () -> Void)? = nil) {
        box.run({ library in try library.removeFolder(id) }) { [weak self] gone in
            guard let self else { return }
            Trace.note("library: removed a folder, with \(gone?.count ?? 0) items")
            forgetPictures(gone ?? [])
            box.forgetInSpare()
            reload(then: done)
        }
    }

    func removeDrive(_ id: Int64, then done: (@MainActor () -> Void)? = nil) {
        box.run({ library in try library.removeDrive(id) }) { [weak self] gone in
            guard let self else { return }
            Trace.note("library: removed a drive, with \(gone?.count ?? 0) items")
            forgetPictures(gone ?? [])
            box.forgetInSpare()
            reload(then: done)
        }
    }

    /// "Change Folder…": the viewer picks the folder to use instead.
    func chooseNewPlace(for folder: FolderSummary) {
        if let server = folder.address.flatMap(ServerAddress.init) { return chooseFolder(on: server, insteadOf: folder) }
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.directoryURL = folder.url?.deletingLastPathComponent() ?? drives.first { $0.id == folder.driveID }?.url
        panel.prompt = "Use This Folder"
        panel.message = "Choose the folder to use instead of “\(folder.name)”. Films in both keep where you stopped."
        guard panel.runModal() == .OK, let url = panel.url else { return }
        changeFolder(folder.id, to: url)
    }

    func changeFolder(_ id: Int64, to url: URL, then done: (@MainActor () -> Void)? = nil) {
        activity = "Adding “\(FolderSummary.name(of: url))”…"
        listed([url], joining: true) { [weak self] troubles in
            guard troubles.isEmpty else { // (the old folder stays)
                self?.activity = nil
                self?.tell(of: troubles)
                return
            }
            self?.box.run({ library in try library.changeFolder(id, to: url) }) { [weak self] result in
                guard let self else { return }
                if let result {
                    Trace.note("library: \(result.report); \(result.gone.count) items left with the old folder")
                    forgetPictures(result.gone)
                }
                activity = nil
                reload(then: done)
            }
        }
    }

    func showInFinder(_ folder: FolderSummary) {
        guard let url = folder.url else { return }
        if folder.path.isEmpty { NSWorkspace.shared.open(url) } else { NSWorkspace.shared.activateFileViewerSelecting([url]) }
    }

    func showInFinder(_ drive: DriveSummary) {
        if let url = drive.url { NSWorkspace.shared.open(url) }
    }

    func showInFinder(_ entry: LibraryEntry) {
        guard entry.connected, !entry.missing else { return }
        NSWorkspace.shared.activateFileViewerSelecting([entry.url])
    }

    /// "Remove from Library" on a film, an episode or a whole show: hidden; Settings can put them back.
    /// With all its files, and with a film or a whole show what came with it: they'd stay behind as films of their own.
    func hide(_ items: [LibraryEntry], then done: (@MainActor () -> Void)? = nil) {
        let whole = items.filter { $0.extra == nil && ($0.episode == nil || items.count >= show(named: $0.title)?.episodes.count ?? .max) }
        let ids = Array(Set((items.flatMap(versions(of:)) + whole.flatMap { entry in entries.filter { $0.extra?.owner == (entry.episode == nil ? .film(entry.titleID) : .show(entry.title)) } }).map(\.id)))
        box.run({ library in for id in ids { try library.hide(id) } }) { [weak self] _ in self?.reload(then: done) }
    }

    /// Puts back everything the viewer removed from the library.
    func unhideAll(then done: (@MainActor () -> Void)? = nil) {
        box.run({ library in try library.unhideAll() }) { [weak self] _ in self?.reload(then: done) }
    }

    /// "Clear Continue Watching" in Settings: asks first, then forgets where the viewer stopped in everything.
    func askToClearContinueWatching() {
        confirm("Clear Continue Watching?", "Tunnel forgets where you stopped in every film and episode. Nothing else changes.",
                button: "Clear") { [weak self] in
            ViewerMemory.forgetAllPlaces()
            ViewerMemory.setUpNextAside(shows: self?.shows.map(\.name) ?? [])
            self?.updateProgress()
        }
    }

    /// "Remove from Continue Watching": forgets where the viewer stopped. For an episode, its show's
    /// next episode is set aside too, until the viewer finishes another.
    func forgetPlace(_ entry: LibraryEntry) {
        for file in versions(of: entry) { ViewerMemory.forgetPlace(name: file.url.lastPathComponent, size: file.size) }
        if entry.episode != nil { ViewerMemory.setUpNextAside(shows: [entry.title]) }
        else if let series = series(with: entry) { ViewerMemory.setUpNextAside(shows: [series.memoryKey]) }
        updateProgress()
    }

    /// "Mark as Watched" and "Mark as Unwatched", for a film, an episode or a whole show.
    func setWatched(_ items: [LibraryEntry], _ watched: Bool) {
        ViewerMemory.setWatched(watched, keys: items.flatMap(versions(of:)).map(Self.memoryKey))
        updateProgress()
    }

    /// "3 films and 12 episodes", "1 film", or nothing.
    static func describe(_ items: [LibraryEntry]) -> String {
        let own = items.filter { $0.extra == nil }
        let films = Set(own.filter { $0.episode == nil }.map(\.titleID)).count, episodes = Set(own.filter { $0.episode != nil }.map(\.titleID)).count
        var parts: [String] = []
        if films > 0 { parts.append(films == 1 ? "1 film" : "\(films) films") }
        if episodes > 0 { parts.append(episodes == 1 ? "1 episode" : "\(episodes) episodes") }
        return parts.joined(separator: " and ")
    }

    /// A question before something the viewer can't undo with a click.
    private func confirm(_ title: String, _ detail: String, button: String, then action: @escaping @MainActor () -> Void) {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = detail
        alert.alertStyle = .warning
        alert.addButton(withTitle: button).hasDestructiveAction = true
        alert.addButton(withTitle: "Cancel")
        if let window = NSApp.keyWindow, window.isVisible {
            alert.beginSheetModal(for: window) { response in
                MainActor.assumeIsolated { if response == .alertFirstButtonReturn { action() } }
            }
        } else if alert.runModal() == .alertFirstButtonReturn {
            action()
        }
    }

    /// "Remove…" in Settings: asks first. The switch goes off with it, or everything would come straight back.
    func askToForgetOnline() {
        confirm("Remove posters and details from the internet?", "Artwork, stories, casts and scores Tunnel fetched leave this Mac, and fetching them is switched off. Your own posters and NFO files stay.",
                button: "Remove") { [weak self] in
            self?.tmdbOn = false
            self?.forgetTMDB()
        }
    }

    // MARK: Posters and details online (D30, D43)

    /// Asks about the films and shows whose own files leave out a poster or a story, one at a
    /// time, in the background: TMDB, then TVmaze for shows and AniList for anime. Stops quietly
    /// when offline and tries again later.
    func fetchFromTMDB() {
        guard tmdbOn, tmdbAvailable, tmdbTask == nil, Date() >= askNoSooner else { return }
        var wanted: [String: (kind: TMDB.Kind, title: String, year: Int?, withYear: String?, seasons: [Int], anime: Bool)] = [:]
        var again: [String: Int] = [:] // found by an older Tunnel, which asked for less (TMDB.asks): once more
        var chosen: [String: Int] = [:]
        var unsure: Set<String> = [] // found by older rules, under another title or year: looked for once more
        var seasons: [String: Set<Int>] = [:] // all that a show has here: what comes replaces what was kept
        for entry in entries { if let season = entry.episode?.season { seasons[entry.lookup.key, default: []].insert(season) } }
        for entry in entries where !entry.missing && entry.match != .none {
            var needs = entry.episode == nil ? entry.poster == nil || entry.plot == nil : entry.showPoster == nil || entry.showPlot == nil
            if entry.info.cast.isEmpty || entry.info.scores.isEmpty { needs = true }
            if entry.episode == nil, entry.info.series != nil, entry.info.wholeSeries == nil { needs = true } // (its own files only name it)
            let lookup = entry.lookup, key = lookup.key
            if case .chosen(let id) = entry.match {
                chosen[key] = id
                if entry.tmdbID != id { needs = true }
            }
            guard needs || entry.asksForMore || entry.isUnsure else { continue }
            if entry.isUnsure { unsure.insert(key) } else if entry.asksForMore { again[key] = entry.tmdbID }
            if wanted[key] == nil {
                wanted[key] = (lookup.kind, lookup.title, lookup.year, lookup.withYear, seasons[key, default: []].sorted(), MediaName.parse(entry.url).looksLikeAnime)
            }
        }
        guard !wanted.isEmpty else { return fetchTheRest() }
        let againNow = again, unsureNow = unsure, known = again.merging(chosen) { _, chosen in chosen }
        box.run({ library in try library.tmdbAsked() }) { [weak self] asked in
            guard let self, tmdbOn, tmdbTask == nil, let asked else { return }
            let now = Date().timeIntervalSince1970
            let todo = wanted.filter { key, _ in
                // (A title missed before 1.8 is asked about once more, for a guess.)
                guard let before = asked[key], againNow[key] == nil, !unsureNow.contains(key), before.found || before.guessed else { return true }
                return now - before.fetched > (before.found ? TMDB.keepFor : TMDB.askAgainAfter)
            }
            guard !todo.isEmpty else { return fetchTheRest() }
            tmdbRun += 1
            let run = tmdbRun
            tmdbActivity = "Looking up posters and details…"
            tmdbTask = Task { [weak self] in
                var done = 0
                /// Something couldn't be reached: it's asked again in a while.
                var later = false
                /// What's found shows as it comes, not only once a long list is through.
                var shown = Date()
                for (key, item) in todo {
                    if Task.isCancelled { break }
                    do {
                        let answer: Online.Answer = if let id = known[key] {
                            .found(try await TMDB.details(item.kind, id: id, title: item.title, seasons: item.seasons))
                        } else {
                            try await Online.find(item.kind, title: item.title, year: item.year, withYear: item.withYear, seasons: item.seasons, anime: item.anime)
                        }
                        let details: TMDB.Details??
                        var guesses: [TMDB.Candidate] = []
                        switch answer {
                        case .found(let found): await Self.download(found); details = .some(found)
                        case .notFound(let likely): (details, guesses) = (.some(nil), likely)
                        case .unsure: (details, later) = (nil, true) // a backup couldn't be reached
                        }
                        if let details {
                            let guesses = guesses
                            await withCheckedContinuation { (resume: CheckedContinuation<Void, Never>) in
                                guard let self else { return resume.resume() }
                                self.box.run({ library in try library.keepTMDB(key, details, guesses: guesses) }) { _ in resume.resume() }
                            }
                        }
                        let source = if case .found(let found) = answer { found.source ?? "tmdb" } else { "" }
                        Trace.note("online: \(item.title): \(source.isEmpty ? "no clear match" : "found on \(source)")")
                    } catch {
                        Trace.note("online: stopped (\(error.localizedDescription)); trying again later")
                        later = true
                        break
                    }
                    done += 1
                    guard let self, run == tmdbRun else { return }
                    tmdbActivity = "Looking up posters and details: \(done) of \(todo.count)"
                    if Date().timeIntervalSince(shown) > 10 {
                        reload()
                        shown = Date()
                    }
                }
                guard let self, run == tmdbRun else { return }
                tmdbTask = nil
                tmdbActivity = nil
                if later { askLater() }
                reload()
                if !later { fetchTheRest() }
            }
        }
    }

    private func fetchTheRest() {
        fetchStills()
        fetchScores()
    }

    @ObservationIgnored private var stillsTask: Task<Void, Never>?
    /// The ones that didn't come, this time the app runs.
    @ObservationIgnored private var stillsMissed: Set<LibraryEntry.Still> = []

    /// Pictures for episodes that can't have a frame of their own yet, as they're in the cloud or on a server (D113):
    /// TMDB's, kept with its posters, four at a time. And the pictures the viewer chose that are due again (Artwork.swift).
    private func fetchStills() {
        guard tmdbOn, tmdbAvailable, stillsTask == nil else { return }
        let todo = Set(entries.filter { $0.connected && !$0.missing }.compactMap(\.still) + entries.flatMap(\.artToFetch)).subtracting(stillsMissed)
        guard !todo.isEmpty else { return }
        stillsTask = Task { [weak self] in
            try? FileManager.default.createDirectory(at: TMDB.pictures, withIntermediateDirectories: true)
            var left = todo.sorted { $0.name < $1.name }.makeIterator(), missed: Set<LibraryEntry.Still> = []
            await withTaskGroup(of: LibraryEntry.Still?.self) { group in
                func fetchNext() {
                    guard !Task.isCancelled, let still = left.next() else { return }
                    group.addTask {
                        guard let data = try? await TMDB.image(still.path, width: still.width), !Task.isCancelled else { return still }
                        return (try? data.write(to: TMDB.pictures.appendingPathComponent(still.name), options: .atomic)) == nil ? still : nil
                    }
                }
                for _ in 0..<4 { fetchNext() }
                while let one = await group.next() {
                    if let one { missed.insert(one) }
                    fetchNext()
                }
            }
            guard let self, !Task.isCancelled else { return }
            stillsTask = nil
            stillsMissed.formUnion(missed)
            if missed.count < todo.count { reload() }
        }
    }

    // MARK: Other sites' scores (MDBList.swift)

    /// The viewer's own MDBList key, if they gave one.
    private(set) var scoresKey = MDBList.savedKey()
    /// Why no scores come: MDBList doesn't accept the key any more.
    private(set) var scoresProblem: String?
    @ObservationIgnored private var scoresTask: Task<Void, Never>?
    @ObservationIgnored private var scoresNoSooner = Date.distantPast

    /// Tries a key and keeps it if MDBList knows it. Nil when it's kept, else why not.
    func useScoresKey(_ key: String) async -> String? {
        do { try await MDBList.check(key) } catch MDBList.Problem.wrongKey { return "MDBList doesn’t know this key. Copy it again from its preferences page." }
        catch MDBList.Problem.busy { return "MDBList says this key’s questions for today are used up. Try again tomorrow." }
        catch { return "MDBList couldn’t be reached. Try again in a while." }
        MDBList.save(key)
        (scoresKey, scoresProblem, scoresNoSooner) = (key, nil, .distantPast)
        fetchScores()
        return nil
    }

    func removeScoresKey() {
        MDBList.save(nil)
        (scoresKey, scoresProblem) = (nil, nil)
        scoresTask?.cancel()
        scoresTask = nil
        box.run({ library in try library.forgetScores() }) { [weak self] _ in self?.reload() }
        box.forgetInSpare()
    }

    /// Asks MDBList about the titles whose scores are missing or a week old, 200 at a time.
    private func fetchScores() {
        guard tmdbOn, let key = scoresKey, scoresProblem == nil, scoresTask == nil, Date() >= scoresNoSooner else { return }
        var ids: [TMDB.Kind: Set<Int>] = [:]
        for entry in entries where !entry.missing { if let id = entry.tmdbID { ids[entry.lookup.kind, default: []].insert(id) } }
        guard !ids.isEmpty else { return }
        box.run({ library in Set(try library.scoresKept().keys) }) { [weak self] kept in
            guard let self, let kept, scoresTask == nil, scoresKey == key else { return }
            var todo: [(kind: TMDB.Kind, ids: [Int])] = []
            for (kind, all) in ids {
                let missing = all.filter { !kept.contains("\(kind.rawValue)|\($0)") }.sorted()
                for start in stride(from: 0, to: missing.count, by: MDBList.batch) { todo.append((kind, Array(missing[start..<min(start + MDBList.batch, missing.count)]))) }
            }
            guard !todo.isEmpty else { return }
            scoresTask = Task { [weak self] in
                var found = 0
                for part in todo {
                    do {
                        let scores = try await MDBList.scores(part.kind, part.ids, key: key)
                        guard let self, !Task.isCancelled else { return }
                        found += scores.values.filter { !$0.isEmpty }.count
                        let named = Dictionary(uniqueKeysWithValues: scores.map { ("\(part.kind.rawValue)|\($0)", $1) })
                        await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
                            self.box.run({ library in try library.keepScores(named) }) { _ in done.resume() }
                        }
                    } catch {
                        guard let self, !Task.isCancelled else { return }
                        if case MDBList.Problem.wrongKey = error { scoresProblem = "MDBList doesn’t accept this key any more." }
                        let wait = if case MDBList.Problem.busy(let seconds) = error { max(seconds, 60) } else { Self.askAgainIn }
                        scoresNoSooner = Date() + wait
                        break
                    }
                }
                guard let self, !Task.isCancelled else { return }
                Trace.note("scores: \(found) titles")
                scoresTask = nil
                reload()
            }
        }
    }

    /// After something couldn't be reached, nothing is asked for a while: five minutes, or until the
    /// viewer asks. (Every look at the library may ask, and each round of asking ends in one.)
    @ObservationIgnored private var askNoSooner = Date.distantPast
    private static let askAgainIn: TimeInterval = 300

    private func askLater() {
        askNoSooner = Date() + Self.askAgainIn
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.askAgainIn + 1) { [weak self] in
            MainActor.assumeIsolated { self?.fetchFromTMDB() }
        }
    }

    // MARK: Fixing a wrong match

    /// The viewer's choice for a film or a show: one of TMDB's titles, none, or back to automatic. It's
    /// kept for good, and comes back with the film when its folder is removed and added again.
    /// False when TMDB couldn't be reached: then nothing changes.
    func setMatch(_ entry: LibraryEntry, _ match: TMDB.Match) async -> Bool {
        let key = entry.lookup.key
        var details: TMDB.Details?
        // On the page of titles to look at, this one stays, with what was said.
        if section == .needsALook, let item = answers[key]?.item ?? unplaced.first(where: { $0.id == key }) { answers[key] = .init(item: item, kind: .asking) }
        if case .chosen(let id) = match {
            let seasons = Set(entries.filter { $0.lookup.key == key }.compactMap { $0.episode?.season }).sorted()
            guard let found = try? await TMDB.details(entry.lookup.kind, id: id, title: entry.lookup.title, seasons: seasons) else {
                answers[key]?.kind = .failed
                return false
            }
            await Self.download(found)
            details = found
        }
        let kept = details
        let old = self.entry(entry.id)?.title ?? entry.title
        askNoSooner = .distantPast
        return await withCheckedContinuation { resume in
            box.run({ library in try library.choose(match, for: key, kept) }) { [weak self] done in
                guard let self, done != nil else { self?.answers[key]?.kind = .failed; return resume.resume(returning: false) }
                Trace.note("online: \(old): the viewer chose \(match)")
                reload {
                    // Said once the library has it, so its row shows the new poster and story at once.
                    switch match {
                    case .chosen: self.answers[key]?.kind = .placed(kept.map { $0.year.map { year in "\(kept!.title) (\(year))" } ?? kept!.title } ?? old)
                    case .none: self.answers[key]?.kind = .left
                    case .automatic: self.answers[key] = nil
                    }
                    // A show goes by its name: its page follows to the new one.
                    if entry.episode != nil, let new = self.entry(entry.id)?.title, new != old {
                        self.pages = self.pages.map { $0 == .show(old) ? .show(new) : $0 }
                    }
                    resume.resume(returning: true)
                }
            }
        }
    }

    /// Finds a title online that nothing was asked about yet, as its own files say all there is: for its pictures (Artwork.swift).
    func askAbout(_ entry: LibraryEntry) async throws {
        let entry = self.entry(entry.id) ?? entry, key = entry.lookup.key
        guard tmdbOn, entry.match == .automatic, entry.guesses == nil else { return }
        let seasons = Set(entries.filter { $0.lookup.key == key }.compactMap { $0.episode?.season }).sorted()
        guard case .found(let found) = try await Online.find(entry.lookup.kind, title: entry.lookup.title, year: entry.lookup.year, withYear: entry.lookup.withYear, seasons: seasons, anime: MediaName.parse(entry.url).looksLikeAnime),
              found.source == nil else { return }
        await Self.download(found)
        await withCheckedContinuation { resume in
            box.run({ library in try library.keepTMDB(key, found) }) { [weak self] _ in
                guard let self else { return resume.resume() }
                reload { resume.resume() }
            }
        }
    }

    /// Keeps the viewer's choice of a picture for a title, under each of the names it goes by (Artwork.swift).
    func chooseArt(_ kind: ArtKind, _ choice: ArtChoice?, _ keys: [String], then done: @escaping @MainActor (Bool) -> Void) {
        box.run({ library in try library.chooseArt(kind, choice, for: keys) }) { [weak self] kept in
            guard let self, kept != nil else { return done(false) }
            reload { done(true) }
        }
    }

    // MARK: Needs a Look (D102)

    /// The films and shows nobody online clearly knew by their names.
    private var unplaced: [Unplaced] = []
    /// What the viewer said about some of them since they opened the page: those stay on it, to be taken back.
    private(set) var answers: [String: Unplaced.Answer] = [:]
    /// Those left as they are with one click.
    private(set) var leftTogether: [Unplaced] = []

    /// Those that wait for the viewer: none while Tunnel isn't allowed online, as it can't place any then.
    var needsALook: [Unplaced] { tmdbOn && tmdbAvailable || unplacedForTests != nil ? unplaced : [] }
    /// Made-up ones, for the checks and pictures of the page.
    private var unplacedForTests: (([LibraryEntry]) -> [Unplaced])?
    func waitForTests(_ madeUp: (([LibraryEntry]) -> [Unplaced])?) {
        unplacedForTests = madeUp
        organise()
    }
    /// The page's rows: those, and the ones just answered, each where it was.
    var lookRows: [Unplaced] { (needsALook.filter { answers[$0.id] == nil } + answers.values.map(\.item)).sorted(by: Unplaced.comesFirst) }

    /// The guess is right: for a show, all its episodes at once.
    func sayYes(_ item: Unplaced, to guess: TMDB.Candidate) {
        Task { _ = await setMatch(item.entry, .chosen(guess.id)) }
    }

    /// They stay as their files have them, for good (home videos, say). "Fix the Match…" can still change that.
    func leave(_ items: [Unplaced]) {
        let keys = items.map(\.id)
        box.run({ library in for key in keys { try library.choose(.none, for: key) } }) { [weak self] done in
            guard let self, done != nil else { return }
            if section == .needsALook {
                for item in items { answers[item.id] = .init(item: item, kind: .left) }
                if items.count > 1 { leftTogether = items }
            }
            reload()
        }
    }

    /// Undo: they wait for the viewer again, with the guesses they had. Nothing is asked for that.
    func takeBack(_ items: [Unplaced]) {
        box.run({ library in
            for item in items {
                try library.choose(.automatic, for: item.id)
                try library.keepTMDB(item.id, nil, guesses: item.guesses)
            }
        }) { [weak self] done in
            guard let self, done != nil else { return }
            leftTogether = []
            reload { for item in items { self.answers[item.id] = nil } } // (its row never leaves the page)
        }
    }

    @ObservationIgnored private var tmdbRun = 0

    /// "Try Again": the titles nobody knew are asked about once more, now.
    func retryOnline() {
        guard tmdbOn else { return }
        tmdbRun += 1
        tmdbTask?.cancel()
        tmdbTask = nil
        tmdbActivity = nil
        askNoSooner = .distantPast
        box.run({ library in try library.forgetMisses() }) { [weak self] _ in self?.fetchFromTMDB() }
    }

    /// "112 of 130 films and shows have a poster", for Settings.
    var postersSummary: String {
        let total = films.count + shows.count
        let withPoster = films.filter { $0.poster != nil }.count + shows.filter { show in show.episodes.contains { $0.showPoster != nil } }.count
        return "\(withPoster) of \(total) \(total == 1 ? "film or show has" : "films and shows have") a poster"
    }

    /// A found film's or show's poster and backdrop, kept with the rest of what was sent.
    private nonisolated static func download(_ details: TMDB.Details) async {
        try? FileManager.default.createDirectory(at: TMDB.pictures, withIntermediateDirectories: true)
        for (path, kind, width) in [(details.posterPath, "poster", "w500"), (details.backdropPath, "backdrop", "w1280")] {
            let file = TMDB.picture(details, kind)
            guard let path, !FileManager.default.fileExists(atPath: file.path) else { continue }
            let data: Data?
            if details.source == nil {
                data = try? await TMDB.image(path, width: width)
            } else if let url = URL(string: path), url.scheme == "https" {
                data = try? await Online.data(from: url)
            } else {
                data = nil
            }
            try? data?.write(to: file, options: .atomic)
        }
        let logo = TMDB.picture(details, "logo")
        if !FileManager.default.fileExists(atPath: logo.path) {
            for path in details.logoPaths ?? [] {
                guard let data = try? await TMDB.image(path, width: "w500") else { break }
                guard LogoArt.isReadable(data) else { continue }
                try? data.write(to: logo, options: .atomic)
                break
            }
        }
        // Photos of its people, four at a time: with the rest, so opening a page asks nothing.
        var left = details.photographed.makeIterator()
        await withTaskGroup(of: Void.self) { group in
            func fetchNext() {
                while let person = left.next() {
                    guard let id = person.id, let path = person.photo else { continue }
                    let file = TMDB.pictures.appendingPathComponent(TMDB.photoName(id))
                    let made = (try? file.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
                    if let made, Date().timeIntervalSince(made) < 24 * 3600 { continue }
                    group.addTask { try? (try? await TMDB.image(path, width: "w185"))?.write(to: file, options: .atomic) }
                    return
                }
            }
            for _ in 0..<4 { fetchNext() }
            while await group.next() != nil { fetchNext() }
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
        tmdbRun += 1
        tmdbTask?.cancel()
        tmdbTask = nil
        tmdbActivity = nil
        stillsTask?.cancel()
        stillsTask = nil
        scoresTask?.cancel()
        scoresTask = nil
        box.run({ library in try library.forgetTMDB(before: nil); try library.forgetScores() }) { [weak self] _ in
            try? FileManager.default.removeItem(at: TMDB.pictures)
            self?.pictures.forgetArt()
            self?.reload(then: done)
        }
        box.forgetInSpare()
    }

    /// For the self-test: makes everything from TMDB look `seconds` older.
    func ageTMDBForTests(by seconds: Double, then done: @escaping @MainActor () -> Void) {
        box.run({ library in try library.store.run("UPDATE tmdb SET fetched = fetched - ?", seconds) }) { _ in done() }
    }

    /// For the self-test: makes titles found so far look as if a Tunnel before 1.1 had asked.
    func forgetCreditsForTests(then done: @escaping @MainActor () -> Void) {
        box.run({ library in try library.store.run("UPDATE tmdb SET json = json_remove(json, '$.sceneAfterCredits', '$.asked')") }) { _ in done() }
    }

    /// For the self-test: what an older Tunnel would have kept.
    func changeForTests(_ changes: [String], then done: @escaping @MainActor () -> Void) {
        box.run({ library in for change in changes { try library.store.run(change) } }) { _ in done() }
    }

    /// For the self-test: (found, not found).
    func tmdbCounts(then done: @escaping @MainActor ((found: Int, unknown: Int)) -> Void) {
        box.run({ library in try library.tmdbAsked() }) { asked in
            let values = Array((asked ?? [:]).values)
            done((values.filter(\.found).count, values.filter { !$0.found }.count))
        }
    }

}

extension Volume {
    /// External drives plugged in now, and network drives, to add films from (not the Mac's own
    /// hidden volumes, such as Recovery).
    static func pluggedIn() -> [Volume] {
        all().filter { volume in
            if volume.network != nil { return volume.url.path.hasPrefix("/Volumes/") }
            let values = try? volume.url.resourceValues(forKeys: [.volumeIsBrowsableKey, .volumeIsInternalKey, .volumeIsEjectableKey])
            return volume.url.path.hasPrefix("/Volumes/") && values?.volumeIsBrowsable == true
                && (values?.volumeIsInternal != true || values?.volumeIsEjectable == true)
        }
    }
}

/// The picture on each card: a frame from the film, made once and kept in the caches
/// folder, so a card keeps its picture while its drive is away; and the viewer's own posters
/// and backdrops. Each card asks for its own picture and gets it without the others redrawing;
/// files are read off the main thread, so scrolling never waits for a disk.
@MainActor
final class CardPictures {
    private let frames = NSCache<NSNumber, NSImage>()
    private let arts = NSCache<NSString, NSImage>()
    /// The colours of titles' pages (ArtTone.swift): small enough to keep them all.
    var tones: [String: ArtTone] = [:]
    /// And the light Home's banner throws (HomeGlow.swift): a third of a megabyte each, for the few that were up there.
    var glows: [String: NSImage] = [:]
    private var waiting: [Int64: [CheckedContinuation<NSImage?, Never>]] = [:]
    private var queued: [LibraryEntry] = []
    private var reader: Thumbnails?
    /// Films no frame could be made from (this time the app runs).
    private var cantMake = Set<Int64>()

    init() {
        frames.totalCostLimit = 192 << 20
        arts.totalCostLimit = 320 << 20
    }

    nonisolated static let folder: URL = {
        let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        let tests = ProcessInfo.processInfo.environment["TUNNEL_SELFTEST"] != nil
        return caches.appendingPathComponent("app.tunnel.Tunnel/\(tests ? "Pictures (tests\(ViewerMemory.testSpace))" : "Pictures")", isDirectory: true)
    }()

    /// The frame already in memory, so a card that comes back into view shows it at once.
    func cachedFrame(_ id: Int64) -> NSImage? { frames.object(forKey: NSNumber(value: id)) }

    /// An entry's frame: kept from before, else made from the film (one film at a time, so a big
    /// library doesn't open hundreds of files at once).
    func frame(for entry: LibraryEntry) async -> NSImage? {
        if let image = cachedFrame(entry.id) { return image }
        if let image = await Self.read(file(for: entry.id)) {
            keep(image, for: entry.id)
            return image
        }
        if let image = cachedFrame(entry.id) { return image } // made meanwhile, for another card
        guard entry.connected, !entry.missing, !entry.isFar, !cantMake.contains(entry.id) else { return nil }
        return await withCheckedContinuation { continuation in
            waiting[entry.id, default: []].append(continuation)
            guard waiting[entry.id]?.count == 1 else { return }
            queued.append(entry)
            next()
        }
    }

    /// Forgets the pictures of items that left the library: a new item may get the same number.
    func forget(_ ids: [Int64]) {
        guard !ids.isEmpty else { return }
        let gone = Set(ids)
        for id in gone { frames.removeObject(forKey: NSNumber(value: id)) }
        cantMake.subtract(gone)
        let folder = Self.folder
        DispatchQueue.global(qos: .utility).async {
            for id in gone {
                for name in ["\(id).jpg", "\(id)-thumb.jpg", "\(id)-poster.jpg", "\(id)-backdrop.jpg", "\(id)-wide.jpg", "\(id)-logo.png"] {
                    try? FileManager.default.removeItem(at: folder.appendingPathComponent(name))
                }
            }
        }
    }

    func forgetArt() {
        arts.removeAllObjects()
        (tones, glows) = ([:], [:])
    }

    /// A title's own artwork, cut to its letters and ready for a dark page (LogoArt).
    func logo(_ key: String, from source: URL?) async -> NSImage? {
        let cacheKey = Self.artKey(key + "-logo", source)
        if let image = arts.object(forKey: cacheKey) { return image }
        let kept = source?.path.hasPrefix(TMDB.pictures.path) == false ? Self.folder.appendingPathComponent(key.replacingOccurrences(of: "/", with: "-") + "-logo.png") : nil
        guard let source, let image = await LogoArt.read(source, kept: kept) else { return nil }
        arts.setObject(image, forKey: cacheKey, cost: Self.cost(image))
        return image
    }

    func cachedLogo(_ key: String, from source: URL?) -> NSImage? { arts.object(forKey: Self.artKey(key + "-logo", source)) }

    /// The widest picture of a film that's in memory, for its window while it opens (OpeningFilm.swift).
    func cachedWide(_ entry: LibraryEntry) -> NSImage? {
        let (key, source) = Backdrop.art(for: entry)
        return cachedArt(key + "-backdrop", from: source) ?? cachedArt(key + "-wide", from: source) ?? cachedArt("\(entry.id)-thumb", from: entry.thumb) ?? cachedFrame(entry.id)
    }

    /// The art already in memory, so a card shows it at once.
    func cachedArt(_ key: String, from source: URL?) -> NSImage? { arts.object(forKey: Self.artKey(key, source)) }

    /// One of the viewer's own pictures (or TMDB's), scaled down. The viewer's own are kept in the
    /// caches folder, so they stay while a drive is away. Read off the main thread: drives can be slow.
    func art(_ key: String, from source: URL?, longestSide: Int) async -> NSImage? {
        let cacheKey = Self.artKey(key, source)
        if let image = arts.object(forKey: cacheKey) { return image }
        // TMDB's pictures live in its own six-month store, and chosen ones beside the library; only the viewer's own art gets a kept copy.
        let keepCopy = !Artwork.isKept(source)
        let kept = Self.folder.appendingPathComponent(key.replacingOccurrences(of: "/", with: "-") + ".jpg")
        guard let image = await Self.readArt(source, kept: kept, keepCopy: keepCopy, longestSide: longestSide) else { return nil }
        arts.setObject(image, forKey: cacheKey, cost: Self.cost(image))
        return image
    }

    private static func artKey(_ key: String, _ source: URL?) -> NSString { (key + "|" + (source?.path ?? "-")) as NSString }

    private static func cost(_ image: NSImage) -> Int {
        guard let picture = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return 1 << 20 }
        return picture.bytesPerRow * picture.height
    }

    private func keep(_ image: NSImage, for id: Int64) {
        frames.setObject(image, forKey: NSNumber(value: id), cost: Self.cost(image))
    }

    private func file(for id: Int64) -> URL { Self.folder.appendingPathComponent("\(id).jpg") }

    /// A kept picture, decoded off the main thread.
    private nonisolated static func read(_ url: URL) async -> NSImage? {
        guard FileManager.default.fileExists(atPath: url.path), let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let picture = CGImageSourceCreateImageAtIndex(source, 0, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary)
        else { return nil }
        return NSImage(cgImage: picture, size: .zero)
    }

    nonisolated static func readArt(_ source: URL?, kept: URL, keepCopy: Bool, longestSide: Int) async -> NSImage? {
        var picture: CGImage?, found: CGImageSource?
        // (Only in the cloud: the kept copy is as good; without one it's brought in, being small.)
        var away = source.map { $0.isFileURL && CloudFile.isAway($0.path) } ?? false
        if away, let source, !FileManager.default.fileExists(atPath: kept.path) { away = await !CloudFile.bring(source.path) }
        let onServer = source.flatMap { $0.isFileURL ? nil : ServerDrive.item(at: $0) }
        if let source, !source.isFileURL {
            // (On a server the same, unless it's another picture by now.)
            if !FileManager.default.fileExists(atPath: kept.path) || onServer.map({ !ServerFiles.carries(kept, $0) }) == true {
                found = await ServerFiles.picture(source).flatMap { CGImageSourceCreateWithData($0 as CFData, nil) }
            }
        } else if let source, !away, FileManager.default.fileExists(atPath: source.path) { found = CGImageSourceCreateWithURL(source as CFURL, nil) }
        if let made = found {
            picture = CGImageSourceCreateThumbnailAtIndex(made, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true,
                                                                    kCGImageSourceThumbnailMaxPixelSize: longestSide,
                                                                    kCGImageSourceCreateThumbnailWithTransform: true,
                                                                    kCGImageSourceShouldCacheImmediately: true] as CFDictionary)
            if let picture, keepCopy {
                try? FileManager.default.createDirectory(at: kept.deletingLastPathComponent(), withIntermediateDirectories: true)
                if let destination = CGImageDestinationCreateWithURL(kept as CFURL, UTType.jpeg.identifier as CFString, 1, nil) {
                    CGImageDestinationAddImage(destination, picture, [kCGImageDestinationLossyCompressionQuality: 0.88] as CFDictionary)
                    CGImageDestinationFinalize(destination)
                }
                if let onServer { ServerFiles.mark(kept, as: onServer) }
            }
        }
        // The kept copy stands in while a drive is away (never for TMDB's own pictures), and only for a
        // picture that exists: with no poster at all, a card shows the one made from the film's frame.
        if picture == nil, source != nil, keepCopy, FileManager.default.fileExists(atPath: kept.path), let made = CGImageSourceCreateWithURL(kept as CFURL, nil) {
            picture = CGImageSourceCreateImageAtIndex(made, 0, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary)
        }
        return picture.map { NSImage(cgImage: $0, size: .zero) }
    }

    private func next() {
        guard reader == nil, !queued.isEmpty else { return }
        let entry = queued.removeFirst()
        guard entry.url.isFileURL, !CloudFile.isAway(entry.url.path) else { // it left this Mac meanwhile
            waiting.removeValue(forKey: entry.id)?.forEach { $0.resume(returning: nil) }
            return next()
        }
        let reader = Thumbnails(path: entry.url.path)
        self.reader = reader
        reader.picture(at: (entry.duration ?? 600) * 0.15) { [weak self] picture in
            guard let self else { return }
            var image: NSImage?
            if let picture {
                let made = NSImage(cgImage: picture, size: .zero)
                image = made
                keep(made, for: entry.id)
                let file = file(for: entry.id)
                DispatchQueue.global(qos: .utility).async { // written off the main thread
                    try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
                    if let destination = CGImageDestinationCreateWithURL(file as CFURL, UTType.jpeg.identifier as CFString, 1, nil) {
                        CGImageDestinationAddImage(destination, picture, [kCGImageDestinationLossyCompressionQuality: 0.85] as CFDictionary)
                        CGImageDestinationFinalize(destination)
                    }
                }
            } else {
                cantMake.insert(entry.id)
            }
            waiting.removeValue(forKey: entry.id)?.forEach { $0.resume(returning: image) }
            // Closing the film and its decoder can take a moment: not on the main thread.
            let finished = self.reader
            self.reader = nil
            DispatchQueue.global(qos: .utility).async { withExtendedLifetime(finished) {} }
            next()
        }
    }
}
