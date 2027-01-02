// TUNNEL_SELFTEST=library-demo TUNNEL_PROBE=mouse TUNNEL_DEMO=testdata/demo: the library by mouse alone
// (decision D78). Everything is found where VoiceOver would find it and clicked there, with pointer events
// put on the app's own queue, so they take the same path as a real mouse's: past every monitor, through the
// window, to whatever is really on top. What a click opened has to be there still, a moment later: 1.4 opened
// every page, and closed it at once. Any library does: whatever isn't in it is passed over, and says so.
import AppKit
import SwiftUI

@MainActor
enum MouseTest {
    /// Something on screen that says what it is, and where (window coordinates, from the bottom left).
    struct Thing { let label: String, role: String, frame: NSRect, element: AnyObject }

    /// What an element says it is, or "". (Plain words say themselves as their value, not as a label; a menu's
    /// label may come as styled text, which Swift won't take for a String by itself.)
    static func name(of element: AnyObject) -> String {
        guard let object = element as? NSObject else { return "" }
        for what in ["accessibilityLabel", "accessibilityTitle", "accessibilityValue"] where object.responds(to: Selector((what))) {
            let said = object.value(forKey: what)
            if let name = said as? String ?? (said as? NSAttributedString)?.string, !name.isEmpty { return name }
        }
        return ""
    }

    static func things(in window: NSWindow) -> [Thing] {
        var found: [Thing] = []
        // (SwiftUI's own elements answer the same questions without saying they're accessibility elements.)
        func look(_ element: AnyObject, _ depth: Int) {
            guard depth < 80 else { return }
            let label = name(of: element)
            let frame = element.accessibilityFrame?() ?? .zero, role = (element.accessibilityRole?() ?? nil)?.rawValue ?? ""
            if !label.isEmpty || role == "AXTextField", frame.width > 0 { found.append(Thing(label: label, role: role, frame: window.convertFromScreen(frame), element: element)) }
            var children = (element.accessibilityChildren?() ?? nil) ?? []
            if let list = element as? NSOutlineView { // (its rows only answer through their views)
                children = (0..<list.numberOfRows).compactMap { list.rowView(atRow: $0, makeIfNecessary: false) }
            } else if children.isEmpty, let view = element as? NSView { children = view.subviews }
            for child in children { look(child as AnyObject, depth + 1) }
        }
        if let content = window.contentView?.superview { look(content, 0) }
        return found
    }

    /// What each row of the sidebar says, from the top.
    static func sidebar(of window: NSWindow) -> [String] {
        func list(_ view: NSView) -> NSOutlineView? { (view as? NSOutlineView) ?? view.subviews.lazy.compactMap(list).first }
        guard let list = window.contentView.flatMap(list) else { return [] }
        let rows = (0..<list.numberOfRows).compactMap { list.rowView(atRow: $0, makeIfNecessary: true) }.map { window.convertToScreen($0.convert($0.bounds, to: nil)) }
        let said = things(in: window)
        return rows.map { row in said.first { row.contains(NSPoint(x: window.convertToScreen($0.frame).midX, y: window.convertToScreen($0.frame).midY)) && $0.frame.height <= row.height + 1 }?.label ?? "" }
    }

    static func post(_ type: NSEvent.EventType, _ point: NSPoint, in window: NSWindow) {
        NSApp.postEvent(NSEvent.mouseEvent(with: type, location: point, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                                           windowNumber: window.windowNumber, context: nil, eventNumber: SelfTest.testEventNumber,
                                           clickCount: type == .mouseMoved ? 0 : 1, pressure: type == .leftMouseDown ? 1 : 0)!, atStart: false)
    }

    static func move(_ point: NSPoint, in window: NSWindow) { post(.mouseMoved, point, in: window) }

    static func click(_ point: NSPoint, in window: NSWindow) async {
        post(.mouseMoved, point, in: window)
        await wait(0.25)
        post(.leftMouseDown, point, in: window)
        await wait(0.1)
        post(.leftMouseUp, point, in: window)
    }

