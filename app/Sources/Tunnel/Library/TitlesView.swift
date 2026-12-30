// The Films and Shows pages (decision D111, drawing B of design round 5), My List and a genre's page (D112): every
// title, with what narrows them down and their order on one line at the top. The line stays while the posters move
// under it. Its menus are drawn here, solid and in the page: they stay open while several things are picked, and go by
// keyboard like everything else.
import SwiftUI

/// Which menu is open on those pages, and where it is in the window.
@MainActor @Observable
final class ListMenus {
    /// One menu's button, on one page: a genre's page can lie over Films, with a line of its own.
    struct Spot: Hashable { let page: LibraryModel.Page?, menu: ListMenu }

    private(set) var open: ListMenu?
    /// The page it's open on; none for a sidebar section's own.
    private(set) var page: LibraryModel.Page?
    /// Where the lines' buttons are: a menu opens under its own.
    var buttons: [Spot: CGRect] = [:]
    @ObservationIgnored var panel = CGRect.zero
    /// Where the page begins, to the right of the sidebar.
    @ObservationIgnored var pageLeft: CGFloat = 0
    /// Where the line at the top ends. Nothing above that opens under the pointer: it's out of sight there.
    @ObservationIgnored var lineBottom: [LibraryModel.Page?: CGFloat] = [:]

    func show(_ menu: ListMenu, on page: LibraryModel.Page? = nil) { (self.page, open) = (page, menu) }
    func opened(on page: LibraryModel.Page?) -> ListMenu? { self.page == page ? open : nil }
    func close() { if open != nil { open = nil } }

    /// A click there is the open menu's own business, or its line's.
    func owns(_ point: CGPoint) -> Bool { panel.contains(point) || buttons.contains { $0.key.page == page && $0.value.contains(point) } }
}

struct TitlesView: View {
    @Bindable var model: LibraryModel
    let list: TitleList
    /// For a genre's own page.
    var page: LibraryModel.Page?
    @State private var width: CGFloat = 900
    @State private var scroll = HomeScroll()
    @State private var lineBottom: CGFloat = 100

    var body: some View {
        ZStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Color.clear.frame(height: 4).id(pageTop)
                    if list.kind == .mine, list.all.isEmpty {
                        EmptyList()
                    } else if list.shown.isEmpty {
                        NothingLeft(list: list)
                    } else {
                        LazyVGrid(columns: PosterGrid.columns, alignment: .leading, spacing: 26) {
                            ForEach(list.shown) { entry in PosterCard(model: model, entry: entry, subtitle: line(entry)).id("poster-\(entry.titleID)") }
                        }
                    }
                }
                .padding([.horizontal, .bottom], PosterGrid.margin)
            }
            .scrollEdgeEffectHidden(true, for: .top)
            .onScrollGeometryChange(for: Double.self) { place in
                (min(max(place.contentOffset.y + place.contentInsets.top, 0) / 420, 1) * 20).rounded() / 20
            } action: { _, depth in scroll.depth = depth }
            .allowsHitTesting(model.menus.open == nil)
            .id(list.turn) // (chosen anew: a new list, from its top)
            .transition(.opacity)
        }
        .animation(.easeInOut(duration: 0.2), value: list.turn)
        // The posters are gone before they reach the line's buttons: only the page's light is behind those.
        .mask {
            VStack(spacing: 0) {
                Color.clear.frame(height: max(lineBottom - TitlesBar.below, 0))
                LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom).frame(height: TitlesBar.below)
                Color.black
            }
            .ignoresSafeArea()
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            TitlesBar(model: model, list: list).onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).maxY } action: { (lineBottom, model.menus.lineBottom[page]) = ($0, $0) }
        }
        .arrives()
        .overlay { MenuLayer(model: model, list: list) }
        .background { HomeGlow(model: model, entry: list.shown.first, scroll: scroll, strength: 0.3) }
        .background { if page != nil { Color.night.ignoresSafeArea() } } // (it lies over another page)
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { (width, model.menus.pageLeft) = ($0.width, $0.minX) }
        .onDisappear { model.menus.close() }
        .keyboardPage(model, page) {
            if let menu = model.menus.opened(on: page) { return model.menuStops(menu, list) }
            let back = list.shown.isEmpty && list.isFiltered ? [[Stop(id: "line-all") { list.clear() }]] : []
            return [model.lineStops(list)].filter { !$0.isEmpty } + back + PosterGrid.rows(model.posterStops(list.shown), width: width)
        }
    }

    /// Under a title. What it's sorted by is said, so the order can be seen.
    private func line(_ entry: LibraryEntry) -> String? {
        var extra: String?
        switch list.order {
        case .score: extra = entry.info.scores.first.map { "\($0.site.name) \($0.text)" }
        case .length where model.progress(entry) == nil: extra = (entry.duration ?? entry.runtime).map(length)
        case .year where entry.episode != nil: extra = entry.year.map(String.init)
        default: break
        }
        guard entry.episode == nil else { return [extra, model.show(named: entry.title).map(episodeCount)].compactMap { $0 }.joined(separator: " · ") }
        return extra.map { [entry.year.map(String.init), $0].compactMap { $0 }.joined(separator: " · ") }
    }
}

