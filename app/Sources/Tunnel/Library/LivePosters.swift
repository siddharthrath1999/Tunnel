// Posters that come alive (decision D86, their look since D110): a poster or card the pointer rests on opens up into a
// small page of its own, in its place: the film's wide picture with its silent preview, its facts, what's good about its
// file in a few words, and Play or Resume and Start Over. It closes as the pointer leaves, the page scrolls or a key is pressed.
import SwiftUI

extension EnvironmentValues {
    /// The page a card is on; none for a sidebar section's own.
    @Entry var libraryPage: LibraryModel.Page?
}

@MainActor @Observable
final class LivePosters {
    /// An upright poster, one of Continue Watching's cards (a click carries on), or a title's wide card on Home.
    enum Kind { case poster, still, wide }

    struct Card: Identifiable, Equatable {
        let id: Int
        let entry: LibraryEntry
        let kind: Kind
        let page: LibraryModel.Page?
        /// Where the poster is, in the window.
        let source: CGRect
        /// Its name for the keyboard's ring: a title can have a card in several of Home's rows.
        var stop: String?
        /// On its way out: back into its poster, or only fading when the page has moved on under it.
        var leaving: Leaving?
    }

    enum Leaving { case shrinking, fading }

    private(set) var cards: [Card] = []
    var open: Card? { cards.last { $0.leaving == nil } }

    /// Where the open card ends up on its page, for telling when the pointer has left it.
    @ObservationIgnored var place: CGRect?
    /// Where the pointer was when the page last scrolled, or when it was sent away: until it moves, nothing opens.
    @ObservationIgnored private var stillAt: NSPoint?
    @ObservationIgnored private var lastClosed = Date.distantPast
    @ObservationIgnored private var count = 0

    /// The pointer on the screen (the self-test has one of its own).
    static var pointer: () -> NSPoint = { NSEvent.mouseLocation }
    /// How long it rests on a poster before that opens, in seconds, and on the next one soon after.
    static let rest = 0.55, restAgain = 0.3

    /// The library's window, which has to be the one in use.
    @ObservationIgnored weak var window: NSWindow?
    fileprivate var inUse: Bool { SelfTest.inCorner || window.map { $0.isKeyWindow && $0.attachedSheet == nil } ?? false }

    /// Returns true once the pointer has rested on a poster (at `frame` in the window) for long enough; false if it
    /// left. In a window that isn't in use, or after a scroll, it goes on waiting.
    /// Nor does one open above `top`, where the page has something lying over it.
    func rested(on frame: CGRect? = nil, below top: CGFloat = 0) async -> Bool {
        repeat {
            let again = Date().timeIntervalSince(lastClosed) < 0.6
            try? await Task.sleep(for: .seconds(again ? Self.restAgain : Self.rest))
            guard !Task.isCancelled else { return false }
        } while stillAt == Self.pointer() || !inUse
        // (SwiftUI can go on believing that the pointer is there after it has left.)
        guard let frame, let window else { return true }
        let point = window.convertPoint(fromScreen: Self.pointer())
        return window.frame.height - point.y >= top && frame.insetBy(dx: -4, dy: -4).contains(CGPoint(x: point.x, y: window.frame.height - point.y))
    }

    func show(_ entry: LibraryEntry, _ kind: Kind, on page: LibraryModel.Page?, from source: CGRect, stop: String? = nil) {
        guard open?.source != source || open?.entry.id != entry.id else { return }
        close()
        count += 1
        stillAt = nil
        place = nil
        cards.append(Card(id: count, entry: entry, kind: kind, page: page, source: source, stop: stop))
    }

    func close(_ how: Leaving = .shrinking) {
        guard let index = cards.lastIndex(where: { $0.leaving == nil }) else { return }
        cards[index].leaving = how
        lastClosed = Date()
    }

    func gone(_ id: Int) { cards.removeAll { $0.id == id } }

    /// The pointer stays where it is while something else happens: a scroll, a key, another page.
    func hold() {
        stillAt = Self.pointer()
        close(.fading)
    }

    /// Another page: nothing of the last one stays.
    func clear() {
        stillAt = Self.pointer()
        cards = []
    }
}

// MARK: - A poster under the pointer

private struct ComesAlive: ViewModifier {
    let model: LibraryModel
    let entry: LibraryEntry
    let kind: LivePosters.Kind
    /// Its name for the keyboard's ring.
    let stop: String
    let hovering: Bool
    @Environment(\.libraryPage) private var page
    @Environment(\.pickedStop) private var picked
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver

