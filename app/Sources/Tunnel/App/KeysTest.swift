// TUNNEL_SELFTEST=library-demo TUNNEL_PROBE=keys TUNNEL_DEMO=testdata/demo: the library by keyboard alone
// (decision D76), with real key presses sent to its window: arrow keys, Return, Escape, the menu bar's
// shortcuts, a search, and pasting into the search field. Needs an unlocked screen.
import AppKit
import SwiftUI

@MainActor
enum KeysTest {
    private enum Key { // (code, character)
        static let left: (UInt16, String) = (123, "\u{F702}"), right: (UInt16, String) = (124, "\u{F703}"), down: (UInt16, String) = (125, "\u{F701}"), up: (UInt16, String) = (126, "\u{F700}")
        static let enter: (UInt16, String) = (36, "\r"), escape: (UInt16, String) = (53, "\u{1b}")
    }

    /// For pictures: TUNNEL_DEMO_KEYS="right down down" goes that way from the sidebar. Moving pictures
    /// (scripts/make-library-pictures.sh) also use wait:<seconds>, film:<title> and show:<title> (with _ for
    /// a space), back, scroll:<points>, banner:<title> (Home's banner changes to it), sidebar (hides it), menu:<genre, quality, year, length, place or order>, shut, pick:<Drama> and sort:<title, added, year, score, length or watched> (on a page of titles), news (an update is ready), section:<home, movies, shows, mine, genres, look or add>, genre:<Drama> (its page), list:<title> (puts it on My List), open:<title> (its
    /// poster opens up), leave and info (that closes, or goes on to its page), preview:<title> (waits until it has one),
    /// play:<title>, seek:<seconds>, card (the opening card) and pause, touch (the controls), tv and here, click:<name>, drive:<name> (its page), nas (the page for
    /// connecting to one, with made-up servers), connect:<server> and link:<address> (typed into Open Web Link); and
    /// server (the page for adding one), address:, name: and word: (typed there), connect, into:<folder> and add.
    /// For "Needs a Look", guesses (its made-up titles, with artwork from TUNNEL_DEMO_ART) and yes:<what a file calls
    /// itself>; for the page with every service, app:<name,name> (this Mac has those), arrives:<name> (its
    /// folder is here now), service:<name> and close.
    /// What stands before a | happens before the recording. It prints when it starts and ends.
    static func press(_ names: String, _ controller: LibraryWindowController) {
        guard let window = controller.window else { return }
        let model = controller.model
        let parts = names.split(separator: "|", maxSplits: 1).map(String.init)
        let before = parts.count > 1 ? parts[0] : "", tour = parts.last ?? ""
        let keys = ["left": Key.left, "right": Key.right, "up": Key.up, "down": Key.down, "enter": Key.enter, "escape": Key.escape]
        Task { @MainActor in
            var moved = false
            window.ignoresMouseEvents = true // the real pointer lights nothing up in a picture
            PageKeys.restingAt = NSEvent.mouseLocation
            for step in before.split(separator: " ") { await show(step, controller) }
            let player = (NSApp.delegate as? AppDelegate)?.players.last, front = player?.window ?? window.attachedSheet ?? window
            for _ in 0..<20 where !front.isKeyWindow && !SelfTest.inCorner { NSApp.activate(); front.makeKeyAndOrderFront(nil); try? await Task.sleep(for: .seconds(0.5)) } // (in a corner it’s only a rehearsal)
            print("tour: ready")
            fflush(stdout)
            if tour.contains("wait:") { try? await Task.sleep(for: .seconds(3.5)) } // the recorder gets going
            let began = ProcessInfo.processInfo.systemUptime
            print("tour: from \(began)")
            for step in tour.split(separator: " ") {
                if !front.isKeyWindow { print("tour: another window took the keyboard") }
                if !step.hasPrefix("wait") { print(String(format: "step: %.2f %@", ProcessInfo.processInfo.systemUptime - began, String(step))) } // (for the camera and the pointer)
                if await show(step, controller) { continue }
                let parts = step.split(separator: ":", maxSplits: 1).map { $0.replacingOccurrences(of: "_", with: " ") }
                switch parts[0] {
                case "film": if let film = model.films.first(where: { $0.title == parts[1] }) { model.pages.append(.film(film.titleID)) }
                case "show": model.pages.append(.show(parts[1]))
                case "series": if let series = model.seriesByID.values.first(where: { $0.name == parts[1] }) { model.pages.append(.series(series.id)) }
                case "back": model.back()
                case "scroll": scroll(to: Double(parts[1]) ?? 0, in: window)
                case "news": Updates.shared.news.pretendForTests("ready")
                default:
                    guard let key = keys[parts[0]] else { continue }
                    if !moved { controller.takeSidebar() }
                    moved = true
                    press(key, [], in: window)
                    try? await Task.sleep(for: .seconds(parts[0] == "enter" ? 1 : 0.3))
                }
            }
            print("tour: to \(ProcessInfo.processInfo.systemUptime)")
            fflush(stdout)
        }
    }

