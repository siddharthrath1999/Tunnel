// The page of a series of films (decision D126): its films in order, which are watched, and a button that goes on with the
// next one. The ways to it: a link and the shelf on each of its films' pages, their menu, and search.
import SwiftUI

struct SeriesView: View {
    @Bindable var model: LibraryModel
    let series: LibrarySeries
    @State private var width: CGFloat = 900

    var body: some View {
        let next = model.nextUp(in: series), film = next.film, art = Backdrop.art(for: film)
        let makers = Self.makers(of: series), page = LibraryModel.Page.series(series.id)
        TitlePage(hasStory: series.story != nil) {
            // The picture is the next film's: it moves on with the viewer.
            HeroHeader(model: model, entry: film, key: art.key, source: art.source) {
                Text(series.name).font(TitleArt.Style.page.font).lineLimit(3).minimumScaleFactor(0.7).accessibilityAddTraits(.isHeader)
                Text(facts).font(.title3).foregroundStyle(.white.opacity(0.85))
                SeriesButtons(model: model, series: series, next: next)
            }
            .id(film.titleID)
        } question: {
        } story: {
            if let story = series.story {
                Text(story).font(.title3).foregroundStyle(.white.opacity(0.88)).lineSpacing(4).textSelection(.enabled)
            }
        } details: {
            Makers(title: makers.count > 1 ? "Directors" : "Director", people: makers)
            GenreLinks(model: model, entry: series.films[0])
        } shelves: {
            VStack(alignment: .leading, spacing: 14) {
                Text("Films").font(.shelfTitle).accessibilityAddTraits(.isHeader)
                LazyVGrid(columns: PosterGrid.columns, alignment: .leading, spacing: 26) {
                    ForEach(series.films) { film in PosterCard(model: model, entry: film).id("poster-\(film.titleID)") }
                }
                if let line = series.missingLine {
                    Text(line).font(.body).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true).textSelection(.enabled).padding(.top, 8)
                }
            }
            .padding(.horizontal, ShelfSize.margin)
        } foot: {
        }
        .toned(model, by: film)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .keyboardPage(model, page) {
            [[Stop(id: "button-play") { SeriesButtons.play(model, next) }], model.personStops(makers, "maker"), model.genreStops(on: series.films[0])]
                + PosterGrid.rows(model.posterStops(series.films), width: width, margin: ShelfSize.margin)
        }
    }

    /// "3 films · 2022–2026 · 5 h 53 min · 1 watched".
    private var facts: String {
        let films = series.films, years = films.compactMap(\.year), minutes = films.map { $0.duration ?? $0.runtime ?? 0 }, count = series.filmCount, watched = series.watchedCount(model.isWatched)
        var parts = ["\(count) film\(count == 1 ? "" : "s")"]
        if let first = years.min(), let last = years.max() { parts.append(first == last ? String(first) : "\(first)–\(last)") }
        if !minutes.contains(0) { parts.append(length(minutes.reduce(0, +))) }
        if watched > 0 { parts.append(watched == count ? "all watched" : "\(watched) watched") }
        return parts.joined(separator: " · ")
    }

    /// Who made them, when a few people made all of them.
    private static func makers(of series: LibrarySeries) -> [Credit] {
        var seen = Set<String>()
        let all = series.films.flatMap(\.info.directors).filter { seen.insert($0.id).inserted }
        return all.count <= 3 ? all : []
    }
}

/// "Play Next", and which film that is.
private struct SeriesButtons: View {
    let model: LibraryModel
    let series: LibrarySeries
    let next: LibrarySeries.Next

    var body: some View {
        let film = next.film
        HStack(spacing: 14) {
            Button { Self.play(model, next) } label: { Label(name, systemImage: "play.fill") }
                .buttonStyle(PillButtonStyle(prominent: true)).ring("button-play", in: Capsule())
                .accessibilityLabel("\(name): \(film.title)")
                .fixedSize()
            VStack(alignment: .leading, spacing: 1) {
                Text(film.title).font(.headline).lineLimit(1)
                if let line { Text(line).font(.callout).foregroundStyle(.white.opacity(0.7)).lineLimit(1) }
            }
            .accessibilityElement(children: .combine)
        }
        .padding(.top, 6)
    }

    private var name: String { next.isUnderWay ? "Resume" : next.isAllWatched ? "Watch Again" : series.films.contains(where: model.isWatched) ? "Play Next" : "Play" }

