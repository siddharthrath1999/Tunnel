// Home as it looks since 1.9 (decision D110, drawing B of design round 5): a framed banner whose picture lights the
// page around it, small pictures in it to change its film, and rows of wide cards with each title's own lettering.
import SwiftUI

/// One of Home's rows of cards.
struct HomeRow: Identifiable, Equatable {
    /// Where its name leads: all of what the row shows the first of.
    enum Lead: Equatable { case section(LibraryModel.Section), page(LibraryModel.Page) }

    /// Its cards and their places for the keyboard are called after it: a film can be in several rows.
    let id: String, title: String
    let entries: [LibraryEntry]
    /// What a click on its cards does: carry on, or open the title's page.
    let kind: LivePosters.Kind
    var leadsTo: Lead?

    func stop(_ entry: LibraryEntry) -> String { "\(id)-\(entry.titleID)" }
}

struct HomeView: View {
    @Bindable var model: LibraryModel
    /// The film the viewer picked in the banner; until then it's the first.
    @State private var chosen: Int64?
    @State private var scroll = HomeScroll()
    /// Without the sidebar the window's own buttons are up here: the banner starts below them.
    @State private var isAlone = false

    var body: some View {
        let banner = model.bannerFilms, shown = banner.first { $0.id == chosen } ?? banner.first
        let rows = rows(but: banner.first)
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if let shown {
                    HomeBanner(model: model, entry: shown, films: banner) { film in withAnimation(.easeInOut(duration: 0.45)) { chosen = film.id } }
                        .padding(.horizontal, RowSize.margin)
                        .padding(.top, isAlone ? 54 : 24)
                        .id(pageTop)
                } else {
                    Color.clear.frame(height: 60) // room under the toolbar
                }
                VStack(alignment: .leading, spacing: 20) {
                    ForEach(rows) { row in CardRow(model: model, row: row) }
                }
                .padding(.top, 26)
                .padding(.bottom, 36)
            }
            .onGeometryChange(for: Bool.self) { $0.frame(in: .global).minX < 60 } action: { isAlone = $0 }
        }
        .ignoresSafeArea(.container, edges: .top)
        .scrollEdgeEffectStyle(.soft, for: .top)
        .onScrollGeometryChange(for: Double.self) { place in
            (min(max(place.contentOffset.y + place.contentInsets.top, 0) / 420, 1) * 20).rounded() / 20
        } action: { _, depth in scroll.depth = depth }
        .background { HomeGlow(model: model, entry: shown, scroll: scroll) }
        .toned(model, by: shown)
        .onAppear { model.suggest() }
        .onChange(of: model.live.open == nil) { withAnimation(.easeInOut(duration: 0.25)) { model.settleHome() } }
        .keyboardPage(model) {
            [shown.map { model.bannerStops($0, banner) { film in withAnimation(.easeInOut(duration: 0.45)) { chosen = film.id } } } ?? []] + rows.map { row in
                row.entries.map { entry in
                    Stop(id: row.stop(entry)) { if row.kind == .still { model.play(entry, start: .resume) } else { model.open(model.page(of: entry)) } }
                }
            }
        }
    }

    /// (The first film in the banner is the first of Continue Watching already.)
    private func rows(but first: LibraryEntry?) -> [HomeRow] {
        [HomeRow(id: "card", title: "Continue Watching", entries: model.continueWatching.filter { $0.id != first?.id }, kind: .still),
         HomeRow(id: "mine", title: "My List", entries: Array(model.myListOnHome.prefix(Suggestions.most)), kind: .wide, leadsTo: .section(.mine)),
         HomeRow(id: "new", title: "Recently Added", entries: model.recentlyAdded, kind: .wide)]
            .filter { !$0.entries.isEmpty } + model.suggested
    }
}

extension LibraryModel {
    /// A film's own page, or for an episode its show's.
    func page(of entry: LibraryEntry) -> Page {
        switch entry.extra?.owner {
        case .film(let id)?: .film(id)
        case .show(let name)?: .show(name)
        case nil: entry.episode == nil ? .film(entry.titleID) : .show(entry.title)
        }
    }