    private static func wait(_ seconds: Double) async { try? await Task.sleep(for: .seconds(seconds)) }

    static func run(_ controller: LibraryWindowController) {
        guard let window = controller.window else { return }
        let model = controller.model
        let real = model.onPlay
        var played: [URL] = []

        /// The page that's open, scrolled so that whatever is at this height comes to the middle.
        @MainActor func bringToMiddle(_ y: CGFloat) {
            func scrolls(_ view: NSView) -> [NSScrollView] { ((view as? NSScrollView).map { [$0] } ?? []) + view.subviews.flatMap(scrolls) }
            guard let page = window.contentView.map(scrolls)?.filter({ $0.frame.width > 500 && !$0.isHiddenOrHasHiddenAncestor })
                .max(by: { ($0.documentView?.frame.height ?? 0) < ($1.documentView?.frame.height ?? 0) }), let document = page.documentView else { return }
            let most = max(0, document.frame.height - page.contentView.bounds.height)
            page.contentView.scroll(to: NSPoint(x: 0, y: min(max(page.contentView.bounds.origin.y + window.frame.height / 2 - y, 0), most)))
            page.reflectScrolledClipView(page.contentView)
        }
        /// The first thing that fits, on screen: the page scrolls to it as a viewer would.
        @MainActor func find(_ fits: (Thing) -> Bool) async -> Thing? {
            var seen = things(in: window).first(where: fits)
            for _ in 0..<10 where seen == nil { await wait(0.1); seen = things(in: window).first(where: fits) } // (its page may still be coming)
            guard let there = seen else { return nil }
            if there.frame.midY > 40, there.frame.midY < window.frame.height - 60 { return there }
            bringToMiddle(there.frame.midY)
            await wait(0.5)
            return things(in: window).first(where: fits)
        }
        /// Clicks it, and says whether what was asked for is so a moment later, and still so after that.
        @MainActor func check(_ what: String, _ fits: (Thing) -> Bool, _ isSo: () -> Bool) async {
            guard let thing = await find(fits) else { return SelfTest.check(false, "\(what): it isn't there to click") }
            let point = NSPoint(x: thing.frame.midX, y: thing.frame.midY)
            await click(point, in: window)
            var came = false
            for _ in 0..<20 where !came { await wait(0.1); came = isSo() }
            await wait(0.6)
            let stayed = isSo()
            // (The sidebar takes no clicks while another app is in front, or a question of macOS's.)
            if !(came && stayed), !NSApp.isActive { print("self-test: \(NSWorkspace.shared.frontmostApplication?.localizedName ?? "another app") is in front, not Tunnel") }
            SelfTest.check(came && stayed, "\(what)\(came && !stayed ? ": it came, and went again" : came ? "" : ": nothing came of it") (“\(thing.label.prefix(40))” at \(Int(point.x)),\(Int(point.y)); \(model.section.map { "\($0)" } ?? "nowhere"), \(model.pages.count) pages)")
        }
        /// A sidebar row, which says its name and maybe its count; only its left part is the sidebar's.
        func row(_ name: String) -> (Thing) -> Bool { { ($0.label == name || $0.label.hasPrefix(name + ", ")) && $0.frame.maxX < 330 && $0.frame.minX < 200 && $0.frame.height < 40 } }
        func button(_ name: String) -> (Thing) -> Bool { { $0.label.hasPrefix(name) && $0.frame.minX > 200 } }
        /// A card on a page: a film's or a show's name is all it's known by.
        func card(_ title: String) -> (Thing) -> Bool { { ($0.label == title || $0.label.hasPrefix(title + ",")) && $0.frame.height > 120 && $0.frame.minX > 200 } }
        func film(_ title: String) -> LibraryModel.Page? { model.films.first { $0.title == title }.map { .film($0.id) } }

        Task { @MainActor in
            NSApp.activate()
            window.makeKeyAndOrderFront(nil)
            NSApp.accessibilitySetValue(true as NSNumber, forAttribute: NSAccessibility.Attribute(rawValue: "AXEnhancedUserInterface")) // (SwiftUI only says what's on screen when asked to)
            await wait(1.5)
            model.onPlay = { url, _ in played.append(url) }
            let asked = model.onAsked
            model.onAsked = nil // (nor the film's window, which would stay in front: there's nothing to come)

            /// What more than one page has.
            func back(_ thing: Thing) -> Bool { thing.label == "Back" || thing.label == "Go Back" }
            func play(_ thing: Thing) -> Bool { thing.label.hasPrefix("Resume") || thing.label.hasPrefix("Play") }
            func tick(_ thing: Thing) -> Bool { thing.label.contains("atched") && thing.frame.width < 60 && thing.frame.minX > 200 }
            func episode(_ show: String) -> (Thing) -> Bool { { $0.role == "AXButton" && $0.label.hasPrefix(show) && $0.frame.width > 400 && (80...200).contains($0.frame.height) } }

            // Home: its buttons, its cards, and back by the toolbar and by the sidebar.
            await check("More Info opens the page", button("More Info")) { model.pages.count == 1 }
            await check("the toolbar's Back closes it", back) { model.pages.isEmpty }
            await check("Play or Resume on Home plays", play) { played.count == 1 }
            if let newest = model.recentlyAdded.first(where: { $0.episode == nil }) {
                await check("a poster on Home opens its film", card(newest.title)) { model.pages == [.film(newest.id)] }
                await check("Home in the sidebar goes back to it", row("Home")) { model.pages.isEmpty && model.section == .home }
            }

            // Films: every poster in view opens its own page.
            await check("Films in the sidebar", row("Films")) { model.section == .films }
            for one in model.films.prefix(2) {
                await check("a poster in Films opens its film", card(one.title)) { model.pages == [.film(one.id)] }
                await check("Films in the sidebar goes back", row("Films")) { model.pages.isEmpty && model.section == .films }
            }
            // A film's page: Play, the tick, its people, their films.
            if let one = model.films.first(where: { !$0.info.cast.isEmpty }) ?? model.films.first {
                await check("its poster", card(one.title)) { model.pages == [.film(one.id)] }
                if model.tmdbAvailable {
                    await check("Fix the Match opens", { $0.label.hasPrefix("Fix the Match") }) { window.attachedSheet != nil }
                    model.fixing = nil
                    await wait(0.8)
                    bringToMiddle(window.frame.height * 3) // back up to the top
                    await wait(0.4)
                }
                let before = played.count, watched = model.isWatched(one)
                await check("Play on its page plays it", play) { played.count == before + 1 && played.last == one.url }
                await check("its tick", tick) { model.isWatched(one) != watched }
                model.setWatched([one], watched)
                if let person = one.info.cast.first {
                    await check("someone in its cast opens their page", { $0.label.hasPrefix(person.name) && $0.frame.height > 60 }) { model.pages.count == 2 && model.pages.last == .person(person.id) }
                    let theirs = model.films.first { film in (film.info.cast + film.info.directors).contains { $0.id == person.id } }
                    if let other = theirs {
                        await check("a film of theirs opens from there", card(other.title)) { model.pages.count == 3 }
                        await check("Back goes one page", back) { model.pages.count == 2 }
                    }
                    await check("Back again", back) { model.pages.count == 1 }
                }
                if let maker = one.info.directors.first {
                    await check("its director's name opens their page", { $0.label == maker.name && $0.frame.height < 40 }) { model.pages.last == .person(maker.id) }
                }
                await check("Home, from a page two deep", row("Home")) { model.pages.isEmpty && model.section == .home }
            }

            // Shows: the show, its seasons, an episode.
            if let show = model.shows.first {
                await check("Shows in the sidebar", row("Shows")) { model.section == .shows }
                await check("a show's poster opens its page", card(show.name)) { model.pages == [.show(show.name)] }
                if show.seasons.count > 1, let last = show.seasons.last {
                    await check("a season", { $0.label == (last == 0 ? "Specials" : "Season \(last)") && $0.frame.height < 50 }) { model.pages == [.show(show.name)] }
                }
                let before = played.count
                await check("an episode plays", episode(show.name)) { played.count == before + 1 }
            } else { print("mouse: no show here") }

            // My List and Genres (D112), and a title on both.
            if let one = model.films.first(where: { !$0.genres.isEmpty }), let genre = ListedTitle.shelves(of: one).first {
                await check("My List in the sidebar", row("My List")) { model.section == .mine && model.pages.isEmpty }
                model.setInMyList(one, true)
                await wait(0.8)
                await check("a poster on My List opens its film", card(one.title)) { model.pages == [.film(one.id)] }
                await check("the bookmark takes it off", button("On My List")) { !model.isInMyList(one) }
                await check("and puts it back", button("Add to My List")) { model.isInMyList(one) }
                await check("Genres in the sidebar", row("Genres")) { model.section == .genres && model.pages.isEmpty }
                await check("a genre opens", { $0.label.hasPrefix(genre + ", ") && $0.frame.height > 100 }) { model.pages == [.genre(genre)] }
                await check("a film in it opens", card(one.title)) { model.pages == [.genre(genre), .film(one.id)] }
                await check("Back to the genre", back) { model.pages == [.genre(genre)] }
                await check("Back to them all", back) { model.pages.isEmpty && model.section == .genres }
            } else { print("mouse: no genres here") }

            // With another window in front, as a film's is: the first click counts, in the sidebar too (D138).
            let other = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 240, height: 120), styleMask: [.titled], backing: .buffered, defer: false)
            other.isReleasedWhenClosed = false
            for (name, section) in [("Films", LibraryModel.Section.films), ("Shows", .shows), ("Films", .films)] {
                other.makeKeyAndOrderFront(nil)
                await wait(0.4)
                let behind = other.isKeyWindow
                await check("the first click on \(name) in the sidebar, with another window in front", row(name)) { behind && model.section == section && model.pages.isEmpty }
            }
            other.close()

