// Opening films: from Finder (Open With, double-click, drag onto the Dock
// icon), from File > Open, from the library, or by dropping them on its window.
import AppKit
import UniformTypeIdentifiers

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuItemValidation {
    private(set) var players: [PlayerWindowController] = []
    private var library: LibraryWindowController?
    private var settings: SettingsWindowController?
    private var whatsNew: WhatsNewWindowController?
    private(set) var openLink: OpenLinkWindowController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        if SelfTest.enabled { ViewerMemory.resetForTests() }
        if SelfTest.mode == "previews" { return PreviewTest.make(Array(CommandLine.arguments.dropFirst())) }
        if SelfTest.mode == "shaped" { return ShapedSoundTest.run(Array(CommandLine.arguments.dropFirst())) }
        if SelfTest.mode == "tv" { return TVTest.run(Array(CommandLine.arguments.dropFirst())) }
        NSApp.mainMenu = MainMenu.make()
        WhatsNew.shared.start() // (before the updater, whose first start would look like an older Tunnel's)
        Updates.shared.closeFilms = { [weak self] in self?.closeFilms() ?? true }
        Updates.shared.start() // in-app updates (D46): nothing goes out until the viewer agrees, or asks
        IntroList.shared.refresh() // IntroDB's list, if the viewer uses it and it's a week old
        // The skip length in Settings names the Playback menu's items and the media keys' buttons.
        NotificationCenter.default.addObserver(forName: Preferences.changed, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated {
                MainMenu.updateSkipTitles()
                NowPlaying.shared.updateSkipIntervals()
            }
        }
        // A file named on the command line opens straight away (handy for testing).
        for path in CommandLine.arguments.dropFirst() where !path.hasPrefix("-") {
            open(URL(fileURLWithPath: path))
        }
        DispatchQueue.main.async { [self] in
            if players.isEmpty, onTheWay.isEmpty, !NetworkOpening.isBusy { showLibrary() }
            if !SelfTest.inCorner { NSApp.activate() }
            if SelfTest.mode == "library", let library { SelfTest.library(library) }
            if SelfTest.mode == "library-demo", let library { SelfTest.libraryDemo(library) }
        }
    }

    func application(_ sender: NSApplication, open urls: [URL]) {
        for url in urls { open(url) }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    func applicationWillTerminate(_ notification: Notification) { try? FileManager.default.removeItem(at: ServerFiles.passing) }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag { showLibrary() }
        return true
    }

    /// Films on their way. Their windows are there already.
    private var onTheWay: [URL: OpeningFilm] = [:]

    /// The film's window comes at once (D138), and everything that may have to wait for a drive happens away from the
    /// main thread. Asked again meanwhile, or right after: it's the same film, and the same window.
    func open(_ url: URL, start: PlayStart = .usual) {
        guard expect(url, toOpen: true) else { return }
        Thread.detachNewThread {
            // (A film in the cloud or on a network drive takes longer, and says what it's waiting for.)
            let far = NetworkOpening.isNeeded(url)
            let result = far ? nil : Result<OpenedFilm, any Error> { try OpenedFilm(here: url.filmPath) }
            DispatchQueue.main.async { MainActor.assumeIsolated { [weak self] in
                guard let self, let way = onTheWay[url] else { return } // the viewer closed its window
                if let result { return open(url, opened: result, start: start) }
                NetworkOpening.open(url, over: way.window) { [weak self] result in
                    if self?.onTheWay[url] != nil { self?.open(url, opened: result, start: start) }
                } calledOff: { [weak self] in self?.dontExpect(url) }
            } }
        }
    }

    /// Shows a film's window before the film is open. False: it's opening already, or has just opened.
    @discardableResult private func expect(_ url: URL, toOpen: Bool = false) -> Bool {
        if let there = onTheWay[url] {
            there.window.makeKeyAndOrderFront(nil)
            return toOpen && opening.insert(url).inserted
        }
        if let player = players.last(where: { $0.model.url == url && $0.age < 3 }) {
            player.window?.makeKeyAndOrderFront(nil)
            return false
        }
        let entry = library?.model.entry(at: url)
        let way = OpeningFilm(url, picture: entry.flatMap { library?.model.pictures.cachedWide($0) }, shape: entry.flatMap(\.shape))
        way.onGiveUp = { [weak self] in
            guard let self else { return }
            onTheWay[url] = nil
            opening.remove(url)
            library?.model.previews.filmOpen = !players.isEmpty || !onTheWay.isEmpty
            NetworkOpening.giveUp(url)
            if players.isEmpty, onTheWay.isEmpty { showLibrary() }
        }
        onTheWay[url] = way
        if toOpen { opening.insert(url) }
        library?.model.previews.filmOpen = true
        WirelessSpeakers.shared.wake()
        way.show()
        return true
    }
    /// The window of a film that isn't open yet (for tests).
    var windowOnTheWay: NSWindow? { onTheWay.values.first?.window }
    /// Those of them whose files are being opened.
    private var opening: Set<URL> = []

    /// It isn't there, or the viewer called it off: its window goes again.
    private func dontExpect(_ url: URL) {
        guard let way = onTheWay.removeValue(forKey: url) else { return }
        opening.remove(url)
        way.close()
        library?.model.previews.filmOpen = !players.isEmpty || !onTheWay.isEmpty
        if players.isEmpty, onTheWay.isEmpty { showLibrary() }
    }

    private func open(_ url: URL, opened: Result<OpenedFilm, any Error>?, start: PlayStart) {
        let way = onTheWay.removeValue(forKey: url)
        opening.remove(url)
        if case .success(let film)? = opened, let contents = film.contents { library?.model.learn(contents, at: url) }
        // A film on a server that wants to hear something from the viewer first: a password, or that it's theirs.
        if case .failure(let error)? = opened, case .web(let why)? = error as? PlayerError, why.needsViewer, let server = ServerAddress(url),
           library != nil || !SelfTest.enabled {
            way?.close()
            library?.model.previews.filmOpen = !players.isEmpty
            showLibrary()
            library?.model.signIn(to: server, because: why) { [weak self] in self?.open(url, start: start) }
            return
        }
        do {
            let player = try PlayerWindowController(url: url, opened: opened?.get(), start: start, way: way)
            player.onClose = { [weak self, weak player] in
                guard let self else { return }
                players.removeAll { $0 === player }
                library?.model.previews.filmOpen = !players.isEmpty
                if players.isEmpty { showLibrary() }
            }
            tellAbout(url, to: player.model)
            player.onNextFilm = { [weak self] next in self?.tellAbout(next.url, to: next, opening: false) }
            players.append(player)
            library?.model.previews.filmOpen = true
            // (TUNNEL_SELFTEST=library checks the library; =library-view just opens the test library to look at.)
            let checkingPlayer = SelfTest.enabled && SelfTest.mode?.hasPrefix("library") != true && players.count == 1
            if checkingPlayer { SelfTest.prepare(player) } else if SelfTest.inCorner { SelfTest.takeCorner(player) }
            // For checking the player on screen without sound (TUNNEL_START_MUTED=1).
            if ProcessInfo.processInfo.environment["TUNNEL_START_MUTED"] != nil { player.model.setMuted(true) }
            player.showWindow(nil)
            if checkingPlayer { SelfTest.run(player) }
            if url.isFileURL { NSDocumentController.shared.noteNewRecentDocumentURL(url) } // (a link may hold somebody's key)
        } catch {
            way?.close()
            library?.model.previews.filmOpen = !players.isEmpty || !onTheWay.isEmpty
            var message = (error as? PlayerError)?.forViewer ?? "\(error)"
            switch error as? PlayerError {
            case .notAnswering, .cloudNotAnswering, .noRoom, .web: break
            case .open(-ENOENT) where CloudDrive.holding(url.path)?.isHere == false:
                message = "\(CloudDrive.holding(url.path)?.service ?? "Its cloud service") isn't open. Open it, wait a moment, then try again."
            default: message = Episodes.cantPlayYet(url) ?? message
            }
            // A test copy says so and quits, instead of waiting on an alert nobody will see.
            if SelfTest.enabled {
                print("self-test: can't play “\(url.filmName)”: \(message)")
                NSApp.terminate(nil)
                return
            }
            let alert = NSAlert()
            alert.messageText = "Tunnel can’t play “\(url.filmName)”"
            alert.informativeText = message
            alert.alertStyle = .warning
            alert.runModal()
            if players.isEmpty, library?.window?.isVisible != true { showLibrary() }
        }
    }

    /// What the library knows about a film that's opening: its rating and facts for the opening card, its story
    /// and cast for the pause screen, and whether a scene comes after its credits. `opening`: false for an episode
    /// that follows another in the same window, which has no card of its own.
    func tellAbout(_ url: URL, to player: PlayerModel, opening: Bool = true) {
        let pictures = library?.model.pictures
        let tell: @MainActor (LibraryEntry?) -> Void = { [weak player] entry in
            guard let player else { return }
            player.sceneAfterCredits = entry?.sceneAfterCredits ?? false
            player.imdb = entry?.imdb ?? IntroList.number(inPath: url.titled.path, ofEpisode: EpisodeNumber.parse(url) != nil)
            IntroList.shared.refresh() // (a week-old one, if the viewer uses it; the whole list, whatever is playing)
            if let entry {
                var story = FilmStory(entry)
                player.story = story
                Task { [weak player] in
                    await story.readPictures(of: entry, from: pictures ?? CardPictures())
                    player?.story = story
                }
            }
            guard opening else { return }
            let year = MediaName.parse(url.titled).year
            player.openingFacts = entry.map { OpeningFacts($0, duration: player.duration) } ?? OpeningFacts(year: year, duration: player.duration)
        }
        if opening { player.opening = .waiting(playingSince: nil) }
        guard url.isFileURL || ServerAddress(url) != nil else { return tell(nil) } // (the library doesn't know films from the web)
        // (A trailer or a deleted scene has no rating or story of its own.)
        if let library { return tell(library.model.entry(at: url).flatMap { $0.extra == nil ? $0 : nil }) }
        // Opened from Finder: the library isn't open, so its records are read once, beside the film.
        let database = LibraryModel.databaseURL.path
        guard FileManager.default.fileExists(atPath: database) else { return tell(nil) }
        DispatchQueue.global(qos: .userInitiated).async {
            let entry = LibraryModel.entry(at: url, in: (try? Library(path: database).entries()) ?? []).flatMap { $0.extra == nil ? $0 : nil }
            DispatchQueue.main.async { MainActor.assumeIsolated { tell(entry) } }
        }
    }

    @objc func openDocument(_ sender: Any?) {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.movie, .audiovisualContent] +
            ["org.matroska.mkv", "org.webmproject.webm", "org.videolan.vob", "org.videolan.divx"].compactMap { UTType($0) }
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        panel.message = "Choose films or episodes to play"
        if panel.runModal() == .OK { panel.urls.forEach { open($0) } }
    }

    /// File > Open Web Link…
    @objc func openWebLink(_ sender: Any?) {
        if openLink == nil { openLink = OpenLinkWindowController { [weak self] url, film in self?.open(url, opened: .success(film), start: .usual) } }
        openLink?.showWindow(nil)
    }

    /// The library window: Home, films, shows and drives (or the first-run screen).
    private func showLibrary() {
        if library != nil { library?.model.reload() } // Continue Watching up to date
        let controller = makeLibrary()
        if SelfTest.inCorner, let window = controller.window { return SelfTest.takeCorner(window, size: window.frame.size) }
        controller.showWindow(nil)
    }

    @discardableResult private func makeLibrary() -> LibraryWindowController {
        if library == nil {
            if SelfTest.mode == "library" || SelfTest.mode == "library-demo" { SelfTest.emptyLibrary() } // they start from nothing
            let model = LibraryModel()
            model.onPlay = { [weak self] url, start in self?.open(url, start: start) }
            model.onAsked = { [weak self] url in self?.expect(url) }
            model.onNotThere = { [weak self] url in self?.dontExpect(url) }
            model.previews.filmOpen = !players.isEmpty
            library = LibraryWindowController(model: model)
        }
        return library!
    }

    /// The About window: the version with its release name ("Version 0.1.0 (Beta 1)") and the credits.
    @objc func showAbout(_ sender: Any?) {
        let info = Bundle.main.infoDictionary ?? [:]
        var options: [NSApplication.AboutPanelOptionKey: Any] = [:]
        if let release = info["TunnelReleaseName"] as? String { options[.version] = release }
        NSApp.orderFrontStandardAboutPanel(options: options)
    }

    /// Before relaunching to update: an open film closes and keeps its place, if the viewer agrees.
    private func closeFilms() -> Bool {
        guard !players.isEmpty else { return true }
        let alert = NSAlert()
        alert.messageText = "Relaunch Tunnel now?"
        alert.informativeText = "The film you have open will close. It keeps its place, so you can carry on where you stopped."
        alert.addButton(withTitle: "Relaunch")
        alert.addButton(withTitle: "Later")
        guard alert.runModal() == .alertFirstButtonReturn else { return false }
        players.forEach { $0.window?.close() }
        return true
    }

    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        switch item.action {
        case #selector(checkForUpdates(_:)): item.title = Updates.shared.news.ready == nil ? "Check for Updates…" : "Relaunch to Update"
        // Back is for the library, while there's a page or a search to go back from.
        case #selector(goBack(_:)): return library?.window?.isKeyWindow == true && library?.model.canGoBack == true
        case #selector(goHome(_:)), #selector(goToFilms(_:)), #selector(goToShows(_:)), #selector(findInLibrary(_:)): return library?.model.isEmpty != true
        default: break
        }
        return true
    }

    @objc func checkForUpdates(_ sender: Any?) { Updates.shared.checkForUpdates() }
    // Links that open in the viewer's browser.
    @objc func showWhatsNew(_ sender: Any?) {
        if whatsNew == nil { whatsNew = WhatsNewWindowController() }
        whatsNew?.showWindow(nil)
        WhatsNew.shared.settled()
    }
    @objc func openHelp(_ sender: Any?) { browse(Links.help) }
    @objc func openWebsite(_ sender: Any?) { browse(Links.website) }
    @objc func openInstallGuide(_ sender: Any?) { browse(Links.install) }
    @objc func reportProblem(_ sender: Any?) { browse(Links.issues) }
    @objc func openGitHub(_ sender: Any?) { browse(Links.github) }
    private func browse(_ url: URL) { NSWorkspace.shared.open(url) }

    @objc func showSettings(_ sender: Any?) {
        if settings == nil { settings = SettingsWindowController(library: makeLibrary().model) }
        settings?.showWindow(nil)
    }

    /// "Font, Size and Position…" in the player's Audio and Subtitles panel.
    func showSubtitleSettings() {
        showSettings(nil)
        settings?.show(page: "Subtitles")
        settings?.window?.makeKeyAndOrderFront(nil)
    }

    @objc func goHome(_ sender: Any?) { go(to: .home) }
    @objc func goToFilms(_ sender: Any?) { go(to: .films) }
    @objc func goToShows(_ sender: Any?) { go(to: .shows) }
    @objc func goToMyList(_ sender: Any?) { go(to: .mine) }
    @objc func goToGenres(_ sender: Any?) { go(to: .genres) }
    @objc func goToNeedsALook(_ sender: Any?) { go(to: .needsALook) }
    /// Every place films can come from (a library with nothing in it shows them anyway).
    @objc func addFilms(_ sender: Any?) { go(to: .addFilms) }
    @objc func goBack(_ sender: Any?) { library?.model.back() }

    private func go(to section: LibraryModel.Section) {
        showLibrary()
        library?.model.choose(section)
    }

    @objc func findInLibrary(_ sender: Any?) {
        showLibrary()
        library?.model.keys.focused = false
        library?.model.keysToSearch += 1
    }

    @objc func addFolderToLibrary(_ sender: Any?) {
        showLibrary()
        library?.model.chooseFolders()
    }

    @objc func connectToServer(_ sender: Any?) {
        showLibrary()
        library?.model.askingForServer = true
    }

    @objc func addFromServer(_ sender: Any?) {
        showLibrary()
        library?.model.addFromServer()
    }
}