/// "2025 · 4K · Dolby Vision" under a film's poster, or "2025 · 38 min left"; its length where its quality isn't known.
func posterLine(_ entry: LibraryEntry, progress: Double?) -> String? {
    guard entry.episode == nil, progress == nil || entry.duration == nil else { return facts(entry, progress: progress) }
    let parts = [entry.year.map(String.init), entry.quality?.text ?? (entry.duration ?? entry.runtime).map(length), entry.missing ? "missing" : nil].compactMap { $0 }
    return parts.isEmpty ? nil : parts.joined(separator: " · ")
}

private struct NothingLeft: View {
    let list: TitleList

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if list.isFiltered {
                Text(list.kind == .films ? "No film fits all of that." : list.kind == .shows ? "No show fits all of that." : "Nothing fits all of that.").font(.title3).foregroundStyle(.secondary)
                Button("Show All") { list.clear() }.buttonStyle(PillButtonStyle(small: true)).ring("line-all", in: Capsule(), gap: 3)
            } else {
                Text(list.kind == .films ? "No films in your library yet." : list.kind == .shows ? "No shows in your library yet." : "Nothing in your library is of this genre any more.").font(.title3).foregroundStyle(.secondary)
            }
        }
        .padding(.top, 20)
    }
}

// MARK: - The line at the top

private struct TitlesBar: View {
    /// The room under its buttons.
    static let below: CGFloat = 14
    let model: LibraryModel
    let list: TitleList

    var body: some View {
        BarLayout {
            Text(list.title).font(.pageTitle).lineLimit(1).fixedSize().accessibilityAddTraits(.isHeader)
                .layoutValue(key: BarPart.self, value: .title)
            Text(count).font(.callout).monospacedDigit().foregroundStyle(.white.opacity(0.62)).lineLimit(1).fixedSize()
                .layoutValue(key: BarPart.self, value: .count)
            if list.all.count > 1 {
                let way = list.order.way(turned: list.turned)
                BarButton(model: model, menu: .order, text: list.order.name + (list.turned ? ", \(way == "Z to A" ? way : way.lowercased())" : ""), symbol: "arrow.up.arrow.down", spoken: "Sorted by \(list.order.name), \(way)") {}
                    .layoutValue(key: BarPart.self, value: .order)
            }
            ForEach(list.menus, id: \.self) { menu in
                let picked = list.picked(in: menu)
                BarButton(model: model, menu: menu, text: picked.isEmpty ? menu.name : Self.words(picked), isOn: !picked.isEmpty,
                          spoken: picked.isEmpty ? "\(menu.name), all" : "\(menu.name): \(picked.joined(separator: ", "))") { list.clear(menu) }
            }
            if list.offersNotWatched { NotWatchedButton(list: list) }
            if list.filtersInUse > 1 {
                Button("Clear All") { list.clear() }.buttonStyle(.plain).font(.system(size: 14, weight: .medium)).foregroundStyle(.white.opacity(0.75))
                    .lineLimit(1).fixedSize().padding(.horizontal, 8).frame(height: BarButton.height).contentShape(Rectangle())
                    .ring("line-clear", in: Capsule(), gap: 1)
            }
        }
        .padding(.horizontal, PosterGrid.margin)
        .padding(.top, 2)
        .padding(.bottom, Self.below)
        // (A poster passing under the line isn't clicked through it. Behind the words, which VoiceOver would else take for one thing.)
        .background { Color.clear.contentShape(Rectangle()).onTapGesture {}.accessibilityHidden(true) }
    }

    private var count: String {
        list.isFiltered ? "\(list.shown.count) of \(list.all.count)" : list.all.isEmpty ? "" : list.counted(list.all.count)
    }

    /// "Drama, Thriller", and with more of them "Drama and 2 more".
    static func words(_ names: [String]) -> String { names.count < 3 ? names.joined(separator: ", ") : "\(names[0]) and \(names.count - 1) more" }
}

