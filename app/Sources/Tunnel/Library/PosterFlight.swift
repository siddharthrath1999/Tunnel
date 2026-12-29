// Moving between pages (decision D86): the poster that was clicked flies to its place on the title's page, and back
// again on the way out; an opened poster's wide picture spreads into the page's. It's only a picture passing over
// the pages: they're there and answer at once, and where anything is missing the page simply opens.
import SwiftUI

@MainActor @Observable
final class Flights {
    struct Flight: Identifiable {
        let id: Int
        let image: NSImage
        /// Whose page it goes to or comes from: "12", "show-Caminandes".
        let key: String
        let isWide: Bool
        let from: CGRect
        /// How round the picture's corners are where it sets out.
        let corner: CGFloat
        /// Known once the page it goes to has been laid out.
        var to: CGRect?
        let goesBack: Bool
        /// The page that it arrives on, which draws it. (macOS puts a page that opens over everything around it.)
        let page: LibraryModel.Page?
        /// It has arrived, and gives way to the page's own.
        var isDown = false
    }

    private(set) var current: Flight?
    /// The poster or wide card under the pointer or the ring, in the window.
    @ObservationIgnored private var under: (key: String, frame: CGRect, wide: Bool)?
    /// An opened poster's picture or Home's banner, about to become its page's.
    @ObservationIgnored private var opened: (key: String, frame: CGRect, corner: CGFloat)?
    /// Where the title pages' own posters and pictures are.
    @ObservationIgnored private var posters: [String: CGRect] = [:]
    /// Where each open page's poster came from.
    @ObservationIgnored private var cameFrom: [LibraryModel.Page: CGRect] = [:]
    @ObservationIgnored private var count = 0

    static func key(_ entry: LibraryEntry) -> String { entry.episode == nil ? "\(entry.id)" : "show-\(entry.title)" }
    private static func key(_ page: LibraryModel.Page) -> String? {
        switch page {
        case .film(let id): "\(id)"
        case .show(let name): "show-\(name)"
        case .person, .genre: nil
        }
    }

    func picked(_ entry: LibraryEntry, _ frame: CGRect, wide: Bool = false) { under = (Self.key(entry), frame, wide) }
    /// `comesBack` false: no poster was there for it to fly home to.
    func leave(from frame: CGRect, _ entry: LibraryEntry, corner: CGFloat, comesBack: Bool = true) {
        opened = (Self.key(entry), frame, corner)
        if !comesBack { under = nil }
    }

    /// The page's own poster waits while a flight is on its way to it.
    func isComing(_ key: String) -> Bool { current.map { $0.key == key && !$0.goesBack && !$0.isWide } ?? false }

    /// The card a poster is flying home to waits for it too.
    func isLanding(_ entry: LibraryEntry, on page: LibraryModel.Page?) -> Bool {
        guard let current, current.goesBack, !current.isDown, current.page == page else { return false }
        return current.key == Self.key(entry)
    }

    /// A page's own picture waits while an opened poster's spreads over it.
    func isSpreading(_ key: String, on page: LibraryModel.Page?) -> Bool {
        current.map { $0.isWide && !$0.isDown && $0.key == key && $0.page == page } ?? false
    }

    /// A title's page says where its poster and its picture are, whenever they move.
    func isAt(_ key: String, wide: Bool, _ frame: CGRect) {
        if !wide { posters[key] = frame }
        if let current, current.key == key, current.isWide == wide, !current.goesBack { self.current?.to = frame }
    }

