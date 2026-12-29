// The rows Home thinks of by itself (decision D112): Because You Watched…, two genres, someone who's in several titles,
// and Watch It Again. All worked out on this Mac from what's in the library and what the viewer finished. A row that has
// too little to offer isn't there, and none begins with what the row above it already shows.
import Foundation

@MainActor
enum Suggestions {
    /// A title and what the viewer did with it.
    struct Title {
        let listed: ListedTitle
        let genres: [String]
        let makers: Set<String>, cast: Set<String>
        /// When the viewer last finished it, or an episode of it.
        let finished: Double?
        /// Watched to its end, all of it.
        let isDone: Bool
        /// It has a place in Continue Watching.
        let isUnderWay: Bool

        var entry: LibraryEntry { listed.entry }
        /// Something to suggest: not watched, not begun, and not on a drive that's away.
        fileprivate var isNew: Bool { !isDone && !isUnderWay && canPlay }
        fileprivate var wasSeen: Bool { finished != nil || isUnderWay }
        fileprivate var canPlay: Bool { entry.connected && !entry.missing }

        init(_ listed: ListedTitle, finished: [Int64: Double] = [:], underWay: Set<Int64> = []) {
            self.listed = listed
            genres = listed.shelves
            makers = Set(listed.entry.info.directors.map(\.id))
            cast = Set(listed.entry.info.cast.prefix(Suggestions.billed).map(\.id))
            let times = listed.ids.compactMap { finished[$0] }
            self.finished = times.max()
            isUnderWay = listed.ids.contains(where: underWay.contains)
            isDone = times.count == listed.ids.count && !isUnderWay
        }
    }

    /// What a row needs to be there, and the most it holds.
    static let least = 3, most = 18
    /// How many a genre needs, and someone.
    private static let plenty = 6, several = 4
    /// Of a title's cast, those everybody would name.
    fileprivate static let billed = 5
    /// How many of a row's cards are seen without scrolling along it.
    private static let inSight = 5
    /// What was watched this week isn't watched again yet.
    private static let aWhile = 7 * 86_400.0

