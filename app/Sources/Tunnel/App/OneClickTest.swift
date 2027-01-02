// One click is enough (D138). On the library's pages (TUNNEL_SELFTEST=library-demo TUNNEL_PROBE=one-click, with
// TUNNEL_PART=edges, taps, behind or opening for one of its parts; look makes pictures, hover needs the Mac): every button is clicked all over, edge to edge, with
// taps as short as a trackpad's, and every click has to count; and a film's window is there at once, however long its
// drive takes, once, however often Play is clicked. In the player (TUNNEL_SELFTEST=qa TUNNEL_PROBE=rested): the controls
// fade under a pointer that rests on them, and Bluetooth headphones are kept awake through a pause, but not for good.
import AppKit
import SwiftUI

@MainActor
enum OneClickTest {
    private static func wait(_ seconds: Double) async { try? await Task.sleep(for: .seconds(seconds)) }
    @discardableResult private static func until(_ seconds: Double, _ done: () -> Bool) async -> Double? {
        let from = CACurrentMediaTime()
        while CACurrentMediaTime() - from < seconds { if done() { return CACurrentMediaTime() - from }; await wait(0.005) }
        return done() ? seconds : nil
    }

    /// A quick click, whose pointer may slip a little between down and up, as a hand's does.
    private static func click(_ point: NSPoint, in window: NSWindow, slips: CGFloat = 0, held: Double = 0.03) async {
        MouseTest.post(.mouseMoved, point, in: window)
        await wait(0.02)
        MouseTest.post(.leftMouseDown, point, in: window)
        if held > 0 { await wait(held) }
        MouseTest.post(.leftMouseUp, NSPoint(x: point.x + slips, y: point.y), in: window)
        await wait(0.04)
    }

    private static func button(_ name: String, in window: NSWindow) -> MouseTest.Thing? {
        // (Or one of two names: the tick's is "Watched" once it's on.)
        let names = name.components(separatedBy: " or ")
        return MouseTest.things(in: window).first { thing in
            thing.role == "AXButton" && (names.count > 1 ? names.contains(thing.label) : thing.label.hasPrefix(name)) && thing.frame.minX > 200 && thing.frame.height < 60
        }
    }

    static func library(_ controller: LibraryWindowController) async {
        guard let window = controller.window else { return }
        let model = controller.model, part = ProcessInfo.processInfo.environment["TUNNEL_PART"].flatMap { $0.isEmpty ? nil : $0 }
        NSApp.accessibilitySetValue(true as NSNumber, forAttribute: NSAccessibility.Attribute(rawValue: "AXEnhancedUserInterface"))
        await wait(1.5)
        let entry = model.films.first { model.progress($0) != nil } ?? model.films[0]
        if part == nil || part == "edges" { await edges(model, entry, in: window) }
        if part == nil || part == "taps" { await taps(model, entry, in: window) }
        if part == nil || part == "behind" { await behind(model, entry, in: window) }
        if part == nil || part == "opening" { await opening(model, entry, in: window) }
        if part == "look" { await look(model, entry, in: window) }
        if part == "hover" { await hover(model, entry, in: window) }
        SelfTest.finish()
    }

    // MARK: Every button, all over

