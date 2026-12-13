// Opening films: from Finder (Open With, double-click, drag onto the Dock
// icon), from File > Open, or by dropping them on the welcome window.
import AppKit
import UniformTypeIdentifiers

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var players: [PlayerWindowController] = []
    private var welcome: WelcomeWindowController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        if SelfTest.enabled { ViewerMemory.resetForTests() }
        NSApp.mainMenu = MainMenu.make()
        // A file named on the command line opens straight away (handy for testing).
        for path in CommandLine.arguments.dropFirst() where !path.hasPrefix("-") {
            open(URL(fileURLWithPath: path))
        }
        DispatchQueue.main.async { [self] in
            if players.isEmpty { showWelcome() }
            NSApp.activate()
        }
    }

    func application(_ sender: NSApplication, open urls: [URL]) {
        for url in urls { open(url) }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag { showWelcome() }
        return true
    }

    func open(_ url: URL) {
        do {
            let player = try PlayerWindowController(url: url)
            player.onClose = { [weak self, weak player] in
                guard let self else { return }
                players.removeAll { $0 === player }
                if players.isEmpty { showWelcome() }
            }
            players.append(player)
            if SelfTest.enabled, players.count == 1 { SelfTest.prepare(player) }
            // For checking the player on screen without sound (TUNNEL_START_MUTED=1).
            if ProcessInfo.processInfo.environment["TUNNEL_START_MUTED"] != nil { player.model.setMuted(true) }
            player.showWindow(nil)
            if SelfTest.enabled, players.count == 1 { SelfTest.run(player) }
            NSDocumentController.shared.noteNewRecentDocumentURL(url)
            welcome?.close()
            welcome = nil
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

    private func showWelcome() {
        welcome?.close() // made afresh each time, so Continue watching is up to date
        welcome = WelcomeWindowController(open: { [weak self] in self?.openDocument(nil) },
                                          play: { [weak self] url in self?.open(url) },
                                          drop: { [weak self] urls in urls.forEach { self?.open($0) } })
        welcome?.showWindow(nil)
    }
}
