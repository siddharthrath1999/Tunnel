// A film's, a show's and a person's page (decision D75), and the words at the top of Home: the title as
// its posters write it, its score and age rating, the story, who made it, the picture and sound of the
// file, the others of its series in the library, and everyone's films behind their name.
import SwiftUI

// MARK: - The words over a picture

/// The title: its own artwork where there is some, else in words.
struct TitleArt: View {
    /// At the top of a page, on an opened card, on a wide card, on one of the small pictures in Home's banner.
    enum Style {
        case page, opened, card, tiny

        /// How large the artwork is, of its size on a page.
        fileprivate var scale: CGFloat { switch self { case .page: 1; case .opened: 0.62; case .card: 0.46; case .tiny: 0.17 } }
        var font: Font {
            switch self {
            case .page: .heroTitle
            case .opened: .system(size: 27, weight: .bold)
            case .card: .system(size: 19, weight: .semibold, design: .serif)
            case .tiny: .system(size: 9, weight: .semibold, design: .serif)
            }
        }
        fileprivate var lines: Int { switch self { case .page: 3; case .opened, .card: 2; case .tiny: 1 } }
        fileprivate var waiting: CGSize { switch self { case .page: CGSize(width: 300, height: 96); case .opened: CGSize(width: 180, height: 56); case .card, .tiny: CGSize(width: 1, height: 1) } }
    }

    let model: LibraryModel
    let entry: LibraryEntry
    let style: Style
    @State private var art: NSImage?
    /// Whether the artwork has been looked for: until then its place is kept, so nothing jumps.
    @State private var looked: Bool

    init(model: LibraryModel, entry: LibraryEntry, style: Style = .page) {
        self.model = model
        self.entry = entry
        self.style = style
        let ready = model.pictures.cachedLogo(Self.key(entry), from: entry.info.logo)
        _art = State(initialValue: ready)
        _looked = State(initialValue: entry.info.logo == nil || ready != nil)
    }

    private static func key(_ entry: LibraryEntry) -> String { entry.artKey }

    var body: some View {
        Group {
            if let art {
                let full = Self.size(art.size), size = CGSize(width: full.width * style.scale, height: full.height * style.scale)
                Image(nsImage: art).resizable().aspectRatio(contentMode: .fit) // (a narrow window makes it smaller)
                    .frame(maxWidth: size.width, maxHeight: size.height, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .shadow(color: .black.opacity(0.45), radius: style == .page ? 10 : 5, y: style == .page ? 3 : 1)
                    .padding(.bottom, style == .page ? 10 : 0)
                    .transition(.opacity)
            } else if looked {
                Text(entry.title).font(style.font).foregroundStyle(.white).lineLimit(style.lines).minimumScaleFactor(style == .card ? 0.8 : 1).multilineTextAlignment(.leading)
            } else {
                Color.clear.frame(width: style.waiting.width, height: style.waiting.height)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(entry.title)
        .accessibilityAddTraits(.isHeader)
        .task(id: entry.info.logo) {
            let found = await model.pictures.logo(Self.key(entry), from: entry.info.logo)
            withAnimation(.easeOut(duration: 0.25)) {
                art = found
                looked = true
            }
        }
    }

    /// Long and tall artwork take the same room on the page, within reason.
    private static func size(_ art: CGSize) -> CGSize {
        guard art.height > 0, art.width > 0 else { return .zero }
        let shape = art.width / art.height
        let width = min((27_000 * shape).squareRoot(), 400, 140 * shape)
        return CGSize(width: width, height: width / shape)
    }
}

/// "★ 8.2 · 2024 · 2 h 46 min · Science Fiction, Adventure" and the age rating in its box.
struct TitleFacts: View {
    let entry: LibraryEntry
    /// A show's page says how many seasons and episodes there are.
    var count: String?
    /// Home's banner says it whole: "4K · Dolby Vision".
    var quality: String?
    /// For an opened poster.
    var small = false
    /// Where it is, on its page, when it isn't on this Mac.
    var source: FilmSource?

    var body: some View {
        ViewThatFits(in: .horizontal) {
            line(genres: 2)
            line(genres: 1)
            line(genres: 0)
            line(genres: 0, withSource: false, withQuality: false)
        }
        .font(small ? .callout.weight(.medium) : .title3)
        .foregroundStyle(.white.opacity(0.85))
    }

    private func line(genres: Int, withSource: Bool = true, withQuality: Bool = true) -> some View {
        var parts: [String] = []
        if let year = entry.year { parts.append(String(year)) }
        if let count { parts.append(count) } else if entry.episode == nil, let duration = entry.duration, duration > 0 { parts.append(length(duration)) }
        if genres > 0, !entry.genres.isEmpty { parts.append(entry.genres.prefix(genres).joined(separator: ", ")) }
        return HStack(spacing: small ? 9 : 12) {
            if let score = entry.info.scores.first { ScoreText(score: score, small: small) }
            if !parts.isEmpty { Text(parts.joined(separator: " · ")) }
            if let certification = AgeRating.plain(entry.certification) { Boxed(text: certification, small: small).accessibilityLabel("Rated \(certification)") }
            if withQuality, let quality { Text(quality) }
            if withSource, let source { SourceText(source: source) }
        }
        .lineLimit(1)
        .fixedSize()
    }
}

/// A star and the score, with whose it is in the tooltip and for VoiceOver.
private struct ScoreText: View {
    let score: Score
    var small = false

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: "star.fill").font(.system(size: small ? 11 : 13)).foregroundStyle(Color.lamp)
            Text(score.text).fontWeight(.semibold).foregroundStyle(.white)
        }
        .help("\(score.text) on \(score.site.name)")
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(score.spoken)
    }
}

