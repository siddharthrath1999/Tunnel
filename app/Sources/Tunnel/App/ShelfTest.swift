// TUNNEL_SELFTEST=library-demo TUNNEL_PROBE=shelves TUNNEL_DEMO=testdata/demo, in a corner of the screen (TUNNEL_SLOT):
// My List, the Genres pages and the rows Home thinks of (D112): their rules with made-up titles, then the real pages by
// mouse and by keyboard. The keys go to the library's own handler: a window in a corner never has the keyboard.
import AppKit
import SwiftUI

@MainActor
enum ShelfTest {
    private static func credit(_ name: String) -> Credit { Credit(name: name, role: nil, picture: nil, id: name.lowercased()) }

    private static func film(_ id: Int64, _ title: String, _ genres: [String], year: Int = 2000, score: Double? = nil, by director: String? = nil, with cast: [String] = [], series: String? = nil) -> LibraryEntry {
        var entry = ListTest.film(id, title, year, genres, score: score)
        entry.info.directors = director.map { [credit($0)] } ?? []
        entry.info.cast = cast.map(credit)
        entry.info.series = series
        return entry
    }

    // MARK: The rules

    private static func listRules() {
        let check = SelfTest.check
        ViewerMemory.myList = []
        let anchor = film(1, "Anchor", ["Drama"]), beacon = film(2, "Beacon", ["Comedy"]), other = ListTest.film(3, "Anchor", 2000, ["Drama"], file: "4K")
        let episodes = (1...3).map { ListTest.film(Int64(100 + $0), "Tide", 2020, ["Drama"], episode: EpisodeNumber(show: "tide", season: 1, episode: $0)) }
        let tide = LibraryShow(name: "Tide", episodes: episodes)
        func found(_ films: [LibraryEntry], _ shows: [LibraryShow] = []) -> [Int64] { let finder = ListedFinder(films: films, shows: shows); return ViewerMemory.myList.compactMap { finder.find($0)?.id } }

        ViewerMemory.myList = [Listed(added: 1, keys: Listed.keys(film: anchor)), Listed(added: 2, keys: Listed.keys(show: tide))]
        ViewerMemory.cachedList = nil
        check(found([anchor, beacon], [tide]) == [1, 101], "a film and a show are kept, and read back")
        check(found([other, anchor, beacon], [tide]) == [1, 101], "of two files of one film, the one that was chosen")
        check(found([other, beacon]) == [3], "a better copy takes its place once that file has gone, and a show that isn't there waits")
        let renamed = LibraryShow(name: "The Tide", episodes: episodes)
        check(found([], [renamed]) == [101], "a show is known under its new name")
        ViewerMemory.myList = []
    }

    private static func genreRules() {
        let check = SelfTest.check
        var show = ListTest.film(50, "Wharf", 2010, ["Sci-Fi & Fantasy", "Drama"], episode: EpisodeNumber(show: "wharf", season: 1, episode: 1))
        show.showBackdrop = URL(filePath: "/made-up/wharf.jpg")
        var pictured = film(1, "Anchor", ["Drama", "Thriller"], score: 60), better = film(2, "Beacon", ["Drama / Thriller"], score: 90)
        (pictured.backdrop, better.backdrop) = (URL(filePath: "/made-up/a.jpg"), URL(filePath: "/made-up/b.jpg"))
        let plain = film(3, "Causeway", ["drama", "sci-fi"], score: 99)
        let shelves = GenreShelf.all(in: [pictured, better, plain].map(ListedTitle.init(film:)) + [ListedTitle(show: LibraryShow(name: "Wharf", episodes: [show]))])
        check(shelves.map { "\($0.name) \($0.count)" } == ["Drama 4", "Science Fiction 2", "Thriller 2", "Fantasy 1"], "genres however they're written, a show's with the films': \(shelves.map { "\($0.name) \($0.count)" })")
        let faces = Dictionary(uniqueKeysWithValues: shelves.map { ($0.name, $0.face.id) })
        check(faces["Fantasy"] == 50 && faces["Thriller"] == 2 && faces["Drama"] == 1, "each has a picture of its own while there are enough: \(faces)")
    }

