// Tunnel > Settings (D116): its pages down the side, like the library's own window, and the chosen one beside them.
// The window takes any size, never opens past the screen's edge, and every page scrolls. Every choice applies at
// once, to a film that's playing too. The pages are in SettingsPages.swift, what they're made of in SettingsParts.swift.
import AppKit
import SwiftUI

enum SettingsPage: String, CaseIterable, Identifiable {
    case playback = "Playback", subtitles = "Subtitles"
    case folders = "Folders", posters = "Posters and Previews", details = "Details and Scores"
    case updates = "Updates", privacy = "Privacy", about = "About"

    var id: String { rawValue }
    static let groups: [(String, [SettingsPage])] = [("Watching", [.playback, .subtitles]), ("Library", [.folders, .posters, .details]), ("Tunnel", [.updates, .privacy, .about])]

    var symbol: String {
        switch self {
        case .playback: "play.rectangle"
        case .subtitles: "captions.bubble"
        case .folders: "folder"
        case .posters: "photo.on.rectangle.angled"
        case .details: "star"
        case .updates: "arrow.down.circle"
        case .privacy: "hand.raised"
        case .about: "info.circle"
        }
    }
}

@MainActor @Observable
final class SettingsModel {
    var page = SettingsPage.playback
}

@MainActor
final class SettingsWindowController: NSWindowController, NSWindowDelegate {
    let model = SettingsModel()
    static let smallest = NSSize(width: 720, height: 420)

    init(library: LibraryModel) {
        let window = SettingsPanel(contentRect: NSRect(x: 0, y: 0, width: 900, height: 680),
                                   styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView], backing: .buffered, defer: false)
        window.title = "Settings"
        window.titleVisibility = .hidden // each page has its own title
        window.titlebarAppearsTransparent = true
        window.appearance = NSAppearance(named: .darkAqua)
        window.isReleasedWhenClosed = false
        window.collectionBehavior.insert(.fullScreenAuxiliary) // it opens over a film in full screen too
        let host = NSHostingController(rootView: SettingsView(model: model, library: library))
        host.sizingOptions = [] // the window keeps its size, and SwiftUI fills it
        window.contentViewController = host
        window.setContentSize(NSSize(width: 900, height: 680))
        window.center()
        if !SelfTest.enabled { window.setFrameAutosaveName("SettingsWindow") }
        super.init(window: window)
        window.delegate = self
        NotificationCenter.default.addObserver(self, selector: #selector(fitScreen), name: NSApplication.didChangeScreenParametersNotification, object: nil)
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    override func showWindow(_ sender: Any?) {
        super.showWindow(sender)
        fitScreen()
    }

    /// Whole on its screen, above the Dock, however big the screen was the last time.
    @objc private func fitScreen() {
        guard !SelfTest.inCorner, let window, let screen = (window.screen ?? .main)?.visibleFrame else { return }
        let frame = Self.fitted(window.frame, in: screen)
        if frame != window.frame { window.setFrame(frame, display: true) }
    }

    nonisolated static func fitted(_ frame: NSRect, in screen: NSRect) -> NSRect {
        let size = NSSize(width: min(frame.width, screen.width), height: min(frame.height, screen.height))
        return NSRect(x: min(max(frame.minX, screen.minX), screen.maxX - size.width), y: min(max(frame.maxY - size.height, screen.minY), screen.maxY - size.height),
                      width: size.width, height: size.height)
    }

    func windowWillResize(_ sender: NSWindow, to size: NSSize) -> NSSize {
        NSSize(width: max(size.width, Self.smallest.width), height: max(size.height, Self.smallest.height))
    }

    /// Opens on a page by its name ("Font, Size and Position…" in the player, and the self-test's pictures).
    func show(page name: String) {
        if let page = SettingsPage(rawValue: name) { model.page = page }
    }
}

/// Escape closes Settings, as in most apps.
private final class SettingsPanel: NSWindow {
    override func cancelOperation(_ sender: Any?) { performClose(sender) }
}

private struct SettingsView: View {
    @Bindable var model: SettingsModel
    let library: LibraryModel
    private let news = Updates.shared.news

    var body: some View {
        NavigationSplitView(columnVisibility: .constant(.all)) {
            List(selection: Binding(get: { model.page }, set: { if let page = $0 { model.page = page } })) {
                ForEach(SettingsPage.groups, id: \.0) { name, pages in
                    Section(name) {
                        ForEach(pages) { page in
                            SidebarRow(name: page.rawValue, symbol: page.symbol, count: page == .updates && news.ready != nil ? 1 : nil, chosen: model.page == page).tag(page)
                        }
                    }
                }
            }
            .toolbar(removing: .sidebarToggle)
            .navigationSplitViewColumnWidth(218)
        } detail: {
            Group {
                switch model.page {
                case .playback: PlaybackSettings(library: library)
                case .subtitles: SubtitleSettings(library: library)
                case .folders: FolderSettings(library: library)
                case .posters: PosterSettings()
                case .details: DetailSettings(library: library)
                case .updates: UpdateSettings()
                case .privacy: PrivacySettings(library: library, model: model)
                case .about: AboutSettings()
                }
            }
            .id(model.page) // (each page from its top)
        }
        .tint(.lamp)
    }
}