/// An age rating, in a thin box.
private struct Boxed: View {
    let text: String
    var small = false

    var body: some View {
        Text(text).font(small ? .caption.weight(.semibold) : .callout.weight(.semibold))
            .padding(.horizontal, small ? 5 : 7).padding(.vertical, 2)
            .overlay(RoundedRectangle(cornerRadius: 5).stroke(.white.opacity(0.5)))
    }
}

// MARK: - A film

struct FilmView: View {
    @Bindable var model: LibraryModel
    let entry: LibraryEntry

    var body: some View {
        let its = model.series(with: entry), series = model.series(of: entry), extras = model.extras(of: entry), page = LibraryModel.Page.film(entry.titleID)
        TitlePage(hasStory: entry.plot != nil || entry.info.scores.count > 1) {
            HeroHeader(model: model, entry: entry, key: entry.artKey, source: entry.backdrop, poster: entry.poster) {
                TitleArt(model: model, entry: entry)
                TitleFacts(entry: entry, source: entry.source)
                TagRow(of: entry)
                PlayButtons(model: model, entry: entry, withTick: true)
            }
        } question: {
            CloudQuestion(model: model, entry: entry)
        } story: {
            Story(entry: entry, plot: entry.plot)
        } details: {
            Makers(title: entry.info.directors.count > 1 ? "Directors" : "Director", people: entry.info.directors)
            GenreLinks(model: model, entry: entry)
            if let its { SeriesLink(model: model, series: its, film: entry) }
            if let quality = entry.qualityText { Fact("Quality", quality) }
            if let sound = entry.facts?.soundText { Fact("Sound", sound) }
            if let subtitles = entry.facts?.subtitleText { Fact("Subtitles", subtitles) }
        } shelves: {
            if !extras.isEmpty { ExtrasShelf(model: model, extras: extras) }
            PeopleShelf(model: model, title: "Cast", people: entry.info.cast)
            if !series.isEmpty, let its { PosterShelf(model: model, title: "More from \(its.name)", entries: series, leadsTo: .series(its.id)) }
        } foot: {
            Text("\(entry.place) · \(entry.path)\(entry.size > 0 ? " · \(sizeText(entry.size))" : "")")
                .font(.callout).foregroundStyle(.secondary).textSelection(.enabled)
            if !entry.connected { NotConnected(entry: entry) }
            FootButtons(model: model, entry: entry).padding(.top, 6)
        }
        .versionMenu(model, entry, on: page)
        .toned(model, by: entry)
        .keyboardPage(model, page) {
            if model.menus.opened(on: page) == .version { return model.versionStops() }
            return [model.buttonStops(entry, withTick: true), CloudQuestion.stops(model, entry), model.personStops(Array(entry.info.directors.prefix(3)), "maker"), model.genreStops(on: entry), model.seriesStops(on: entry),
                    model.extraStops(extras), model.personStops(entry.info.cast, "cast"), model.posterStops(series), FootButtons.stops(model, entry)]
        }
        .onAppear { model.lookAtFacts(entry) }
    }
}