    /// `onShow`: the rows above, whose first cards needn't be there once more. `day` changes what comes round.
    static func rows(_ titles: [Title], onShow above: [[LibraryEntry]], day: Int, now: Double = Date().timeIntervalSince1970) -> [HomeRow] {
        var onShow = Set(above.flatMap { $0.prefix(inSight).map(\.id) }), rows: [HomeRow] = []
        /// What isn't on show yet comes first; true when that's enough for a row.
        func add(_ id: String, _ title: String, _ found: [Title], leadsTo: HomeRow.Lead? = nil, evenIfOnShow: Bool = false) -> Bool {
            let fresh = found.filter { !onShow.contains($0.entry.id) }
            guard found.count >= least, evenIfOnShow || fresh.count >= least else { return false }
            let entries = (fresh + found.filter { onShow.contains($0.entry.id) }).prefix(most).map(\.entry)
            rows.append(HomeRow(id: id, title: title, entries: entries, kind: .wide, leadsTo: leadsTo))
            onShow.formUnion(entries.prefix(inSight).map(\.id))
            return true
        }
        let new = titles.filter(\.isNew)
        var shares: [String: Double] = [:]
        for title in titles { for genre in title.genres { shares[genre, default: 0] += 1 / Double(titles.count) } }

        // The last thing watched that there's more like.
        for last in titles.filter({ $0.finished != nil }).sorted(by: { ($0.finished!, $1.entry.id) > ($1.finished!, $0.entry.id) }).prefix(5) {
            let alike = new.filter { $0.entry.id != last.entry.id }.map { (title: $0, how: likeness($0, last, shares)) }.filter { $0.how >= 1 }
                .sorted { ($0.how, $1.title.entry.title) > ($1.how, $0.title.entry.title) }.map(\.title)
            if add("because", "Because You Watched \(last.entry.title)", alike) { break }
        }

        // Two genres with plenty to see, the ones the viewer watches most among them; others tomorrow.
        var fits: [String: [Title]] = [:], seen: [String: Int] = [:]
        for title in titles { for genre in title.genres { if title.isNew { fits[genre, default: []].append(title) } else if title.wasSeen { seen[genre, default: 0] += 1 } } }
        let genres = fits.filter { $0.value.count >= plenty }.keys.sorted { (seen[$0] ?? 0, fits[$0]!.count, $1) > (seen[$1] ?? 0, fits[$1]!.count, $0) }
        var chosen = 0
        for genre in turned(Array(genres.prefix(6)), by: day * 2) where chosen < 2 {
            if add("genre\(chosen + 1)", genre, mixed(fits[genre]!, day), leadsTo: .page(.genre(genre))) { chosen += 1 }
        }

        // Someone who's in several of them, or made them.
        var known: [String: (credit: Credit, titles: [Title], made: Int)] = [:]
        for title in titles {
            var here = Set<String>()
            for (credit, made) in title.entry.info.directors.map({ ($0, 1) }) + title.entry.info.cast.prefix(billed).map({ ($0, 0) }) where here.insert(credit.id).inserted {
                known[credit.id, default: (credit, [], 0)].titles.append(title)
                known[credit.id]!.made += made
            }
        }
        let people = known.values.filter { $0.titles.count >= several && $0.titles.count(where: \.isNew) >= least }
            .sorted { a, b in (a.titles.count(where: \.wasSeen), a.titles.count, b.credit.id) > (b.titles.count(where: \.wasSeen), b.titles.count, a.credit.id) }
        for person in turned(Array(people.prefix(5)), by: day) {
            let made = person.made == person.titles.count
            if add("with", (made ? "Directed by " : "With ") + person.credit.name, mixed(person.titles.filter(\.isNew), day), leadsTo: .page(.person(person.credit.id))) { break }
        }

        _ = add("again", "Watch It Again", titles.filter { $0.isDone && $0.canPlay && now - ($0.finished ?? now) > aWhile }.sorted { chance($0, day) < chance($1, day) }, evenIfOnShow: true)
        return rows
    }

    /// How much one title is like another: of one series, by or with the same people, of the same genres. A genre that
    /// half the library has says little.
    static func likeness(_ a: Title, _ b: Title, _ shares: [String: Double]) -> Double {
        var how = 0.0
        if let series = a.entry.info.series, let other = b.entry.info.series, TMDB.normalized(series) == TMDB.normalized(other) { how += 5 }
        how += 2 * Double(a.makers.intersection(b.makers).count)
        how += min(Double(a.cast.intersection(b.cast).count), 3)
        for genre in Set(a.genres).intersection(b.genres) { how += 1.4 * (1 - (shares[genre] ?? 0)) }
        guard how > 0 else { return 0 }
        if let year = a.listed.year, let other = b.listed.year, abs(year - other) <= 8 { how += 0.2 }
        return how + (a.listed.score ?? 60) / 1000 // (between two that are as alike, the better one)
    }

    /// The better ones tend to come first, in an order of each day's own.
    private static func mixed(_ titles: [Title], _ day: Int) -> [Title] {
        titles.map { (title: $0, place: ($0.listed.score ?? 60) + 45 * chance($0, day)) }.sorted { ($0.place, $1.title.entry.id) > ($1.place, $0.title.entry.id) }.map(\.title)
    }

    /// 0 to 1, the same all day.
    private static func chance(_ title: Title, _ day: Int) -> Double {
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        for byte in "\(day)|\(title.entry.lookup.key)".utf8 { hash = (hash ^ UInt64(byte)) &* 0x100_0000_01b3 }
        hash ^= hash >> 33
        return Double((hash &* 0xff51_afd7_ed55_8ccd) >> 32) / Double(UInt32.max)
    }

    private static func turned<T>(_ all: [T], by places: Int) -> [T] {
        guard !all.isEmpty else { return all }
        let start = places % all.count
        return Array(all[start...] + all[..<start])
    }
}
