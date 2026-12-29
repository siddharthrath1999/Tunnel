// The Genres page and each genre's own (decision D112): a large picture for every genre the library has, from one of its
// titles, in that picture's colour. It opens the genre's films and shows together, with the same line of filters and
// orders as Films and Shows (TitlesView.swift).
import SwiftUI

/// A genre, how many titles it has, and the one whose picture stands for it.
struct GenreShelf: Identifiable, Equatable {
    let name: String
    let count: Int
    let face: LibraryEntry
    var id: String { name }

    /// Those with most titles first. Each has a picture of its own where there are enough to go round: the rarest choose first.
    @MainActor static func all(in titles: [ListedTitle]) -> [GenreShelf] {
        var fits: [String: [ListedTitle]] = [:]
        for title in titles { for genre in title.shelves { fits[genre, default: []].append(title) } }
        var taken = Set<Int64>(), shelves: [GenreShelf] = []
        for (name, titles) in fits.sorted(by: { ($0.value.count, $0.key) < ($1.value.count, $1.key) }) {
            let ranked = titles.map { title in
                (entry: title.entry, art: Backdrop.art(for: title.entry).source != nil ? 2 : (title.entry.poster ?? title.entry.showPoster) != nil ? 1 : 0, score: title.score ?? 0)
            }
            let better = { (a: (entry: LibraryEntry, art: Int, score: Double), b: (entry: LibraryEntry, art: Int, score: Double)) in (a.art, a.score, a.entry.id) < (b.art, b.score, b.entry.id) }
            guard let best = ranked.max(by: better) else { continue }
            let face = ranked.filter { $0.art == best.art && !taken.contains($0.entry.id) }.max(by: better) ?? best
            taken.insert(face.entry.id)
            shelves.append(GenreShelf(name: name, count: titles.count, face: face.entry))
        }
        return shelves.sorted { ($0.count, $1.name) > ($1.count, $0.name) }
    }
}

extension ListedTitle {
    /// The genres a title is found under. TMDB gives shows genres of their own, two in one: they go with the films'.
    static func shelves(of entry: LibraryEntry) -> [String] {
        var seen = Set<String>()
        return entry.genres.flatMap(genres).flatMap { name in
            switch name {
            case "Action & Adventure": ["Action", "Adventure"]
            case "Sci-Fi & Fantasy": ["Science Fiction", "Fantasy"]
            case "War & Politics": ["War"]
            default: [name]
            }
        }.filter { seen.insert($0).inserted }
    }
}

extension LibraryModel {
    /// A genre's films and shows, by title.
    func titles(ofGenre name: String) -> [ListedTitle] {
        (filmList.all + showList.all).filter { $0.shelves.contains(name) }.sorted { $0.entry.title.localizedStandardCompare($1.entry.title) == .orderedAscending }
    }

    /// Those on a title's own page.
    func genresOnPage(_ entry: LibraryEntry) -> [String] { Array(ListedTitle.shelves(of: entry).prefix(4)) }
    func genreStops(on entry: LibraryEntry) -> [Stop] { genresOnPage(entry).map { name in Stop(id: "in-\(name)") { self.open(.genre(name)) } } }

    func genreStops() -> [Stop] { genres.map { genre in Stop(id: "genre-\(genre.name)") { self.open(.genre(genre.name)) } } }
}

struct GenresView: View {
    @Bindable var model: LibraryModel
    @State private var width: CGFloat = 900
    @State private var scroll = HomeScroll()