// MARK: - A show

struct ShowView: View {
    @Bindable var model: LibraryModel
    let show: LibraryShow
    @State private var season: Int?

    var body: some View {
        let next = model.nextUp(in: show)
        let current = season ?? next?.episode?.season ?? show.seasons.first ?? 1
        let first = show.episodes[0]
        let episodes = show.episodes.filter { $0.episode?.season == current }, extras = model.extras(of: first), page = LibraryModel.Page.show(show.name)
        TitlePage(hasStory: first.showPlot != nil || first.info.scores.count > 1) {
            HeroHeader(model: model, entry: first, key: "show-\(show.name)", source: first.showBackdrop, poster: first.showPoster) {
                TitleArt(model: model, entry: first)
                TitleFacts(entry: first, count: episodeCount(show), source: show.source)
                TagRow(of: next ?? first)
                if let next { PlayButtons(model: model, entry: next) }
            }
        } question: {
            if model.previews.asksAboutCloud(model.previewed(first)) { CloudQuestion(model: model, entry: model.previewed(first)) } else { IntroQuestion(show: first) }
        } story: {
            Story(entry: first, plot: first.showPlot)
        } details: {
            Makers(title: "Created by", people: first.info.directors)
            GenreLinks(model: model, entry: first)
            if let quality = show.qualityText(next: next) { Fact("Quality", quality) }
            if let sound = (next ?? first).facts?.soundText { Fact("Sound", sound) }
            if let subtitles = (next ?? first).facts?.subtitleText { Fact("Subtitles", subtitles) }
        } shelves: {
            VStack(alignment: .leading, spacing: 14) {
                Text(show.seasons.count > 1 ? "Episodes" : current == 0 ? "Specials" : "Season \(current)").font(.shelfTitle)
                if show.seasons.count > 1 {
                    SeasonPicker(seasons: show.seasons, season: Binding(get: { current }, set: { season = $0 }))
                }
                VStack(spacing: 6) {
                    ForEach(episodes) { episode in EpisodeRow(model: model, entry: episode).id("episode-\(episode.id)") }
                }
                .padding(.horizontal, -8) // the rows' own room, so their pictures line up with the words above
                .animation(.easeOut(duration: 0.2), value: current)
            }
            .padding(.horizontal, ShelfSize.margin)
            if !extras.isEmpty { ExtrasShelf(model: model, extras: extras) }
            PeopleShelf(model: model, title: "Cast", people: first.info.cast)
        } foot: {
            Text(whereItIs).font(.callout).foregroundStyle(.secondary)
            FootButtons(model: model, entry: first).padding(.top, 6)
        }
        .versionMenu(model, next, on: page)
        .toned(model, by: first)
        .keyboardPage(model, page) {
            if model.menus.opened(on: page) == .version { return model.versionStops() }
            var rows = [next.map { model.buttonStops($0) } ?? [], model.previews.asksAboutCloud(model.previewed(first)) ? CloudQuestion.stops(model, model.previewed(first)) : IntroQuestion.stops(first), model.personStops(Array(first.info.directors.prefix(3)), "maker"), model.genreStops(on: first)]
            if show.seasons.count > 1 { rows.append(show.seasons.map { number in Stop(id: "season-\(number)") { season = number } }) }
            rows += episodes.map { episode in [Stop(id: "episode-\(episode.id)") { model.play(episode) }] }
            return rows + [model.extraStops(extras), model.personStops(first.info.cast, "cast"), FootButtons.stops(model, first)]
        }
        .onAppear { model.lookAtFacts(next ?? first) }
    }

    private var whereItIs: String {
        let places = Set(show.episodes.map { FilmSource(kind: $0.kind, name: $0.drive).words }).sorted()
        return places.enumerated().map { $0 == 0 ? $1 : $1.prefix(1).lowercased() + $1.dropFirst() }.joined(separator: " and ")
    }
}

