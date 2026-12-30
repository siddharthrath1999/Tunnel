// Sorting and filters for the Films and Shows pages (decision D111), My List and a genre's page (D112): what each title
// can be picked out by, which are left, in which order, and how many each choice would leave. Within one filter any of the chosen will do ("Drama" or
// "Thriller"); between filters all have to fit. Only what's known counts: a film nobody gave a year is in no year.
import Foundation
import Observation

enum TitleFilter: Hashable, CaseIterable {
    case kind, genre, picture, light, sound, help, year, length, place
}

/// The menus on the line at the top of those pages; and the versions of a film, on its own page (VersionMenu.swift).
enum ListMenu: String, CaseIterable {
    case kind, genre, quality, year, length, place, order, version

    var name: String {
        switch self {
        case .kind: "Films and Shows"
        case .genre: "Genre"
        case .quality: "Quality"
        case .year: "Year"
        case .length: "Length"
        case .place: "Where It Is"
        case .order: "Sort"
        case .version: "Version"
        }
    }
    var filters: [TitleFilter] {
        switch self {
        case .kind: [.kind]
        case .genre: [.genre]
        case .quality: [.picture, .light, .sound, .help]
        case .year: [.year]
        case .length: [.length]
        case .place: [.place]
        case .order, .version: []
        }
    }
}

enum TitleOrder: String, CaseIterable {
    case title, added, year, score, length, watched

    var name: String {
        switch self {
        case .title: "Title"
        case .added: "Recently Added"
        case .year: "Year"
        case .score: "Score"
        case .length: "Length"
        case .watched: "Last Watched"
        }
    }
    /// Which way it goes; choosing it once more turns it round.
    func way(turned: Bool) -> String {
        switch self {
        case .title: turned ? "Z to A" : "A to Z"
        case .added, .year: turned ? "Oldest first" : "Newest first"
        case .score: turned ? "Lowest first" : "Highest first"
        case .length: turned ? "Longest first" : "Shortest first"
        case .watched: turned ? "Longest ago first" : "Latest first"
        }
    }
    /// The largest number comes first, unless it's turned round.
    fileprivate var falls: Bool { ![.title, .length].contains(self) }
}

/// A film, or a show as one title.
struct ListedTitle {
    /// Its card: the film, or a show's first episode.
    let entry: LibraryEntry
    /// The film, or all of a show's episodes.
    let ids: [Int64]
    let values: [TitleFilter: Set<String>]
    /// The genres it's found under on the Genres page (Genres.swift).
    let shelves: [String]
    /// When it came into the library, or onto My List.
    var added: Double
    let year: Int?, score: Double?, length: Double?

    @MainActor init(film: LibraryEntry) { self.init(film, [film]) }
    /// With all the film's files, where it has several.
    @MainActor init(film: LibraryEntry, files: [LibraryEntry]) { self.init(film, files) }
    @MainActor init(show: LibraryShow) { self.init(show.episodes[0], show.episodes) }

    @MainActor private init(_ card: LibraryEntry, _ files: [LibraryEntry]) {
        (entry, ids, shelves) = (card, files.map(\.id), Self.shelves(of: card))
        added = files.map(\.added).max() ?? 0 // (a new episode brings its show back to the top)
        year = card.year
        score = card.info.scores.first?.hundredths
        length = card.episode == nil ? card.duration.flatMap { $0 > 0 ? $0 : nil } ?? card.runtime : nil
        var values: [TitleFilter: Set<String>] = [.kind: [Self.kinds[card.episode == nil ? 0 : 1]], .genre: Set(card.genres.flatMap(Self.genres)), .place: Set(files.map { $0.source?.name ?? "This Mac" })]
        let qualities = files.compactMap { Self.quality(of: $0) }
        values[.picture] = Set(qualities.compactMap(\.resolution).map { Self.pictures.contains($0) ? $0 : Self.lowest })
        values[.light] = Set(qualities.compactMap(\.hdr).flatMap { $0 == "Dolby Vision" ? [$0, "HDR"] : ["HDR"] }) // (Dolby Vision is HDR too)
        values[.sound] = Set(files.compactMap(\.facts).flatMap(\.films).flatMap { sound in
            (["Dolby Atmos", "DTS:X"].contains(sound.name) ? [sound.name!] : []) + (sound.channels >= 6 || sound.name == "Dolby Atmos" ? ["Surround sound"] : [])
        })
        values[.help] = Set(files.compactMap(\.facts).flatMap { [$0.isDescribed ? FileFacts.described : nil, $0.isForDeaf ? FileFacts.forDeaf : nil].compactMap { $0 } })
        if let length { values[.length] = [Self.lengths[length < 90 * 60 ? 0 : length <= 120 * 60 ? 1 : 2]] }
        self.values = values
    }