            // A drive or a folder, and a film from there.
            if let drive = model.drives.first(where: { !$0.isThisMac && !$0.folders.isEmpty }) {
                await check("a drive in the sidebar", row(drive.name)) { model.section == .drive(drive.id) && model.pages.isEmpty }
                if let one = model.cards(for: model.entries(on: drive.id)).first(where: { $0.episode == nil }) {
                    await check("a film on it", card(one.title)) { model.pages == [.film(one.id)] }
                }
            }

            // A search: typed after a click in its field, a result opened, and out again by the sidebar.
            if let wanted = model.films.last {
                await check("a click in the search field", { $0.role == "AXTextField" }) { window.firstResponder is NSText }
                (window.firstResponder as? NSTextView)?.insertText(wanted.title, replacementRange: NSRange(location: NSNotFound, length: 0))
                await wait(1)
                SelfTest.check(model.searchText == wanted.title, "typing in it searches")
                await check("a film it found opens", card(wanted.title)) { model.pages == film(wanted.title).map { [$0] } }
                await check("and the sidebar leaves the search", row("Films")) { model.searchText.isEmpty && model.pages.isEmpty && model.section == .films }
            }

            // Titles that wait for a look (D102): left, taken back, looked up by hand.
            SelfTest.pretendUnplaced(model)
            await wait(1)
            await check("Needs a Look in the sidebar", row("Needs a Look")) { model.section == .needsALook && model.pages.isEmpty }
            let waiting = model.needsALook.count
            await check("Leave It", { $0.label.hasPrefix("Leave ") && $0.role == "AXButton" }) { model.answers.values.contains { $0.kind == .left } && model.lookRows.count == waiting }
            await check("Undo", { $0.label.hasPrefix("Undo") && $0.role == "AXButton" }) { model.answers.isEmpty }
            await check("Yes, without the internet", { $0.label.hasPrefix("Yes, ") && $0.role == "AXButton" }) { model.answers.values.contains { $0.kind == .failed } }
            await check("Something Else…", { $0.label.hasPrefix("Look up ") && $0.role == "AXButton" }) { model.fixing != nil }
            model.fixing = nil
            await wait(0.8)
            model.waitForTests(nil)
            TMDB.standIn = nil
            await withCheckedContinuation { done in model.reload { done.resume() } }

