// Films of one series (decision D126): which belong together, in what order, which one comes next, and which films of it
// aren't here. From the series a film's own files name, or TMDB. The page is SeriesView.swift.
import Foundation

struct LibrarySeries: Identifiable, Equatable {
    /// What its page goes by. TMDB's number once it's known: two series can share a name.
    let id: String
    let name: String
    /// The films here, in the order they came out: each title once, by the file that stands for it.
    let films: [LibraryEntry]
    /// What TMDB says of it as a whole.
    let story: String?
    /// The films of it that are out but not here. Only known with details from the internet.
    let missing: [TMDB.Series.Film]
    /// How many there are, here or not; nil when only the viewer's own files name it.
    let count: Int?
    fileprivate let days: [Int64: String]
    /// The names its page may have been opened by, before TMDB was asked.
    fileprivate let names: Set<String>

    static func == (a: Self, b: Self) -> Bool {
        a.id == b.id && a.name == b.name && a.films == b.films && a.story == b.story && a.missing == b.missing && a.count == b.count
    }

    /// Whether a film of it that isn't here comes between these two: then the second isn't what comes next.
    func hasGap(between one: LibraryEntry, and other: LibraryEntry) -> Bool {
        guard let from = days[one.id], let to = days[other.id] else { return false }
        return missing.contains { film in film.released.map { $0 > from && $0 < to } ?? false }
    }

    /// Which film of the series this is, counting those that aren't here: 2 of 4.
    func place(of film: LibraryEntry) -> Int? {
        guard count != nil, let day = days[film.titleID] ?? days[film.id] else { return nil }
        let before = Set(films.prefix { Self.key($0) != Self.key(film) }.map(Self.key))
        return before.count + 1 + missing.count { ($0.released ?? "9") < day }
    }
    /// A film in two parts, in two files, is one film of its series.
    private static func key(_ film: LibraryEntry) -> String { film.tmdbID.map { "tmdb-\($0)" } ?? film.lookup.key }

    var filmCount: Int { Set(films.map(Self.key)).count }
    func watchedCount(_ isWatched: (LibraryEntry) -> Bool) -> Int { filmCount - Set(films.filter { !isWatched($0) }.map(Self.key)).count }

    /// "Not in your library: Alien³ (1992) and Prometheus (2012)", a long list only begun.
    var missingLine: String? {
        guard !missing.isEmpty else { return nil }
        let most = 6, shown = missing.count > most + 1 ? most : missing.count
        var names = missing.prefix(shown).map { film in film.title + (film.year.map { " (\($0))" } ?? "") }
        if shown < missing.count { names.append("\(missing.count - shown) more") }
        return "Not in your library: " + (names.count == 1 ? names[0] : names.dropLast().joined(separator: ", ") + " and " + names.last!)
    }

    // MARK: Sorting films into series