    private static func edges(_ model: LibraryModel, _ entry: LibraryEntry, in window: NSWindow) async {
        let real = model.onPlay, asked = model.onAsked
        var played = 0
        (model.onPlay, model.onAsked) = ({ _, _ in played += 1 }, nil)
        defer { (model.onPlay, model.onAsked) = (real, asked) }

        /// `size`: what's drawn, where VoiceOver is told of less. (The button is looked for before every click: what the
        /// last one did may have moved it, and the page has to have come to rest.)
        func all(over name: String, size: CGSize? = nil, _ counted: () -> Int, undo: (() -> Void)? = nil) async {
            guard let first = button(name, in: window) else { return SelfTest.check(false, "\(name) isn't there") }
            let size = size ?? first.frame.size, round = size.width < size.height * 1.3
            var map = "", lost = 0, clicks = 0
            for row in [0.1, 0.5, 0.9] {
                for column in stride(from: 0.02, through: 0.981, by: round ? 0.16 : 0.08) {
                    let p = CGPoint(x: size.width * (column - 0.5), y: size.height * (row - 0.5)), r = size.height / 2
                    guard hypot(max(abs(p.x) - (size.width / 2 - r), 0), p.y) < r - 1 else { map += " "; continue } // outside its round ends
                    guard let thing = button(name, in: window) else { lost += 1; clicks += 1; map += "?"; continue }
                    let before = counted()
                    await click(NSPoint(x: thing.frame.midX + p.x, y: thing.frame.midY + p.y), in: window)
                    await until(0.5) { counted() != before }
                    clicks += 1
                    if counted() == before { lost += 1; map += "·" } else { map += "#" }
                    if let undo { undo(); await wait(0.45) }
                }
                map += "\n"
            }
            SelfTest.check(lost == 0 && clicks > 8, "\(name), \(Int(size.width)) × \(Int(size.height)): \(clicks - lost) of \(clicks) clicks counted, edge to edge")
            if lost > 0 { print(map) }
        }
        // (VoiceOver is told of a pill's words and not of the room around them.)
        func pill(_ name: String) -> CGSize? { button(name, in: window).map { CGSize(width: $0.frame.width < 125 && $0.frame.height < 30 ? $0.frame.width + 44 : $0.frame.width, height: 41) } }
        let round = CGSize(width: 42, height: 42)
        await all(over: "Resume", { played })
        await all(over: "More Info", size: pill("More Info"), { model.pages.count }, undo: { model.pages = [] })
        model.pages = [.film(entry.titleID)]
        await wait(1)
        await all(over: "Resume", { played })
        await all(over: "Start Over", size: pill("Start Over"), { played })
        await all(over: "Add to My List", size: round, { model.isInMyList(entry) ? 1 : 0 }, undo: { model.setInMyList(entry, false) })
        // (On another film: this one keeps its place, for what comes next.)
        guard let other = model.films.first(where: { $0.titleID != entry.titleID && !model.isWatched($0) }) else { return }
        model.pages = [.film(other.titleID)]
        await wait(1)
        await all(over: "Mark as Watched or Watched", size: round, { model.isWatched(other) ? 1 : 0 }, undo: {})
        model.pages = []
        await wait(1)
    }

    // MARK: A window that isn't in front

