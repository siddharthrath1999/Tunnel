// Going through the library with the keyboard (decision D76), the way a remote goes through a television
// app: arrow keys move an amber ring from card to card, Return opens or plays, Escape goes back a page, and
// left from the first card goes to the sidebar. The pointer never needs the ring, so it shows only once an
// arrow key has been pressed.
import SwiftUI

/// Something the arrow keys can reach on a page, and what Return does there.
struct Stop {
    let id: String
    /// What to scroll to for it, in a long list whose rows come and go: itself, unless it's part of a row.
    var row: String?
    /// The ring doesn't begin here: it's above what the page is about.
    var isPassed = false
    let act: () -> Void

    init(id: String, row: String? = nil, isPassed: Bool = false, act: @escaping () -> Void) { (self.id, self.row, self.isPassed, self.act) = (id, row, isPassed, act) }
}

extension EnvironmentValues {
    /// The stop the ring is on.
    @Entry var pickedStop: String?
}

extension View {
    /// Makes a page go by the keyboard: its stops, row by row, asked for only when a key is pressed. `page` is
    /// the one it shows, or none for a sidebar section's own.
    func keyboardPage(_ model: LibraryModel, _ page: LibraryModel.Page? = nil, rows: @escaping () -> [[Stop]]) -> some View {
        modifier(KeyboardPage(model: model, page: page, rows: rows))
    }

    /// The amber ring, while the arrow keys are on this stop.
    func ring(_ id: String, in shape: some Shape, gap: CGFloat = 4) -> some View { modifier(Ring(id: id, shape: shape, gap: gap)) }
}

private struct Ring<Outline: Shape>: ViewModifier {
    let id: String
    let shape: Outline
    let gap: CGFloat
    @Environment(\.pickedStop) private var picked

    func body(content: Content) -> some View {
        content.overlay {
            if picked == id { shape.stroke(Color.lamp, lineWidth: 3).padding(-gap).transition(.opacity) }
        }
        .animation(.easeOut(duration: 0.12), value: picked == id)
    }
}

/// A card lifts under the pointer, but not under one that's resting while the viewer goes by keyboard and the
/// page moves beneath it.
private struct Hovers: ViewModifier {
    @Binding var hovering: Bool
    @Environment(\.pickedStop) private var picked

    func body(content: Content) -> some View {
        content
            .onContinuousHover { phase in
                var over = false
                if case .active = phase { over = NSEvent.mouseLocation != PageKeys.restingAt }
                if hovering != over { hovering = over }
            }
            .onChange(of: picked) { if picked != nil { hovering = false } }
    }
}

extension View {
    func hovers(_ hovering: Binding<Bool>) -> some View { modifier(Hovers(hovering: hovering)) }
}

/// Where the ring is on each open page. One keeper for the whole window: the pages come and go.
@MainActor @Observable
final class PageKeys {
    /// The pages have the keyboard, not the sidebar or the search field.
    var focused = false
    /// The ring shows from the first arrow key until the pointer clicks somewhere.
    var showing = false
    fileprivate(set) var picked: [LibraryModel.Page?: String] = [:]
    /// Where the pointer was at the last arrow key: until it moves, nothing lifts under it.
    static var restingAt: NSPoint?
    /// The next page to open was opened with Return.
    @ObservationIgnored fileprivate var openedByKeys = false
    @ObservationIgnored fileprivate var rows: [LibraryModel.Page?: () -> [[Stop]]] = [:]
    @ObservationIgnored fileprivate var scroll: [LibraryModel.Page?: ScrollViewProxy] = [:]

    fileprivate func offer(_ page: LibraryModel.Page?, _ rows: @escaping () -> [[Stop]], _ proxy: ScrollViewProxy) {
        self.rows[page] = rows
        scroll[page] = proxy
    }

    func stops(on page: LibraryModel.Page?) -> [[Stop]] { (rows[page]?() ?? []).filter { !$0.isEmpty } }
    func ring(on page: LibraryModel.Page?) -> String? { focused && showing ? picked[page] : nil }