    /// The steps of a tour that show something instead of pressing a key. False: it isn't one of those.
    @discardableResult
    private static func show(_ step: Substring, _ controller: LibraryWindowController) async -> Bool {
        let model = controller.model, parts = step.split(separator: ":", maxSplits: 1).map { $0.replacingOccurrences(of: "_", with: " ") }
        let what = parts.count > 1 ? parts[1] : ""
        guard let delegate = NSApp.delegate as? AppDelegate else { return false }
        let entry = model.films.first { $0.title == what } ?? model.show(named: what)?.episodes.first
        switch parts[0] {
        case "wait": try? await Task.sleep(for: .seconds(Double(what) ?? 1))
        case "section": model.section = ["movies": .films, "shows": .shows, "mine": .mine, "genres": .genres, "look": .needsALook, "add": .addFilms][what] ?? .home
        case "genre": model.open(.genre(what))
        case "list": if let entry { model.setInMyList(entry, true) } // that title goes on My List
        case "open": PosterTest.speak(); PosterTest.open(what, controller)
        case "banner": // Home's banner changes to that title
            PosterTest.speak()
            try? await Task.sleep(for: .seconds(0.5))
            guard let window = controller.window, let small = MouseTest.things(in: window).first(where: { $0.label == "Show \(what) here" }) else { print("tour: no \(what) in the banner"); break }
            await MouseTest.click(NSPoint(x: small.frame.midX, y: small.frame.midY), in: window)
        case "click": // whatever has that name: a click:Change_Artwork…
            PosterTest.speak()
            try? await Task.sleep(for: .seconds(0.3))
            guard let library = controller.window, let window = library.attachedSheet ?? library as NSWindow?, let thing = MouseTest.things(in: window).first(where: { $0.label == what }) else { print("tour: no \(what) to click"); break }
            print(String(format: "tour: %@ is at %.0f, %.0f of %.0f x %.0f", what, thing.frame.midX, window.frame.height - thing.frame.midY, window.frame.width, window.frame.height))
            await MouseTest.click(NSPoint(x: thing.frame.midX, y: thing.frame.midY), in: window)
        case "tv", "here": // the film goes on a pretend TV, or comes back (macOS's own list of TVs isn't opened)
            guard let player = delegate.players.last?.model else { break }
            TVPlayer.pretends = true
            if parts[0] == "here" { player.tv.comeBack(); break }
            player.tv.menuOpened()
            player.tv.menuClosed()
            player.tv.pretend(active: true)
        case "previews": Preferences.shared.previews = what == "on" // (silent ones, on a film's page)
        case "touch": delegate.players.last?.model.touch() // the player's controls come up
        case "sidebar": _ = controller.window?.firstResponder?.tryToPerform(#selector(NSSplitViewController.toggleSidebar(_:)), with: nil)
        case "shut": model.closeMenu()
        case "menu": if let menu = ListMenu(rawValue: what) { model.open(menu) } // on a page of titles
        case "pick", "sort":
            let list = model.listOnShow
            if let order = TitleOrder(rawValue: what), parts[0] == "sort" { list.sort(by: order) }
            else if let choice = list.menus.flatMap(list.choices).joined().first(where: { $0.name == what }) { list.toggle(what, in: choice.filter) }
            else { print("tour: nothing called \(what) to choose") }
        case "leave": model.live.close()
        case "info": PosterTest.goOn(model)
        case "preview":
            guard let entry else { print("tour: no \(what)"); break }
            model.previews.want(entry)
            for _ in 0..<900 where model.previews.kept[entry.id] == nil { try? await Task.sleep(for: .seconds(0.1)) }
            print("tour: \(what)'s preview is \(model.previews.kept[entry.id] == nil ? "missing" : "there")")
        case "play":
            guard let entry else { print("tour: no \(what)"); break }
            model.play(entry, start: .beginning)
            for _ in 0..<100 where delegate.players.last?.model.time ?? 0 < 0.2 { try? await Task.sleep(for: .seconds(0.1)) }
            guard let window = delegate.players.last?.window else { break }
            window.ignoresMouseEvents = true
            controller.window?.orderOut(nil)
            let shape = window.contentAspectRatio, size = NSSize(width: 1280, height: shape.width > 0 ? (1280 * shape.height / shape.width).rounded() : 720)
            window.setContentSize(size)
            window.center()
        case "seek": delegate.players.last?.model.seek(to: Double(what) ?? 0)
        case "card": if let player = delegate.players.last?.model { delegate.tellAbout(player.url, to: player) }
        case "pause": delegate.players.last?.model.togglePlay()
        case "drive": if let drive = model.drives.first(where: { $0.name == what }) { model.section = .drive(drive.id) } else { print("tour: no \(what)") }
        case "nas":
            ServerConnector.standIn = ["Living Room NAS", "Office Mac"]
            NetworkConnection.standIn = { _ in Thread.sleep(forTimeInterval: 30); return ECANCELED } // (macOS's own window would come)
            model.askingForServer = true
        case "connect" where model.visiting == nil: model.connector?.connect(to: what)
        case "link":
            delegate.openWebLink(nil)
            // (Over the library, wherever that is: a recording can be made in a corner.)
            if let library = controller.window?.frame { NSApp.windows.first { $0.title == "Open Web Link" }?.setFrameTopLeftPoint(NSPoint(x: library.minX + 590, y: library.maxY - 190)) }
            if let opener = delegate.openLink?.opener { await type(what, into: \.text, of: opener) }
        case "server": model.addFromServer()
        case "address": if let page = model.visiting { await type(what, into: \.text, of: page) }
        case "name": if let page = model.visiting { await type(what, into: \.user, of: page) }
        case "word": if let page = model.visiting { await type(what, into: \.password, of: page) }
        case "connect", "into":
            if parts[0] == "into" { model.visiting?.goInto(what) } else { model.visiting?.connect() }
            for _ in 0..<100 where model.visiting?.isAsking == true { try? await Task.sleep(for: .seconds(0.05)) }
            if let said = model.visiting?.problem { print("tour: \(said)") }
        case "add": model.visiting?.choose()
        case "guesses": madeUpGuesses(model)
        case "yes": if let item = model.lookRows.first(where: { $0.name == what }), let guess = item.guesses.first { model.sayYes(item, to: guess) } else { print("tour: no guess for \(what)") }
        case "app": // (the others look as they do on a Mac without them)
            CloudService.standIns = nil
            // (One that isn't on this Mac can be a folder made to look like it, "<TUNNEL_DEMO_APPS>/Box.app".)
            let made = ProcessInfo.processInfo.environment["TUNNEL_DEMO_APPS"].map { URL(filePath: $0) }
            CloudService.standIns = Dictionary(uniqueKeysWithValues: what.split(separator: ",").map(String.init).compactMap { name in
                let like = made?.appending(path: name + ".app")
                return (CloudService.named(name)?.app ?? like.flatMap { FileManager.default.fileExists(atPath: $0.path) ? $0 : nil }).map { (name, $0) }
            })
        case "arrives": // (its folder turns up in the pretend place, as when somebody signs in)
            if let place = ProcessInfo.processInfo.environment["TUNNEL_CLOUD"], let service = CloudService.named(what) {
                let folder = URL(filePath: place).appending(path: service.isICloud ? "iCloud" : service.folder + "-anna@example.com")
                try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                try? Data("Holiday".utf8).write(to: folder.appending(path: "Holiday.txt"))
            }
        case "service": model.addingService = CloudService.named(what)
        case "close": model.addingService = nil
        default: return false
        }
        return true
    }

    /// Files of the demo library with names nobody could place, and a TMDB on this Mac alone that knows better.
    private static func madeUpGuesses(_ model: LibraryModel) {
        let art = URL(filePath: ProcessInfo.processInfo.environment["TUNNEL_DEMO_ART"] ?? "")
        let known: [(id: Int, file: String, title: String, year: Int, story: String, kind: TMDB.Kind)] = [
            (1, "nrthbd fnl cut", "Northbound", 2026, "A retired train driver takes the last sleeper north to return a violin he stole forty years ago.", .movie),
            (2, "cartogrphr sisters", "The Cartographers", 2024, "Three sisters map a coast that moves a little every night.", .tv),
            (3, "garden made of glass", "The Glass Garden", 2024, "A botanist finds a garden that only blooms in the dark.", .movie),
        ]
        let answers = known.map { item -> [String: Any] in
            let name = item.kind == .tv ? item.title : "\(item.title) (\(item.year))"
            return ["id": item.id, "title": item.title, "name": item.title, "release_date": "\(item.year)-02-03", "first_air_date": "\(item.year)-02-03", "overview": item.story,
                    "vote_count": 900, "poster_path": "/\(name)-poster.jpg", "backdrop_path": "/\(name)-fanart.jpg"]
        }
        nonisolated(unsafe) let pages = answers // (never changed)
        TMDB.standIn = { path, _ in
            let parts = path.split(separator: "/")
            guard parts.count == 2, let page = pages.first(where: { $0["id"] as? Int == Int(parts[1]) }) else { return [:] }
            return page
        }
        TMDB.standInPictures = { try? Data(contentsOf: art.appending(path: String($0.dropFirst()))) }
        model.waitForTests { entries in
            zip(known, answers).compactMap { item, answer in
                let files = entries.filter { TMDB.normalized($0.lookup.title) == TMDB.normalized(item.file) && TMDB.normalized($0.title) == TMDB.normalized(item.file) }
                return files.isEmpty ? nil : Unplaced(id: files[0].lookup.key, entries: files, guesses: [TMDB.Candidate(answer, item.kind)].compactMap { $0 })
            }
        }
    }

    /// Letter by letter, as somebody types.
    private static func type<Page: AnyObject>(_ words: String, into field: ReferenceWritableKeyPath<Page, String>, of page: Page) async {
        for letter in words {
            page[keyPath: field].append(letter)
            try? await Task.sleep(for: .seconds(0.035))
        }
    }

    /// The page in front glides to so many points from its top: the page is the tallest thing that scrolls.
    private static func scroll(to down: Double, in window: NSWindow) {
        func scrolls(_ view: NSView) -> [NSScrollView] { ((view as? NSScrollView).map { [$0] } ?? []) + view.subviews.flatMap(scrolls) }
        guard let page = window.contentView.map(scrolls)?.filter({ $0.frame.width > 500 && !$0.isHiddenOrHasHiddenAncestor })
            .max(by: { ($0.documentView?.frame.height ?? 0) < ($1.documentView?.frame.height ?? 0) }) else { return }
        NSAnimationContext.runAnimationGroup { motion in
            motion.duration = 1.3
            motion.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            page.contentView.animator().setBoundsOrigin(NSPoint(x: 0, y: down))
        }
    }

    private static func press(_ key: (UInt16, String), _ modifiers: NSEvent.ModifierFlags, in window: NSWindow) {
        let arrow = key.1.unicodeScalars.first!.value >= 0xF700
        for type in [NSEvent.EventType.keyDown, .keyUp] {
            guard let event = NSEvent.keyEvent(with: type, location: .zero, modifierFlags: arrow ? modifiers.union([.function, .numericPad]) : modifiers,
                                               timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber, context: nil,
                                               characters: key.1, charactersIgnoringModifiers: key.1, isARepeat: false, keyCode: key.0) else { return }
            NSApp.sendEvent(event)
        }
    }

    static func run(_ controller: LibraryWindowController) {
        guard let window = controller.window else { return }
        let model = controller.model
        let pasteboard = NSPasteboard.general, before = pasteboard.string(forType: .string)

        func press(_ key: (UInt16, String), _ modifiers: NSEvent.ModifierFlags = []) { Self.press(key, modifiers, in: window) }
        var ring: String? { model.keys.ring(on: model.pages.last) }
        func command(_ letter: String) { press((0, letter), .command) }

        Task { @MainActor in
            /// Waits, and takes the keyboard back if someone using the Mac clicked elsewhere meanwhile.
            @MainActor func wait(_ seconds: Double = 0.45) async {
                try? await Task.sleep(for: .seconds(seconds))
                for attempt in 0..<20 where !window.isKeyWindow {
                    if attempt == 0 { print("keys: the window lost the keyboard to something else") }
                    NSApp.activate()
                    window.makeKeyAndOrderFront(nil)
                    try? await Task.sleep(for: .seconds(0.5))
                }
            }
            window.makeKeyAndOrderFront(nil)
            NSApp.activate()
            await wait(1.5)
            SelfTest.check(window.isKeyWindow, "the library's window has the keys")
            controller.takeSidebar()
            await wait()

            // Down the sidebar, and into the page.
            press(Key.down)
            await wait()
            SelfTest.check(model.section == .films, "down in the sidebar goes to Films")
            press(Key.right)
            await wait()
            let first = model.films.first.map { "poster-\($0.id)" }
            SelfTest.check(ring == first && first != nil, "right goes into the page, to the first film (\(ring ?? "nothing"))")
            press(Key.right)
            await wait()
            let second = model.films.dropFirst().first
            SelfTest.check(ring == second.map { "poster-\($0.id)" }, "right again, to the second")
            press(Key.enter)
            await wait(1)
            SelfTest.check(second != nil && model.pages == [.film(second!.id)] && ring == "button-play", "Return opens its page, with the ring on Play (\(ring ?? "nothing"))")

            // On a film's page: the tick, the people, someone's page, and back twice.
            while let on = ring, !on.hasPrefix("cast-") {
                press(Key.down)
                await wait(0.3)
                if ring == on { break }
            }
            let someone = ring
            SelfTest.check(someone?.hasPrefix("cast-") == true, "down the page to the cast (\(someone ?? "nothing"))")
            press(Key.enter)
            await wait(1)
            SelfTest.check(model.pages.count == 2 && ring?.hasPrefix("poster-") == true, "Return opens someone's page, with the ring on a film of theirs")
            press(Key.escape)
            await wait(1)
            SelfTest.check(model.pages.count == 1 && ring == someone, "Escape goes back, the ring where it was (\(ring ?? "nothing"))")
            command("[")
            await wait(1)
            SelfTest.check(model.pages.isEmpty && ring == second.map { "poster-\($0.id)" }, "⌘[ goes back too (\(ring ?? "nothing"))")
            press(Key.left)
            await wait()
            press(Key.left)
            await wait()
            SelfTest.check(ring == nil, "left from the first film leaves the page")
            press(Key.up)
            await wait()
            SelfTest.check(model.section == .home, "and up goes to Home in the sidebar")

            // A search: ⌘F, pasted, Return to its results, Escape to leave it.
            command("f")
            await wait()
            pasteboard.clearContents()
            pasteboard.setString("north", forType: .string)
            command("v")
            await wait()
            SelfTest.check(model.searchText == "north", "⌘F and ⌘V search for what was copied (“\(model.searchText)”)")
            pasteboard.clearContents() // (what the owner had copied goes back)
            if let before { pasteboard.setString(before, forType: .string) }
            press(Key.enter)
            await wait()
            SelfTest.check(ring?.hasPrefix("poster-") == true, "Return goes to the results (\(ring ?? "nothing"))")
            press(Key.escape)
            await wait()
            SelfTest.check(model.searchText.isEmpty, "Escape leaves the search")

            // Every key that means something to a film is a plain letter here.
            command("f")
            await wait()
            for letter in "mwc 0.,k" { press((0, String(letter))) }
            await wait()
            SelfTest.check(model.searchText == "mwc 0.,k", "typing in the search field loses no letter (“\(model.searchText)”)")
            model.searchText = ""
            await wait()

            // Choosing in the sidebar always goes there, whatever was open.
            model.searchText = "north"
            await wait()
            command("2")
            await wait()
            SelfTest.check(model.searchText.isEmpty && model.section == .films, "⌘2 goes to Films out of a search")
            if let film = model.films.first { model.pages = [.film(film.id)] }
            await wait(0.8)
            let opened = model.pages.count == 1
            model.choose(.films)
            await wait()
            SelfTest.check(opened && model.pages.isEmpty, "choosing Films again goes back to it from a film's page")

            // A show: the seasons and episodes are reached one by one.
            command("3")
            await wait()
            if let show = model.shows.first {
                model.pages = [.show(show.name)]
                await wait(1)
                controller.takePage()
                await wait()
                var seen: [String] = []
                for _ in 0..<14 {
                    if let on = ring, seen.last != on { seen.append(on) }
                    press(Key.down)
                    await wait(0.25)
                }
                SelfTest.check(seen.filter { $0.hasPrefix("episode-") }.count == show.episodes.count, "down a show's page passes each of its \(show.episodes.count) episodes (\(seen.joined(separator: ", ")))")
            }
            // Titles that wait for a look (D102): along the answers, and down from one title to the next.
            SelfTest.pretendUnplaced(model)
            await wait(0.6)
            model.choose(.needsALook)
            await wait(0.8)
            controller.takePage()
            await wait()
            var rings: [String] = []
            for key in [Key.right, Key.right, Key.down, Key.left] {
                if let ring { rings.append(ring) }
                press(key)
                await wait(0.3)
            }
            SelfTest.check(rings.map { $0.split(separator: "-").prefix(2).joined(separator: "-") }.prefix(3) == ["look-yes", "look-other", "look-leave"] && ring?.hasPrefix("look-") == true, "the arrows go along a title's answers and down to the next (\((rings + [ring ?? "none"]).joined(separator: ", ")))")
            model.waitForTests(nil)
            TMDB.standIn = nil
            // Every place films come from (D103): along a row and down to the next, and Return opens one.
            model.choose(.addFilms)
            await wait(1.2)
            controller.takePage()
            await wait()
            var places: [String] = []
            for key in [Key.right, Key.down, Key.down] {
                if let ring { places.append(ring) }
                press(key)
                await wait(0.3)
            }
            SelfTest.check(places.first == "source-folder" && Set(places).count == 3 && places.allSatisfy { $0.hasPrefix("source-") }, "the arrow keys go through the places films come from (\(places.count) of them)")
            SelfTest.finish()
        }
    }
}
