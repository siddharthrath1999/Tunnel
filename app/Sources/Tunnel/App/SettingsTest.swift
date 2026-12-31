// TUNNEL_SELFTEST=library-demo TUNNEL_PROBE=settings TUNNEL_DEMO=testdata/demo, in a corner of the screen (TUNNEL_SLOT):
// the Settings window (D116). Every page at the smallest size, the usual one and a big one: nothing lies on anything else
// and the page scrolls to its last line. Then its choices by mouse, on the test's own preferences, and the keys.
// TUNNEL_LOOK=<folder> with TUNNEL_BEHIND=1 keeps a picture of every page.
import AppKit
import SwiftUI

@MainActor
enum SettingsTest {
    static func run(_ library: LibraryWindowController) async {
        let check = SelfTest.check, prefs = Preferences.shared
        func pause(_ seconds: Double) async { try? await Task.sleep(for: .seconds(seconds)) }

        // However big the screen was last time, the window opens whole on this one.
        let screen = NSRect(x: 0, y: 70, width: 1440, height: 805)
        for (frame, wanted) in [(NSRect(x: 200, y: 200, width: 900, height: 600), NSRect(x: 200, y: 200, width: 900, height: 600)),
                                (NSRect(x: 200, y: -120, width: 900, height: 900), NSRect(x: 200, y: 70, width: 900, height: 805)),
                                (NSRect(x: 2100, y: 400, width: 900, height: 680), NSRect(x: 540, y: 195, width: 900, height: 680)),
                                (NSRect(x: -400, y: 60, width: 2000, height: 1300), NSRect(x: 0, y: 70, width: 1440, height: 805))] {
            let fitted = SettingsWindowController.fitted(frame, in: screen)
            check(fitted == wanted, "a window at \(frame) opens at \(fitted)")
        }

        PosterTest.speak()
        await pause(1)
        if let row = library.window, let foot = MouseTest.things(in: row).first(where: { $0.label == "Settings" && $0.role == "AXButton" }) {
            await MouseTest.click(NSPoint(x: foot.frame.midX, y: foot.frame.midY), in: row)
            for _ in 0..<20 where !NSApp.windows.contains(where: { $0.windowController is SettingsWindowController }) { await pause(0.1) }
        }
        check(NSApp.windows.contains { $0.windowController is SettingsWindowController && $0.isVisible }, "a click on Settings at the foot of the library's sidebar opens it")
        guard let settings = NSApp.windows.compactMap({ $0.windowController as? SettingsWindowController }).first, let window = settings.window else {
            check(false, "Settings opens")
            return SelfTest.finish()
        }
        func things() -> [MouseTest.Thing] { MouseTest.things(in: window) }
        /// The page's own scroll view, beside the sidebar's.
        func page() -> NSScrollView? {
            func scrolls(_ view: NSView) -> [NSScrollView] { ((view as? NSScrollView).map { [$0] } ?? []) + view.subviews.flatMap(scrolls) }
            return window.contentView.map(scrolls)?.filter { !($0.documentView is NSTableView) }.max { $0.frame.width < $1.frame.width }
        }
        func scroll(to y: CGFloat) {
            guard let page = page(), let document = page.documentView else { return }
            page.contentView.scroll(to: NSPoint(x: 0, y: min(max(y, -page.contentInsets.top), max(-page.contentInsets.top, document.frame.height - page.contentView.bounds.height))))
            page.reflectScrolledClipView(page.contentView)
        }

        // Every page, in three sizes.
        let sizes = [("small", SettingsWindowController.smallest), ("usual", NSSize(width: 900, height: 680)), ("big", NSSize(width: 1300, height: 760))]
        check(window.styleMask.contains(.resizable) && settings.windowWillResize(window, to: NSSize(width: 100, height: 100)) == SettingsWindowController.smallest, "the window takes any size from \(SettingsWindowController.smallest) up")
        for (name, size) in sizes {
            if SelfTest.inCorner { SelfTest.takeCorner(window, size: size) } else { window.setContentSize(size) }
            await pause(0.4)
            var faults: [String] = [], short: [String] = []
            for one in SettingsPage.allCases {
                settings.model.page = one
                await pause(0.45)
                let top = LayoutTest.faults(in: window, atTop: true, titleBar: 32)
                if top.measured < 4 { faults.append("\(one.rawValue): only \(top.measured) things to see") }
                faults += top.faults.map { "\(one.rawValue): \($0)" } + LayoutTest.nameless(in: window).map { "\(one.rawValue): no name to say for \($0)" }
                await NetworkTest.photograph(window, "\(name)-\(one.rawValue.replacingOccurrences(of: " ", with: ""))")
                scroll(to: .greatestFiniteMagnitude)
                await pause(0.3)
                // The last line of the page is on screen, clear of its edge.
                let last = things().filter { $0.frame.minX > 230 && $0.role != "AXScrollBar" && $0.frame.height < 200 }.map(\.frame.minY).min() ?? -1
                if last < 12 { short.append("\(one.rawValue): \(Int(last))") }
                if let page = page(), page.documentView!.frame.height > page.contentView.bounds.height + 40 {
                    faults += LayoutTest.faults(in: window, atTop: false, titleBar: 32).faults.map { "\(one.rawValue), lower down: \($0)" }
                    await NetworkTest.photograph(window, "\(name)-\(one.rawValue.replacingOccurrences(of: " ", with: ""))-end")
                }
            }
            check(faults.isEmpty, "\(name): every page holds together\(faults.isEmpty ? "" : ": " + faults.prefix(8).joined(separator: "; "))")
            check(short.isEmpty, "\(name): every page scrolls to its last line\(short.isEmpty ? "" : ", but not " + short.joined(separator: ", "))")
        }

        // The choices, by mouse.
        if SelfTest.inCorner { SelfTest.takeCorner(window, size: NSSize(width: 900, height: 680)) }
        func thing(_ label: String) -> MouseTest.Thing? { things().first { $0.label == label && $0.frame.minX > 225 && $0.role != "AXStaticText" } }
        func click(_ label: String) async {
            guard var found = thing(label) else { return check(false, "“\(label)” isn't there to click; there is \(things().filter { $0.frame.minX > 225 }.map { "\($0.label.prefix(30)) (\($0.role))" })") }
            if found.frame.midY < 50 || found.frame.midY > window.frame.height - 60, let page = page() {
                scroll(to: page.contentView.bounds.minY + window.frame.height / 2 - found.frame.midY)
                await pause(0.3)
                found = thing(label) ?? found
            }
            await MouseTest.click(NSPoint(x: found.frame.midX, y: found.frame.midY), in: window)
            await pause(0.6)
        }
        func says(_ text: String) -> Bool { things().contains { $0.label.contains(text) && $0.frame.minX > 225 } }
        func open(_ one: SettingsPage) async {
            guard let row = things().first(where: { ($0.label == one.rawValue || $0.label.hasPrefix(one.rawValue + ",")) && $0.frame.maxX < 225 }) else { return check(false, "\(one.rawValue) isn't in the sidebar") }
            await MouseTest.click(NSPoint(x: row.frame.midX, y: row.frame.midY), in: window)
            await pause(0.6)
            if settings.model.page != one, SelfTest.inCorner { settings.model.page = one; await pause(0.5) } // (a sidebar takes no clicks in a window that's never in front)
        }

        let adult = "Also for films and shows rated for adults", cloud = "Also for films in Google Drive and Dropbox"
        await open(.posters)
        prefs.previews = true
        await pause(0.5)
        if let parent = things().first(where: { $0.label == "Play silent previews" && $0.role == "AXStaticText" }), let child = things().first(where: { $0.label == adult && $0.role == "AXStaticText" }) {
            check(child.frame.minX > parent.frame.minX + 12, "what belongs to the previews is set in under them, by \(Int(child.frame.minX - parent.frame.minX)) points")
        } else { check(false, "the previews and what belongs to them are there") }
        await click("Play silent previews")
        check(!prefs.previews && thing(adult) == nil && thing(cloud) == nil, "switched off, they fold away with it")
        await click("Play silent previews")
        check(prefs.previews && thing(adult) != nil && thing(cloud) != nil, "and come back with it")
        let was = prefs.adultPreviews
        await click(adult)
        check(prefs.adultPreviews != was, "one of them switches by itself")
        await click(adult)
        await click(cloud)
        check(prefs.cloudPreviews == true, "and the other")
        prefs.cloudPreviews = nil

        await open(.playback)
        prefs.playNextEpisode = true
        await pause(0.4)
        check(says("Count down for"), "the countdown is there with the next episode")
        await click("Play the next episode automatically")
        check(!prefs.playNextEpisode && !says("Count down for"), "and folds away without it")
        prefs.playNextEpisode = true

        // IntroDB's list, with a stand-in that can't be reached.
        IntroList.standIn = { _ in throw IntroList.Problem.unreachable }
        await pause(0.6) // (the countdown above it unfolds)
        await click("Find missing intros with IntroDB")
        await pause(0.4)
        check(prefs.introList == true && says("IntroDB’s list") && says(IntroList.credit), "IntroDB's list can be switched on, and says whose it is")
        check(says("Couldn’t be fetched") && says("Needs posters and details online"), "that it couldn't be fetched, and what it needs")
        await NetworkTest.photograph(window, "introdb")
        await click("Find missing intros with IntroDB")
        check(prefs.introList == false && !says(IntroList.credit), "and off, with what belongs to it")

        await open(.privacy)
        check(says("What goes online") && says("Off"), "Privacy says what goes online, and whether it's on")
        if let link = things().first(where: { $0.label.hasPrefix("Previews of films in the cloud") && $0.role == "AXButton" }) {
            await MouseTest.click(NSPoint(x: link.frame.midX, y: link.frame.midY), in: window)
            await pause(0.6)
            check(settings.model.page == .posters, "a click there goes to its switch")
        } else { check(false, "the cloud's previews are on the Privacy page") }

        // Posters and details from the internet, with stand-ins that know nothing: titles that need a look, a key that's refused, a good one.
        let model = library.model
        TMDB.standIn = { _, _ in ["results": [Any]()] }
        MDBList.standIn = { _, _, key in if key != "right" { throw MDBList.Problem.wrongKey }; return [] }
        await open(.details)
        check(says("Switch on “Fetch posters and details online” first"), "more scores say what they need")
        await click("Fetch posters and details online")
        for _ in 0..<40 where model.tmdbActivity != nil { await pause(0.25) }
        model.waitForTests { entries in entries.prefix(1).map { Unplaced(id: $0.lookup.key, entries: [$0], guesses: []) } }
        await pause(0.5)
        check(model.tmdbOn && says("have a poster") && says("1 needs a look") && thing("Try Again") != nil && thing("Show It") != nil, "switched on: how it went, and what needs a look, hang under it")
        check(thing("Use Key") != nil && things().contains { $0.role == "AXTextField" && $0.frame.minX > 225 }, "and there's a place for a key")
        await NetworkTest.photograph(window, "details-key")
        check(await model.useScoresKey("wrong") != nil && model.scoresKey == nil, "a wrong key isn't kept")
        check(await model.useScoresKey("right") == nil, "a good one is")
        await pause(0.4)
        check(thing("Remove Key") != nil, "and can be removed")
        await NetworkTest.photograph(window, "details-on")
        var faults = LayoutTest.faults(in: window, atTop: true, titleBar: 32).faults
        check(faults.isEmpty, "the page holds together with all of it\(faults.isEmpty ? "" : ": " + faults.joined(separator: "; "))")
        await click("Remove Key")
        check(model.scoresKey == nil, "a click removes the key")

        // Removing what was fetched asks first, and switches fetching off.
        /// Presses a button of the question that's up, once it's there.
        func answer(_ name: String) async -> Bool {
            func buttons(_ view: NSView) -> [NSButton] { ((view as? NSButton).map { [$0] } ?? []) + view.subviews.flatMap(buttons) }
            for _ in 0..<30 {
                if let button = (NSApp.modalWindow ?? window.attachedSheet)?.contentView.map(buttons)?.first(where: { $0.title == name }) { button.performClick(nil); await pause(0.5); return true }
                await pause(0.1)
            }
            return false
        }
        await open(.privacy)
        let remove = "Remove posters and details from the internet…"
        await click(remove)
        check(await answer("Cancel") && model.tmdbOn, "removing what was fetched asks first, and Cancel leaves it")
        await click(remove)
        check(await answer("Remove") && !model.tmdbOn, "Remove removes it, and fetches no more")
        (TMDB.standIn, MDBList.standIn) = (nil, nil)

        // A library of many folders, some with long names.
        let testdata = Bundle.main.bundleURL.deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("testdata")
        let more = FileManager.default.temporaryDirectory.appendingPathComponent("tunnel-settings-\(UUID().uuidString)")
        let names = ["Films", "Box Sets", "Everything We Recorded From the Television Between 1998 and 2011, Not Yet Sorted", "Documentaries", "Für die Kinder", "Old Drive"]
        for name in names { // (a film each: an empty folder is one too, but says so)
            let folder = more.appendingPathComponent(name)
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            if name != "Old Drive" { try? FileManager.default.copyItem(at: testdata.appendingPathComponent("tmdb/Qzxv Lumbering Teapot (2031).mkv"), to: folder.appendingPathComponent("\(name.prefix(12)) One.mkv")) }
        }
        await withCheckedContinuation { done in model.addFolders(names.map { more.appendingPathComponent($0) }) { done.resume() } }
        await open(.folders)
        for (name, size) in sizes.prefix(2) {
            if SelfTest.inCorner { SelfTest.takeCorner(window, size: size) } else { window.setContentSize(size) }
            await pause(0.4)
            scroll(to: -100)
            await pause(0.4)
            await NetworkTest.photograph(window, "\(name)-many")
            faults = LayoutTest.faults(in: window, atTop: true, titleBar: 32).faults
            scroll(to: .greatestFiniteMagnitude)
            await pause(0.4)
            check(faults.isEmpty && says("Films you removed") && (things().first { $0.label == "Films you removed" }?.frame.minY ?? 0) > 12,
                  "\(name): \(model.drives.flatMap(\.folders).count) folders, and the end of the page is within reach\(faults.isEmpty ? "" : ": " + faults.prefix(5).joined(separator: "; "))")
        }
        try? FileManager.default.removeItem(at: more)

        // The keys: up and down in the sidebar, and Escape.
        settings.model.page = .playback
        await pause(0.4)
        func list(_ view: NSView) -> NSOutlineView? { (view as? NSOutlineView) ?? view.subviews.lazy.compactMap(list).first }
        if let sidebar = window.contentView.flatMap(list), window.makeFirstResponder(sidebar) {
            func press(_ code: UInt16, _ letters: String) async {
                NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [.numericPad, .function], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber, context: nil,
                                 characters: letters, charactersIgnoringModifiers: letters, isARepeat: false, keyCode: code).map(sidebar.keyDown)
                await pause(0.5)
            }
            await press(125, "\u{F701}")
            check(settings.model.page == .subtitles, "the down arrow goes to the next page: \(settings.model.page.rawValue)")
            await press(125, "\u{F701}")
            check(settings.model.page == .folders, "and on past a heading: \(settings.model.page.rawValue)")
            await press(126, "\u{F700}")
            check(settings.model.page == .subtitles, "and back up: \(settings.model.page.rawValue)")
        } else { check(false, "the sidebar takes the keyboard") }
        window.firstResponder?.doCommand(by: #selector(NSResponder.cancelOperation(_:)))
        await pause(0.4)
        check(!window.isVisible, "Escape closes Settings")
        SelfTest.finish()
    }
}