/// The seasons side by side, scrolling when they don't fit.
private struct SeasonPicker: View {
    let seasons: [Int]
    @Binding var season: Int

    var body: some View {
        ScrollViewReader { row in
            picker.onAppear { row.scrollTo("season-\(season)", anchor: .center) } // (a long show's fourteenth isn't in sight)
        }
    }

    private var picker: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(seasons, id: \.self) { number in
                    let chosen = number == season
                    Button { season = number } label: {
                        Text(number == 0 ? "Specials" : "Season \(number)").font(.body.weight(chosen ? .semibold : .regular))
                            .foregroundStyle(chosen ? .white : .white.opacity(0.66))
                            .padding(.horizontal, 14).padding(.vertical, 7)
                            .background(Capsule().fill(.white.opacity(chosen ? 0.16 : 0)))
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .ring("season-\(number)", in: Capsule(), gap: 2)
                    .id("season-\(number)")
                    .accessibilityAddTraits(chosen ? .isSelected : [])
                }
            }
            .padding(.vertical, 4)
        }
        .contentMargins(.horizontal, ShelfSize.margin - 14, for: .scrollContent) // (the words line up, not their pill)
        .padding(.horizontal, -ShelfSize.margin)
        .animation(.easeOut(duration: 0.15), value: season)
    }
}

private struct EpisodeRow: View {
    let model: LibraryModel
    let entry: LibraryEntry
    @State private var hovering = false

    var body: some View {
        Button { model.play(entry) } label: {
            HStack(spacing: 18) {
                CardPicture(model: model, entry: entry)
                    .frame(width: 192, height: 108)
                    .overlay(alignment: .bottom) { ProgressLine(value: model.progress(entry)) }
                    .overlay(alignment: .topTrailing) { if model.isWatched(entry), model.progress(entry) == nil { WatchedTick() } }
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                VStack(alignment: .leading, spacing: 4) {
                    Text(entry.detail ?? entry.title).font(.cardTitle).lineLimit(1)
                    Text(facts(entry, short: true, progress: model.progress(entry)) ?? "").font(.callout).foregroundStyle(.secondary)
                    if let plot = entry.plot {
                        Text(plot).font(.body).foregroundStyle(.white.opacity(0.72)).lineLimit(2).padding(.top, 2)
                            .frame(maxWidth: 640, alignment: .leading)
                            .help(plot)
                    }
                    if !entry.connected { NotConnected(entry: entry) }
                }
                Spacer(minLength: 0)
            }
            .padding(8)
            .background(RoundedRectangle(cornerRadius: 14).fill(.white.opacity(hovering ? 0.07 : 0)))
            .ring("episode-\(entry.id)", in: RoundedRectangle(cornerRadius: 14), gap: 0)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .hovers($hovering)
        .animation(.easeOut(duration: 0.15), value: hovering)
        .contextMenu { EntryMenu(model: model, entry: entry) }
        .accessibilityLabel(spoken(entry, model))
        .accessibilityHint(entry.plot ?? "")
    }
}

// MARK: - A person

/// Someone from the credits: their films and shows in this library.
struct PersonView: View {
    @Bindable var model: LibraryModel
    let person: PersonInLibrary
    @State private var width: CGFloat = 900

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 30) {
                HStack(spacing: 24) {
                    PersonPicture(model: model, credit: person.credit).frame(width: 132, height: 132)
                    VStack(alignment: .leading, spacing: 6) {
                        Text(person.credit.name).font(.pageTitle).accessibilityAddTraits(.isHeader)
                        Text(count).font(.title3).foregroundStyle(.secondary)
                    }
                }
                .id(pageTop)
                LazyVGrid(columns: PosterGrid.columns, alignment: .leading, spacing: 26) {
                    ForEach(person.titles, id: \.entry.id) { title in
                        PosterCard(model: model, entry: title.entry, subtitle: title.role ?? title.entry.year.map(String.init))
                            .id("poster-\(title.entry.titleID)")
                    }
                }
            }
            .padding([.horizontal, .bottom], ShelfSize.margin)
            .padding(.top, 20)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollEdgeEffectStyle(.soft, for: .top)
        .arrives()
        .background(Color.night)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .keyboardPage(model, .person(person.credit.id)) { PosterGrid.rows(model.posterStops(person.titles.map(\.entry)), width: width, margin: ShelfSize.margin) }
    }

    private var count: String {
        let films = person.titles.filter { $0.entry.episode == nil }.count, shows = person.titles.count - films
        let parts = [films > 0 ? "\(films) film\(films == 1 ? "" : "s")" : nil, shows > 0 ? "\(shows) show\(shows == 1 ? "" : "s")" : nil]
        return parts.compactMap { $0 }.joined(separator: " and ") + " in your library"
    }
}