            // Every place films come from (D103), and out again by the sidebar.
            let chooser = LibraryModel.chooserStandIn
            var offered: URL??
            LibraryModel.chooserStandIn = { offered = $0; return [] }
            await check("Add Films and Shows, at the sidebar's foot", { $0.label == "Add Films and Shows" && $0.role == "AXButton" }) { model.section == .addFilms }
            await wait(1)
            await check("Folder on This Mac", { $0.label.hasPrefix("Folder on This Mac") }) { offered != nil }
            if let missing = model.sourceGroups[1].sources.first(where: { $0.state == .missing }) {
                await check("a service this Mac doesn't have (\(missing.name))", { $0.label.hasPrefix(missing.name + ",") }) { model.addingService?.name == missing.name }
                model.addingService = nil
                await wait(0.8)
            }
            ServerConnector.standIn = ["Living Room NAS"] // (a look at the real network has macOS ask for leave, in front of the library)
            await check("NAS or Shared Folder", { $0.label.hasPrefix("NAS or Shared Folder") }) { model.askingForServer }
            model.askingForServer = false
            await wait(0.8)
            ServerConnector.standIn = nil
            LibraryModel.chooserStandIn = chooser
            await check("and the sidebar leaves the page", row("Films")) { model.section == .films }
            await check("Add Films and Shows again", { $0.label == "Add Films and Shows" && $0.role == "AXButton" }) { model.section == .addFilms }
            await check("and back to the row it was opened from", row("Films")) { model.section == .films }
            await check("Home in the sidebar, after it", row("Home")) { model.section == .home }
            await check("Add Films and Shows, from Home", { $0.label == "Add Films and Shows" && $0.role == "AXButton" }) { model.section == .addFilms }
            await check("and Home leaves it", row("Home")) { model.section == .home }

