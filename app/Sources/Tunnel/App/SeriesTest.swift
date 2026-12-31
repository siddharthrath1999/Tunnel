// Films of one series (D126): the rules with made-up films, called from the self-test's other rules; then
// TUNNEL_SELFTEST=library-demo TUNNEL_PROBE=series TUNNEL_DEMO=testdata/series, in a corner of the screen (TUNNEL_SLOT):
// the page by mouse and by keyboard, the ways to it, and what Home suggests, with a stand-in for TMDB. That library is
// made by scripts/make-series-clips.sh. For pictures, TUNNEL_DEMO_SERIES=1 puts the stand-in there.
import AppKit
import SwiftUI

@MainActor
enum SeriesTest {
    // MARK: The rules, with made-up films

    private static func film(_ id: Int64, _ title: String, _ year: Int?, _ series: String?, tmdb: Int? = nil, whole: TMDB.Series? = nil, here: Bool = true, file: String? = nil) -> LibraryEntry {
        let name = file ?? title
        var entry = LibraryEntry(id: id, url: URL(filePath: "/made-up/\(name).mkv"), path: "\(name).mkv", title: title, episode: nil, duration: 6000, added: Double(id), drive: "Drive", driveID: 1,
                                 size: 4_000_000_000 + id, connected: here, missing: false, kind: .thisMac, isAway: false, streams: nil, lookup: TMDB.Lookup(kind: .movie, title: title, year: year))
        (entry.year, entry.tmdbID, entry.info.series, entry.info.wholeSeries) = (year, tmdb, series, whole)
        return entry
    }
    private static func whole(_ id: Int, _ name: String, _ films: [(Int, String, String?)]) -> TMDB.Series {
        TMDB.Series(id: id, name: name, story: nil, films: films.map { .init(id: $0.0, title: $0.1, released: $0.2) })
    }