/// Opens one of the line's menus. In use it's amber, and has a cross that lets go of what's chosen.
private struct BarButton: View {
    static let height: CGFloat = 34
    let model: LibraryModel
    let menu: ListMenu
    let text: String
    var symbol: String?
    var isOn = false
    let spoken: String
    let clear: () -> Void
    @State private var hovering = false
    @Environment(\.libraryPage) private var page

    var body: some View {
        let open = model.menus.opened(on: page) == menu, spot = ListMenus.Spot(page: page, menu: menu)
        HStack(spacing: 0) {
            Button { if open { model.menus.close() } else { model.open(menu) } } label: {
                HStack(spacing: 7) {
                    if let symbol { Image(systemName: symbol).font(.system(size: 11.5, weight: .semibold)).opacity(0.75) }
                    Text(text).lineLimit(1).fixedSize()
                    if symbol == nil, !isOn { Image(systemName: "chevron.down").font(.system(size: 10, weight: .bold)).opacity(0.6).rotationEffect(.degrees(open ? 180 : 0)) }
                }
                .padding(.leading, 14).padding(.trailing, isOn ? 4 : 13)
                .frame(height: Self.height)
                .contentShape(Rectangle())
            }
            .accessibilityLabel(spoken)
            .accessibilityHint("Opens a menu")
            if isOn {
                Button(action: clear) {
                    Image(systemName: "xmark").font(.system(size: 10.5, weight: .bold)).padding(.leading, 5).padding(.trailing, 13).frame(height: Self.height).contentShape(Rectangle())
                }
                .help("Clear").accessibilityLabel("Clear \(menu.name)")
            }
        }
        .buttonStyle(.plain)
        .barCapsule(isOn: isOn, bright: hovering || open)
        .onHover { hovering = $0 }
        .ring("line-\(menu)", in: Capsule(), gap: 3)
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { model.menus.buttons[spot] = $0 }
        .onDisappear { model.menus.buttons[spot] = nil }
    }
}

private struct NotWatchedButton: View {
    let list: TitleList
    @State private var hovering = false

    var body: some View {
        Button { list.toggleNotWatched() } label: {
            HStack(spacing: 9) {
                Text("Not Watched").lineLimit(1).fixedSize()
                if list.notWatched { Image(systemName: "xmark").font(.system(size: 10.5, weight: .bold)) }
            }
            .padding(.horizontal, 14).frame(height: BarButton.height).contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .barCapsule(isOn: list.notWatched, bright: hovering)
        .onHover { hovering = $0 }
        .ring("line-notWatched", in: Capsule(), gap: 3)
        .accessibilityAddTraits(list.notWatched ? .isSelected : [])
    }
}

private struct BarCapsule: ViewModifier {
    let isOn: Bool, bright: Bool
    @Environment(\.colorSchemeContrast) private var contrast

    func body(content: Content) -> some View {
        content.font(.system(size: 14, weight: isOn ? .semibold : .medium))
            .foregroundStyle(isOn ? Color.black.opacity(0.85) : .white.opacity(0.95))
            .background(Capsule().fill(isOn ? AnyShapeStyle(Color.lamp) : AnyShapeStyle(.white.opacity(bright ? 0.19 : 0.115))))
            .overlay { if contrast == .increased, !isOn { Capsule().strokeBorder(.white.opacity(0.6), lineWidth: 1).allowsHitTesting(false) } }
            .animation(.easeOut(duration: 0.12), value: bright)
    }
}

private extension View {
    func barCapsule(isOn: Bool, bright: Bool) -> some View { modifier(BarCapsule(isOn: isOn, bright: bright)) }
}

private struct BarPart: LayoutValueKey {
    enum Part { case title, count, order, filter }
    static let defaultValue = Part.filter
}

/// The title, the filters after it, and at the right how many there are and their order. Where that's too much for one
/// line the filters get lines of their own.
private struct BarLayout: Layout {
    private static let gap: CGFloat = 8

