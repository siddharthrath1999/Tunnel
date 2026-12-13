// Opening films: from Finder (Open With, double-click, drag onto the Dock
// icon), from File > Open, from the library, or by dropping them on its window.
import AppKit
import UniformTypeIdentifiers

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var players: [PlayerWindowController] = []
    private var library: LibraryWindowController?
    private var settings: SettingsWindowController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        if SelfTest.enabled { ViewerMemory.resetForTests() }
        NSApp.mainMenu = MainMenu.make()
        // A file named on the command line opens straight away (handy for testing).
        for path in CommandLine.arguments.dropFirst() where !path.hasPrefix("-") {
            open(URL(fileURLWithPath: path))
        }
        DispatchQueue.main.async { [self] in
            if players.isEmpty { showLibrary() }
            NSApp.activate()
            if SelfTest.mode == "library", let library { SelfTest.library(library) }
        }
    }

    func application(_ sender: NSApplication, open urls: [URL]) {
        for url in urls { open(url) }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag { showLibrary() }
        return true
    }

    func open(_ url: URL) {
        do {
            let player = try PlayerWindowController(url: url)
            player.onClose = { [weak self, weak player] in
                guard let self else { return }
                players.removeAll { $0 === player }
                if players.isEmpty { showLibrary() }
            }
            players.append(player)
            // (TUNNEL_SELFTEST=library checks the library; =library-view just opens the test library to look at.)
            let checkingPlayer = SelfTest.enabled && SelfTest.mode?.hasPrefix("library") != true && players.count == 1
            if checkingPlayer { SelfTest.prepare(player) }
            // For checking the player on screen without sound (TUNNEL_START_MUTED=1).
            if ProcessInfo.processInfo.environment["TUNNEL_START_MUTED"] != nil { player.model.setMuted(true) }
            player.showWindow(nil)
            if checkingPlayer { SelfTest.run(player) }
            NSDocumentController.shared.noteNewRecentDocumentURL(url)
        } catch {
            let alert = NSAlert()
            alert.messageText = "Tunnel can’t play “\(url.lastPathComponent)”"
            alert.informativeText = "\(error)"
            alert.alertStyle = .warning
            alert.runModal()
        }
    }

    @objc func openDocument(_ sender: Any?) {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.movie, .audiovisualContent] +
            ["org.matroska.mkv", "org.webmproject.webm"].compactMap { UTType($0) }
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        panel.message = "Choose films or episodes to play"
        if panel.runModal() == .OK { panel.urls.forEach(open) }
    }

    /// The library window: Home, films, shows and drives (or the first-run screen).
    private func showLibrary() {
        if library == nil {
            if SelfTest.mode == "library" { SelfTest.emptyLibrary() } // the checks start from nothing
            let model = LibraryModel()
            model.onPlay = { [weak self] url in self?.open(url) }
            library = LibraryWindowController(model: model)
        } else {
            library?.model.reload() // Continue Watching up to date
        }
        library?.showWindow(nil)
    }

    @objc func showSettings(_ sender: Any?) {
        if library == nil { showLibrary() }
        guard let model = library?.model else { return }
        if settings == nil { settings = SettingsWindowController(library: model) }
        settings?.showWindow(nil)
    }

    @objc func addFolderToLibrary(_ sender: Any?) {
        showLibrary()
        library?.model.chooseFolders()
    }
}