    /// What Home's banner offers: what the viewer was watching if it can play now, else the newest arrival; then
    /// more that's new, first what has a wide picture and hasn't been watched. A show stands there with its next episode.
    var bannerFilms: [LibraryEntry] {
        let new = recentlyAdded.filter { $0.connected && !$0.missing }
        guard let first = continueWatching.first(where: \.connected) ?? new.first else { return [] }
        func ready(_ entry: LibraryEntry) -> LibraryEntry { entry.episode == nil ? entry : show(named: entry.title).flatMap(nextUp) ?? entry }
        // (What's in Continue Watching has its card just below.)
        let more = new.filter { film in page(of: film) != page(of: first) && !isAllWatched(film) && !continueWatching.contains { page(of: $0) == page(of: film) } }
        let pictured = more.filter { Backdrop.art(for: $0).source != nil }, plain = more.filter { Backdrop.art(for: $0).source == nil }
        return [continueWatching.contains(first) ? first : ready(first)] + (pictured + plain).prefix(3).map(ready).filter { $0.connected && !$0.missing }
    }

    /// A film watched (and not being watched again), or for a show's card every episode of it.
    func isAllWatched(_ entry: LibraryEntry) -> Bool {
        if entry.episode != nil { return show(named: entry.title)?.episodes.allSatisfy(isWatched) ?? false }
        return isWatched(entry) && progress(entry) == nil
    }

    /// The banner's buttons and small pictures, as they stand there.
    func bannerStops(_ entry: LibraryEntry, _ films: [LibraryEntry], choose: @escaping (LibraryEntry) -> Void) -> [Stop] {
        let started = progress(entry) != nil
        var stops = [Stop(id: "button-play") { self.play(entry, start: started ? .resume : .usual) }, Stop(id: "button-info") { self.open(self.page(of: entry)) },
                     Stop(id: "button-list") { self.setInMyList(entry, !self.isInMyList(entry)) }]
        if started { stops.append(Stop(id: "button-over") { self.play(entry, start: .beginning) }) }
        return stops + (films.count > 1 ? films.map { film in Stop(id: "banner-\(film.id)") { choose(film) } } : [])
    }
}

// MARK: - The banner