            await check("Settings, at the sidebar's foot", { $0.label == "Settings" && $0.role == "AXButton" }) { NSApp.windows.contains { $0.windowController is SettingsWindowController && $0.isVisible } }
            NSApp.windows.first { $0.windowController is SettingsWindowController }?.close()
            window.makeKeyAndOrderFront(nil)
            await wait(0.5)

            // Tunnel's own line, when there's something to say (TUNNEL_NEWS=new).
            if WhatsNew.shared.fresh != nil {
                await check("“New in” opens What's New", { $0.label.hasPrefix("New in") }) { NSApp.windows.contains { $0.windowController is WhatsNewWindowController && $0.isVisible } }
                NSApp.windows.first { $0.windowController is WhatsNewWindowController }?.close()
                window.makeKeyAndOrderFront(nil)
                await wait(0.5)
            }

            // And for real: a click on Play opens the player, and the film moves.
            (model.onPlay, model.onAsked) = (real, asked)
            model.choose(.films)
            await wait(0.8) // (Home has a poster of it too, somewhere else)
            if let one = model.films.first {
                await check("the first film, once more", card(one.title)) { model.pages == [.film(one.id)] }
                func player() -> PlayerWindowController? { NSApp.windows.lazy.compactMap { $0.windowController as? PlayerWindowController }.first }
                await check("Play opens the player", play) { player()?.window?.isVisible == true }
                let from = player()?.model.time ?? 0
                await wait(1.5)
                let to = player()?.model.time ?? 0
                SelfTest.check(to > from + 0.8, "and the film is playing (\(from) to \(to))")
                player()?.window?.close()
            }
            SelfTest.finish()
        }
    }
}