    private static func rowRules() {
        let check = SelfTest.check, day = 86_400.0, now = 1_000 * 86_400.0
        // Sixty films in five genres, some of a series, by one director, with one actor.
        let genres = ["Drama", "Comedy", "Thriller", "Horror", "Family"]
        let films = (0..<60).map { n -> LibraryEntry in
            let id = Int64(n + 1), number = n < 9 ? "0\(n + 1)" : "\(n + 1)"
            return film(id, "Film \(number)", [genres[n % 5]], year: 1960 + n, score: Double(50 + n % 40), by: n % 10 == 3 ? "Ada Quill" : "Director \(n)",
                        with: n % 12 == 0 ? ["Otis Penhallow", "Actor \(n)"] : ["Actor \(n)"], series: [0, 21, 32, 43].contains(n) ? "Night Crossings" : nil)
        }
        func rows(finished: [Int64: Double] = [:], underWay: Set<Int64> = [], above: [[LibraryEntry]] = [], on: Int = 0, _ all: [LibraryEntry]? = nil) -> [HomeRow] {
            Suggestions.rows((all ?? films).map { Suggestions.Title(ListedTitle(film: $0), finished: finished, underWay: underWay) }, onShow: above, day: on, now: now)
        }
        func ids(_ row: HomeRow?) -> [Int64] { row?.entries.map(\.id) ?? [] }
        let plain = rows()
        check(plain.map(\.id) == ["genre1", "genre2", "with"], "nothing watched: two genres and someone (\(plain.map(\.title)))")
        check(plain.allSatisfy { $0.entries.count >= 3 && $0.entries.count <= Suggestions.most }, "each has enough: \(plain.map(\.entries.count))")

        let watched = rows(finished: [1: now - 2 * day, 7: now - 30 * day, 8: now - 40 * day, 9: now - 9 * day], underWay: [22])
        let because = watched.first { $0.id == "because" }
        check(because?.title == "Because You Watched Film 01", "the last film watched leads: \(because?.title ?? "nothing")")
        check(Set(ids(because).prefix(2)) == [33, 44] && !ids(because).contains(1) && !ids(because).contains(22), "its series first, without itself or what's under way: \(ids(because).prefix(6))")
        check(ids(watched.first { $0.id == "again" }).sorted() == [7, 8, 9], "Watch It Again has what was watched more than a week ago: \(ids(watched.first { $0.id == "again" }))")
        check(watched.filter { $0.id != "again" }.allSatisfy { Set(ids($0)).isDisjoint(with: [1, 7, 8, 9, 22]) }, "nothing else suggests what was watched")

        // Rows don't all begin with the same films.
        let above = Array(films.prefix(5)), under = rows(above: [above])
        check(under.allSatisfy { Set(ids($0).prefix(3)).isDisjoint(with: Set(above.map(\.id))) }, "no row begins with what's on show above it")
        var before = Set<Int64>()
        var repeats = 0
        for row in under { repeats += ids(row).prefix(3).count(where: before.contains); before.formUnion(ids(row).prefix(5)) }
        check(repeats == 0, "nor with what the row above it shows")

        // What's on a drive that's away isn't suggested.
        let away = films.map { film in
            guard film.id % 2 == 0 else { return film }
            var gone = LibraryEntry(id: film.id, url: film.url, path: film.path, title: film.title, episode: nil, duration: nil, added: 0, drive: "Made Up", driveID: 1, size: film.id, connected: false, missing: false, kind: .thisMac, isAway: false,
                                streams: nil, lookup: film.lookup)
            (gone.year, gone.genres, gone.info) = (film.year, film.genres, film.info)
            return gone
        }
        check(rows(away).allSatisfy { ids($0).allSatisfy { $0 % 2 == 1 } } && !rows(away).isEmpty, "nothing suggested is on a drive that's away")

        // The same all day, something else tomorrow.
        check(rows(on: 3) == rows(on: 3) && rows(on: 3).map(\.title) != rows(on: 4).map(\.title), "the same all day, and others tomorrow: \(rows(on: 3).map(\.title)), \(rows(on: 4).map(\.title))")
        let people = Set((0..<10).flatMap { rows(on: $0) }.filter { $0.id == "with" }.map(\.title))
        check(people == ["With Otis Penhallow", "Directed by Ada Quill"], "someone who only directed is named for that: \(people)")
        check(rows(Array(films.prefix(2))).isEmpty && rows([]).isEmpty, "a small library has none, and an empty one doesn't mind")

        // Thousands of titles don't hold Home up.
        let many = (0..<5000).map { ListedTitle(film: film(Int64($0), "Film \($0)", [genres[$0 % 5], genres[$0 / 5 % 5]], year: 1950 + $0 % 75, by: "Director \($0 % 900)", with: (0..<8).map { "Actor \($0)" })) }
        let finished = Dictionary(uniqueKeysWithValues: (0..<400).map { (Int64($0), now - Double($0) * day) })
        // (Its own work alone: other checks may be running beside this one.)
        func worked() -> Double { Double(clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID)) / 1e9 }
        var began = worked()
        let shown = Suggestions.rows(many.map { Suggestions.Title($0, finished: finished) }, onShow: [], day: 5, now: now)
        let took = worked() - began
        began = worked()
        _ = GenreShelf.all(in: many)
        let sorted = worked() - began
        check(!shown.isEmpty && took < 0.25 && sorted < 0.15, String(format: "5,000 films: %.0f ms for Home's rows, %.0f ms for the genres", took * 1000, sorted * 1000))
    }

    // MARK: The pages

    static func run(_ controller: LibraryWindowController) async {
        listRules()
        genreRules()
        rowRules()
        let model = controller.model, list = model.myTitles, check = SelfTest.check
        guard let window = controller.window else { return SelfTest.finish() }
        func pause(_ seconds: Double) async { try? await Task.sleep(for: .seconds(seconds)) }
        func things() -> [MouseTest.Thing] { MouseTest.things(in: window) }
        func thing(_ label: String, in room: CGRect = CGRect(x: 215, y: 0, width: 9999, height: 9999)) -> MouseTest.Thing? { things().first { $0.label == label && room.contains(CGPoint(x: $0.frame.midX, y: $0.frame.midY)) } }
        func click(_ label: String) async {
            guard let found = thing(label) else { return check(false, "“\(label)” isn't there to click; there is \(things().map(\.label).filter { !$0.isEmpty }.suffix(40))") }
            await MouseTest.click(NSPoint(x: found.frame.midX, y: found.frame.midY), in: window)
            await pause(0.8)
        }
        func press(_ code: UInt16) async {
            let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber, context: nil,
                                         characters: "", charactersIgnoringModifiers: "", isARepeat: false, keyCode: code)
            _ = event.map(controller.pressed)
            await pause(0.35)
        }
        func named(_ title: String) -> LibraryEntry? { model.films.first { $0.title == title } ?? model.show(named: title)?.episodes.first }
        let (left, right, down, up, enter, escape): (UInt16, UInt16, UInt16, UInt16, UInt16, UInt16) = (123, 124, 125, 126, 36, 53)
        _ = left
        var ring: String? { model.keys.ring(on: model.pages.last) }
        PosterTest.speak()
        model.section = .home
        await pause(1)

        // From Home: the bookmark in the banner, and the row it brings.
        let top = model.bannerFilms.first
        check(model.myList.isEmpty && thing("My List") == nil, "nothing's on My List, and Home doesn't mention it")
        await click("Add to My List")
        check(top.map { model.isInMyList($0) } == true && model.myList.count == 1 && thing("On My List") != nil, "the bookmark on Home's banner puts \(top?.title ?? "nothing") on it")
        check(thing("My List") != nil, "and My List has a row on Home")
        await click("My List")
        check(model.section == .mine && thing("1 title") != nil, "its name leads to the page, which says 1 title")

        // From a film's page and a show's, and by a keyboard. (Northbound is on it first, whatever the banner had.)
        for entry in model.myList { model.setInMyList(entry, false) }
        if let north = named("Northbound") { model.setInMyList(north, true) }
        guard let paper = named("Paper Moons"), let maps = named("The Cartographers") else { check(false, "not the demo library"); return SelfTest.finish() }
        model.section = .films
        await pause(0.6)
        model.open(.film(paper.id))
        await pause(1)
        await click("Add to My List")
        check(model.isInMyList(paper) && thing("On My List") != nil, "the bookmark on a film's page")
        model.section = .shows
        await pause(0.5)
        model.open(.show(maps.title))
        await pause(1)
        controller.takePage()
        await pause(0.2)
        while let on = ring, on != "button-list" { await press(right); if ring == on { break } }
        check(ring == "button-list", "the keyboard reaches it on a show's page (\(ring ?? "nothing"))")
        await press(enter)
        check(model.isInMyList(maps) && model.isInMyList(model.show(named: maps.title)!.episodes[1]), "Return puts the show on it, for every episode")
        check(model.listWords(maps) == "Remove “The Cartographers” from My List" && model.listWords(named("Midnight Ferry")!) == "Add to My List", "the menus say so too")

        // The page: the latest first, with films and shows apart in a menu.
        model.section = .mine
        await pause(0.8)
        check(list.shown.map(\.title) == ["The Cartographers", "Paper Moons", "Northbound"], "the latest comes first: \(list.shown.map(\.title))")
        check(list.menus.contains(.kind), "films and shows can be told apart: \(list.menus.map(\.name))")
        await click("Films and Shows, all")
        await click("Shows, 1")
        check(list.shown.map(\.title) == ["The Cartographers"] && thing("1 of 3") == nil, "Shows leaves the show, and VoiceOver stays in the menu")
        await press(escape)
        list.clear()
        await pause(0.4)
        await withCheckedContinuation { done in model.reload { done.resume() } }
        ViewerMemory.cachedList = nil
        model.updateMyList()
        check(model.myList.count == 3, "it's kept")

        // Off again on an opened card: the card goes with it.
        PosterTest.open("Paper Moons", controller)
        await pause(1.2)
        let opened = model.live.open != nil
        if let button = things().last(where: { $0.label == "On My List" }) { await MouseTest.click(NSPoint(x: button.frame.midX, y: button.frame.midY), in: window) }
        await pause(0.8)
        check(opened && !model.isInMyList(paper) && model.live.open == nil && list.shown.count == 2, "taken off on its opened card, which closes: \(list.shown.map(\.title)) left")
        LivePosters.pointer = { NSPoint(x: -9999, y: -9999) }
        for entry in model.myList { model.setInMyList(entry, false) }
        await pause(0.6)
        check(model.myList.isEmpty && thing("Nothing on your list yet") != nil, "an empty list says what it's for")

        // Genres.
        model.section = .genres
        await pause(1)
        let first = model.genres.first
        check(first?.name == "Drama" && thing("Drama, \(first?.count ?? 0) titles") != nil, "Genres begins with Drama, \(first?.count ?? 0) titles")
        await click("Drama, \(first?.count ?? 0) titles")
        let drama = model.list(ofGenre: "Drama")
        check(model.pages == [.genre("Drama")] && drama.shown.count == first?.count && thing("Drama") != nil, "a click opens its films and shows: \(drama.shown.map(\.title))")
        check(!drama.menus.contains(.genre) && drama.menus.contains(.year), "which can be narrowed down further: \(drama.menus.map(\.name))")
        await click("Year, all")
        let years = drama.choices(in: .year).joined().first
        await click("\(years?.name ?? ""), \(years?.count ?? 0)")
        check(model.menus.opened(on: .genre("Drama")) == .year && drama.shown.count == years?.count, "its menu opens there, and leaves \(drama.shown.count)")
        await press(escape)
        check(model.menus.open == nil && model.pages.count == 1, "Escape only closes the menu")
        if let film = drama.shown.first {
            await MouseTest.click(NSPoint(x: PosterTest.card(film.title, in: window)?.midX ?? 0, y: window.frame.height - (PosterTest.card(film.title, in: window)?.midY ?? 0)), in: window)
            await pause(1)
            check(model.pages == [.genre("Drama"), model.page(of: film)], "a poster opens its page")
            model.back()
            await pause(0.8)
            check(model.pages == [.genre("Drama")] && drama.shown.count == years?.count && model.list(ofGenre: "Drama") === drama, "and back, with what was picked still so")
        }
        model.back()
        await pause(0.8)

        // By keyboard.
        controller.takePage()
        await pause(0.2)
        check(ring == "genre-Drama", "the ring begins on the first genre (\(ring ?? "nothing"))")
        await press(right)
        check(ring == model.genres.dropFirst().first.map { "genre-\($0.name)" }, "right goes to the next (\(ring ?? "nothing"))")
        await press(enter)
        await pause(0.6)
        let second = model.genres[1].name
        check(model.pages == [.genre(second)] && ring?.hasPrefix("poster-") == true, "Return opens it, with the ring on a poster (\(ring ?? "nothing"))")
        await press(up)
        check(ring?.hasPrefix("line-") == true, "up goes to its line (\(ring ?? "nothing"))")
        await press(enter)
        check(model.menus.opened(on: .genre(second)) != nil && ring?.hasPrefix("menu-") == true, "Return opens a menu there (\(ring ?? "nothing"))")
        await press(escape)
        await press(escape)
        await pause(0.6)
        check(model.pages.isEmpty && ring == "genre-\(second)", "Escape twice goes back to it (\(ring ?? "nothing"))")

        // A genre's name on a film's page, over Films, whose own menus still work afterwards.
        model.section = .films
        await pause(0.8)
        model.open(.film(named("Northbound")!.id))
        await pause(1)
        if thing("Drama").map({ $0.frame.minY < 30 }) ?? true { // (its details are below the window's foot)
            controller.takePage()
            for _ in 0..<4 where ring != "in-Adventure" { await press(down) }
            await press(right)
            check(ring == "in-Drama", "the keyboard reaches the genres on a film's page (\(ring ?? "nothing"))")
            await press(enter)
        } else { await click("Drama") }
        await pause(0.8)
        check(model.pages.last == .genre("Drama") && !model.list(ofGenre: "Drama").isFiltered, "a genre on a film's page opens it, without the last visit's filters")
        model.back()
        await pause(0.6)
        model.back()
        await pause(0.8)
        controller.clicked()
        await click("Genre, all")
        check(model.menus.open == .genre && thing("Drama, 3") != nil && model.menus.panel.minX > 200, "back on Films its menu opens under its own button")
        model.menus.close()

        // With a card open further down, My List's row waits: it would push that card's place away from the pointer.
        model.section = .home
        await pause(1)
        let newest = model.recentlyAdded.first { $0.episode == nil && !model.bannerFilms.contains($0) } ?? model.recentlyAdded[0]
        PosterTest.open(newest.title, controller)
        await pause(1.2)
        let isOpen = model.live.open != nil
        model.setInMyList(newest, true)
        await pause(0.3)
        check(isOpen && model.live.open != nil && model.isInMyList(newest) && model.myListOnHome.isEmpty, "with a card open, Home's rows stay where they are")
        LivePosters.pointer = { NSPoint(x: -9999, y: -9999) }
        model.live.hold()
        await pause(0.6)
        check(model.myListOnHome == model.myList, "and My List's row comes once it has closed")
        model.setInMyList(newest, false)

        // Home's rows: only with enough for them. The demo library is small, the pretend one isn't.
        model.section = .home
        await pause(1)
        check(model.suggested.allSatisfy { $0.entries.count >= Suggestions.least }, "Home's own rows, in a library of \(model.films.count + model.shows.count): \(model.suggested.map(\.title))")
        if let row = model.suggested.first(where: { $0.leadsTo != nil }), thing(row.title) != nil {
            await click(row.title)
            check(model.pages.count == 1, "“\(row.title)” leads to its page (\(model.pages))")
        }
        SelfTest.finish()
    }
}