private struct HomeBanner: View {
    let model: LibraryModel
    let entry: LibraryEntry
    let films: [LibraryEntry]
    let choose: (LibraryEntry) -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.pageTone) private var tone
    @State private var previewPlays = false
    @State private var isAway = false
    @State private var frame = CGRect.zero

    private static let corner: CGFloat = 28

    var body: some View {
        let art = Backdrop.art(for: entry), shape = RoundedRectangle(cornerRadius: Self.corner, style: .continuous), still = reduceMotion
        ZStack(alignment: .bottomLeading) {
            // More than half the window's height, and more when the words need it.
            Color.clear.frame(width: 1).containerRelativeFrame(.vertical) { height, _ in min(max(height * 0.565, 330), 660) }
            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 10) {
                    TitleArt(model: model, entry: entry)
                    TitleFacts(entry: entry, count: entry.episode == nil ? nil : model.show(named: entry.title).map(episodeCount), quality: entry.quality?.text)
                    if let line = episodeLine { Text(line).font(.title3.weight(.medium)).lineLimit(1) }
                    if let plot = entry.episode == nil ? entry.plot : entry.showPlot { HomePlot(text: plot) }
                }
                .environment(\.previewIsPlaying, previewPlays)
                .shadow(color: .black.opacity(0.45), radius: 7, y: 1)
                .frame(maxWidth: 560, alignment: .leading)
                .id(entry.id).transition(.opacity)
                foot
            }
            .foregroundStyle(.white)
            .padding(.leading, 36).padding(.trailing, 30).padding(.top, 34).padding(.bottom, 30)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            Color.clear
                .overlay {
                    ZStack {
                        Backdrop(model: model, entry: entry, key: art.key, source: art.source)
                            .modifier(Drift(model: model, entry: model.previewed(entry), isAway: isAway || model.live.open != nil))
                            .id(entry.id).transition(.opacity)
                        PreviewView(model: model, entry: model.previewed(entry), isPlaying: $previewPlays, isAway: isAway || model.live.open != nil)
                    }
                    // (The picture lies a little deeper than its frame: it moves more slowly as the page scrolls.)
                    .visualEffect { content, place in
                        let past = max(0, 24 - place.frame(in: .scrollView(axis: .vertical)).minY)
                        return content.scaleEffect(still ? 1 : 1.06).offset(y: still ? 0 : min(past * 0.06, place.size.height * 0.03))
                    }
                }
                .overlay {
                    ZStack {
                        tone.mask(LinearGradient(stops: [.init(color: .white.opacity(0.94), location: 0), .init(color: .white.opacity(0.6), location: 0.26), .init(color: .clear, location: 0.7)],
                                                 startPoint: .bottom, endPoint: .top))
                        tone.mask(LinearGradient(colors: [.white.opacity(0.62), .white.opacity(0.34), .clear], startPoint: .leading, endPoint: UnitPoint(x: 0.7, y: 0.45)))
                    }
                    .modifier(OverPreview())
                }
        }
        .clipShape(shape)
        .overlay { shape.strokeBorder(.white.opacity(0.16), lineWidth: 1).allowsHitTesting(false) }
        .background { shape.fill(.black.opacity(0.5)).blur(radius: 34).offset(y: 22) }
        .contentShape(shape)
        .contextMenu { EntryMenu(model: model, entry: entry, inContinueWatching: model.continueWatching.contains(entry)) }
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frame = $0 }
        .onScrollVisibilityChange(threshold: 0.55) { isAway = !$0 }
    }

    /// "S1 · E2  True North · 31 min left", or "38 min left" for a film under way.
    private var episodeLine: String? {
        guard let progress = model.progress(entry) else { return entry.episode == nil ? model.nextWords(entry).map { $0.prefix(1).uppercased() + $0.dropFirst() } : (model.isUpNext(entry) ? "Next: " : "") + (entry.detail ?? "") }
        return facts(entry, short: entry.episode == nil, progress: progress)
    }

    /// The buttons, and beside them as much of the small pictures as there's room for.
    private var foot: some View {
        ViewThatFits(in: .horizontal) {
            foot(pictures: 92)
            foot(pictures: 70)
            foot(pictures: 0)
        }
    }

    private func foot(pictures width: CGFloat) -> some View {
        HStack(alignment: .bottom, spacing: 0) {
            buttons.fixedSize().id(entry.id).transition(.opacity)
            if films.count > 1 {
                Spacer(minLength: 24)
                HStack(spacing: width > 0 ? 10 : 0) { ForEach(films) { film in SmallPicture(model: model, entry: film, chosen: film.id == entry.id, width: width) { choose(film) } } }
            }
        }
    }

    private var buttons: some View {
        let started = model.progress(entry) != nil, episode = entry.episode.map { " \($0.code)" } ?? ""
        return HStack(spacing: 10) {
            Button { model.play(entry, start: started ? .resume : .usual) } label: { Label((started ? "Resume" : "Play") + episode, systemImage: "play.fill") }
                .buttonStyle(PillButtonStyle(prominent: true)).ring("button-play", in: Capsule())
            Button {
                model.flights.leave(from: frame, entry, corner: Self.corner, comesBack: false)
                model.open(model.page(of: entry))
            } label: { Label("More Info", systemImage: "info.circle") }
                .buttonStyle(PillButtonStyle()).ring("button-info", in: Capsule())
            MyListButton(model: model, entry: entry).ring("button-list", in: Circle())
            if started {
                Button { model.play(entry, start: .beginning) } label: { RoundSymbol(name: "arrow.counterclockwise", size: 42) }.buttonStyle(RoundButtonStyle())
                    .ring("button-over", in: Circle())
                    .help("Play\(episode) from the beginning").accessibilityLabel("Start Over")
            }
        }
    }
}

/// The story in Home's banner: it steps aside while a preview plays, and the title settles down in its place.
private struct HomePlot: View {
    let text: String
    @Environment(\.previewIsPlaying) private var previewIsPlaying

    var body: some View {
        if !previewIsPlaying {
            Text(text).font(.body).foregroundStyle(.white.opacity(0.82)).lineLimit(2).frame(maxWidth: 460, alignment: .leading)
                // (The lines above move through its place: it's gone before they come, and back once they've left.)
                .transition(.asymmetric(insertion: .opacity.animation(.easeOut(duration: 0.35).delay(PreviewView.fade * 0.75)), removal: .opacity.animation(.easeOut(duration: 0.18))))
        }
    }
}