    /// The pages changed: something may fly.
    func turned(from old: [LibraryModel.Page], to new: [LibraryModel.Page], _ model: LibraryModel) {
        defer { opened = nil }
        current = nil
        guard !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return }
        func poster(_ page: LibraryModel.Page) -> NSImage? {
            let entry: LibraryEntry? = switch page {
            case .film(let id): model.entry(id)
            case .show(let name): model.show(named: name)?.episodes.first
            case .person, .genre: nil
            }
            return entry.flatMap { model.pictures.cachedArt(Self.key($0) + "-poster", from: $0.episode == nil ? $0.poster : $0.showPoster) }
        }
        if new.count == old.count + 1, let page = new.last, let key = Self.key(page) {
            posters[key] = nil
            let card = under?.key == key ? under : nil
            cameFrom[page] = card?.wide == false ? card?.frame : nil
            if let opened = opened?.key == key ? opened : card.flatMap({ $0.wide ? ($0.key, $0.frame, WideFace.corner) : nil }) {
                let entry: LibraryEntry? = if case .film(let id) = page { model.entry(id) } else if case .show(let name) = page { model.show(named: name)?.episodes.first } else { nil }
                let source = entry.flatMap { Backdrop.art(for: $0).source }
                if let image = model.pictures.cachedArt(key + "-backdrop", from: source) ?? model.pictures.cachedArt(key + "-wide", from: source) {
                    start(image, key, on: page, wide: true, from: opened.frame, corner: opened.corner)
                }
            } else if let from = cameFrom[page], let image = poster(page) {
                start(image, key, on: page, wide: false, from: from)
            }
        } else if old.count == new.count + 1, let page = old.last, let key = Self.key(page) {
            // (Only from a page that's still at its top: otherwise its poster has scrolled away.)
            if let from = posters[key], from.minY > 20, let to = cameFrom[page], let image = poster(page) { start(image, key, on: new.last, wide: false, from: from, to: to) }
            cameFrom[page] = nil
        } else if new.isEmpty { cameFrom = [:] }
    }

    private func start(_ image: NSImage, _ key: String, on page: LibraryModel.Page?, wide: Bool, from: CGRect, to: CGRect? = nil, corner: CGFloat = PosterCard.corner) {
        count += 1
        let id = count
        current = Flight(id: id, image: image, key: key, isWide: wide, from: from, corner: corner, to: to, goesBack: to != nil, page: page)
        // A page without that picture never says where it is.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in
            MainActor.assumeIsolated { if let self, self.current?.id == id, self.current?.to == nil { self.current = nil } }
        }
    }

    func touchDown(_ id: Int) { if current?.id == id { current?.isDown = true } }
    func landed(_ id: Int) { if current?.id == id { current = nil } }
}

/// Over a page, and never in the pointer's way: the poster arriving on it. An opened poster's picture (`wide`) has
/// a layer of its own, in the page's picture.
struct FlightLayer: View {
    let flights: Flights
    let page: LibraryModel.Page?
    var wide = false

    var body: some View {
        if let flight = flights.current, flight.page == page, flight.isWide == wide {
            GeometryReader { space in FlyingPicture(flights: flights, flight: flight, origin: space.frame(in: .global).origin).id(flight.id) }
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }
}

private struct FlyingPicture: View {
    let flights: Flights
    let flight: Flights.Flight
    let origin: CGPoint
    @State private var left = false
    @State private var faded = false

    var body: some View {
        let box = (left ? flight.to ?? flight.from : flight.from).offsetBy(dx: -origin.x, dy: -origin.y)
        let corner = flight.isWide && left ? 0 : flight.corner
        Color.clear.overlay { Image(nsImage: flight.image).resizable().aspectRatio(contentMode: .fill) }
            .frame(width: box.width, height: box.height)
            .clipShape(RoundedRectangle(cornerRadius: corner))
            .shadow(color: .black.opacity(flight.isWide ? 0 : 0.5), radius: 18, y: 8)
            .opacity(faded ? 0 : 1)
            .offset(x: box.minX, y: box.minY)
            .animation(.spring(response: 0.42, dampingFraction: 0.9), value: box)
            .onChange(of: flight.to != nil, initial: true) {
                guard flight.to != nil, !left else { return }
                withAnimation(.spring(response: 0.42, dampingFraction: 0.9)) { left = true } completion: {
                    if flight.goesBack { giveWay(in: 0.12) } else if !flight.isWide { flights.landed(flight.id) }
                }
                // An opened poster's picture dissolves into the page's as soon as it's nearly there.
                if flight.isWide { DispatchQueue.main.asyncAfter(deadline: .now() + 0.26) { giveWay(in: 0.28) } }
            }
    }

    private func giveWay(in seconds: Double) {
        flights.touchDown(flight.id)
        withAnimation(.easeOut(duration: seconds)) { faded = true } completion: { flights.landed(flight.id) }
    }
}