/// A row of people: each opens their page.
struct PeopleShelf: View {
    let model: LibraryModel
    let title: String?
    let people: [Credit]
    var margin = ShelfSize.margin

    var body: some View {
        if !people.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                if let title { Text(title).font(.shelfTitle).padding(.horizontal, margin) }
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(alignment: .top, spacing: 20) {
                        ForEach(people) { PersonCard(model: model, credit: $0).id("cast-\($0.id)") }
                    }
                    .scrollTargetLayout()
                    .padding(.vertical, 8)
                }
                .contentMargins(.horizontal, margin - 10, for: .scrollContent) // (a card is wider than its photo)
                .scrollTargetBehavior(.viewAligned)
            }
        }
    }
}

private struct PersonCard: View {
    let model: LibraryModel
    let credit: Credit
    @State private var hovering = false

    var body: some View {
        NavigationLink(value: LibraryModel.Page.person(credit.id)) {
            VStack(spacing: 4) {
                PersonPicture(model: model, credit: credit).frame(width: 96, height: 96)
                    .overlay { Circle().strokeBorder(.white.opacity(hovering ? 0.5 : 0), lineWidth: 1.5) }
                    .ring("cast-\(credit.id)", in: Circle())
                    .padding(.bottom, 6)
                Text(credit.name).font(.body.weight(.medium)).lineLimit(2).minimumScaleFactor(0.85)
                if let role = credit.role { Text(role).font(.callout).foregroundStyle(.secondary).lineLimit(2) }
            }
            .multilineTextAlignment(.center)
            .frame(width: 116)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .hovers($hovering)
        .animation(.easeOut(duration: 0.15), value: hovering)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([credit.name, credit.role.map { "as \($0)" }].compactMap { $0 }.joined(separator: " "))
        .accessibilityHint("Shows their films and shows in your library")
        .accessibilityAddTraits(.isLink)
    }
}

/// Their photo in a circle, or their initials.
private struct PersonPicture: View {
    let model: LibraryModel
    let credit: Credit
    @State private var photo: NSImage?

    var body: some View {
        Circle().fill(LinearGradient(colors: [Color(white: 0.2), Color(white: 0.12)], startPoint: .top, endPoint: .bottom))
            .overlay {
                if let photo {
                    // (Faces sit in the upper part of a portrait.)
                    Color.clear.overlay(alignment: .top) { Image(nsImage: photo).resizable().aspectRatio(contentMode: .fill) }.transition(.opacity)
                } else {
                    GeometryReader { box in
                        Text(credit.initials).font(.system(size: box.size.width * 0.32, weight: .medium)).foregroundStyle(.white.opacity(0.45))
                            .frame(width: box.size.width, height: box.size.height)
                    }
                }
            }
            .clipShape(Circle())
            .task(id: credit.picture) {
                let found = await model.pictures.art("person-" + credit.id, from: credit.picture, longestSide: 280)
                withAnimation(.easeOut(duration: 0.2)) { photo = found }
            }
    }
}

// MARK: - A page's parts

/// A title's page: the picture and the words over it, the story with the details beside it (or under it
/// in a narrow window), shelves, and where it is.
struct TitlePage<Hero: View, Question: View, Words: View, Details: View, Shelves: View, Foot: View>: View {
    /// Without one, the details move up to where it would be.
    let hasStory: Bool
    @ViewBuilder let hero: Hero
    @ViewBuilder let question: Question
    @ViewBuilder let story: Words
    @ViewBuilder let details: Details
    @ViewBuilder let shelves: Shelves
    @ViewBuilder let foot: Foot
    @State private var width: CGFloat = 950

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                hero.id(pageTop)
                VStack(alignment: .leading, spacing: 34) {
                    question
                    let beside = width > 820
                    let layout = beside ? AnyLayout(HStackLayout(alignment: .top, spacing: 56)) : AnyLayout(VStackLayout(alignment: .leading, spacing: 22))
                    layout {
                        if hasStory { VStack(alignment: .leading, spacing: 22) { story }.frame(maxWidth: 640, alignment: .leading) }
                        Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 16, verticalSpacing: 9) { details }
                            .frame(maxWidth: beside && hasStory ? 340 : 640, alignment: .leading)
                    }
                    .padding(.horizontal, ShelfSize.margin)
                    shelves
                    VStack(alignment: .leading, spacing: 4) { foot }.padding(.horizontal, ShelfSize.margin)
                }
                .padding(.top, 14)
                .padding(.bottom, 36)
                .arrives()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .ignoresSafeArea(.container, edges: .top)
        .scrollEdgeEffectStyle(.soft, for: .top)
        // (A page opened from a card has no background of its own: `toned` gives it one.)
    }
}