    private func places(_ width: CGFloat, _ views: Subviews) -> (frames: [CGRect], height: CGFloat) {
        let sizes = views.map { $0.sizeThatFits(.unspecified) }
        var frames = sizes.map { CGRect(origin: .zero, size: $0) }
        func first(_ part: BarPart.Part) -> Int? { views.indices.first { views[$0][BarPart.self] == part } }
        let filters = views.indices.filter { views[$0][BarPart.self] == .filter }
        guard let title = first(.title), let count = first(.count) else { return (frames, 0) }
        let order = first(.order), line = max(sizes.map(\.height).max() ?? 0, 34)
        func put(_ view: Int, x: CGFloat, top: CGFloat) { frames[view].origin = CGPoint(x: x, y: top + (line - sizes[view].height) / 2) }

        let across = filters.map { sizes[$0].width + Self.gap }.reduce(0, +)
        let ends = sizes[count].width + (order.map { sizes[$0].width + 12 } ?? 0)
        let fits = sizes[title].width + 18 + across + 14 + ends <= width
        put(title, x: 0, top: 0)
        if let order { put(order, x: width - sizes[order].width, top: 0) }
        if fits, !filters.isEmpty { put(count, x: width - ends, top: 0) } else { put(count, x: sizes[title].width + 12, top: 1.5) }
        var x = fits ? sizes[title].width + 18 : 0, top = fits ? 0 : line + 12
        for view in filters {
            if !fits, x > 0, x + sizes[view].width > width { (x, top) = (0, top + line + Self.gap) }
            put(view, x: x, top: top)
            x += sizes[view].width + Self.gap
        }
        return (frames, (filters.isEmpty ? 0 : top) + line)
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 900
        return CGSize(width: width, height: places(width, subviews).height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (view, frame) in zip(subviews, places(bounds.width, subviews).frames) {
            view.place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY), proposal: ProposedViewSize(frame.size))
        }
    }
}

// MARK: - A menu

/// Over the page, under its button.
private struct MenuLayer: View {
    let model: LibraryModel
    let list: TitleList
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.libraryPage) private var here

    var body: some View {
        GeometryReader { space in
            let page = space.frame(in: .global)
            ZStack(alignment: .topLeading) {
                Color.clear.allowsHitTesting(false)
                if let menu = model.menus.opened(on: here), let button = model.menus.buttons[.init(page: here, menu: menu)] {
                    let width = min(MenuPanel.width(menu, list), page.width - 24)
                    // The order's hangs from its button's right edge, the others from the left, and all stay on the page.
                    let x = min(max((menu == .order ? button.maxX - width : button.minX) - page.minX, 12), page.width - width - 12), y = button.maxY - page.minY + 8
                    MenuPanel(model: model, list: list, menu: menu, most: max(page.height - y - 14, 120))
                        .frame(width: width)
                        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { model.menus.panel = $0 }
                        .offset(x: x, y: y)
                        .id(menu)
                        .transition(reduceMotion ? .opacity : .opacity.combined(with: .scale(scale: 0.96, anchor: UnitPoint(x: (button.midX - page.minX) / max(page.width, 1), y: y / max(page.height, 1)))))
                }
            }
            .animation(.spring(response: 0.24, dampingFraction: 0.9), value: model.menus.open)
        }
    }
}

/// The box every menu here is in: as tall as its lines, or as the room there is under its button.
struct MenuBox<Lines: View>: View {
    let model: LibraryModel
    let name: String
    let most: CGFloat
    @ViewBuilder let lines: Lines
    @AccessibilityFocusState private var isHeard: Bool

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        ViewThatFits(in: .vertical) {
            lines
            ScrollView { lines }.frame(height: most)
        }
        .frame(maxHeight: most, alignment: .top)
        .fixedSize(horizontal: false, vertical: true)
        .background(shape.fill(Color(red: 0.165, green: 0.169, blue: 0.196)))
        .clipShape(shape)
        .overlay { shape.strokeBorder(.white.opacity(0.13), lineWidth: 1).allowsHitTesting(false) }
        .shadow(color: .black.opacity(0.55), radius: 28, y: 16)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(name)
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape) { model.menus.close() }
        .accessibilityFocused($isHeard)
        .onAppear { isHeard = true }
    }
}

private struct MenuPanel: View {
    let model: LibraryModel
    let list: TitleList
    let menu: ListMenu
    /// The room there is under its button.
    let most: CGFloat

    static func width(_ menu: ListMenu, _ list: TitleList) -> CGFloat { menu == .order ? 268 : columns(list.choices(in: menu)) == 2 ? 404 : 232 }
    /// Many are easier to look over side by side.
    static func columns(_ groups: [[TitleList.Choice]]) -> Int { groups.count == 1 && groups[0].count > 8 ? 2 : 1 }

    var body: some View { MenuBox(model: model, name: menu.name, most: most) { lines } }

