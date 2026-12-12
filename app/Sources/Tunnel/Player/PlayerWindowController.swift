// One player window per film: the picture fills it, the controls float over
// it, and the window's own buttons fade with the controls.
import AppKit
import SwiftUI

@MainActor
final class PlayerWindowController: NSWindowController, NSWindowDelegate, NSMenuItemValidation {
    let model: PlayerModel
    private let videoView = VideoView()
    var onClose: (() -> Void)?

    init(url: URL) throws {
        model = try PlayerModel(url: url)
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1280, height: 720),
                              styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                              backing: .buffered, defer: false)
        window.title = url.lastPathComponent
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.backgroundColor = .black
        window.appearance = NSAppearance(named: .darkAqua)
        window.collectionBehavior = [.fullScreenPrimary]
        window.isReleasedWhenClosed = false
        window.minSize = NSSize(width: 480, height: 270)
        super.init(window: window)
        window.delegate = self

        let container = PlayerContainerView()
        videoView.autoresizingMask = [.width, .height]
        container.addSubview(videoView)
        // The controls float over the picture and take a click only where a control is.
        let regions = HitRegions()
        let overlay = OverlayHostingView(rootView: PlayerOverlay(model: model, regions: regions))
        overlay.regions = regions
        overlay.autoresizingMask = [.width, .height]
        container.addSubview(overlay)
        window.contentView = container
        videoView.frame = container.bounds
        overlay.frame = container.bounds

        // Sized to the film, at most most of the screen, and keeping its shape.
        let videoSize = model.videoSize ?? CGSize(width: 16, height: 9)
        let area = (NSScreen.main?.visibleFrame.size ?? CGSize(width: 1440, height: 900))
        let scale = min(1, area.width * 0.8 / videoSize.width, area.height * 0.8 / videoSize.height)
        var size = CGSize(width: (videoSize.width * scale).rounded(), height: (videoSize.height * scale).rounded())
        if size.width < 640 { size = CGSize(width: 640, height: (640 * videoSize.height / videoSize.width).rounded()) }
        window.setContentSize(size)
        window.contentAspectRatio = videoSize
        window.center()

        videoView.attach(model.session, videoSize: model.videoSize)
        videoView.onClick = { [weak self] in self?.model.togglePlay() }
        videoView.onDoubleClick = { [weak self] in
            // The first click of the two already toggled playback: undo it.
            self?.model.togglePlay()
            self?.window?.toggleFullScreen(nil)
        }
        videoView.onKey = { [weak self] event in self?.handleKey(event) ?? false }
        container.onPointerMove = { [weak self] in self?.model.touch() }
        container.onPointerExit = { [weak self] in self?.model.pointerLeft() }
        model.onSessionChange = { [weak self] session in
            guard let self else { return }
            videoView.attach(session, videoSize: model.videoSize)
        }
        model.onControlsChange = { [weak self] visible in
            guard let self else { return }
            setChromeVisible(visible)
            videoView.subtitleLift = visible ? (model.look == .clean ? 104 : 128) : 0
        }
        model.onToggleFullScreen = { [weak self] in self?.window?.toggleFullScreen(nil) }
        model.onCloseRequest = { [weak self] in self?.window?.close() }
        model.onPictureInPictureChange = { [weak self] active in self?.videoView.subtitlesEnabled = !active }
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    override func showWindow(_ sender: Any?) {
        super.showWindow(sender)
        window?.makeFirstResponder(videoView)
        model.start()
    }

    func windowDidBecomeKey(_ notification: Notification) { model.becameFront() }
    // The full-screen button shows the way back out once the window fills the screen.
    func windowWillEnterFullScreen(_ notification: Notification) { model.setFullScreen(true) }
    func windowDidExitFullScreen(_ notification: Notification) { model.setFullScreen(false) }
    func windowDidFailToEnterFullScreen(_ window: NSWindow) { model.setFullScreen(false) }

    func windowWillClose(_ notification: Notification) {
        videoView.detach()
        model.stop()
        onClose?()
    }

    /// The close, minimise and zoom buttons fade with the controls; the
    /// pointer hides while the film plays undisturbed.
    private func setChromeVisible(_ visible: Bool) {
        guard let window else { return }
        for kind in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] {
            window.standardWindowButton(kind)?.animator().alphaValue = visible ? 1 : 0
        }
        if !visible { NSCursor.setHiddenUntilMouseMoves(true) }
    }

    // MARK: Keys (the shortcuts people already know from Netflix and YouTube)

    private func handleKey(_ event: NSEvent) -> Bool {
        let flags = event.modifierFlags.intersection([.command, .control, .option])
        guard flags.isEmpty else { return false }
        switch event.keyCode {
        case 49: model.togglePlay()                       // space
        case 123: model.skip(-10)                         // ←
        case 124: model.skip(10)                          // →
        case 126: model.setVolume(model.volume + 0.1, pulse: true) // ↑
        case 125: model.setVolume(model.volume - 0.1, pulse: true) // ↓
        case 53:                                          // esc
            if window?.styleMask.contains(.fullScreen) == true { window?.toggleFullScreen(nil) } else { return false }
        default:
            switch event.charactersIgnoringModifiers?.lowercased() {
            case "k": model.togglePlay()
            case "j": model.skip(-10)
            case "l": model.skip(10)
            case "f": window?.toggleFullScreen(nil)
            case "m": model.setMuted(!model.muted, pulse: true)
            case "c": model.toggleSubtitles()
            case "p": model.togglePictureInPicture()
            case "0": model.startOver()
            default: return false
            }
        }
        return true
    }

    // MARK: Menu commands (the Playback and View menus send these)

    @objc func togglePlayback(_ sender: Any?) { model.togglePlay() }
    @objc func skipBackward(_ sender: Any?) { model.skip(-10) }
    @objc func skipForward(_ sender: Any?) { model.skip(10) }
    @objc func volumeUp(_ sender: Any?) { model.setVolume(model.volume + 0.1, pulse: true) }
    @objc func volumeDown(_ sender: Any?) { model.setVolume(model.volume - 0.1, pulse: true) }
    @objc func toggleMute(_ sender: Any?) { model.setMuted(!model.muted, pulse: true) }
    @objc func useCleanLook(_ sender: Any?) { ViewerMemory.look = .clean }
    @objc func useGlassBarLook(_ sender: Any?) { ViewerMemory.look = .glassBar }
    @objc func toggleSubtitles(_ sender: Any?) { model.toggleSubtitles() }
    @objc func showAudioAndSubtitles(_ sender: Any?) { model.touch(); model.menuOpen = true }
    @objc func togglePictureInPicture(_ sender: Any?) { model.togglePictureInPicture() }
    @objc func startOver(_ sender: Any?) { model.startOver() }

    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        switch item.action {
        case #selector(togglePlayback(_:)): item.title = model.isPlaying ? "Pause" : "Play"
        case #selector(toggleMute(_:)): item.title = model.muted ? "Turn Sound On" : "Mute"
        case #selector(toggleSubtitles(_:)):
            item.title = model.selectedSubtitle == nil ? "Subtitles On" : "Subtitles Off"
            return model.selectedSubtitle != nil || model.subtitleTracks.contains { $0.enabled }
        case #selector(togglePictureInPicture(_:)):
            item.title = model.pictureInPictureActive ? "Exit Picture in Picture" : "Picture in Picture"
        case #selector(useCleanLook(_:)): item.state = model.look == .clean ? .on : .off
        case #selector(useGlassBarLook(_:)): item.state = model.look == .glassBar ? .on : .off
        default: break
        }
        return true
    }
}
