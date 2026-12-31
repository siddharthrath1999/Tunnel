// TUNNEL_SELFTEST=library-demo TUNNEL_PROBE=layout TUNNEL_DEMO=testdata/odd (scripts/make-odd-library.sh): every page of
// the library, in the smallest window, a usual one and a big one, with films whose pictures, artwork, names and stories
// are nothing like the demo's (decision D94). Everything on a page is measured where VoiceOver would find it: nothing may
// start under the sidebar or run off the right (a shelf's later cards do), lie on anything else, or sit in the title bar.
// Works in a corner of the screen (TUNNEL_SLOT); TUNNEL_SHOTS=<folder>, with TUNNEL_BEHIND=1, keeps a picture of each.
import AppKit
import SwiftUI

@MainActor
enum LayoutTest {
    private struct Piece {
        let label: String, role: String, frame: NSRect
        /// In a row that goes on past the window's edge.
        let inShelf: Bool
        /// The labelled things around it, which it may of course lie on.
        let around: [Int]
        let number: Int
    }

    private static func pieces(in window: NSWindow) -> [Piece] {
        var found: [Piece] = []
        func look(_ element: AnyObject, _ depth: Int, _ inShelf: Bool, _ around: [Int]) {
            guard depth < 90 else { return }
            let label = MouseTest.name(of: element)
            let frame = window.convertFromScreen(element.accessibilityFrame?() ?? .zero), role = (element.accessibilityRole?() ?? nil)?.rawValue ?? ""
            var around = around, inShelf = inShelf
            if role == "AXScrollArea", frame.height < window.frame.height * 0.7 { inShelf = true }
            if !label.isEmpty, frame.width > 0, ["AXButton", "AXStaticText", "AXLink", "AXHeading", "AXImage", "AXMenuButton", "AXCheckBox"].contains(role) {
                found.append(Piece(label: label, role: role, frame: frame, inShelf: inShelf, around: around, number: found.count))
                around.append(found.count - 1)
            }
            var children = (element.accessibilityChildren?() ?? nil) ?? []
            if children.isEmpty, let view = element as? NSView { children = view.subviews }
            for child in children where !(child is NSOutlineView) { look(child as AnyObject, depth + 1, inShelf, around) }
        }
        if let content = window.contentView?.superview { look(content, 0, false, []) }
        return found
    }

    /// Whatever can be pressed and has no name to say, or only its symbol's ("xmark", "chevron.left"): VoiceOver would say
    /// "button", or nonsense (D131).
    static func nameless(in window: NSWindow) -> [String] {
        var found: [String] = []
        let macOSs = [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton].compactMap { window.standardWindowButton($0) }.map { $0.convert($0.bounds, to: nil) }
        func look(_ element: AnyObject, _ depth: Int) {
            guard depth < 90 else { return }
            let role = (element.accessibilityRole?() ?? nil)?.rawValue ?? "", frame = window.convertFromScreen(element.accessibilityFrame?() ?? .zero)
            var said = MouseTest.name(of: element)
            for other in ["accessibilityHelp", "accessibilityPlaceholderValue"] where said.isEmpty {
                if let object = element as? NSObject, object.responds(to: Selector((other))) { said = object.value(forKey: other) as? String ?? "" }
            }
            // (The window's own three buttons are macOS's.)
            let isOurs = !macOSs.contains { abs($0.midX - frame.midX) < 3 && abs($0.midY - frame.midY) < 3 }
            if ["AXButton", "AXMenuButton", "AXPopUpButton", "AXCheckBox", "AXSlider", "AXTextField", "AXRadioButton", "AXLink"].contains(role), isOurs, frame.width > 1, frame.height > 1,
               said.trimmingCharacters(in: .whitespaces).isEmpty || said.wholeMatch(of: #/[a-z0-9]+(\.[a-z0-9]+)+/#) != nil || ["xmark", "play", "pause", "plus", "minus", "gear", "ellipsis", "checkmark"].contains(said) {
                found.append("\(role.dropFirst(2)) “\(said)” at \(Int(frame.midX)),\(Int(frame.midY)) (\(Int(frame.width)) × \(Int(frame.height)))")
            }
            var children = (element.accessibilityChildren?() ?? nil) ?? []
            if children.isEmpty, let view = element as? NSView { children = view.subviews }
            for child in children where !(child is NSScroller) { look(child as AnyObject, depth + 1) }
        }
        if let content = window.contentView?.superview { look(content, 0) }
        return found
    }

    private static func split(in window: NSWindow) -> NSSplitView? {
        func look(_ view: NSView) -> NSSplitView? { (view as? NSSplitView) ?? view.subviews.lazy.compactMap(look).first }
        return window.contentView.flatMap(look)
    }