    /// A section or a search begins without a ring, and a closed page is forgotten.
    func forget(but open: [LibraryModel.Page]) {
        picked = picked.filter { $0.key.map(open.contains) ?? true }
        rows = rows.filter { $0.key.map(open.contains) ?? true }
        scroll = scroll.filter { $0.key.map(open.contains) ?? true }
    }
    func startOver() { picked[nil] = nil }

    /// Where the ring begins on a page.
    static func start(of stops: [[Stop]]) -> String? { (stops.lazy.compactMap { $0.first { !$0.isPassed } }.first ?? stops.first?.first)?.id }
}

private struct KeyboardPage: ViewModifier {
    let model: LibraryModel
    let page: LibraryModel.Page?
    let rows: () -> [[Stop]]

    func body(content: Content) -> some View {
        ScrollViewReader { proxy in
            let _ = model.keys.offer(page, rows, proxy) // (kept fresh, and not watched: nothing redraws for it)
            content
                .overlay { LivePosterLayer(model: model, page: page) }
                .overlay { FlightLayer(flights: model.flights, page: page) }
                .environment(\.pickedStop, model.keys.ring(on: page))
                .environment(\.libraryPage, page)
                .onAppear {
                    guard model.keys.openedByKeys, model.pages.last == page else { return }
                    model.keys.openedByKeys = false
                    model.keys.picked[page] = PageKeys.start(of: model.keys.stops(on: page))
                }
        }
    }
}

/// The library window's plain keys, taken before SwiftUI sees them: its own focus gets lost whenever a page
/// opens or closes. Everything with ⌘, ⌥ or ⌃ goes past (menus, VoiceOver), and so does typing.
extension LibraryWindowController {
    private enum Keys { static let enter: UInt16 = 36, tab: UInt16 = 48, space: UInt16 = 49, escape: UInt16 = 53, left: UInt16 = 123, right: UInt16 = 124, down: UInt16 = 125, up: UInt16 = 126 }

    /// True when the key was for the pages, and nobody else should have it.
    func pressed(_ event: NSEvent) -> Bool {
        if let artwork = model.artwork, let sheet = window?.attachedSheet, event.window === sheet, event.modifierFlags.isDisjoint(with: [.command, .option, .control]) {
            NSCursor.setHiddenUntilMouseMoves(true)
            return artwork.pressed(event.keyCode)
        }
        guard let window, event.window === window, window.isKeyWindow || SelfTest.inCorner, window.attachedSheet == nil, !model.isEmpty,
              event.modifierFlags.isDisjoint(with: [.command, .option, .control]) else { return false }
        if model.live.open != nil { // (Escape only closes an opened poster)
            model.live.hold()
            if event.keyCode == Keys.escape { return true }
        }
        if model.menus.open != nil, event.keyCode == Keys.escape { // (and only the menu that's open on the page)
            model.closeMenu()
            return true
        }
        if window.firstResponder is NSText, !model.keys.focused, model.menus.open == nil { // typing a search: Return or ↓ goes to what it found
            guard !model.searchText.isEmpty, event.keyCode == Keys.enter || event.keyCode == Keys.down else { return false }
            takePage()
            return true
        }
        let inSidebar = !model.keys.focused && window.firstResponder is NSOutlineView && model.menus.open == nil
        if !inSidebar || event.keyCode == Keys.right { // the pointer steps aside until it's moved
            PageKeys.restingAt = NSEvent.mouseLocation
            NSCursor.setHiddenUntilMouseMoves(true)
        }
        switch event.keyCode {
        case Keys.right where inSidebar: takePage()
        case Keys.escape: return model.back()
        case _ where inSidebar: return false
        case Keys.left, Keys.right, Keys.up, Keys.down: move(event.keyCode)
        case Keys.enter, Keys.space: return open()
        case Keys.tab: // on to macOS's own way of going round a window
            model.keys.focused = false
            return false
        default: return false
        }
        return true
    }