    /// "38 min left", else "2024 · 2 h 6 min", or that it can't play now.
    private var line: String? {
        let film = next.film
        if !film.connected { return film.kind == .cloud || film.kind == .server ? film.notHere : "On “\(film.drive)”, not connected" }
        if let progress = model.progress(film), let duration = film.duration { return left(duration * (1 - progress)) }
        let parts = [film.year.map(String.init), (film.duration ?? film.runtime).map(length)].compactMap { $0 }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    static func play(_ model: LibraryModel, _ next: LibrarySeries.Next) { model.play(next.film, start: next.isUnderWay ? .resume : next.isAllWatched ? .beginning : .usual) }
}

/// On a film's page: "Series  Night Crossings, film 2 of 4".
struct SeriesLink: View {
    let model: LibraryModel
    let series: LibrarySeries
    let film: LibraryEntry

    var body: some View {
        GridRow {
            Text("Series").foregroundStyle(.secondary).fixedSize()
            // (A long name takes lines of its own.)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 0) { name; place.map { Text(", film \($0)") } }
                VStack(alignment: .leading, spacing: 3) { name; place.map { Text("Film \($0)") } }
            }
            .foregroundStyle(.white.opacity(0.88))
        }
        .font(.body)
    }

    private var place: String? {
        guard let place = series.place(of: film), let count = series.count, place <= count else { return nil }
        return "\(place) of \(count)"
    }

    private var name: some View {
        Button { model.open(.series(series.id)) } label: { Text(series.name).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true).underlined() }
            .buttonStyle(.plain)
            .ring("series-link", in: RoundedRectangle(cornerRadius: 6), gap: 4)
            .id("series-link")
            .accessibilityHint("Shows all its films")
    }
}

/// A series among what a search found: its first film's poster, with two more behind it.
struct SeriesCard: View {
    let model: LibraryModel
    let series: LibrarySeries
    @State private var hovering = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: PosterCard.corner, style: .continuous)
        Button { model.open(.series(series.id)) } label: {
            VStack(alignment: .leading, spacing: 8) {
                Color.clear
                    .aspectRatio(2 / 3, contentMode: .fit)
                    .overlay {
                        // As big as any poster, all three together.
                        GeometryReader { box in
                            let films = Array(series.films.prefix(3)), step = box.size.height * 0.045
                            ZStack(alignment: .bottom) {
                                ForEach(Array(films.enumerated()).reversed(), id: \.element.id) { place, film in
                                    let behind = CGFloat(place), size = 1 - behind * 0.09
                                    SeriesPoster(model: model, film: film)
                                        .frame(width: box.size.width * size, height: (box.size.height - step * CGFloat(films.count - 1)) * size)
                                        .clipShape(shape)
                                        .overlay { shape.fill(.black.opacity(behind * 0.32)) }
                                        .overlay { shape.strokeBorder(.white.opacity(0.14), lineWidth: 1) }
                                        .shadow(color: .black.opacity(0.4), radius: 5, y: -1)
                                        .offset(y: -behind * step - (box.size.height - step * CGFloat(films.count - 1)) * (1 - size))
                                }
                            }
                            .frame(width: box.size.width, height: box.size.height, alignment: .bottom)
                        }
                    }
                    .ring("series-\(series.id)", in: RoundedRectangle(cornerRadius: PosterCard.corner + 4, style: .continuous))
                    .scaleEffect(hovering ? 1.03 : 1)
                Text(series.name).font(.cardTitle).lineLimit(1)
                Text("Series · \(series.filmCount) films").font(.callout).foregroundStyle(.secondary).lineLimit(1)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .hovers($hovering)
        .animation(.easeOut(duration: 0.18), value: hovering)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(series.name), series, \(series.filmCount) films")
        .accessibilityAddTraits(.isButton)
    }
}

private struct SeriesPoster: View {
    let model: LibraryModel
    let film: LibraryEntry
    @State private var art: NSImage?

    init(model: LibraryModel, film: LibraryEntry) {
        (self.model, self.film) = (model, film)
        _art = State(initialValue: model.pictures.cachedArt("\(film.titleID)-poster", from: film.poster))
    }

    var body: some View {
        Color(white: 0.12)
            .overlay { if let art { Image(nsImage: art).resizable().aspectRatio(contentMode: .fill).transition(.opacity) } else { StandInPoster(model: model, entry: film) } }
            .task(id: film.poster) {
                let image = await model.pictures.art("\(film.titleID)-poster", from: film.poster, longestSide: 720)
                withAnimation(.easeOut(duration: 0.25)) { art = image }
            }
    }
}

extension LibraryModel {
    func seriesStops(on film: LibraryEntry) -> [Stop] { series(with: film).map { series in [Stop(id: "series-link") { self.open(.series(series.id)) }] } ?? [] }
    func seriesStops(_ all: [LibrarySeries]) -> [Stop] { all.map { series in Stop(id: "series-\(series.id)") { self.open(.series(series.id)) } } }

    /// "next in Night Crossings", for a film Home suggests.
    func nextWords(_ film: LibraryEntry) -> String? { isUpNext(film) ? series(with: film).map { "next in \($0.name)" } : nil }
}
