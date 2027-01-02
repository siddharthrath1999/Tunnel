// One player window per film: the picture fills it, the controls float over
// it, and the window's own buttons fade with the controls.
import AppKit
import SwiftUI

@MainActor
final class PlayerWindowController: NSWindowController, NSWindowDelegate, NSMenuItemValidation {
    private(set) var model: PlayerModel
    private let videoView = VideoView()
    /// The subtitles on screen (for the self-test).
    var shownSubtitle: (image: CGImage, place: CGRect)? { videoView.shownSubtitle }
    private var pointerMonitor: Any?
    private var clickMonitor: Any?

    /// For the recording (Trace): where a click landed and what it did.
    private func traceClick(_ event: NSEvent) {
        guard let window, event.window === window, let container = window.contentView else { return }
        let point = event.locationInWindow
        let hit = container.hitTest(container.convert(point, from: nil))
        let hitName = hit.map { String(describing: type(of: $0)).components(separatedBy: "<").first! } ?? "nothing"
        let bottomUp = container.convert(point, from: nil)
        let local = NSPoint(x: bottomUp.x, y: container.bounds.height - bottomUp.y)
        let onControls = controlsOwn(local)
        let before = model.isPlaying
        Trace.note("\(event.type == .leftMouseDown ? "mouse down" : "mouse up") at \(Int(local.x)),\(Int(local.y)) (click \(event.clickCount)) " +
                   "hit \(hitName); on controls \(onControls); controls \(model.controlsVisible ? "shown" : "hidden"); " +
                   "window \(window.isKeyWindow ? "key" : "not key")\(model.isFullScreen ? ", full screen" : ""); film \(before ? "playing" : "paused")")
        if event.type == .leftMouseUp {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in
                MainActor.assumeIsolated {
                    guard let self else { return }
                    Trace.note(self.model.isPlaying == before ? "  → film unchanged" : "  → FILM \(self.model.isPlaying ? "PLAYED" : "PAUSED")")
                }
            }
        }
    }
    private weak var overlay: OverlayHostingView<PlayerOverlay>?

    /// Whether a point (top-left coordinates of the window's content) belongs
    /// to the controls right now: the strip along the bottom while they show,
    /// and everything on the end screen.
    private func controlsOwn(_ point: CGPoint) -> Bool {
        guard let content = window?.contentView else { return false }
        if model.ended || model.onTV { return true }
        if model.cornerShowing, !model.showPauseScreen, PlayerModel.cornerArea(in: content.bounds.size).contains(point) { return true }
        guard model.controlsVisible, !model.showPauseScreen else { return false }
        return point.y >= content.bounds.height - model.controlsBandHeight
    }

    /// A pointer move: whether the pointer is over the controls, from where the move says it is.
    /// That's where the real pointer is, except in the self-tests, which move a pointer of their own.
    private func pointerMoved(_ event: NSEvent) {
        guard let window else { return }
        let location = event.window.map { $0.convertPoint(toScreen: event.locationInWindow) } ?? event.locationInWindow
        guard window.frame.contains(location) else { return }
        model.touch()
        let over = overlay?.owns(screenPoint: location) ?? false
        if model.hoveringControls != over { model.hoveringControls = over }
    }
    /// How long the window has been there, in seconds: a second click on Play isn't a second film.
    var age: TimeInterval { Date().timeIntervalSince(made) }
    private let made = Date()
    var onClose: (() -> Void)?
    /// Another episode took over the window (Up Next).
    var onNextFilm: ((PlayerModel) -> Void)?

    /// `way`: the film's window, when it's there already (OpeningFilm.swift): the player moves in.
    init(url: URL, opened: OpenedFilm? = nil, start: PlayStart = .usual, way: OpeningFilm? = nil) throws {
        model = try PlayerModel(url: url, opened: opened)
        model.startChoice = start
        let window = way?.window ?? Self.makeWindow(named: url.filmName)
        window.collectionBehavior = [.fullScreenPrimary]
        super.init(window: window)
        window.delegate = self

        let container = PlayerContainerView()
        videoView.autoresizingMask = [.width, .height]
        container.addSubview(videoView)
        // The controls float over the picture and take a click only where a control is.
        let overlay = OverlayHostingView(rootView: PlayerOverlay(model: model))
        self.overlay = overlay
        overlay.autoresizingMask = [.width, .height]
        container.addSubview(overlay)
        container.frame = window.contentView?.bounds ?? .zero
        window.contentView = container
        videoView.frame = container.bounds
        overlay.frame = container.bounds
        if let way {
            way.onGiveUp = nil
            way.curtain.frame = container.bounds
            container.addSubview(way.curtain, positioned: .below, relativeTo: overlay)
            liftCurtain(way.curtain)
        }
        let middle = NSPoint(x: window.frame.midX, y: window.frame.midY)
        Self.size(window, for: model.videoSize)
        if way == nil { window.center() } else { Self.centre(window, on: middle) }

        videoView.attach(model.session, videoSize: model.videoSize)
        videoView.onClick = { [weak self] in self?.model.togglePlay(from: "a click on the picture") }
        videoView.onDoubleClick = { [weak self] in
            // The first click of the two already toggled playback: undo it.
            self?.model.togglePlay(from: "a double-click on the picture")
            self?.window?.toggleFullScreen(nil)
        }
        videoView.closesPanel = { [weak self] press in self?.model.closesPanel(press: press) ?? false }
        videoView.onKey = { [weak self] event in self?.handleKey(event) ?? false }
        // One rule for where the controls are, asked by the overlay (to take a
        // click) and by the picture (to refuse one).
        overlay.owns = { [weak self] point in self?.controlsOwn(point) ?? false }
        videoView.ignoresClick = { [weak self] windowPoint in
            guard let self, let content = self.window?.contentView else { return false }
            let local = content.convert(windowPoint, from: nil)
            return self.controlsOwn(NSPoint(x: local.x, y: content.bounds.height - local.y))
        }
        container.onPointerMove = { [weak self] in if !SelfTest.ownsPointer { self?.model.touch() } }
        // Every pointer movement over the window shows the controls, whichever
        // view is under it and whether or not the window is in front.
        // Decided by where the pointer actually is, not by which view or window
        // macOS says the event belongs to: over the window shows the controls,
        // over the controls keeps them up.
        pointerMonitor = NSEvent.addLocalMonitorForEvents(matching: [.mouseMoved, .leftMouseDragged, .leftMouseDown, .leftMouseUp]) { [weak self] event in
            // While a self-test moves a pointer of its own, the real mouse is set aside, so someone
            // using the Mac meanwhile can't change what the test sees.
            if SelfTest.ownsPointer, !SelfTest.isTestEvent(event) { return nil }
            if event.type == .mouseMoved || event.type == .leftMouseDragged { self?.pointerMoved(event) }
            return event
        }
        if Trace.enabled {
            clickMonitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .leftMouseUp]) { [weak self] event in
                self?.traceClick(event)
                return event
            }
        }
        // Only a pointer really outside the window counts as leaving: a pop-up
        // over the window (a menu, a label) sends the same "exited" signal.
        container.onPointerExit = { [weak self] in
            guard let self, let window = self.window, !SelfTest.ownsPointer else { return }
            let inside = window.frame.contains(NSEvent.mouseLocation)
            Trace.note("pointer exited signal; pointer really \(inside ? "inside" : "outside") the window")
            if !inside { self.model.pointerLeft() }
        }
        wire(model)
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    static func makeWindow(named name: String) -> NSWindow {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1280, height: 720),
                              styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                              backing: .buffered, defer: false)
        window.title = name
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.titlebarSeparatorStyle = .none // no strip behind the window buttons
        window.backgroundColor = .black
        window.appearance = NSAppearance(named: .darkAqua)
        window.isReleasedWhenClosed = false
        window.minSize = NSSize(width: 480, height: 270)
        return window
    }

    /// Sized to the film, at most most of the screen, and keeping its shape.
    static func size(_ window: NSWindow, for shape: CGSize?) {
        let videoSize = shape ?? CGSize(width: 16, height: 9)
        let area = (NSScreen.main?.visibleFrame.size ?? CGSize(width: 1440, height: 900))
        let scale = min(1, area.width * 0.8 / videoSize.width, area.height * 0.8 / videoSize.height)
        var size = CGSize(width: (videoSize.width * scale).rounded(), height: (videoSize.height * scale).rounded())
        if size.width < 640 { size = CGSize(width: 640, height: (640 * videoSize.height / videoSize.width).rounded()) }
        window.setContentSize(size)
        window.contentAspectRatio = videoSize
    }

    /// Around the same middle as before (the viewer may have moved it meanwhile), and wholly on its screen.
    private static func centre(_ window: NSWindow, on middle: NSPoint) {
        var place = NSPoint(x: middle.x - window.frame.width / 2, y: middle.y - window.frame.height / 2)
        if let area = window.screen?.visibleFrame {
            place.x = min(max(place.x, area.minX), max(area.minX, area.maxX - window.frame.width))
            place.y = min(max(place.y, area.minY), max(area.minY, area.maxY - window.frame.height))
        }
        window.setFrameOrigin(NSPoint(x: place.x.rounded(), y: place.y.rounded()))
    }

    /// The artwork goes as the first picture comes (or when there won't be one soon: a notice says why).
    private func liftCurtain(_ curtain: Curtain) {
        let since = Date()
        curtainTimer = Timer.scheduledTimer(withTimeInterval: 1 / 30, repeats: true) { [weak self, weak curtain] timer in
            MainActor.assumeIsolated {
                guard let self, let curtain else { return timer.invalidate() }
                if self.model.loading { curtain.dimLight() }
                guard self.model.session.isShowingPicture || self.model.notice != nil || self.model.onTV || Date().timeIntervalSince(since) > 8 else { return }
                timer.invalidate()
                curtain.lift()
            }
        }
    }
    private var curtainTimer: Timer?

    /// Connects a film's model to this window (again for each episode Up Next plays).
    private func wire(_ model: PlayerModel) {
        model.onSessionChange = { [weak self] session in
            guard let self else { return }
            videoView.attach(session, videoSize: self.model.videoSize)
        }
        model.onControlsChange = { [weak self] visible in
            guard let self else { return }
            setChromeVisible(visible)
            videoView.controlsReach = visible ? PlayerModel.controlsTop : 0
        }
        model.onToggleFullScreen = { [weak self] in self?.window?.toggleFullScreen(nil) }
        model.onCloseRequest = { [weak self] in self?.window?.close() }
        model.onPictureInPictureChange = { [weak self] active in self?.videoView.subtitlesEnabled = !active }
        model.onPlayNext = { [weak self] url in self?.playNext(url) }
    }

    /// Up Next: the next episode plays in this window, in full screen if this one was.
    private func playNext(_ url: URL) {
        guard NetworkOpening.isNeeded(url) else { return playNext(url, opened: nil) }
        NetworkOpening.open(url) { [weak self] result in
            if self?.window?.isVisible == true { self?.playNext(url, opened: result) }
        }
    }

    private func playNext(_ url: URL, opened: Result<OpenedFilm, any Error>?) {
        let next: PlayerModel
        do { next = try PlayerModel(url: url, opened: opened?.get()) } catch {
            Trace.note("Up Next: can't open \(url.lastPathComponent): \(error)")
            return
        }
        let previous = model
        previous.handTV(to: next)
        previous.stop()
        model = next
        wire(next)
        overlay?.rootView = PlayerOverlay(model: next)
        videoView.attach(next.session, videoSize: next.videoSize)
        window?.title = url.lastPathComponent
        if let size = next.videoSize { window?.contentAspectRatio = size }
        next.setFullScreen(previous.isFullScreen)
        // The sound carries on as the viewer left it: muted stays muted.
        next.setVolume(previous.volume)
        next.setMuted(previous.muted)
        next.setSpeed(previous.speed)
        setChromeVisible(true)
        videoView.controlsReach = PlayerModel.controlsTop
        next.start()
        onNextFilm?(next)
        Trace.note("now playing the next episode: \(url.lastPathComponent)")
    }

    override func showWindow(_ sender: Any?) {
        super.showWindow(sender)
        hideTitlebarStrip()
        window?.makeFirstResponder(videoView)
        model.start()
        // "Open films in full screen" (Settings).
        if Preferences.shared.openFullScreen, window?.styleMask.contains(.fullScreen) == false {
            DispatchQueue.main.async { [weak self] in self?.window?.toggleFullScreen(nil) }
        }
    }

    func windowDidBecomeKey(_ notification: Notification) {
        Trace.note("window became key")
        model.becameFront()
        hideTitlebarStrip()
    }

    /// macOS 26 draws a frosted strip across the top of the window behind its
    /// buttons. The player shows nothing at the top (decision D26), so that
    /// strip is hidden and only the buttons remain, fading with the controls.
    /// AppKit can rebuild the titlebar, so this runs again after window changes.
    /// Hides the title bar's decoration and frosted blur; returns how many were showing.
    @discardableResult private func hideTitlebarStrip() -> Int { window.map { Self.hideStrip(of: $0) } ?? 0 }
    @discardableResult static func hideStrip(of window: NSWindow) -> Int {
        guard let titlebar = window.standardWindowButton(.closeButton)?.superview,
              let container = titlebar.superview else { return 0 }
        var hid = 0
        for view in container.subviews where !view.isHidden && String(describing: type(of: view)).contains("TitlebarDecoration") {
            view.isHidden = true
            hid += 1
        }
        // The frosted look itself is a blur layer behind the buttons.
        for layer in titlebar.layer?.sublayers ?? [] where !layer.isHidden && String(describing: type(of: layer)) == "CABackdropLayer" {
            layer.isHidden = true
            hid += 1
        }
        return hid
    }
    /// macOS adds the strip a moment after the window opens and may add it again later, so every
    /// window update checks for it (a handful of views and layers, so it costs next to nothing).
    func windowDidUpdate(_ notification: Notification) {
        let hid = hideTitlebarStrip()
        if hid > 0 { Trace.note("top strip: macOS added \(hid) piece(s); hidden") }
    }
    func windowDidResize(_ notification: Notification) { hideTitlebarStrip() }
    func windowDidResignKey(_ notification: Notification) {
        Trace.note("window lost key")
        hideTitlebarStrip()
    }
    func windowDidEnterFullScreen(_ notification: Notification) { hideTitlebarStrip() }
    // The full-screen button shows the way back out once the window fills the screen.
    func windowWillEnterFullScreen(_ notification: Notification) {
        Trace.note("entering full screen")
        model.setFullScreen(true)
    }
    func windowDidExitFullScreen(_ notification: Notification) {
        Trace.note("left full screen")
        model.setFullScreen(false)
        hideTitlebarStrip()
    }
    func windowDidFailToEnterFullScreen(_ window: NSWindow) { model.setFullScreen(false) }
    // The window itself grows into full screen and back: macOS's own way ends on a still picture of
    // it, and the film stood for 0.4 s each time.
    func customWindowsToEnterFullScreen(for window: NSWindow) -> [NSWindow]? { [window] }
    func customWindowsToExitFullScreen(for window: NSWindow) -> [NSWindow]? {
        // (Where it was may be on a display that's been unplugged since: macOS finds a place then.)
        guard let frameBefore, NSScreen.screens.contains(where: { $0.visibleFrame.intersects(frameBefore) }) else { return nil }
        return [window]
    }
    func window(_ window: NSWindow, startCustomAnimationToEnterFullScreenWithDuration duration: TimeInterval) {
        guard let screen = window.screen ?? NSScreen.main else { return }
        frameBefore = window.frame
        move(window, to: screen.frame, in: duration)
    }
    func window(_ window: NSWindow, startCustomAnimationToExitFullScreenWithDuration duration: TimeInterval) {
        guard let frameBefore else { return }
        move(window, to: frameBefore, in: duration)
    }
    private func move(_ window: NSWindow, to frame: NSRect, in duration: TimeInterval) {
        NSAnimationContext.runAnimationGroup { context in
            context.duration = duration
            context.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            window.animator().setFrame(frame, display: true)
        }
    }
    /// Where the window was before it filled the screen.
    private var frameBefore: NSRect?

    func windowWillClose(_ notification: Notification) {
        if let pointerMonitor { NSEvent.removeMonitor(pointerMonitor) }
        if let clickMonitor { NSEvent.removeMonitor(clickMonitor) }
        pointerMonitor = nil
        clickMonitor = nil
        videoView.detach()
        model.stop()
        onClose?()
    }

    /// The window's whole top strip (its buttons, and the strip macOS draws
    /// behind them) fades with the controls, so nothing is left at the top;
    /// the pointer hides while the film plays undisturbed.
    private func setChromeVisible(_ visible: Bool) {
        guard let window else { return }
        let titlebar = window.standardWindowButton(.closeButton)?.superview?.superview ?? window.standardWindowButton(.closeButton)
        if visible {
            if Trace.enabled, let bar = window.standardWindowButton(.closeButton)?.superview {
                let blurs = (bar.layer?.sublayers ?? []).filter { String(describing: type(of: $0)) == "CABackdropLayer" }
                let decorations = (bar.superview?.subviews ?? []).filter { String(describing: type(of: $0)).contains("TitlebarDecoration") }
                Trace.note("top strip before showing: \(blurs.count) blur layer(s), \(blurs.filter { !$0.isHidden }.count) showing; " +
                           "\(decorations.count) decoration(s), \(decorations.filter { !$0.isHidden }.count) showing")
            }
            hideTitlebarStrip() // also checked on every window update (windowDidUpdate)
        }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.3
            titlebar?.animator().alphaValue = visible ? 1 : 0
        }
        if !visible { NSCursor.setHiddenUntilMouseMoves(true) }
    }

    /// The title bar's frosted strip and decoration, counted for the self-test: (found, showing).
    var titlebarStripShowing: (found: Int, showing: Int) {
        guard let bar = window?.standardWindowButton(.closeButton)?.superview else { return (0, 0) }
        let blurs = (bar.layer?.sublayers ?? []).filter { String(describing: type(of: $0)) == "CABackdropLayer" }
        let decorations = (bar.superview?.subviews ?? []).filter { String(describing: type(of: $0)).contains("TitlebarDecoration") }
        return (blurs.count + decorations.count, blurs.filter { !$0.isHidden }.count + decorations.filter { !$0.isHidden }.count)
    }

    // MARK: Keys (the shortcuts people already know from Netflix and YouTube)

    private func handleKey(_ event: NSEvent) -> Bool {
        let flags = event.modifierFlags.intersection([.command, .control, .option])
        guard flags.isEmpty else { return false }
        if model.menuOpen { // the Audio and Subtitles panel's keys: the film's place and volume stay put
            switch event.keyCode {
            case 123: model.menuSideways(-1)               // ←
            case 124: model.menuSideways(1)                // →
            case 125: model.menuMove(rows: 1)              // ↓
            case 126: model.menuMove(rows: -1)             // ↑
            case 36, 76, 49: model.menuChoose()            // return, enter, space
            case 53: model.menuOpen = false                // escape
            default: return false
            }
            return true
        }
        if model.speedOpen { // the speed panel's keys
            switch event.keyCode {
            case 123: model.changeSpeed(faster: false)     // ←
            case 124: model.changeSpeed(faster: true)      // →
            case 36, 76, 49, 53: model.speedOpen = false   // return, enter, space, escape
            default: return false
            }
            return true
        }
        if event.modifierFlags.contains(.shift), !model.chapters.isEmpty, [123, 124].contains(event.keyCode) {
            model.changeChapter(forward: event.keyCode == 124) // ⇧← and ⇧→
            return true
        }
        switch event.keyCode {
        case 49: model.togglePlay(from: "the space key")    // space
        case 123: model.skip(-model.skipSeconds)          // ←
        case 124: model.skip(model.skipSeconds)           // →
        case 126: model.setVolume(model.volume + 0.1, pulse: true) // ↑
        case 125: model.setVolume(model.volume - 0.1, pulse: true) // ↓
        case 36, 76:                                      // return, enter: the button in the corner
            if model.upNextProgress != nil { model.playNext(from: "the return key") }
            else if model.skippable != nil { model.takeSkip() }
            else { return false }
        case 53:                                          // esc
            if window?.styleMask.contains(.fullScreen) == true { window?.toggleFullScreen(nil) } else { return false }
        default:
            switch event.charactersIgnoringModifiers?.lowercased() {
            case "k": model.togglePlay(from: "the k key")
            case "j": model.skip(-model.skipSeconds)
            case "l": model.skip(model.skipSeconds)
            case "f": window?.toggleFullScreen(nil)
            case "m": model.setMuted(!model.muted, pulse: true)
            case "c": model.toggleSubtitles()
            case "w": if !event.isARepeat { model.whatDidTheySay() }
            case "p": model.togglePictureInPicture()
            case "a": if !event.isARepeat { model.chooseTV() }
            case "0": model.startOver()
            case "[": model.moveSound(later: false, pulse: true)
            case "]": model.moveSound(later: true, pulse: true)
            case "<": model.changeSpeed(faster: false, pulse: true)
            case ">": model.changeSpeed(faster: true, pulse: true)
            case ",": model.stepFrame(forward: false, held: event.isARepeat)
            case ".": model.stepFrame(forward: true, held: event.isARepeat)
            default: return false
            }
        }
        return true
    }

    // MARK: Menu commands (the Playback and View menus send these)

    @objc func togglePlayback(_ sender: Any?) { model.togglePlay(from: "the Playback menu") }
    @objc func skipBackward(_ sender: Any?) { model.skip(-model.skipSeconds) }
    @objc func whatDidTheySay(_ sender: Any?) { model.whatDidTheySay() }
    @objc func skipForward(_ sender: Any?) { model.skip(model.skipSeconds) }
    @objc func volumeUp(_ sender: Any?) { model.setVolume(model.volume + 0.1, pulse: true) }
    @objc func volumeDown(_ sender: Any?) { model.setVolume(model.volume - 0.1, pulse: true) }
    @objc func toggleMute(_ sender: Any?) { model.setMuted(!model.muted, pulse: true) }
    @objc func toggleSubtitles(_ sender: Any?) { model.toggleSubtitles() }
    @objc func showAudioAndSubtitles(_ sender: Any?) { model.touch(); model.menuOpen = true }
    @objc func addSubtitleFile(_ sender: Any?) { model.chooseSubtitleFile() }
    @objc func syncSubtitles(_ sender: Any?) { model.syncSubtitles() }
    @objc func makeSubtitles(_ sender: Any?) { model.makeSubtitles() }
    @objc func togglePictureInPicture(_ sender: Any?) { model.togglePictureInPicture() }
    @objc func playOnTV(_ sender: Any?) { model.chooseTV() }
    @objc func playHere(_ sender: Any?) { model.tv.comeBack() }
    @objc func startOver(_ sender: Any?) { model.startOver() }
    @objc func chooseSpeed(_ sender: NSMenuItem) { model.setSpeed(Double(sender.tag) / 100, pulse: true) }
    @objc func slower(_ sender: Any?) { model.changeSpeed(faster: false, pulse: true) }
    @objc func faster(_ sender: Any?) { model.changeSpeed(faster: true, pulse: true) }
    @objc func chooseDialogueBoost(_ sender: NSMenuItem) {
        (sender.representedObject as? String).flatMap(SoundChoice.Dialogue.init).map { Preferences.shared.dialogueBoost = $0 }
    }
    @objc func toggleNightMode(_ sender: Any?) { Preferences.shared.nightMode.toggle() }
    @objc func soundEarlier(_ sender: Any?) { model.moveSound(later: false, pulse: true) }
    @objc func soundLater(_ sender: Any?) { model.moveSound(later: true, pulse: true) }
    @objc func soundInTime(_ sender: Any?) { model.moveSound(later: nil, pulse: true) }
    @objc func nextChapter(_ sender: Any?) { model.changeChapter(forward: true) }
    @objc func previousChapter(_ sender: Any?) { model.changeChapter(forward: false) }
    @objc func chooseChapter(_ sender: NSMenuItem) {
        if model.chapters.indices.contains(sender.tag - 1) { model.goTo(model.chapters[sender.tag - 1]) }
    }
    @objc func nextFrame(_ sender: Any?) { model.stepFrame(forward: true, held: NSApp.currentEvent.map { $0.type == .keyDown && $0.isARepeat } ?? false) }
    @objc func previousFrame(_ sender: Any?) { model.stepFrame(forward: false, held: NSApp.currentEvent.map { $0.type == .keyDown && $0.isARepeat } ?? false) }

    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        switch item.action {
        case #selector(togglePlayback(_:)): item.title = model.isPlaying ? "Pause" : "Play"
        case #selector(skipBackward(_:)): item.title = MainMenu.skipTitle(back: true)
        case #selector(skipForward(_:)): item.title = MainMenu.skipTitle(back: false)
        case #selector(toggleMute(_:)): item.title = model.muted ? "Turn Sound On" : "Mute"
        case #selector(toggleSubtitles(_:)):
            item.title = model.selectedSubtitle == nil ? "Subtitles On" : "Subtitles Off"
            return model.selectedSubtitle != nil || model.subtitleTracks.contains { $0.enabled }
        case #selector(togglePictureInPicture(_:)):
            item.title = model.pictureInPictureActive ? "Exit Picture in Picture" : "Picture in Picture"
            return !model.onTV
        case #selector(playHere(_:)):
            item.isHidden = !model.onTV
            return model.onTV
        case #selector(chooseSpeed(_:)):
            item.state = Double(item.tag) / 100 == model.speed ? .on : .off
            return !model.onTV
        case #selector(chooseDialogueBoost(_:)):
            item.state = item.representedObject as? String == Preferences.shared.dialogueBoost.rawValue ? .on : .off
            return model.hasSound
        case #selector(toggleNightMode(_:)):
            item.state = Preferences.shared.nightMode ? .on : .off
            return model.hasSound
        case #selector(soundEarlier(_:)): return model.hasSound && model.lipSync.total > -LipSync.reach
        case #selector(soundLater(_:)): return model.hasSound && model.lipSync.total < LipSync.reach
        case #selector(soundInTime(_:)):
            let moved = model.lipSync.total
            item.title = moved == 0 ? "In Time" : "Back in Time (Now \(LipSync.words(moved)))"
            item.state = moved == 0 && model.hasSound ? .on : .off
            return model.hasSound
        case #selector(slower(_:)): return !model.onTV && model.speed > PlayerModel.speeds.first!
        case #selector(faster(_:)): return !model.onTV && model.speed < PlayerModel.speeds.last!
        case #selector(nextChapter(_:)): return model.chapters.contains { $0.start > model.time }
        case #selector(previousChapter(_:)): return !model.chapters.isEmpty
        case #selector(nextFrame(_:)), #selector(previousFrame(_:)): return model.session.video != nil && !model.onTV
        case #selector(makeSubtitles(_:)):
            item.title = model.makeSubtitlesTitle
            return model.subtitleWork == nil && model.canMakeSubtitles
        default: break
        }
        return true
    }
}