/// A question a page asks once, in a card under its picture: Settings has the answer after that.
private struct QuestionCard: View {
    /// Names its two buttons for the keyboard: "previews-yes", "previews-no".
    let name: String
    let symbol: String, title: String, text: String, yes: String
    let answer: (Bool) -> Void

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 18) { icon; words.frame(minWidth: 330, maxWidth: 520, alignment: .leading); buttons }
            HStack(alignment: .top, spacing: 18) { icon; VStack(alignment: .leading, spacing: 14) { words; buttons } }
        }
        .padding(.leading, 20).padding(.trailing, 16).padding(.vertical, 15)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(.white.opacity(0.07)))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(.white.opacity(0.1)))
        .padding(.horizontal, ShelfSize.margin)
        .transition(.opacity)
    }

    private var icon: some View { Image(systemName: symbol).font(.system(size: 22)).foregroundStyle(Color.lamp).accessibilityHidden(true) }

    private var words: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).font(.headline)
            Text(text).font(.callout).foregroundStyle(.white.opacity(0.72)).fixedSize(horizontal: false, vertical: true)
        }
    }

    private var buttons: some View {
        HStack(spacing: 10) {
            Button(yes) { withAnimation(.easeOut(duration: 0.25)) { answer(true) } }.buttonStyle(PillButtonStyle(prominent: true, small: true)).ring(name + "-yes", in: Capsule())
            Button("No Thanks") { withAnimation(.easeOut(duration: 0.25)) { answer(false) } }.buttonStyle(PillButtonStyle(small: true)).ring(name + "-no", in: Capsule())
        }
        .fixedSize()
    }

    static func stops(_ name: String, answer: @escaping @MainActor (Bool) -> Void) -> [Stop] {
        [Stop(id: name + "-yes") { answer(true) }, Stop(id: name + "-no") { answer(false) }]
    }
}

/// Previews for films in the cloud need small pieces of them (D113): asked once, on the first such film's page, before
/// anything is fetched.
struct CloudQuestion: View {
    let model: LibraryModel
    /// The film or episode whose preview it would be.
    let entry: LibraryEntry

    var body: some View {
        if model.previews.asksAboutCloud(entry) {
            QuestionCard(name: "previews", symbol: "play.rectangle.on.rectangle", title: "Show previews of films in the cloud?",
                         text: "Tunnel would fetch small pieces of a film from \(entry.drive) when you stop at it, usually less than 100 MB. You can change this in Settings.",
                         yes: "Show Previews") { model.previews.answerAboutCloud($0, for: entry) }
        }
    }

    static func stops(_ model: LibraryModel, _ entry: LibraryEntry) -> [Stop] {
        model.previews.asksAboutCloud(entry) ? QuestionCard.stops("previews") { model.previews.answerAboutCloud($0, for: entry) } : []
    }
}

/// IntroDB's list for the intros Tunnel can't find (D122): asked once, on the page of a show whose episode played
/// without one, before anything is fetched. One question at a time: the cloud's comes first.
struct IntroQuestion: View {
    let show: LibraryEntry