    static func rules() {
        let check = SelfTest.check
        func all(_ films: [LibraryEntry], online: Bool = true) -> [LibrarySeries] { LibrarySeries.all(in: films, online: online, today: "2026-06-01") }
        func said(_ series: [LibrarySeries]) -> [String] { series.map { "\($0.name): " + $0.films.map(\.title).joined(separator: ", ") } }

        // From the viewer's own files alone.
        let own = all([film(1, "Third", 1990, "Tides"), film(2, "First", 1979, "Tides"), film(3, "Second", 1986, "tides"), film(4, "Alone", 2001, "Solo"), film(5, "None", 2002, nil)])
        check(said(own) == ["Tides: First, Second, Third"] && own.first?.missingLine == nil && own.first?.count == nil, "films that name a series, in the order they came out; one alone has no page: \(said(own))")
        let two = all([film(1, "Long Way", 1960, "Ways", file: "Long Way CD1"), film(2, "Long Way", 1960, "Ways", file: "Long Way CD2")])
        check(two.isEmpty, "a film in two parts isn't a series")
        let parts = all([film(1, "Long Way", 1960, "Ways", file: "Long Way CD1"), film(2, "Long Way", 1960, "Ways", file: "Long Way CD2"), film(3, "Short Way", 1965, "Ways")]).first
        check(parts?.films.count == 3 && parts?.filmCount == 2 && parts?.watchedCount { $0.id == 1 } == 0 && parts?.watchedCount { $0.id < 3 } == 1, "but it counts as one film of one, watched with its second part")

        // With TMDB's list of it.
        let tides = whole(9, "Tides Collection", [(103, "Third", "1990-03-01"), (101, "First", "1979-05-25"), (102, "Second", "1986-07-18"), (104, "Fourth", "2027-01-01"), (105, "Fifth", nil)])
        let some = all([film(1, "First", 1979, "Tides", tmdb: 101, whole: tides), film(2, "Third", 1990, "Tides", tmdb: 103, whole: tides)])
        check(some.first?.missingLine == "Not in your library: Second (1986)", "one that isn't here is named; not those that aren't out: \(some.first?.missingLine ?? "nothing")")
        check(some.first?.count == 3 && some.first.map { $0.films.map($0.place) } == [1, 3], "the third film is the third, though only two are here")
        check(some.first.map { $0.hasGap(between: $0.films[0], and: $0.films[1]) } == true, "and there's a gap between them")
        let offline = all([film(1, "First", 1979, "Tides", tmdb: 101, whole: tides), film(2, "Third", 1990, "Tides", tmdb: 103, whole: tides)], online: false)
        check(offline.count == 1 && offline[0].missingLine == nil, "with details from the internet switched off, nothing is said to be missing")
        let one = all([film(1, "Third", 1990, "Tides", tmdb: 103, whole: tides)])
        check(one.first?.missingLine == "Not in your library: First (1979) and Second (1986)" && one.first?.place(of: one[0].films[0]) == 3, "a third film alone has a page that says what comes before it")
        check(all([film(1, "Only", 2020, "Onlys", tmdb: 7, whole: whole(3, "Onlys", [(7, "Only", "2020-01-01"), (8, "Soon", "2028-01-01")]))]).isEmpty, "a first film whose second isn't out has none")
        let unfound = all([film(1, "First", 1979, "Tides", tmdb: 101, whole: tides), film(2, "Second", 1987, nil), film(3, "Third", nil, "Tides")])
        check(unfound.first?.missingLine == nil, "a film that's here by name isn't missing, whether or not its details were found: \(unfound.first?.missingLine ?? "nothing")")
        let mixed = all([film(1, "First", 1979, "Tides", tmdb: 101, whole: tides), film(2, "Second", 1986, "Tides")])
        check(mixed.count == 1 && mixed[0].films.count == 2 && mixed[0].isCalled("tides"), "one named by its own file and one by TMDB are one series")
        let namesakes = all([film(1, "A", 1950, "Ghosts", tmdb: 1, whole: whole(1, "Ghosts", [(1, "A", "1950-01-01"), (2, "B", "1952-01-01")])),
                             film(2, "C", 2010, "Ghosts", tmdb: 3, whole: whole(2, "Ghosts", [(3, "C", "2010-01-01"), (4, "D", "2012-01-01")]))])
        check(namesakes.count == 2, "two series of one name stay two")
        let many = all([film(1, "Film 0", 1950, "Many", tmdb: 0, whole: whole(5, "Many", (0..<12).map { ($0, "Film \($0)", "19\(50 + $0)-01-01") }))])
        check(many.first?.missingLine?.hasSuffix("Film 6 (1956) and 5 more") == true, "a long list is only begun: \(many.first?.missingLine ?? "nothing")")

        // What comes next.
        let films = [film(1, "One", 2001, "Row"), film(2, "Two", 2002, "Row"), film(3, "Three", 2003, "Row"), film(4, "Four", 2004, "Row", here: false)]
        guard let row = all(films).first else { return check(false, "four films are a series") }
        let now = 1_000_000_000.0, day = 86_400.0
        func next(_ finished: [Int64: Double], underWay: Set<Int64> = []) -> LibrarySeries.Next { row.next(finished: finished, lastSeen: finished) { underWay.contains($0.id) } }
        func suggested(_ finished: [Int64: Double], underWay: Set<Int64> = [], setAside: Double = 0) -> String? {
            let next = next(finished, underWay: underWay)
            return row.suggests(next, finished: finished, setAside: setAside, now: now).map { _ in next.film.title }
        }
        check(next([:]).film.title == "One" && suggested([:]) == nil, "nothing watched: the first one, and Home says nothing")
        check(next([1: now - day]).film.title == "Two" && suggested([1: now - day]) == "Two", "the first one watched: the second, on Home too")
        check(next([2: now - day]).film.title == "Three", "begun in the middle, it goes on from there")
        check(next([2: now], underWay: [1]).film.title == "One" && suggested([2: now], underWay: [1]) == nil, "one under way comes before all others")
        check(suggested([1: now - 70 * day]) == nil && suggested([1: now - day], setAside: now) == nil, "Home stops after two months, or once it's set aside")
        check(next([3: now]).film.title == "Four" && suggested([3: now]) == nil, "Home doesn't suggest one whose drive is away")
        check(next([1: now, 2: now, 3: now, 4: now]).isAllWatched && next([4: now]).film.title == "One", "all watched: from the start; only the last: what they haven't seen")
        if let some = some.first {
            let after = some.next(finished: [1: now], lastSeen: [1: now]) { _ in false }
            check(after.film.title == "Third" && some.suggests(after, finished: [1: now], setAside: 0, now: now) == nil, "Home doesn't skip a film that isn't here; the page still offers what is")
        }
    }

    // MARK: The page