    private static let spacing: CGFloat = 16, least: CGFloat = 250

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text("Genres").font(.pageTitle).accessibilityAddTraits(.isHeader).id(pageTop)
                if model.genres.isEmpty { NoGenres(model: model) }
                LazyVGrid(columns: [GridItem(.adaptive(minimum: Self.least), spacing: Self.spacing, alignment: .top)], alignment: .leading, spacing: Self.spacing) {
                    ForEach(model.genres) { genre in GenreCard(model: model, genre: genre).id("genre-\(genre.name)") }
                }
            }
            .padding([.horizontal, .bottom], PosterGrid.margin)
            .padding(.top, 2)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollEdgeEffectStyle(.soft, for: .top)
        .onScrollGeometryChange(for: Double.self) { place in
            (min(max(place.contentOffset.y + place.contentInsets.top, 0) / 420, 1) * 20).rounded() / 20
        } action: { _, depth in scroll.depth = depth }
        .arrives()
        .background { HomeGlow(model: model, entry: model.genres.first?.face, scroll: scroll, strength: 0.3) }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .keyboardPage(model) {
            let stops = model.genreStops(), across = max(1, Int((width - PosterGrid.margin * 2 + Self.spacing) / (Self.least + Self.spacing)))
            return stride(from: 0, to: stops.count, by: across).map { Array(stops[$0..<min($0 + across, stops.count)]) }
        }
    }
}

private struct GenreCard: View {
    let model: LibraryModel
    let genre: GenreShelf
    @State private var hovering = false
    @State private var tone: ArtTone

    init(model: LibraryModel, genre: GenreShelf) {
        (self.model, self.genre) = (model, genre)
        _tone = State(initialValue: model.pictures.cachedTone(of: genre.face) ?? .none)
    }

    var body: some View {
        let art = Backdrop.art(for: genre.face), shape = RoundedRectangle(cornerRadius: WideFace.corner, style: .continuous)
        Button { model.open(.genre(genre.name)) } label: {
            Backdrop(model: model, entry: genre.face, key: art.key, source: art.source, wide: true)
                .overlay { tone.card.opacity(0.28) }
                .overlay { tone.card.mask(LinearGradient(stops: [.init(color: .white, location: 0), .init(color: .white.opacity(0.74), location: 0.3), .init(color: .clear, location: 0.86)], startPoint: .bottomLeading, endPoint: .topTrailing)) }
                .overlay(alignment: .bottomLeading) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(genre.name).font(.system(size: 23, weight: .bold)).lineLimit(2).minimumScaleFactor(0.8).multilineTextAlignment(.leading)
                        Text("\(genre.count) title\(genre.count == 1 ? "" : "s")").font(.callout).foregroundStyle(.white.opacity(0.78))
                    }
                    .shadow(color: .black.opacity(0.4), radius: 5, y: 1)
                    .padding(.horizontal, 17).padding(.bottom, 14)
                }
                .foregroundStyle(.white)
                .aspectRatio(16 / 9, contentMode: .fit)
                .clipShape(shape)
                .overlay { shape.strokeBorder(.white.opacity(0.08), lineWidth: 1).allowsHitTesting(false) }
                .ring("genre-\(genre.name)", in: RoundedRectangle(cornerRadius: WideFace.corner + 4, style: .continuous))
                .lift(hovering, corner: WideFace.corner)
                .contentShape(shape)
        }
        .buttonStyle(.plain)
        .hovers($hovering)
        .task(id: genre.face.id) {
            guard let found = await model.pictures.tone(of: genre.face), found != tone else { return }
            withAnimation(.easeOut(duration: 0.25)) { tone = found }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(genre.name), \(genre.count) title\(genre.count == 1 ? "" : "s")")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { model.open(.genre(genre.name)) }
    }
}

/// Where genres come from, while no title has one.
private struct NoGenres: View {
    @Bindable var model: LibraryModel

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(model.tmdbOn || !model.tmdbAvailable ? "No genres yet. They come with your films’ details, or from your own NFO files."
                : "No genres yet. They come with your films’ details, which Tunnel can look up online, or from your own NFO files.")
                .font(.title3).foregroundStyle(.secondary).frame(maxWidth: 520, alignment: .leading).fixedSize(horizontal: false, vertical: true)
            if model.tmdbAvailable, !model.tmdbOn {
                Toggle("Fetch posters and details online", isOn: $model.tmdbOn).toggleStyle(.switch).fixedSize()
                TMDBCredit()
            }
        }
        .padding(.top, 10)
    }
}