    func body(content: Content) -> some View {
        content
            .opacity(kind == .poster && model.flights.isLanding(entry, on: page) ? 0 : 1)
            .background {
            // (Only for the one under the pointer or the ring: a page of hundreds isn't measured as it scrolls.)
            if hovering || picked == stop {
                GeometryReader { box in
                    let frame = box.frame(in: .global)
                    Color.clear
                        .onChange(of: frame, initial: true) { if kind != .still { model.flights.picked(entry, frame, wide: kind == .wide) } }
                        .task(id: hovering ? frame : nil) {
                            guard hovering, !voiceOver, Preferences.shared.livePosters else { return }
                            async let ready: Void = model.pictures.getReady(entry)
                            guard await model.live.rested(on: frame, below: model.lineBottom(on: page)) else { return }
                            await ready
                            if !Task.isCancelled { model.live.show(entry, kind, on: page, from: frame, stop: stop) }
                        }
                }
            }
        }
    }
}

extension View {
    func comesAlive(_ model: LibraryModel, _ entry: LibraryEntry, _ kind: LivePosters.Kind, stop: String, hovering: Bool) -> some View {
        modifier(ComesAlive(model: model, entry: entry, kind: kind, stop: stop, hovering: hovering))
    }
}

private struct StepsAside: ViewModifier {
    let model: LibraryModel
    let entry: LibraryEntry
    let kind: LivePosters.Kind
    let stop: String
    @Environment(\.libraryPage) private var page

    func body(content: Content) -> some View {
        let opened = model.live.open.map { $0.entry.id == entry.id && $0.kind == kind && $0.page == page && ($0.stop ?? stop) == stop } ?? false
        content.opacity(opened ? 0 : 1).animation(.easeOut(duration: 0.15), value: opened)
    }
}

extension View {
    /// The words under a card, which its opened poster says too.
    func stepsAside(for entry: LibraryEntry, _ kind: LivePosters.Kind, stop: String, _ model: LibraryModel) -> some View {
        modifier(StepsAside(model: model, entry: entry, kind: kind, stop: stop))
    }
}

extension CardPictures {
    /// What an opened poster shows, read while the pointer is still resting.
    func getReady(_ entry: LibraryEntry) async {
        let art = Backdrop.art(for: entry)
        _ = await self.art(art.key + "-backdrop", from: art.source, longestSide: 1800)
        _ = await tone(of: entry)
    }
}

// MARK: - The opened one

/// Over a page: the opened poster, if it's one of this page's.
struct LivePosterLayer: View {
    let model: LibraryModel
    let page: LibraryModel.Page?

    var body: some View {
        let cards = model.live.cards.filter { $0.page == page }
        if !cards.isEmpty {
            GeometryReader { space in
                let origin = space.frame(in: .global).origin
                ZStack(alignment: .topLeading) {
                    // (The window changes size, or the sidebar goes: the poster is somewhere else now.)
                    Color.clear.allowsHitTesting(false).onChange(of: space.size) { model.live.hold() }
                    PointerWatch(model: model, source: cards.last?.source.offsetBy(dx: -origin.x, dy: -origin.y) ?? .zero).allowsHitTesting(false)
                    ForEach(cards) { card in
                        LiveCard(model: model, card: card, entry: model.entry(card.entry.id) ?? card.entry,
                                 source: card.source.offsetBy(dx: -origin.x, dy: -origin.y), space: space.size)
                    }
                }
            }
        }
    }
}