    /// The pages get the keyboard: the ring shows where it was, or on the first stop.
    func takePage() {
        window?.makeFirstResponder(nil)
        let page = model.pages.last, stops = model.keys.stops(on: page)
        if place(in: stops) == nil { model.keys.picked[page] = PageKeys.start(of: stops) }
        model.keys.focused = true
        model.keys.showing = true
    }

    /// The sidebar gets it, with its arrow keys as on every Mac.
    func takeSidebar() {
        model.keys.focused = false
        func outline(_ view: NSView) -> NSView? { view is NSOutlineView ? view : view.subviews.lazy.compactMap(outline).first }
        if let outline = window?.contentView?.superview.flatMap(outline) { window?.makeFirstResponder(outline) }
    }

    /// A click: the pointer takes over, and the ring goes away until the next arrow key.
    func clicked() {
        guard model.keys.focused || model.keys.showing else { return }
        model.keys.focused = false
        model.keys.showing = false
    }

    /// A click anywhere but on the open menu or its line closes it, and in the page does nothing else. (True: it did.)
    func clickedBesideMenu(_ event: NSEvent) -> Bool {
        guard model.menus.open != nil, let window, let list = window.contentView else { return false }
        let point = CGPoint(x: event.locationInWindow.x, y: list.frame.height - event.locationInWindow.y)
        guard !model.menus.owns(point) else { return false }
        model.menus.close()
        // (The title bar and the sidebar still do what they do.)
        return point.y > window.frame.height - window.contentLayoutRect.height && point.x > model.menus.pageLeft
    }

    /// The page scrolls: a poster that's open closes, and the page gets the scroll that was over it. (True: it did.)
    func scrolled(_ event: NSEvent) -> Bool {
        let wasOpen = model.live.open != nil
        model.live.hold()
        guard wasOpen, let frame = window?.contentView else { return false }
        func under(_ view: NSView) -> NSScrollView? { // the innermost page or shelf at the pointer
            guard !view.isHidden, view.bounds.contains(view.convert(event.locationInWindow, from: nil)) || !(view is NSClipView) else { return nil }
            for child in view.subviews.reversed() { if let found = under(child) { return found } }
            return (view as? NSScrollView).flatMap { $0.bounds.contains($0.convert(event.locationInWindow, from: nil)) ? $0 : nil }
        }
        guard let page = under(frame) else { return false }
        page.scrollWheel(with: event)
        return true
    }

    /// A click on the section that's chosen already goes back to it, from a page or a search: the sidebar's
    /// list says nothing about such a click, as nothing was chosen.
    func clickedSidebar(_ event: NSEvent) {
        guard model.canGoBack, let section = model.section, !event.modifierFlags.contains(.control) else { return } // (⌃-click opens a menu)
        var view = window?.contentView?.superview?.hitTest(event.locationInWindow)
        while let here = view, !(here is NSOutlineView) { view = here.superview }
        guard let list = view as? NSOutlineView else { return }
        let row = list.row(at: list.convert(event.locationInWindow, from: nil))
        if row >= 0, row == list.selectedRow { Task { @MainActor in model.choose(section) } }
    }

    private func place(in rows: [[Stop]]) -> (row: Int, column: Int)? {
        guard let picked = model.keys.picked[model.pages.last] else { return nil }
        for (row, stops) in rows.enumerated() { if let column = stops.firstIndex(where: { $0.id == picked }) { return (row, column) } }
        return nil
    }

    private func move(_ key: UInt16) {
        let page = model.pages.last, rows = model.keys.stops(on: page)
        guard model.keys.focused, model.keys.showing, var (row, column) = place(in: rows) else {
            // The first arrow key only shows where the ring is.
            return rows.isEmpty ? takeSidebar() : takePage()
        }
        switch key {
        case Keys.left:
            guard column > 0 else { return model.menus.open == nil ? takeSidebar() : () }
            column -= 1
        case Keys.right: column += 1
        case Keys.up: row = max(row - 1, 0)
        default: row = min(row + 1, rows.count - 1)
        }
        column = min(column, rows[row].count - 1)
        let stop = rows[row][column]
        model.keys.picked[page] = stop.id
        withAnimation(NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? nil : .easeOut(duration: 0.25)) {
            let proxy = model.keys.scroll[page]
            if row == 0, model.menus.open == nil { proxy?.scrollTo(pageTop, anchor: .top) }
            proxy?.scrollTo(stop.row ?? stop.id, anchor: row == 0 ? nil : .center)
        }
    }