/// A film the banner can change to; the one it shows has a white frame. A small window has only a dot for each.
private struct SmallPicture: View {
    let model: LibraryModel
    let entry: LibraryEntry
    let chosen: Bool
    let width: CGFloat
    let choose: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: choose) { if width > 0 { picture } else { dot } }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.15), value: hovering)
        .help(entry.title)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Show \(entry.title) here")
        .accessibilityAddTraits(chosen ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction { choose() }
    }

    private var dot: some View {
        Circle().fill(.white.opacity(chosen ? 1 : hovering ? 0.75 : 0.42)).frame(width: 8, height: 8)
            .ring("banner-\(entry.id)", in: Circle(), gap: 4)
            .frame(width: 22, height: 42).contentShape(Rectangle())
    }

    private var picture: some View {
        let art = Backdrop.art(for: entry), shape = RoundedRectangle(cornerRadius: 9, style: .continuous)
        return Group {
            Backdrop(model: model, entry: entry, key: art.key, source: art.source, wide: true)
                .overlay { LinearGradient(colors: [.black.opacity(0.6), .clear], startPoint: .bottom, endPoint: UnitPoint(x: 0.5, y: 0.35)) }
                .overlay(alignment: .bottomLeading) { TitleArt(model: model, entry: entry, style: .tiny).padding(.horizontal, 6).padding(.bottom, 5) }
                .frame(width: width, height: (width * 9 / 16).rounded())
                .clipShape(shape)
                .opacity(chosen || hovering ? 1 : 0.72)
                .overlay { if chosen { RoundedRectangle(cornerRadius: 11, style: .continuous).stroke(.white, lineWidth: 2).padding(-2.5).transition(.opacity) } }
                .ring("banner-\(entry.id)", in: RoundedRectangle(cornerRadius: 13, style: .continuous), gap: 5)
                .contentShape(shape)
        }
    }
}

// MARK: - The rows

/// How wide the cards of Home's rows are: a whole number of them, with the next one looking in from the edge.
struct RowSize {
    static let margin: CGFloat = 28, spacing: CGFloat = 16
    private static let least: CGFloat = 238, looksIn: CGFloat = 44
    let card: CGFloat

    init(width: CGFloat) {
        let room = max(width - Self.margin - Self.spacing - Self.looksIn, Self.least)
        let count = max(2, Int((room + Self.spacing) / (Self.least + Self.spacing)))
        card = ((room - Self.spacing * CGFloat(count - 1)) / CGFloat(count)).rounded(.down)
    }
}

private struct CardRow: View {
    @Bindable var model: LibraryModel
    let row: HomeRow
    @State private var width: CGFloat = 900

    var body: some View {
        let size = RowSize(width: width)
        VStack(alignment: .leading, spacing: 0) {
            RowTitle(model: model, title: row.title, leadsTo: row.leadsTo).padding(.horizontal, RowSize.margin)
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(alignment: .top, spacing: RowSize.spacing) {
                    ForEach(row.entries) { entry in
                        WideCard(model: model, entry: entry, row: row).frame(width: size.card).id(row.stop(entry))
                    }
                }
                .scrollTargetLayout()
                .padding(.vertical, 12) // room for a card's lift and shadow
            }
            .contentMargins(.horizontal, RowSize.margin, for: .scrollContent)
            .scrollTargetBehavior(.viewAligned)
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
    }
}

/// A row's name; one that has a page of its own leads there.
struct RowTitle: View {
    let model: LibraryModel
    let title: String
    var leadsTo: HomeRow.Lead?
    var font = Font.rowTitle
    @State private var hovering = false