    /// What's wrong with the page as it stands, in words.
    static func faults(in window: NSWindow, atTop: Bool, titleBar: CGFloat = 52) -> (measured: Int, faults: [String]) {
        guard let split = split(in: window), let page = split.arrangedSubviews.last else { return (0, ["no page to measure"]) }
        let space = page.convert(page.bounds, to: nil), all = pieces(in: window)
        // (The page may lie under a sidebar of glass: what counts is where the sidebar ends.)
        let sidebar = split.isSubviewCollapsed(split.arrangedSubviews[0]) ? 0 : split.arrangedSubviews[0].convert(split.arrangedSubviews[0].bounds, to: nil).maxX
        let left = max(space.minX, sidebar), right = space.maxX, bar = window.frame.height - titleBar
        // (A page scrolled down passes under the title bar, whose own buttons lie on it.)
        func isBars(_ piece: Piece) -> Bool { piece.role != "AXStaticText" && piece.role != "AXHeading" && piece.frame.minY > bar - 4 && piece.frame.height < 60 }
        let shown = all.filter { $0.frame.midX > left && $0.frame.maxY > 0 && !isBars($0) && (atTop || $0.frame.minY < bar - 20) }
        var faults: [String] = []
        func name(_ piece: Piece) -> String { "“\(piece.label.prefix(36))” (\(piece.role.dropFirst(2)) \(Int(piece.frame.minX))…\(Int(piece.frame.maxX)) × \(Int(piece.frame.minY))…\(Int(piece.frame.maxY)))" }
        for piece in shown {
            // (The seasons' row scrolls along to the chosen one.)
            // (The margin is 28, and a person's card is 10 wider than the photo that keeps to it.)
            if piece.frame.minX < left + 17.5, !(piece.inShelf && piece.label.hasPrefix("Season ")) { faults.append("\(name(piece)) starts under the sidebar or in the margin (the page begins at \(Int(left)))") }
            if !piece.inShelf, piece.frame.maxX > right - 8 { faults.append("\(name(piece)) runs off the right (the page ends at \(Int(right)))") }
            if atTop, piece.frame.maxY > bar + 1 { faults.append("\(name(piece)) is up in the title bar (it ends at \(Int(bar)))") }
        }
        for one in shown {
            for other in shown where other.number > one.number && !other.around.contains(one.number) {
                let both = one.frame.intersection(other.frame)
                if both.width > 3, both.height > 3 { faults.append("\(name(one)) lies on \(name(other))") }
            }
        }
        return (shown.count, faults)
    }