private struct LiveCard: View {
    let model: LibraryModel
    let card: LivePosters.Card
    let entry: LibraryEntry
    let source: CGRect
    let space: CGSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorSchemeContrast) private var contrast
    /// How high its words and picture come to at its full width: known once they've been laid out.
    @State private var height: CGFloat?
    @State private var grown = false
    @State private var faded = false
    @State private var plays = false

    /// The room it keeps from the edges of the page.
    private static let margin: CGFloat = 12, corner: CGFloat = 26

    private var width: CGFloat { min(max(400, min(source.width * (card.kind == .poster ? 1.9 : 1.6), 520)), max(space.width - Self.margin * 2, 300)) }

    /// Its full size, around the middle of its poster and inside the page.
    private var target: CGRect {
        let size = CGSize(width: width, height: max(height ?? 0, source.height))
        func fit(_ middle: CGFloat, _ length: CGFloat, _ room: CGFloat) -> CGFloat { max(Self.margin, min(middle - length / 2, room - Self.margin - length)) }
        return CGRect(x: fit(source.midX, size.width, space.width), y: fit(source.midY, size.height, space.height), width: size.width, height: size.height)
    }

    var body: some View {
        let box = grown ? target : source, tone = model.pictures.cachedTone(of: entry) ?? .none
        ZStack(alignment: .top) {
            content(tone)
                .frame(width: width)
                .fixedSize(horizontal: false, vertical: true)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
            if !reduceMotion { cover.frame(width: box.width, height: box.height).clipped().opacity(grown ? 0 : 1).allowsHitTesting(false) }
        }
        .frame(width: box.width, height: box.height, alignment: .top)
        .background(tone.card)
        .clipShape(RoundedRectangle(cornerRadius: Self.corner, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: Self.corner, style: .continuous).strokeBorder(.white.opacity(0.16), lineWidth: 1).allowsHitTesting(false) }
        // The light of its own colours around it, and its shadow under that.
        .background { Image(nsImage: Halo.image).resizable().renderingMode(.template).foregroundStyle(tone.glow).padding(-Halo.reach).opacity(grown && contrast != .increased ? 0.42 : 0).allowsHitTesting(false).accessibilityHidden(true) }
        .background { RoundedRectangle(cornerRadius: Self.corner).fill(.black.opacity(0.6)).blur(radius: 26).offset(y: 16).opacity(grown ? 1 : 0) }
        .contentShape(RoundedRectangle(cornerRadius: Self.corner))
        .contextMenu { menu }
        .opacity(faded || (reduceMotion && !grown) ? 0 : 1)
        .offset(x: box.minX, y: box.minY)
        .allowsHitTesting(card.leaving == nil)
        .foregroundStyle(.white)
        .onChange(of: height, initial: true) {
            guard height != nil, card.leaving == nil else { return }
            model.live.place = target
            withAnimation(reduceMotion ? .easeOut(duration: 0.15) : .spring(response: 0.38, dampingFraction: 0.84)) { grown = true }
        }
        .onChange(of: card.leaving) { leave() }
    }

    private func leave() {
        let fades = card.leaving == .fading || reduceMotion
        withAnimation(.easeOut(duration: fades ? 0.12 : 0.2)) {
            if fades { faded = true } else { grown = false }
        } completion: { model.live.gone(card.id) }
    }

    /// The poster or card itself, which it grows out of and goes back into.
    @ViewBuilder private var cover: some View {
        if card.kind == .poster {
            PosterFace(model: model, entry: entry).overlay(alignment: .topLeading) { SourceBadge(source: place) }
        } else {
            WideFace(model: model, entry: entry, kind: card.kind)
        }
    }

    /// The card stands for a whole show.
    private var isShow: Bool { card.kind != .still && entry.episode != nil }
    private var place: FilmSource? { model.source(of: entry, isShow: isShow) }

    @ViewBuilder private var menu: some View {
        if isShow, let show = model.show(named: entry.title) { ShowMenu(model: model, show: show) }
        else { EntryMenu(model: model, entry: entry, inContinueWatching: card.kind == .still) }
    }

    /// What Play plays: a film, the episode on the card, or a show's next one.
    private var playing: LibraryEntry { isShow ? model.show(named: entry.title).flatMap(model.nextUp) ?? entry : entry }

    private func openPage() {
        model.flights.leave(from: CGRect(x: target.minX, y: target.minY, width: width, height: width * 9 / 16).offsetBy(dx: card.source.minX - source.minX, dy: card.source.minY - source.minY),
                            entry, corner: Self.corner, comesBack: card.kind == .poster)
        model.open(model.page(of: entry))
    }

    private func play(_ start: PlayStart) {
        model.live.hold()
        model.play(playing, start: start)
    }

    private func content(_ tone: ArtTone) -> some View {
        let art = Backdrop.art(for: entry), playing = playing, progress = model.progress(playing), tags = playing.fewTags
        return VStack(alignment: .leading, spacing: 0) {
            // The picture does what the card under it does: a title's opens its page, one of Continue Watching carries on.
            Button { if card.kind == .still { play(.resume) } else { openPage() } } label: {
                Color.clear.aspectRatio(16 / 9, contentMode: .fit)
                    .overlay {
                        Backdrop(model: model, entry: entry, key: art.key, source: art.source).modifier(Drift(model: model, entry: model.previewed(playing), rest: 0.6))
                        PreviewView(model: model, entry: model.previewed(playing), isPlaying: $plays, isAway: false, rest: 0.3, byPointer: true)
                    }
                    .clipped()
                    .overlay {
                        Color.clear
                            .overlay { tone.card.mask(LinearGradient(stops: [.init(color: .white, location: 0), .init(color: .white.opacity(0.62), location: 0.16), .init(color: .clear, location: 0.58)], startPoint: .bottom, endPoint: .top)) }
                            .overlay(alignment: .bottomLeading) { TitleArt(model: model, entry: entry, style: .opened).padding(.leading, 20).padding(.trailing, 40).padding(.bottom, 10) }
                            .overlay(alignment: .topLeading) { SourceBadge(source: place, named: true).padding(6) }
                            .modifier(OverPreview())
                    }
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(card.kind == .still ? "Resume \(entry.title)" : "\(entry.title), more")
            VStack(alignment: .leading, spacing: 12) {
                line(playing, progress)
                if !playing.connected { NotConnected(entry: playing) }
                // What's good about its file; one that says little of that gets the start of its story.
                else if tags.count > 1 { TagRow(tags: tags) }
                else if let plot = entry.episode == nil ? entry.plot : card.kind == .still ? entry.plot ?? entry.showPlot : entry.showPlot {
                    Text(plot).font(.callout).foregroundStyle(.white.opacity(0.76)).lineLimit(2).frame(maxWidth: .infinity, alignment: .leading)
                }
                buttons(playing, progress).padding(.top, 2)
            }
            .padding(.horizontal, 20).padding(.top, 6).padding(.bottom, 20)
        }
    }

    private func buttons(_ playing: LibraryEntry, _ progress: Double?) -> some View {
        let episode = isShow ? playing.episode.map { " \($0.code)" } ?? "" : ""
        return HStack(spacing: 9) {
            Button { play(progress == nil ? .usual : .resume) } label: {
                Label((progress == nil ? "Play" : "Resume") + episode, systemImage: "play.fill").lineLimit(1).frame(maxWidth: .infinity).frame(height: 21)
            }
            .buttonStyle(PillButtonStyle(prominent: true, small: true))
            if entry.episode == nil { WatchedButton(model: model, entry: entry, size: 37) }
            MyListButton(model: model, entry: entry, size: 37)
            if progress != nil {
                Button { play(.beginning) } label: { RoundSymbol(name: "arrow.counterclockwise") }.buttonStyle(.plain)
                    .help("Start Over").accessibilityLabel("Start Over")
            }
            Button { openPage() } label: { RoundSymbol(name: "info") }.buttonStyle(.plain)
                .help("More Info").accessibilityLabel("More Info")
        }
    }

    @ViewBuilder private func line(_ playing: LibraryEntry, _ progress: Double?) -> some View {
        if card.kind == .still, entry.episode != nil {
            Text(facts(entry, progress: progress) ?? " ").font(.callout.weight(.medium)).lineLimit(1)
        } else {
            TitleFacts(entry: entry, count: entry.episode == nil ? nil : model.show(named: entry.title).map(episodeCount), quality: playing.tags.count == 1 ? playing.tags[0] : nil, small: true)
        }
        if progress != nil { ProgressLine(value: progress).clipShape(Capsule()) }
    }
}