    var body: some View {
        if let lead = leadsTo {
            Button {
                switch lead {
                case .section(let section): model.choose(section)
                case .page(let page): model.open(page)
                }
            } label: {
                HStack(spacing: 6) {
                    Text(title).font(font).lineLimit(1)
                    Image(systemName: "chevron.right").font(.system(size: 13, weight: .bold)).foregroundStyle(hovering ? Color.lamp : .white.opacity(0.5)).offset(x: hovering ? 2 : 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .onHover { hovering = $0 }
            .animation(.easeOut(duration: 0.15), value: hovering)
            .accessibilityLabel(title)
            .accessibilityHint("Shows all of it")
            .accessibilityAddTraits(.isHeader)
        } else {
            Text(title).font(font).lineLimit(1).accessibilityAddTraits(.isHeader)
        }
    }
}

/// A title's wide card: its picture with its lettering on it. In Continue Watching a line under it says where the
/// viewer is; elsewhere only that its drive is away.
private struct WideCard: View {
    let model: LibraryModel
    let entry: LibraryEntry
    let row: HomeRow
    @State private var hovering = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: WideFace.corner, style: .continuous), stop = row.stop(entry), show = row.kind == .wide && entry.episode != nil ? model.show(named: entry.title) : nil
        Button {
            if row.kind == .still { model.play(entry, start: .resume) } else { model.open(model.page(of: entry)) }
        } label: {
            VStack(alignment: .leading, spacing: 9) {
                WideFace(model: model, entry: entry, kind: row.kind)
                    .aspectRatio(16 / 9, contentMode: .fit)
                    .clipShape(shape)
                    .ring(stop, in: RoundedRectangle(cornerRadius: WideFace.corner + 4, style: .continuous))
                    .lift(hovering, corner: WideFace.corner)
                    .comesAlive(model, entry, row.kind, stop: stop, hovering: hovering)
                Group {
                    if !entry.connected { NotConnected(entry: entry) }
                    else if row.kind == .still { line.font(.body).lineLimit(1) }
                }
                .padding(.horizontal, 2)
                .stepsAside(for: entry, row.kind, stop: stop, model)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .hovers($hovering)
        .contextMenu {
            if let show { ShowMenu(model: model, show: show) } else { EntryMenu(model: model, entry: entry, inContinueWatching: row.kind == .still) }
        }
        .accessibilityLabel(row.kind == .wide && entry.episode != nil ? spokenShow(entry, model) : spoken(entry, model))
    }

    /// "Charge · 2 min left", "S1 · E2 True North · 31 min left", "S1 · E3 The Keeper’s Daughter · next".
    private var line: Text {
        var name = entry.title, more: [String] = []
        if let code = entry.episode?.code {
            name = code
            if let title = entry.detail.map({ $0.hasPrefix(code) ? String($0.dropFirst(code.count)) : $0 })?.trimmingCharacters(in: .whitespaces), !title.isEmpty { more.append(title) }
        }
        let place = model.isUpNext(entry) ? model.nextWords(entry) ?? "next" : entry.missing ? "missing" : model.progress(entry).flatMap { at in entry.duration.map { left($0 * (1 - at)) } }
        let rest = (more.isEmpty ? "" : " " + more[0]) + (place.map { " · " + $0 } ?? "")
        return Text("\(Text(verbatim: name).fontWeight(.semibold))\(Text(verbatim: rest).foregroundStyle(.secondary))")
    }
}

/// What's on a wide card, filling whatever box it's given.
struct WideFace: View {
    static let corner: CGFloat = 16
    let model: LibraryModel
    let entry: LibraryEntry
    let kind: LivePosters.Kind

    var body: some View {
        let art = Backdrop.art(for: entry), isShow = kind == .wide && entry.episode != nil, progress = isShow ? nil : model.progress(entry)
        Backdrop(model: model, entry: entry, key: art.key, source: art.source, wide: true)
            .overlay {
                LinearGradient(stops: [.init(color: .black.opacity(0.78), location: 0), .init(color: .black.opacity(0.42), location: 0.3), .init(color: .clear, location: 0.68)],
                               startPoint: .bottom, endPoint: .top)
            }
            .overlay(alignment: .bottomLeading) {
                TitleArt(model: model, entry: entry, style: .card).padding(.leading, 14).padding(.trailing, 26).padding(.bottom, progress == nil ? 12 : 21)
            }
            .overlay(alignment: .bottom) { ProgressLine(value: progress, height: 3).clipShape(Capsule()).padding(.horizontal, 12).padding(.bottom, 9) }
            .overlay(alignment: .topTrailing) { if kind == .wide, model.isAllWatched(entry) { WatchedTick() } }
            .overlay(alignment: .topLeading) { SourceBadge(source: model.source(of: entry, isShow: isShow)) }
            .opacity(entry.connected && !entry.missing ? 1 : 0.5)
    }
}