    static let kinds = ["Films", "Shows"]
    static let pictures = ["8K", "4K", "1440p", "1080p", "720p"], lowest = "Below 720p"
    static let lengths = ["Under 90 min", "90 min to 2 h", "Over 2 h"]
    /// As their menus have them; the others go by how many titles they have.
    static let known: [TitleFilter: [String]] = [.kind: kinds, .picture: pictures + [lowest], .light: ["Dolby Vision", "HDR"], .sound: ["Dolby Atmos", "DTS:X", "Surround sound"], .help: [FileFacts.described, FileFacts.forDeaf], .length: lengths]

    /// NFO files put several in one ("Action / Drama"), and write one in several ways.
    static func genres(_ written: String) -> [String] {
        written.components(separatedBy: CharacterSet(charactersIn: "/,|")).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }.map { name in
            let plain = name.lowercased().filter(\.isLetter)
            return ["scifi": "Science Fiction", "sciencefiction": "Science Fiction", "romcom": "Romance"][plain] ?? (name == name.lowercased() ? name.capitalized : name)
        }
    }

    /// (What a name says is worked out once: a library in the cloud has only names, and thousands of them.)
    @MainActor private static var named: [String: FilmQuality?] = [:]
    @MainActor static func quality(of entry: LibraryEntry) -> FilmQuality? {
        if let facts = entry.facts { return facts.quality }
        if let known = named[entry.path] { return known }
        let said = FilmQuality(path: entry.path)
        named[entry.path] = .some(said)
        return said
    }
}

/// One page of titles: all of them, what the viewer chose, and what that leaves.
@MainActor @Observable
final class TitleList {
    enum Kind: String { case films, shows, mine, genre }

    /// One line in a filter's menu.
    struct Choice: Identifiable, Equatable {
        let filter: TitleFilter
        let name: String
        /// How many titles there would be with it, going by the other filters.
        let count: Int
        let isChosen: Bool
        var id: String { "\(filter)-\(name)" }
    }

    let kind: Kind
    /// The page's name.
    let title: String
    private(set) var all: [ListedTitle] = []
    /// What the page shows.
    private(set) var shown: [LibraryEntry] = []
    /// Counted up when the viewer chooses something: the page begins again from its top.
    private(set) var turn = 0

    private(set) var chosen: [TitleFilter: Set<String>] = [:]
    private(set) var notWatched = false
    private(set) var order: TitleOrder
    private(set) var turned = false

    /// Each filter's names, as its menu has them. Empty for one that wouldn't leave anything out.
    @ObservationIgnored private var names: [TitleFilter: [String]] = [:]
    private var watched: Set<Int64> = []
    private var underWay: Set<Int64> = []
    @ObservationIgnored private var lastWatched: [Int64: Double] = [:]

    init(_ kind: Kind, _ title: String) {
        (self.kind, self.title, order) = (kind, title, Self.usual(kind))
        // (The order is remembered. The filters aren't: a library that opens with half its films gone would frighten.)
        let kept = (ViewerMemory.defaults.string(forKey: "order-\(kind.rawValue)") ?? "").split(separator: " ")
        if let first = kept.first, let order = TitleOrder(rawValue: String(first)), orders.contains(order) { (self.order, turned) = (order, kept.count > 1) }
    }

    /// What was put on My List last is what the viewer has in mind.
    private static func usual(_ kind: Kind) -> TitleOrder { kind == .mine ? .added : .title }

    /// "12 films", "1 show"; "7 titles" where there are both.
    func counted(_ count: Int) -> String {
        let one = switch kind { case .films: "film"; case .shows: "show"; default: "title" }
        return "\(count) \(one)\(count == 1 ? "" : "s")"
    }

    /// (A show has no length of its own.)
    var orders: [TitleOrder] { TitleOrder.allCases.filter { kind != .shows || $0 != .length } }

    // MARK: What the library says

    /// The library changed: its titles, by name.
    func take(_ titles: [ListedTitle]) {
        all = titles
        names = [:]
        for filter in TitleFilter.allCases {
            var counts: [String: Int] = [:]
            for title in titles { for value in title.values[filter] ?? [] { counts[value, default: 0] += 1 } }
            guard counts.contains(where: { $0.value < titles.count }) else { continue }
            if let known = ListedTitle.known[filter] {
                names[filter] = known.filter { counts[$0] != nil }
            } else {
                names[filter] = counts.keys.sorted { (counts[$0]!, $1) > (counts[$1]!, $0) }
            }
        }
        // Years by themselves while they're few, else by decades.
        var years: [Int: Int] = [:]
        for year in titles.compactMap(\.year) { years[year, default: 0] += 1 }
        byDecade = years.count > 12
        if years.contains(where: { $0.value < titles.count }) {
            var seen = Set<String>()
            names[.year] = years.keys.sorted(by: >).map(yearName).filter { seen.insert($0).inserted }
        }
        // (A choice whose last title has gone goes too.)
        let still = chosen.reduce(into: [TitleFilter: Set<String>]()) { kept, each in
            let left = each.value.intersection(names[each.key] ?? [])
            if !left.isEmpty { kept[each.key] = left }
        }
        if still != chosen { chosen = still }
    }