    var body: some View {
        if IntroList.shared.asks(about: show.imdb) {
            QuestionCard(name: "intros", symbol: "forward.end", title: "Look for missing intros in a free list?",
                         text: "Tunnel couldn’t find the intro in an episode you played. IntroDB’s list, made by viewers, may have it. Tunnel fetches all of it, about 2 MB a week, so nobody learns what you watch. You can change this in Settings.",
                         yes: "Use the List") { IntroList.shared.use($0) }
        }
    }

    static func stops(_ show: LibraryEntry) -> [Stop] {
        IntroList.shared.asks(about: show.imdb) ? QuestionCard.stops("intros") { IntroList.shared.use($0) } : []
    }
}

/// The story, and other sites' scores under it when the viewer has them (Settings).
private struct Story: View {
    let entry: LibraryEntry
    let plot: String?

    var body: some View {
        if let plot {
            Text(plot).font(.title3).foregroundStyle(.white.opacity(0.88)).lineSpacing(4).textSelection(.enabled)
        }
        if entry.info.scores.count > 1 {
            HStack(alignment: .top, spacing: 30) {
                ForEach(entry.info.scores.filter { $0.site != .popcorn }) { score in
                    VStack(alignment: .leading, spacing: 1) {
                        Text(score.text).font(.title2.weight(.semibold))
                        Text(score.site.name).font(.callout).foregroundStyle(.secondary)
                    }
                    .fixedSize()
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(score.spoken)
                }
            }
        }
    }
}

/// "Picture  4K · Dolby Vision", in the details' two columns.
private struct Fact: View {
    let name: String, value: String

    init(_ name: String, _ value: String) { (self.name, self.value) = (name, value) }

    var body: some View {
        GridRow {
            // (Its own width and no more: the grid would share the room out evenly between the two.)
            Text(name).foregroundStyle(.secondary).fixedSize().gridColumnAlignment(.leading)
            Text(value).foregroundStyle(.white.opacity(0.88)).fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .font(.body)
        .accessibilityElement(children: .combine)
    }
}

/// The directors or creators, each a way to their other films.
struct Makers: View {
    let title: String
    let people: [Credit]

    var body: some View {
        if !people.isEmpty {
            GridRow {
                Text(title).foregroundStyle(.secondary).fixedSize()
                VStack(alignment: .leading, spacing: 3) {
                    ForEach(people.prefix(3)) { person in
                        NavigationLink(value: LibraryModel.Page.person(person.id)) { Text(person.name).underlined() }
                            .buttonStyle(.plain)
                            .ring("maker-\(person.id)", in: RoundedRectangle(cornerRadius: 6), gap: 5)
                            .id("maker-\(person.id)")
                            .accessibilityHint("Shows their films and shows in your library")
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            .font(.body)
        }
    }
}

/// Its genres, each a way to everything of that kind.
struct GenreLinks: View {
    let model: LibraryModel
    let entry: LibraryEntry

    var body: some View {
        let names = model.genresOnPage(entry)
        if !names.isEmpty {
            GridRow {
                Text(names.count == 1 ? "Genre" : "Genres").foregroundStyle(.secondary).fixedSize()
                Flow(spacing: 0) {
                    ForEach(names, id: \.self) { name in
                        HStack(spacing: 0) {
                            Button { model.open(.genre(name)) } label: { Text(name).underlined() }
                                .buttonStyle(.plain)
                                .ring("in-\(name)", in: RoundedRectangle(cornerRadius: 6), gap: 4)
                                .id("in-\(name)")
                                .accessibilityHint("Shows everything of this genre in your library")
                            if name != names.last { Text(", ").foregroundStyle(.white.opacity(0.88)).accessibilityHidden(true) }
                        }
                    }
                }
            }
            .font(.body)
        }
    }
}

private struct UnderlineOnHover: ViewModifier {
    @State private var hovering = false
    func body(content: Content) -> some View {
        content.foregroundStyle(hovering ? Color.lamp : .white.opacity(0.88)).onHover { hovering = $0 }.pointerStyle(.link)
    }
}

extension View {
    func underlined() -> some View { modifier(UnderlineOnHover()) }
}