    private func open() -> Bool {
        let rows = model.keys.stops(on: model.pages.last), before = model.pages.count
        guard model.keys.focused, model.keys.showing, let place = place(in: rows) else { return false }
        rows[place.row][place.column].act()
        model.keys.openedByKeys = model.pages.count > before // (that page starts with a ring too)
        return true
    }
}

/// The id a page's top carries.
let pageTop = "top of the page"

// MARK: - What each part of a page offers

extension LibraryModel {
    func open(_ page: Page) {
        // From one of its films, that's the way back to a series.
        if case .series = page, let there = pages.firstIndex(of: page) { pages.removeLast(pages.count - there - 1); return }
        if case .genre(let name) = page {
            // From a film in it, that's the way back; otherwise it opens without the last visit's filters.
            if let there = pages.firstIndex(of: page) { pages.removeLast(pages.count - there - 1); return }
            forgetList(ofGenre: name)
        }
        pages.append(page)
    }

    /// One of the menus on a page of titles; by keyboard the ring goes into it, and comes back out to its button.
    func open(_ menu: ListMenu) {
        live.hold()
        menus.show(menu, on: pages.last)
        if keys.focused { keys.picked[pages.last] = PageKeys.start(of: menuStops(menu, listOnShow)) }
    }
    func closeMenu() {
        guard let menu = menus.open else { return }
        menus.close()
        if keys.focused { keys.picked[pages.last] = "line-\(menu)" }
    }

    /// The buttons over a picture, as `PlayButtons` shows them.
    func buttonStops(_ entry: LibraryEntry, withTick: Bool = false) -> [Stop] {
        var stops: [Stop] = []
        if progress(entry) != nil {
            stops.append(Stop(id: "button-play") { self.play(entry, start: .resume) })
            stops.append(Stop(id: "button-over") { self.play(entry, start: .beginning) })
        } else {
            stops.append(Stop(id: "button-play") { self.play(entry) })
        }
        if versions(of: entry).count > 1 { stops.append(Stop(id: "line-version") { self.open(.version) }) }
        if withTick { stops.append(Stop(id: "button-tick") { self.setWatched([entry], !self.isWatched(entry)) }) }
        stops.append(Stop(id: "button-list") { self.setInMyList(entry, !self.isInMyList(entry)) })
        return stops
    }

    /// Where a page of titles has its line of filters: nothing opens under the pointer behind that.
    func lineBottom(on page: Page?) -> CGFloat {
        let hasOne = if case .genre? = page { true } else { page == nil && [.films, .shows, .mine].contains(section) && searchText.isEmpty }
        return hasOne ? menus.lineBottom[page] ?? 0 : 0
    }

    func posterStops(_ entries: [LibraryEntry]) -> [Stop] {
        entries.map { entry in Stop(id: "poster-\(entry.titleID)") { self.open(self.page(of: entry)) } }
    }

    func personStops(_ people: [Credit], _ part: String) -> [Stop] {
        people.map { person in Stop(id: "\(part)-\(person.id)") { self.open(.person(person.id)) } }
    }
}

/// How the pages of posters are laid out: as many columns as fit.
enum PosterGrid {
    static let margin: CGFloat = 28
    private static let spacing: CGFloat = 20, least: CGFloat = 176
    static let columns = [GridItem(.adaptive(minimum: least), spacing: spacing, alignment: .top)]

    /// A page's stops, row by row, for its width.
    static func rows(_ stops: [Stop], width: CGFloat, margin: CGFloat = margin) -> [[Stop]] {
        let count = max(1, Int((width - margin * 2 + spacing) / (least + spacing)))
        return stride(from: 0, to: stops.count, by: count).map { Array(stops[$0..<min($0 + count, stops.count)]) }
    }
}