/// A small round button's picture, in glass.
struct RoundSymbol: View {
    let name: String
    var size: CGFloat = 37

    var body: some View {
        Image(systemName: name).font(.system(size: size * 0.4, weight: .semibold)).frame(width: size, height: size)
            .tunnelGlass(.regular, interactive: true, in: Circle())
            .contentShape(Circle())
    }
}

/// Watches where the pointer really is while a poster is open, and closes it a moment after the pointer has left
/// both. (SwiftUI's own hovering misses a pointer that was never over the card, or left with the window.)
private struct PointerWatch: NSViewRepresentable {
    let model: LibraryModel
    let source: CGRect

    final class Watch: NSView {
        var model: LibraryModel?
        var source = CGRect.zero
        private var timer: Timer?
        private var away = 0

        override var isFlipped: Bool { true }
        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            timer?.invalidate()
            timer = nil
            guard window != nil else { return }
            // (It waits by itself while a menu is open: then only the menu's own events are looked at.)
            timer = Timer.scheduledTimer(withTimeInterval: 0.08, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.look() } }
        }

        private func look() {
            guard let window, let live = model?.live, live.open != nil, let place = live.place else { return away = 0 }
            let point = convert(window.convertPoint(fromScreen: LivePosters.pointer()), from: nil)
            let near = [place, source].contains { $0.insetBy(dx: -4, dy: -4).contains(point) }
            away = near && live.inUse ? 0 : away + 1
            if away >= 2 { live.close() }
        }
    }

    func makeNSView(context: Context) -> Watch { Watch() }
    func updateNSView(_ view: Watch, context: Context) { (view.model, view.source) = (model, source) }
}