    /// What TMDB would say of the two series in testdata/series.
    static func standIn() {
        let series: [Int: (String, String, [(Int, String, String)])] = [
            9001: ("Night Crossings Collection", "Every night something leaves the harbour that nobody will put on a timetable. Strangers share a cabin, a lie or a stolen violin, and by morning one of them has changed places with another.",
                   [(1, "Midnight Ferry", "2019-10-04"), (2, "Northbound", "2022-02-11"), (3, "The Sleeping Car", "2023-11-24"), (4, "Signal Fires", "2025-01-17"), (5, "Last Light Out", "2031-05-01")]),
            9002: ("Small Hours Collection", "", [(6, "Breakfast at Midnight", "2020-06-12"), (7, "Golden Hour Diner", "2023-08-25")])]
        TMDB.standIn = { path, query in
            let parts = path.split(separator: "/").map(String.init), all = series.flatMap { id, one in one.2.map { (id, one.0, $0) } }
            func answer(_ film: (Int, String, (Int, String, String))) -> [String: Any] {
                ["id": film.2.0, "title": film.2.1, "release_date": film.2.2, "vote_count": 900, "vote_average": 7.9, "belongs_to_collection": ["id": film.0, "name": film.1]]
            }
            switch parts[0] {
            case "search": return ["results": all.filter { TMDB.normalized($0.2.1) == TMDB.normalized(query["query"] ?? "") }.map(answer)]
            case "discover": return ["results": [Any]()]
            case "collection":
                guard let id = Int(parts[1]), let one = series[id] else { throw URLError(.badServerResponse) }
                return ["id": id, "name": one.0, "overview": one.1, "parts": one.2.map { ["id": $0.0, "title": $0.1, "release_date": $0.2] }]
            default:
                guard let film = all.first(where: { String($0.2.0) == parts[1] }) else { throw URLError(.badServerResponse) }
                return answer(film)
            }
        }
    }

    static func run(_ controller: LibraryWindowController) async {
        let model = controller.model, check = SelfTest.check
        guard let window = controller.window else { return SelfTest.finish() }
        func pause(_ seconds: Double) async { try? await Task.sleep(for: .seconds(seconds)) }
        func things() -> [MouseTest.Thing] { MouseTest.things(in: window) }
        func thing(_ label: String) -> MouseTest.Thing? { things().first { $0.label.hasPrefix(label) && $0.frame.midX > 215 } }
        func click(_ label: String) async {
            guard let found = thing(label) else { return check(false, "“\(label)” isn't there to click; there is \(things().map(\.label).filter { !$0.isEmpty }.suffix(40))") }
            await MouseTest.click(NSPoint(x: found.frame.midX, y: found.frame.midY), in: window)
            await pause(0.9)
        }
        func press(_ code: UInt16) async {
            let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber, context: nil,
                                         characters: "", charactersIgnoringModifiers: "", isARepeat: false, keyCode: code)
            _ = event.map(controller.pressed)
            await pause(0.35)
        }
        let (right, down, up, enter): (UInt16, UInt16, UInt16, UInt16) = (124, 125, 126, 36)
        var ring: String? { model.keys.ring(on: model.pages.last) }
        var played: (url: URL, start: PlayStart)?
        let plays = model.onPlay
        model.onPlay = { played = ($0, $1) }
        defer { model.onPlay = plays }
        PosterTest.speak()
        func film(_ title: String) -> LibraryEntry { model.films.first { $0.title == title }! }

        // Offline: what the files themselves say.
        model.section = .films
        await pause(1.2)
        check(model.films.count == 6, "every film keeps its own place in Films (\(model.films.count))")
        check(model.seriesByID.values.map { "\($0.name) \($0.films.count)" } == ["Night Crossings 3"] && model.seriesByID.values.first?.missingLine == nil, "one series, from their NFO files, with nothing said to be missing: \(model.seriesByID.values.map(\.name))")
        model.open(.series("nightcrossings"))
        if model.series("nightcrossings") == nil, let id = model.seriesByID.keys.first { model.pages = [.series(id)] }
        await pause(0.8)

        // Online: TMDB's list of them, with the page open meanwhile.
        standIn()
        model.tmdbOn = true
        for _ in 0..<80 where model.seriesByID.count < 2 || model.tmdbActivity != nil { await pause(0.1) }
        await pause(0.5)
        guard let series = model.series(with: film("Northbound")) else { return check(false, "no series for Northbound") }
        check(series.films.map(\.title) == ["Midnight Ferry", "Northbound", "Signal Fires"] && series.missingLine == "Not in your library: The Sleeping Car (2023)", "in order, with the one that's missing and not the one that isn't out: \(series.missingLine ?? "nothing")")
        check(model.pages == [.series(series.id)], "the page that was open stays open as the details come: \(model.pages)")
        check(model.series(with: film("Golden Hour Diner"))?.missingLine == "Not in your library: Breakfast at Midnight (2020)" && model.series(with: film("Paper Moons")) == nil, "a second film without its first; and a film in no series")