    @ViewBuilder private var lines: some View {
        VStack(spacing: 0) {
            if menu == .order {
                ForEach(list.orders, id: \.self) { order in
                    let chosen = order == list.order
                    MenuLine(name: order.name, more: order.way(turned: chosen && list.turned), isChosen: chosen, ring: "menu-\(order)", hint: chosen ? "Turns the order round" : "") {
                        model.sort(list, by: order)
                    }
                }
            } else {
                let groups = list.choices(in: menu), columns = Self.columns(groups)
                ForEach(groups.indices, id: \.self) { index in
                    if index > 0 { Rectangle().fill(.white.opacity(0.1)).frame(height: 1).padding(.horizontal, 12).padding(.vertical, 6) }
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: columns), spacing: 1) {
                        ForEach(groups[index]) { choice in
                            MenuLine(name: choice.name, more: "\(choice.count)", isChosen: choice.isChosen, isEmpty: choice.count == 0 && !choice.isChosen, ring: "menu-\(choice.id)") {
                                list.toggle(choice.name, in: choice.filter)
                            }
                        }
                    }
                }
            }
        }
        .padding(7)
    }
}

struct MenuLine: View {
    let name: String
    /// How many there are, or which way the order goes.
    let more: String
    /// A second line, for what takes more words.
    var below: String?
    let isChosen: Bool
    /// It can be chosen, but not played now.
    var isFaint = false
    /// Nothing would be left: it's there to be seen, not chosen.
    var isEmpty = false
    let ring: String
    var hint = ""
    let act: () -> Void
    @State private var hovering = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 11, style: .continuous)
        Button(action: act) {
            HStack(spacing: 9) {
                Image(systemName: "checkmark").font(.system(size: 11, weight: .bold)).foregroundStyle(Color.lamp).opacity(isChosen ? 1 : 0).frame(width: 15)
                VStack(alignment: .leading, spacing: 2) {
                    Text(name).font(.system(size: 14, weight: below == nil ? .regular : .medium)).lineLimit(1).truncationMode(.middle)
                    if let below { Text(below).font(.system(size: 12.5)).foregroundStyle(.white.opacity(0.6)).lineLimit(1).truncationMode(.middle) }
                }
                .opacity(isFaint ? 0.55 : 1)
                Spacer(minLength: 8)
                Text(more).font(.system(size: 12.5)).monospacedDigit().foregroundStyle(.white.opacity(0.55)).lineLimit(1)
            }
            .foregroundStyle(.white.opacity(isEmpty ? 0.35 : 0.95))
            .padding(.horizontal, 11)
            .frame(height: below == nil ? 32 : 50)
            .background(shape.fill(.white.opacity(hovering && !isEmpty ? 0.14 : isChosen ? 0.09 : 0)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(isEmpty)
        .onHover { hovering = $0 }
        .ring(ring, in: shape, gap: 0)
        .accessibilityLabel("\(name), \(below ?? more)")
        .accessibilityHint(hint)
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }
}

// MARK: - By keyboard

extension LibraryModel {
    /// Everything on the line, from left to right.
    func lineStops(_ list: TitleList) -> [Stop] {
        var stops = list.menus.map { menu in Stop(id: "line-\(menu)", isPassed: true) { self.open(menu) } }
        if list.offersNotWatched { stops.append(Stop(id: "line-notWatched", isPassed: true) { list.toggleNotWatched() }) }
        if list.filtersInUse > 1 { stops.append(Stop(id: "line-clear", isPassed: true) { list.clear() }) }
        if list.all.count > 1 { stops.append(Stop(id: "line-\(ListMenu.order)", isPassed: true) { self.open(.order) }) }
        return stops
    }

    /// An open menu's lines: the arrow keys stay in it.
    func menuStops(_ menu: ListMenu, _ list: TitleList) -> [[Stop]] {
        if menu == .version { return versionStops() }
        if menu == .order { return list.orders.map { order in [Stop(id: "menu-\(order)") { self.sort(list, by: order) }] } }
        let groups = list.choices(in: menu), columns = groups.count == 1 && groups[0].count > 8 ? 2 : 1
        return groups.flatMap { group in
            stride(from: 0, to: group.count, by: columns).map { start in
                group[start..<min(start + columns, group.count)].map { choice in
                    Stop(id: "menu-\(choice.id)") { if choice.count > 0 || choice.isChosen { list.toggle(choice.name, in: choice.filter) } }
                }
            }
        }
    }

    /// Another order, or the same one turned round: that's all there's to choose, so its menu closes.
    func sort(_ list: TitleList, by order: TitleOrder) {
        list.sort(by: order)
        closeMenu()
    }
}