    /// Every series that has a page: with two films here, or one and others that are out. `films` are all of the library's;
    /// `online`: posters and details from the internet are switched on.
    static func all(in films: [LibraryEntry], online: Bool, today: String = Self.today) -> [LibrarySeries] {
        /// A name some films have from TMDB, with its number there: the others of that name belong to it.
        var numbers: [String: String] = [:]
        func name(_ film: LibraryEntry) -> String? { film.info.series.map(TMDB.normalized).flatMap { $0.isEmpty ? nil : $0 } }
        for film in films { if let whole = film.info.wholeSeries, let name = name(film), numbers[name] == nil { numbers[name] = "tmdb-\(whole.id)" } }
        let groups = Dictionary(grouping: films.filter { name($0) != nil }) { film in film.info.wholeSeries.map { "tmdb-\($0.id)" } ?? numbers[name(film)!] ?? name(film)! }
        let ids = Set(films.compactMap(\.tmdbID))
        lazy var titles = Set(films.map { "\(TMDB.normalized($0.title))|\($0.year ?? 0)" })
        func isHere(_ film: TMDB.Series.Film) -> Bool {
            let title = TMDB.normalized(film.title)
            // (One whose details weren't found goes by its name; a festival year before counts as the same.)
            return ids.contains(film.id) || film.year.map { year in (year - 1...year + 1).contains { titles.contains("\(title)|\($0)") } } ?? false || titles.contains("\(title)|0")
        }
        return groups.compactMap { id, group in
            let whole = online ? group.lazy.compactMap(\.info.wholeSeries).first : nil
            let released = Dictionary((whole?.films ?? []).compactMap { film in film.released.map { (film.id, $0) } }, uniquingKeysWith: { first, _ in first })
            var days: [Int64: String] = [:]
            for film in group { days[film.id] = film.tmdbID.flatMap { released[$0] } ?? film.year.map { "\($0)" } ?? "9999" }
            let films = group.sorted { a, b in
                (days[a.id]!, a.title) == (days[b.id]!, b.title) ? a.id < b.id : days[a.id]! == days[b.id]! ? a.title.localizedStandardCompare(b.title) == .orderedAscending : days[a.id]! < days[b.id]!
            }
            for film in films { days[film.titleID] = days[film.id] }
            let missing = (whole?.films ?? []).filter { film in film.released.map { $0 <= today } ?? false && !isHere(film) }.sorted { ($0.released!, $0.title) < ($1.released!, $1.title) }
            let here = Set(films.map(Self.key)).count
            guard here > 1 || !missing.isEmpty else { return nil }
            return LibrarySeries(id: id, name: whole.map { TitleInfo.seriesName($0.name) } ?? films[0].info.series!, films: films, story: whole?.story, missing: missing,
                                 count: whole == nil ? nil : here + missing.count, days: days, names: Set(group.compactMap(name)))
        }.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    static var today: String {
        let now = Calendar(identifier: .gregorian).dateComponents([.year, .month, .day], from: Date())
        return String(format: "%04d-%02d-%02d", now.year!, now.month!, now.day!)
    }

    // MARK: What comes next

    /// The film Play starts on its page: the one under way, else the first unwatched after the last one watched, else
    /// the first unwatched, else the first.
    struct Next { let film: LibraryEntry; let isUnderWay: Bool; let isAllWatched: Bool; let after: LibraryEntry? }
    func next(finished: [Int64: Double], lastSeen: [Int64: Double], isUnderWay: (LibraryEntry) -> Bool) -> Next {
        if let current = films.filter(isUnderWay).max(by: { lastSeen[$0.id] ?? 0 < lastSeen[$1.id] ?? 0 }) { return Next(film: current, isUnderWay: true, isAllWatched: false, after: nil) }
        let unwatched = films.indices.filter { finished[films[$0].id] == nil }
        let latest = films.indices.filter { finished[films[$0].id] != nil }.max { (finished[films[$0].id]!, $0) < (finished[films[$1].id]!, $1) }
        if let latest, let next = unwatched.first(where: { $0 > latest }) { return Next(film: films[next], isUnderWay: false, isAllWatched: false, after: films[latest]) }
        return Next(film: films[unwatched.first ?? 0], isUnderWay: false, isAllWatched: unwatched.isEmpty, after: nil)
    }

    /// How long Home goes on suggesting it: whoever hasn't watched it two months later didn't want to.
    static let suggestedFor = 60 * 86_400.0

    /// Whether Home suggests the next film: they've just watched the one before it, nothing between the two is missing,
    /// it can play now, and it wasn't set aside since.
    func suggests(_ next: Next, finished: [Int64: Double], setAside: Double, now: Double = Date().timeIntervalSince1970) -> Double? {
        guard let after = next.after, let when = finished[after.id], when > setAside, now - when < Self.suggestedFor, next.film.canPlay, !hasGap(between: after, and: next.film) else { return nil }
        return when
    }
}

extension TMDB.Series.Film {
    var year: Int? { released.flatMap { Int($0.prefix(4)) } }
}

extension LibraryModel {
    /// The series a film belongs to, when it has a page.
    func series(with film: LibraryEntry) -> LibrarySeries? { film.episode == nil ? seriesOfFilm[film.titleID].flatMap { seriesByID[$0] } : nil }
    func series(_ id: String) -> LibrarySeries? { seriesByID[id] ?? seriesByID.values.first { $0.isCalled(id) } }

    /// Its film to play.
    func nextUp(in series: LibrarySeries) -> LibrarySeries.Next {
        _ = watchedIDs // (what a page is drawn again for)
        return series.next(finished: finishedAt, lastSeen: lastSeen) { progress($0) != nil }
    }

    /// Those whose name was typed; one film of a series is found by itself.
    var seriesResults: [LibrarySeries] {
        let text = searchText.trimmingCharacters(in: .whitespaces)
        guard text.count > 1 else { return [] }
        return seriesByID.values.filter { $0.filmCount > 1 && $0.name.localizedStandardContains(text) }.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }
}

extension LibrarySeries {
    func isCalled(_ name: String) -> Bool { names.contains(name) }
    /// What "Remove from Continue Watching" remembers it by.
    var memoryKey: String { "films of " + TMDB.normalized(name) }
}