    private static func behind(_ model: LibraryModel, _ entry: LibraryEntry, in window: NSWindow) async {
        let real = model.onPlay, asked = model.onAsked
        var played = 0
        (model.onPlay, model.onAsked) = ({ _, _ in played += 1 }, nil)
        defer { (model.onPlay, model.onAsked) = (real, asked) }
        guard let thing = button("Resume", in: window) else { return SelfTest.check(false, "Resume isn't there") }
        let middle = NSPoint(x: thing.frame.midX, y: thing.frame.midY)
        let other = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 200, height: 120), styleMask: [.titled], backing: .buffered, defer: false)
        other.isReleasedWhenClosed = false
        other.alphaValue = 0.02
        defer { other.close() }
        var counts = 0
        for _ in 0..<5 {
            other.makeKeyAndOrderFront(nil)
            await wait(0.2)
            let before = played
            await click(middle, in: window)
            await until(0.4) { played > before }
            if played == before + 1, !window.isKeyWindow || NSApp.isActive { counts += 1 }
        }
        SelfTest.check(counts == 5, "the first click counts while another window is in front (\(counts) of 5)")
    }

    // MARK: Taps and presses

    private static func taps(_ model: LibraryModel, _ entry: LibraryEntry, in window: NSWindow) async {
        let real = model.onPlay, asked = model.onAsked
        var played = 0
        (model.onPlay, model.onAsked) = ({ _, _ in played += 1 }, nil)
        defer { (model.onPlay, model.onAsked) = (real, asked) }
        for page in ["Home", "a film's page"] {
            if page != "Home" { model.pages = [.film(entry.titleID)]; await wait(1) }
            // A tap on a trackpad is over in a few milliseconds; a press of a mouse's button takes about a hundred.
            for held in [0, 0.005, 0.015, 0.1] {
                var counts = 0
                for round in 0..<10 {
                    guard let thing = button("Resume", in: window) else { return SelfTest.check(false, "Resume isn't there") }
                    let before = played
                    // (Every other one near its rim, where the button shrinks under a pointer that slips.)
                    await click(NSPoint(x: round % 2 == 0 ? thing.frame.midX : thing.frame.maxX - 5, y: thing.frame.midY), in: window, slips: round % 2 == 0 ? 0 : 2, held: held)
                    await until(0.3) { played > before }
                    if played == before + 1 { counts += 1 }
                    await wait(0.08)
                }
                SelfTest.check(counts == 10, "Resume on \(page), pressed for \(Int(held * 1000)) ms: \(counts) of 10 clicks counted")
            }
        }
        model.pages = []
        await wait(1)
    }

    // MARK: From the click to the film

    private static func opening(_ model: LibraryModel, _ entry: LibraryEntry, in window: NSWindow) async {
        guard let app = NSApp.delegate as? AppDelegate else { return }
        defer { OpenedFilm.sleepyDrive = nil }
        model.pages = [.film(entry.titleID)]
        await wait(1)
        guard let thing = button("Resume", in: window) else { return SelfTest.check(false, "Resume isn't there") }
        let middle = NSPoint(x: thing.frame.midX, y: thing.frame.midY)

        // A drive that takes a second and a half to wake, and somebody who clicks four times.
        OpenedFilm.sleepyDrive = 1.5
        let from = CACurrentMediaTime()
        await click(middle, in: window)
        let came = await until(1) { app.windowOnTheWay?.isVisible == true }
        SelfTest.check(came != nil && CACurrentMediaTime() - from < 0.5, "the film's window is there \(Int((CACurrentMediaTime() - from) * 1000)) ms after the click, while its drive still sleeps")
        let first = app.windowOnTheWay
        for _ in 0..<3 { await click(middle, in: window); await wait(0.1) }
        await until(6) { !app.players.isEmpty }
        SelfTest.check(app.players.count == 1 && app.players.first?.window === first, "four clicks open one film, and the player moves into that window")
        await click(middle, in: window)
        await until(4) { app.players.first?.model.session.isShowingPicture == true && (app.players.first?.model.session.currentTime ?? 0) > 0 }
        await wait(0.7)
        func curtains(in view: NSView?) -> Int { (view?.subviews ?? []).reduce(0) { $0 + ($1 is Curtain ? 1 : 0) + curtains(in: $1) } }
        SelfTest.check(app.players.count == 1 && curtains(in: first?.contentView) == 0, "the artwork has made way for the picture, and a click just after doesn't open it again")
        app.players.first?.window?.close()
        await wait(0.6)

        // Closed while the drive still sleeps: nothing comes of it.
        await click(middle, in: window)
        await until(1) { app.windowOnTheWay != nil }
        app.windowOnTheWay?.close()
        await wait(2.2)
        SelfTest.check(app.players.isEmpty && app.windowOnTheWay == nil, "a window closed before its film is open stays closed")

        // And without a wait: how long it takes, and how long nothing else could happen meanwhile.
        OpenedFilm.sleepyDrive = nil
        var longest = 0.0, last = CACurrentMediaTime()
        let pulse = Timer.scheduledTimer(withTimeInterval: 0.004, repeats: true) { _ in MainActor.assumeIsolated { let now = CACurrentMediaTime(); longest = max(longest, now - last); last = now } }
        let again = CACurrentMediaTime()
        await click(middle, in: window)
        await until(2) { app.windowOnTheWay != nil || !app.players.isEmpty }
        let window2 = CACurrentMediaTime() - again
        await until(6) { app.players.first?.model.session.isShowingPicture == true }
        let picture = CACurrentMediaTime() - again
        pulse.invalidate()
        SelfTest.check(window2 < 0.5 && picture < 2, String(format: "from the click: window after %.0f ms, picture after %.0f ms (the app was busy for %.0f ms at most)", window2 * 1000, picture * 1000, longest * 1000))
    }

    /// For pictures (TUNNEL_PART=look with TUNNEL_BEHIND=1): the buttons at rest, as under the pointer and pressed, then a
    /// film's window while its drive sleeps and as the picture comes. It says when each is there.
    private static func look(_ model: LibraryModel, _ entry: LibraryEntry, in window: NSWindow) async {
        guard let app = NSApp.delegate as? AppDelegate else { return }
        func say(_ what: String, _ window: NSWindow?) async { print("look: \(what) \(window?.windowNumber ?? 0)"); fflush(stdout); await wait(1.2) }
        model.pages = [.film(entry.titleID)]
        await wait(2)
        await say("rest", window)
        ButtonLight.all = true
        model.pages = []
        await wait(1)
        await say("home", window)
        model.pages = [.film(entry.titleID)]
        await wait(1.5)
        await say("lit", window)
        guard let thing = button("Resume", in: window) else { return }
        let middle = NSPoint(x: thing.frame.midX, y: thing.frame.midY)
        MouseTest.post(.leftMouseDown, middle, in: window)
        await wait(0.5)
        await say("pressed", window)
        ButtonLight.all = false
        OpenedFilm.sleepyDrive = 4
        defer { OpenedFilm.sleepyDrive = nil }
        MouseTest.post(.leftMouseUp, middle, in: window)
        await until(2) { app.windowOnTheWay != nil }
        await wait(0.6)
        await say("opening", app.windowOnTheWay)
        await until(8) { app.players.first?.model.session.isShowingPicture == true }
        await wait(1)
        await say("playing", app.players.first?.window)
    }

    /// TUNNEL_PART=hover, without a TUNNEL_SLOT and with the Mac left alone: macOS only tells the app in front where the
    /// pointer is. The real one goes to each button, and back to where it was.
    private static func hover(_ model: LibraryModel, _ entry: LibraryEntry, in window: NSWindow) async {
        model.pages = [.film(entry.titleID)]
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
        await until(3) { NSApp.isActive && window.isKeyWindow }
        guard NSApp.isActive else { return SelfTest.check(false, "another app is in front: nothing hovers") }
        await wait(1)
        let was = CGEvent(source: nil)?.location, top = NSScreen.screens.first?.frame.maxY ?? 0
        defer { if let was { CGWarpMouseCursorPosition(was) } }
        for name in ["Resume", "Start Over", "Mark as Watched or Watched", "Add to My List"] {
            guard let thing = button(name, in: window) else { SelfTest.check(false, "\(name) isn't there"); continue }
            let before = ButtonLight.count, middle = NSPoint(x: thing.frame.midX, y: thing.frame.midY), there = window.convertPoint(toScreen: middle)
            CGWarpMouseCursorPosition(CGPoint(x: there.x, y: top - there.y))
            MouseTest.move(NSPoint(x: middle.x + 1, y: middle.y), in: window)
            MouseTest.move(middle, in: window)
            let lit = await until(1) { ButtonLight.count > before }
            SelfTest.check(lit != nil, "\(name) lights up under the pointer")
        }
    }

    // MARK: In the player

    static func rested(_ player: PlayerWindowController) async {
        guard let window = player.window else { return }
        let model = player.model
        NSApp.accessibilitySetValue(true as NSNumber, forAttribute: NSAccessibility.Attribute(rawValue: "AXEnhancedUserInterface"))
        WirelessSpeakers.patience = 9
        Speakers.pretendWireless = false
        await wait(2)
        // The pointer rests on Play after the click that carried on.
        func press(_ name: String) async {
            guard let thing = MouseTest.things(in: window).first(where: { $0.role == "AXButton" && $0.label == name }) else {
                return SelfTest.check(false, "\(name) isn't there, only " + MouseTest.things(in: window).filter { $0.role == "AXButton" }.map(\.label).joined(separator: ", "))
            }
            await click(NSPoint(x: thing.frame.midX, y: thing.frame.midY), in: window, held: 0.05)
        }
        MouseTest.move(NSPoint(x: window.frame.width / 2, y: window.frame.height / 2), in: window)
        await wait(0.4)
        await press("Pause")
        await wait(1)
        SelfTest.check(!model.isPlaying && model.controlsVisible && model.hoveringControls, "paused with a click on the bar, the controls stay")
        // Ordinary speakers are let go of, as ever.
        let slept = await until(14) { !Speakers.areRunning }
        SelfTest.check(slept != nil, "paused, macOS lets the Mac's own speakers go after \(slept.map { String(format: "%.0f s", $0 + 1) } ?? "more than 14 s")")
        MouseTest.move(NSPoint(x: window.frame.width / 2, y: window.frame.height / 2), in: window)
        await wait(0.3)
        await press("Play")
        await wait(1.5)
        SelfTest.check(model.isPlaying && model.controlsVisible && model.hoveringControls, "played on with a click, the pointer rests on the bar")
        await wait(2.5)
        SelfTest.check(!model.controlsVisible, "and the controls fade under it")
        if let content = window.contentView { MouseTest.move(NSPoint(x: content.bounds.midX + 3, y: 50), in: window) }
        await wait(0.3)
        SelfTest.check(model.controlsVisible, "the next movement brings them back")
        model.volumeOpen = true
        await wait(3.6)
        SelfTest.check(!model.controlsVisible && !model.volumeOpen, "with the volume's level open, they fade together")

        // Bluetooth ones are kept awake.
        Speakers.pretendWireless = true
        model.togglePlay(from: "the test")
        await wait(1)
        var gaps = 0
        for _ in 0..<80 { if !Speakers.areRunning { gaps += 1 }; await wait(0.1) }
        SelfTest.check(!model.isPlaying && gaps == 0, "Bluetooth speakers stay awake through a pause (\(gaps) of 80 looks found them asleep)")
        let letGo = await until(20) { !Speakers.areRunning }
        SelfTest.check(letGo != nil, "but not for good: they may sleep \(letGo.map { String(format: "%.0f s", $0 + 9) } ?? "never") after the pause (it was set to 9)")
        model.touch()
        let woke = await until(2) { Speakers.areRunning }
        SelfTest.check(woke != nil, "a movement wakes them, before Play is clicked")
        model.togglePlay(from: "the test")
        gaps = 0
        for _ in 0..<60 { if !Speakers.areRunning { gaps += 1 }; await wait(0.1) }
        SelfTest.check(model.isPlaying && gaps == 0, "and they're awake all along as the film's own sound takes over")
        SelfTest.finish()
    }
}