        // From a film's page: the link, and the shelf's name.
        let night = LibraryModel.Page.series(series.id)
        model.pages = []
        await pause(0.4)
        model.open(.film(film("Northbound").titleID))
        await pause(1.4)
        check(thing(", film 2 of 4") != nil, "its page says which film of the series it is")
        await click("Night Crossings")
        check(model.pages.last == night, "a click on the series' name opens its page")
        check(thing("Not in your library: The Sleeping Car (2023)") != nil && thing("Play: Midnight Ferry") != nil, "which begins with the first film, and names the missing one")
        let cards = ["Midnight Ferry", "Northbound", "Signal Fires"].compactMap { title in things().first { $0.label.hasPrefix(title) && $0.frame.height > 200 }?.frame }
        check(cards.count == 3 && cards[0].minX < cards[1].minX && cards[1].minX < cards[2].minX, "its films stand in order: \(cards.map { Int($0.minX) })")
        await click("Play: Midnight Ferry")
        check(played?.url == film("Midnight Ferry").url, "Play starts it")

        // By keyboard.
        controller.takePage()
        await pause(0.2)
        for _ in 0..<6 where ring?.hasPrefix("poster-") != true { await press(down) }
        for _ in 0..<3 where ring != "poster-\(film("Northbound").titleID)" { await press(right) }
        check(ring == "poster-\(film("Northbound").titleID)", "the arrow keys go along its films (\(ring ?? "nothing"))")
        await press(enter)
        await pause(0.8)
        check(model.pages.last == .film(film("Northbound").titleID), "Return opens one")
        controller.takePage()
        for _ in 0..<8 where ring != "series-link" { await press(down) }
        check(ring == "series-link", "the link is reached by keyboard (\(ring ?? "nothing"))")
        let before = model.pages.count
        await press(enter)
        await pause(0.8)
        check(model.pages.last == night && model.pages.count == before - 1, "and goes back to the page it came from, not to another of it")
        for _ in 0..<6 where ring != "button-play" { await press(up) }
        played = nil
        await press(enter)
        check(played?.url == film("Midnight Ferry").url, "Return on Play plays")

        // Watched: Play Next, and Home.
        model.setWatched([film("Midnight Ferry")], true)
        await pause(0.8)
        check(thing("Play Next: Northbound") != nil && thing("3 films · 2019–2025 · 5 h 59 min · 1 watched") != nil, "the first one watched, it's Play Next: \(things().map(\.label).filter { $0.contains("watched") || $0.hasPrefix("Play") })")
        check(model.continueWatching.map(\.title) == ["Northbound"] && model.nextWords(film("Northbound")) == "next in Night Crossings", "and Northbound waits on Home")
        model.section = .home
        await pause(1.2)
        check(thing("Next in Night Crossings") != nil, "whose banner says why")
        model.forgetPlace(film("Northbound"))
        await pause(0.6)
        check(model.continueWatching.isEmpty, "set aside, it's gone from there")
        await pause(1.1)
        model.setWatched([film("Northbound")], true)
        await pause(0.6)
        check(model.continueWatching.isEmpty && model.nextUp(in: series).film.title == "Signal Fires", "after Northbound Home says nothing, as the next film isn't here; the page goes on with Signal Fires")
        ViewerMemory.remember(1800, duration: 118 * 60, for: film("Signal Fires").url)
        await pause(1)
        model.section = .films
        model.open(night)
        await pause(1.2)
        check(thing("Resume: Signal Fires") != nil, "one under way is Resume")

        // Search.
        model.pages = []
        model.searchText = "night cross"
        await pause(1)
        check(model.seriesResults.map(\.name) == ["Night Crossings"] && model.searchResults.count == 3, "a search finds the series and its films (\(model.searchResults.map(\.title)))")
        await click("Night Crossings, series, 3 films")
        check(model.pages == [night], "and a click on it opens its page")
        model.searchText = ""
        await pause(0.4)

        // Out of the library, and offline again.
        model.pages = [night]
        await pause(0.4)
        await withCheckedContinuation { done in model.hide([film("Signal Fires")]) { done.resume() } }
        await pause(0.6)
        check(model.series(with: film("Northbound"))?.missingLine == "Not in your library: The Sleeping Car (2023) and Signal Fires (2025)" && model.pages == [night], "one that's removed is missing now")
        model.tmdbOn = false
        await pause(0.5)
        check(model.series(with: film("Northbound"))?.missingLine == nil && model.series(with: film("Golden Hour Diner")) == nil, "switched off, nothing is said to be missing")
        await withCheckedContinuation { done in model.hide([film("Northbound"), film("Midnight Ferry")]) { done.resume() } }
        await pause(0.6)
        check(model.pages.isEmpty && model.seriesByID.isEmpty, "with its last films the page closes")
        TMDB.standIn = nil
        SelfTest.finish()
    }
}