    @ObservationIgnored private var byDecade = false
    private func yearName(_ year: Int) -> String { byDecade ? "\(year / 10 * 10)s" : String(year) }

    /// Where the viewer stopped, or what they finished, changed (or the titles did).
    func arrange(watched: Set<Int64>, underWay: Set<Int64>, lastWatched: [Int64: Double]) {
        if watched != self.watched { self.watched = watched }
        if underWay != self.underWay { self.underWay = underWay }
        self.lastWatched = lastWatched
        arrange()
    }

    // MARK: What the viewer chooses

    func toggle(_ name: String, in filter: TitleFilter) {
        var picked = chosen[filter] ?? []
        if picked.remove(name) == nil { picked.insert(name) }
        chosen[filter] = picked.isEmpty ? nil : picked
        begin()
    }

    func toggleNotWatched() {
        notWatched.toggle()
        begin()
    }

    /// Everything a menu's filters hold is let go of, or without one every filter.
    func clear(_ menu: ListMenu? = nil) {
        if let menu { for filter in menu.filters { chosen[filter] = nil } } else { (chosen, notWatched) = ([:], false) }
        begin()
    }

    /// Another order; the one it has already turns round.
    func sort(by new: TitleOrder) {
        (order, turned) = (new, new == order ? !turned : false)
        ViewerMemory.defaults.set(order.rawValue + (turned ? " turned" : ""), forKey: "order-\(kind.rawValue)")
        begin()
    }

    /// A test begins as somebody new does.
    func startOverForTests() {
        guard ViewerMemory.defaults !== UserDefaults.standard else { return }
        ViewerMemory.defaults.removeObject(forKey: "order-\(kind.rawValue)")
        (order, turned) = (Self.usual(kind), false)
        clear()
    }

    private func begin() {
        turn += 1
        arrange()
    }

    // MARK: What that leaves

    var isFiltered: Bool { notWatched || !chosen.isEmpty }
    /// How many of the line's filters are in use.
    var filtersInUse: Int { menus.filter { !picked(in: $0).isEmpty }.count + (notWatched ? 1 : 0) }

    /// The menus worth having: a filter that every title fits, or none, isn't there.
    var menus: [ListMenu] { ListMenu.allCases.filter { menu in all.count > 1 && !(kind == .genre && menu == .genre) && menu.filters.contains { !(names[$0] ?? []).isEmpty } } }
    /// "Not Watched" too: only while some are and some aren't.
    var offersNotWatched: Bool {
        guard !notWatched else { return true }
        let seen = all.count { isWatched($0) }
        return seen > 0 && seen < all.count
    }

    /// What's chosen in a menu, in its order.
    func picked(in menu: ListMenu) -> [String] {
        menu.filters.flatMap { filter in (names[filter] ?? []).filter { chosen[filter]?.contains($0) == true } }
    }

    /// A menu's lines, filter by filter.
    func choices(in menu: ListMenu) -> [[Choice]] {
        menu.filters.compactMap { filter in
            guard let names = names[filter], !names.isEmpty else { return nil }
            var counts: [String: Int] = [:]
            for title in all where fits(title, but: filter) { for value in values(title, filter) { counts[value, default: 0] += 1 } }
            return names.map { Choice(filter: filter, name: $0, count: counts[$0] ?? 0, isChosen: chosen[filter]?.contains($0) == true) }
        }
    }

    private func values(_ title: ListedTitle, _ filter: TitleFilter) -> Set<String> {
        if filter == .year { return title.year.map { [yearName($0)] } ?? [] }
        return title.values[filter] ?? []
    }

    private func isWatched(_ title: ListedTitle) -> Bool {
        title.ids.allSatisfy(watched.contains) && (title.entry.episode != nil || !underWay.contains(title.entry.id))
    }

    private func fits(_ title: ListedTitle, but left: TitleFilter? = nil) -> Bool {
        if notWatched, isWatched(title) { return false }
        return chosen.allSatisfy { filter, picked in filter == left || !values(title, filter).isDisjoint(with: picked) }
    }

    private func number(_ title: ListedTitle) -> Double? {
        switch order {
        case .title: nil
        case .added: title.added
        case .year: title.year.map(Double.init)
        case .score: title.score
        case .length: title.length
        case .watched: title.ids.compactMap { lastWatched[$0] }.max()
        }
    }

    /// (`all` is in order of title: that settles what's equal, and those without a year or a score come last either way.)
    func arrange() {
        let left = all.filter { fits($0) }
        var new: [LibraryEntry]
        if order == .title {
            new = left.map(\.entry)
            if turned { new.reverse() }
        } else {
            let falls = order.falls != turned
            new = left.enumerated().map { (place: $0.offset, number: number($0.element), entry: $0.element.entry) }.sorted { a, b in
                guard let x = a.number, let y = b.number, x != y else { return (a.number == nil ? 1 : 0, a.place) < (b.number == nil ? 1 : 0, b.place) }
                return falls ? x > y : x < y
            }.map(\.entry)
        }
        if new != shown { shown = new }
    }
}