    static func run(_ controller: LibraryWindowController) {
        guard let window = controller.window else { return }
        let model = controller.model, shots = ProcessInfo.processInfo.environment["TUNNEL_SHOTS"].map { URL(filePath: $0, directoryHint: .isDirectory) }
        func wait(_ seconds: Double) async { try? await Task.sleep(for: .seconds(seconds)) }
        /// The page scrolls down by this much (nil: to its foot).
        @MainActor func scroll(_ down: CGFloat?) {
            func scrolls(_ view: NSView) -> [NSScrollView] { ((view as? NSScrollView).map { [$0] } ?? []) + view.subviews.flatMap(scrolls) }
            guard let page = window.contentView.map(scrolls)?.filter({ $0.frame.width > 500 && !$0.isHiddenOrHasHiddenAncestor })
                .max(by: { ($0.documentView?.frame.height ?? 0) < ($1.documentView?.frame.height ?? 0) }), let document = page.documentView else { return }
            let most = max(0, document.frame.height - page.contentView.bounds.height)
            page.contentView.scroll(to: NSPoint(x: 0, y: min(down ?? most, most)))
            page.reflectScrolledClipView(page.contentView)
        }
        @MainActor func picture(_ page: String, _ size: String) async {
            guard let shots else { return }
            try? FileManager.default.createDirectory(at: shots, withIntermediateDirectories: true)
            let shot = Process()
            shot.executableURL = URL(filePath: "/usr/sbin/screencapture")
            shot.arguments = ["-x", "-o", "-l", "\(window.windowNumber)", shots.appendingPathComponent("\(size) \(page).png".replacingOccurrences(of: "/", with: "-")).path]
            try? shot.run()
            while shot.isRunning { await wait(0.05) }
        }
        @MainActor func look(_ page: String, _ size: String, atTop: Bool = true) async {
            var (measured, wrong) = faults(in: window, atTop: atTop)
            // (Something may still have been moving, on a busy Mac for longer: what's wrong has to be wrong twice, in the same place.)
            for _ in 0..<8 where !wrong.isEmpty {
                let before = wrong
                await wait(0.8)
                (measured, wrong) = faults(in: window, atTop: atTop)
                if wrong == before { break }
            }
            SelfTest.check(measured > 0 && wrong.isEmpty, "\(size): \(page), \(measured) things in their places" + (wrong.isEmpty ? "" : ", but \(wrong.count) not: \(wrong.prefix(4).joined(separator: "; "))"))
            for one in nameless(in: window) where !unnamed.contains("\(page): \(one)") { unnamed.append("\(page): \(one)") }
            await picture(page, size)
        }
        var unnamed: [String] = []
        Task { @MainActor in
            NSApp.accessibilitySetValue(true as NSNumber, forAttribute: NSAccessibility.Attribute(rawValue: "AXEnhancedUserInterface"))
            for entry in model.films + model.shows.prefix(1).flatMap({ $0.episodes.prefix(1) }) {
                if let duration = entry.duration { ViewerMemory.remember(duration * 0.4, duration: duration, for: entry.url) }
            }
            await withCheckedContinuation { done in model.reload { done.resume() } }
            // Each film gets its turn at the top of Home: the one watched last.
            @MainActor func bringToTop(_ film: LibraryEntry) async {
                if let duration = film.duration { ViewerMemory.remember(duration * 0.41, duration: duration, for: film.url) }
                await withCheckedContinuation { done in model.reload { done.resume() } }
            }
            let least = window.delegate?.windowWillResize?(window, to: NSSize(width: 300, height: 200)) ?? .zero
            SelfTest.check(least == LibraryWindowController.smallest, "the window can't be made smaller than its pages need (\(least))")
            let sizes: [(name: String, size: NSSize, sidebar: Bool)] = [("smallest", LibraryWindowController.smallest, true), ("usual", NSSize(width: 1180, height: 760), true),
                                                                        ("usual, no sidebar", NSSize(width: 1180, height: 760), false), ("big", NSSize(width: 1460, height: 880), true)]
            // (TUNNEL_SIZE=big: only that one, so that four copies can share the work.)
            for entry in model.films + model.shows.map({ $0.episodes[0] }) { model.setInMyList(entry, true) } // (My List, and its row on Home, with every kind of picture)
            for (size, frame, sidebar) in sizes where [nil, size].contains(ProcessInfo.processInfo.environment["TUNNEL_SIZE"]) {
                SelfTest.takeCorner(window, size: frame)
                await wait(0.5)
                if let split = split(in: window), split.isSubviewCollapsed(split.arrangedSubviews[0]) == sidebar {
                    (split.delegate as? NSSplitViewController)?.toggleSidebar(nil)
                    await wait(0.8)
                    SelfTest.check(split.isSubviewCollapsed(split.arrangedSubviews[0]) != sidebar, "\(size): the sidebar is \(sidebar ? "there" : "away")")
                }
                model.pages = []
                model.searchText = ""
                model.section = .home
                await wait(1.2)
                for film in model.films where size == "usual" || ["Long", "Tall", "Wide H"].contains(where: { film.title.contains($0) || film.url.lastPathComponent.hasPrefix($0) }) {
                    await bringToTop(film)
                    await wait(0.7)
                    await look("Home with \(film.url.deletingPathExtension().lastPathComponent)", size)
                }
                scroll(nil)
                await wait(0.4)
                await look("Home's foot", size, atTop: false)
                scroll(0)
                for section in [LibraryModel.Section.films, .shows, .mine, .genres] {
                    model.section = section
                    await wait(0.7)
                    await look("\(section)", size)
                }
                if let genre = model.genres.first {
                    model.pages = [.genre(genre.name)]
                    await wait(0.8)
                    await look("the genre \(genre.name)", size)
                    model.pages = []
                }
                // Titles that wait for a look, with guesses as long as they come.
                SelfTest.pretendUnplaced(model)
                await wait(0.5)
                model.section = .needsALook
                await wait(0.8)
                await look("Needs a Look", size)
                @MainActor func press(_ name: String) -> Bool { MouseTest.things(in: window).first { $0.label.hasPrefix(name) && $0.role == "AXButton" }.map { $0.element.accessibilityPerformPress?() == true } ?? false }
                if size == "usual" {
                    let rows = model.lookRows.count
                    let left = press("Leave ")
                    await wait(0.8)
                    SelfTest.check(left && press("Yes, "), "usual: its buttons can be pressed")
                    await wait(0.8)
                    SelfTest.check(model.answers.values.map(\.kind).contains(.left) && model.answers.values.map(\.kind).contains(.failed) && model.lookRows.count == rows, "usual: one is left as it is, another says TMDB can't be reached, and every row is still there")
                    await look("Needs a Look with answers", size)
                    SelfTest.check(press("Undo"), "usual: Undo can be pressed")
                    await wait(0.8)
                    SelfTest.check(!model.answers.values.map(\.kind).contains(.left), "usual: and takes it back")
                }
                scroll(nil)
                await wait(0.4)
                await look("its foot", size, atTop: false)
                scroll(0)
                model.waitForTests(nil)
                TMDB.standIn = nil
                // Every place films come from, and how to add one that isn't here.
                model.section = .addFilms
                await wait(1.2)
                await look("Add Films and Shows", size)
                scroll(nil)
                await wait(0.4)
                await look("its foot", size, atTop: false)
                scroll(0)
                model.section = .films
                await withCheckedContinuation { done in model.reload { done.resume() } }
                // A poster that opens under the pointer, and one of Continue Watching: inside the page, with its words inside it.
                for (section, title) in [(LibraryModel.Section.films, "Wide Horizon"), (.films, "Upright"), (.home, "Square Peg"), (.home, "Wide Horizon")] where size != "big" {
                    model.section = section
                    await wait(0.8)
                    guard PosterTest.open(title, controller) else { continue } // (another library, or it's the one at the top)
                    await wait(1.4)
                    let card = model.live.place, room = split(in: window)?.arrangedSubviews.last?.bounds.size ?? .zero
                    let inside = card.map { $0.minX >= 0 && $0.minY >= 0 && $0.maxX <= room.width && $0.maxY <= room.height } == true
                    SelfTest.check(inside, "\(size): \(title), opened on \(section), is inside the page (\(card.map { "\(Int($0.minX))…\(Int($0.maxX)) × \(Int($0.minY))…\(Int($0.maxY))" } ?? "it isn't open") of \(Int(room.width)) × \(Int(room.height)))")
                    await picture("\(title) opened on \(section)", size)
                    LivePosters.pointer = { NSPoint(x: -9999, y: -9999) }
                    model.live.hold()
                    await wait(0.4)
                }
                model.searchText = "the"
                await wait(0.7)
                await look("a search", size)
                model.searchText = ""
                model.section = .films
                await wait(0.3)
                for film in model.films where size != "big" || film.title.count > 30 {
                    model.pages = [] // (the app never swaps one page for another in place either: it would stay scrolled)
                    await wait(0.4)
                    model.pages = [.film(film.id)]
                    await wait(1)
                    await look("the page of \(film.url.deletingPathExtension().lastPathComponent)", size)
                    scroll(nil)
                    await wait(0.4)
                    await look("the foot of \(film.url.deletingPathExtension().lastPathComponent)", size, atTop: false)
                }
                if let show = model.shows.first {
                    // (Its next episode is in a season far along the row: that one has to be in sight.)
                    ViewerMemory.forgetAllPlaces()
                    if let far = show.episodes.first(where: { $0.episode?.season == 13 }), let duration = far.duration { ViewerMemory.remember(duration * 0.3, duration: duration, for: far.url) }
                    await withCheckedContinuation { done in model.reload { done.resume() } }
                    model.pages = [.show(show.name)]
                    await wait(1)
                    await look("a show", size)
                    scroll(frame.height * 0.7)
                    await wait(0.4)
                    await look("its episodes", size, atTop: false)
                    if show.seasons.contains(13), let page = split(in: window)?.arrangedSubviews.last {
                        let chosen = pieces(in: window).first { $0.label == "Season 13" }?.frame, space = page.convert(page.bounds, to: nil)
                        SelfTest.check(chosen.map { $0.minX > space.minX && $0.maxX < space.maxX } == true, "\(size): the season that's chosen, the 13th, is in sight (\(chosen.map { "\(Int($0.minX))…\(Int($0.maxX))" } ?? "nowhere"))")
                    }
                    scroll(nil)
                    await wait(0.4)
                    await look("its foot", size, atTop: false)
                }
                if let series = model.seriesByID.values.first {
                    model.pages = [.series(series.id)]
                    await wait(1)
                    await look("a series", size)
                    scroll(nil)
                    await wait(0.4)
                    await look("its films", size, atTop: false)
                }
                if let person = model.people(named: "Ada").first ?? model.people(named: "Max").first {
                    model.pages = [.person(person.credit.id)]
                    await wait(0.8)
                    await look("a person", size)
                }
            }
            SelfTest.check(unnamed.isEmpty, "everything that can be pressed has a name to say" + (unnamed.isEmpty ? "" : ", but \(unnamed.count) haven't: \(unnamed.prefix(12).joined(separator: "; "))"))
            SelfTest.finish()
        }
    }
}
