// TUNNEL_SELFTEST=library-demo TUNNEL_PROBE=lists TUNNEL_DEMO=testdata/demo, in a corner of the screen (TUNNEL_SLOT):
// the Films and Shows pages (D111): what sorting and filters leave of a made-up library, then the line at the top of the
// real page by mouse and by keyboard. The keys go to the library's own handler: a window in a corner never has the keyboard.
import AppKit
import SwiftUI

@MainActor
enum ListTest {
    // MARK: The rules, with made-up titles

    static func film(_ id: Int64, _ title: String, _ year: Int?, _ genres: [String], file: String = "", minutes: Double? = nil, score: Double? = nil, added: Double = 0,
                             kind: SourceKind = .thisMac, sounds: String? = nil, episode: EpisodeNumber? = nil) -> LibraryEntry {
        let path = "Films/\(title) \(file).mkv", url = URL(filePath: "/made-up/" + path)
        var entry = LibraryEntry(id: id, url: url, path: path, title: title, episode: episode, duration: minutes.map { $0 * 60 }, added: added, drive: kind == .cloud ? "Google Drive" : "Made Up", driveID: 1, size: id,
                                 connected: true, missing: false, kind: kind, isAway: false, streams: nil, lookup: TMDB.Lookup(kind: episode == nil ? .movie : .tv, title: title, year: year))
        (entry.year, entry.genres) = (year, genres)
        entry.info.scores = score.map { [Score(site: .imdb, hundredths: $0)] } ?? []
        entry.facts = sounds.flatMap { try? JSONDecoder().decode(FileFacts.self, from: Data($0.utf8)) }
        return entry
    }

    static func rules() {
        let check = SelfTest.check
        ViewerMemory.defaults.removeObject(forKey: "order-films")
        let atmos = #"{"version":1,"width":3840,"height":2160,"hdr":"Dolby Vision","sounds":[{"language":"en","name":"Dolby Atmos","channels":8}],"subtitles":[]}"#
        let stereo = #"{"version":2,"width":1920,"height":1080,"sounds":[{"language":"en","channels":2},{"language":"fr","channels":2},{"language":"en","channels":6,"extra":"described"}],"subtitles":["en","fr"],"subtitleKinds":["forDeaf","forced"]}"#
        let titles = [film(1, "Anchor", 2024, ["Drama", "Thriller"], minutes: 80, score: 71, added: 5, sounds: atmos),
                      film(2, "Beacon", 2019, ["Comedy"], minutes: 100, score: 88, added: 9, sounds: stereo),
                      film(3, "Causeway", nil, ["drama"], file: "2160p HDR10", added: 1, kind: .cloud),
                      film(4, "Dune Road", 2024, ["Sci-Fi / Thriller"], file: "1080p", minutes: 150, added: 7),
                      film(5, "Estuary", 1998, [], minutes: 120, score: 60, added: 3)]
        let list = TitleList(.films, "Films")
        func names() -> String { list.shown.map { String($0.title.prefix(1)) }.joined() }
        func count(_ name: String, _ menu: ListMenu) -> Int? { list.choices(in: menu).joined().first { $0.name == name }?.count }
        list.take(titles.map(ListedTitle.init(film:)))
        list.arrange(watched: [2, 5], underWay: [5], lastWatched: [2: 40, 5: 90])
        check(names() == "ABCDE" && !list.isFiltered, "every title, by name: \(names())")

        // Orders. What isn't known comes last, either way round.
        for (order, wanted, turned) in [(TitleOrder.added, "BDAEC", "CEADB"), (.year, "ADBEC", "EBADC"), (.score, "BAECD", "EABCD"), (.length, "ABEDC", "DEBAC"), (.watched, "EBACD", "BEACD"), (.title, "ABCDE", "EDCBA")] {
            list.sort(by: order)
            let first = names()
            list.sort(by: order)
            check(first == wanted && names() == turned, "\(order.name): \(first), turned round: \(names())")
        }
        check(TitleList(.films, "Films").order == .title && TitleList(.films, "Films").turned, "the order is remembered")
        list.sort(by: .added)
        list.sort(by: .title)

        // Filters: any of one, all of several, and how many each would leave.
        check(list.choices(in: .genre).joined().map(\.name) == ["Drama", "Thriller", "Comedy", "Science Fiction"], "the genres, however they're written: \(list.choices(in: .genre).joined().map(\.name))")
        list.toggle("Drama", in: .genre)
        check(names() == "AC", "Drama: \(names())")
        check(count("Thriller", .genre) == 2 && count("4K", .quality) == 2 && count("1080p", .quality) == 0, "counts go by the other filters")
        list.toggle("Thriller", in: .genre)
        check(names() == "ACD" && list.picked(in: .genre) == ["Drama", "Thriller"], "Drama or Thriller: \(names())")
        list.toggle("4K", in: .picture)
        check(names() == "AC", "and 4K, from the file or its name: \(names())")
        list.toggle("Dolby Vision", in: .light)
        check(names() == "A" && count("HDR", .quality) == 2, "and Dolby Vision, which is HDR too: \(names())")
        list.clear(.quality)
        check(names() == "ACD" && list.isFiltered, "a menu let go of: \(names())")
        list.clear()
        check(names() == "ABCDE" && !list.isFiltered, "and everything")
        list.toggle("Dolby Atmos", in: .sound)
        check(names() == "A" && count("Surround sound", .quality) == 1, "Dolby Atmos: \(names())")
        list.clear()
        for name in [FileFacts.described, FileFacts.forDeaf] {
            list.toggle(name, in: .help)
            check(names() == "B" && count(name, .quality) == 1, "\(name): \(names())")
            list.clear()
        }
        check(titles[0].tags == ["4K", "Dolby Vision", "Dolby Atmos"] && titles[1].tags == ["1080p", "Sound in 2 languages", "English subtitles", "Audio description", "Subtitles for the deaf"],
              "what their pages say, the described sound not taken for the film's own: \(titles[0].tags), \(titles[1].tags)")
        for (name, wanted) in [("Harbour 1982 Final Cut 1080p", "Final cut"), ("Harbour (2024) Director's.Cut", "Director’s cut"), ("Harbour.2003.EXTENDED.2160p", "Extended version"), ("1917 (2019) IMAX", "IMAX"),
                               ("Uncut Stones 2019 1080p", nil), ("Extended Family (2023) 720p", nil), ("Harbour 2020", nil)] {
            check(film(9, name, nil, []).edition == wanted, "“\(name)” is \(film(9, name, nil, []).edition ?? "no special version")")
        }
        for (name, wanted) in [("Under 90 min", "A"), ("90 min to 2 h", "BE"), ("Over 2 h", "D")] {
            list.toggle(name, in: .length)
            check(names() == wanted, "\(name): \(names())")
            list.clear()
        }
        list.toggle("2024", in: .year)
        check(names() == "AD", "2024: \(names())")
        list.clear()
        list.toggle("Google Drive", in: .place)
        check(names() == "C", "in Google Drive: \(names())")
        list.clear()
        check(list.offersNotWatched, "Not Watched is offered")
        list.toggleNotWatched()
        check(names() == "ACDE", "not watched, or being watched again: \(names())")
        list.clear()

        // The library changes under it.
        list.toggle("Google Drive", in: .place)
        list.toggle("Drama", in: .genre)
        list.take(titles.filter { $0.id != 3 }.map(ListedTitle.init(film:)))
        list.arrange(watched: [], underWay: [], lastWatched: [:])
        check(names() == "A" && !list.menus.contains(.place) && !list.offersNotWatched, "a filter goes with its last title: \(names()), \(list.menus.map(\.name))")
        list.clear()
        list.take([titles[0]].map(ListedTitle.init(film:)))
        list.arrange(watched: [], underWay: [], lastWatched: [:])
        check(list.menus.isEmpty, "one title has nothing to filter")
        list.take((0..<30).map { ListedTitle(film: film(Int64($0), "Film \($0)", 1970 + $0 * 2, ["Drama"])) })
        check(list.choices(in: .year).joined().map(\.name) == ["2020s", "2010s", "2000s", "1990s", "1980s", "1970s"] && list.menus == [.year], "many years are decades: \(list.choices(in: .year).joined().map(\.name)), \(list.menus.map(\.name))")

        // A show is one title.
        ViewerMemory.defaults.removeObject(forKey: "order-shows")
        let episodes = (1...3).map { film(Int64(100 + $0), "Tide", 2020, ["Drama"], minutes: 40, added: Double($0), episode: EpisodeNumber(show: "tide", season: 1, episode: $0)) }
        let other = [film(200, "Wharf", 2010, ["Comedy"], minutes: 40, added: 2, episode: EpisodeNumber(show: "wharf", season: 1, episode: 1))]
        let shows = TitleList(.shows, "Shows")
        shows.take([LibraryShow(name: "Tide", episodes: episodes), LibraryShow(name: "Wharf", episodes: other)].map(ListedTitle.init(show:)))
        shows.arrange(watched: [101, 102, 200], underWay: [], lastWatched: [:])
        shows.toggleNotWatched()
        check(shows.shown.map(\.title) == ["Tide"], "a show with an episode left isn't watched")
        shows.clear()
        shows.sort(by: .added)
        check(shows.shown.map(\.title) == ["Tide", "Wharf"] && !shows.orders.contains(.length) && !shows.menus.contains(.length), "a new episode brings its show up, and shows have no length")
        for kind in ["films", "shows"] { ViewerMemory.defaults.removeObject(forKey: "order-\(kind)") }

        // Thousands of films don't hold a click up.
        let genres = ["Drama", "Comedy", "Thriller", "Horror", "Family", "Music", "War", "Western"]
        let many = TitleList(.films, "Films")
        var began = Date()
        many.take((0..<5000).map { ListedTitle(film: film(Int64($0), "Film \($0)", 1950 + $0 % 75, [genres[$0 % 8], genres[$0 / 8 % 8]], file: $0 % 3 == 0 ? "2160p" : "1080p", minutes: Double(70 + $0 % 100), score: Double($0 % 100))) })
        many.arrange(watched: [], underWay: [], lastWatched: [:])
        let first = Date().timeIntervalSince(began)
        began = Date()
        many.sort(by: .score)
        many.toggle("Drama", in: .genre)
        _ = many.menus.map { many.choices(in: $0) }
        let next = Date().timeIntervalSince(began)
        check(next < 0.15, String(format: "5,000 films: %.0f ms to take in, %.0f ms to sort, filter and count again", first * 1000, next * 1000))
        for kind in ["films", "shows"] { ViewerMemory.defaults.removeObject(forKey: "order-\(kind)") }
    }

    // MARK: The page

    static func run(_ controller: LibraryWindowController) async {
        rules()
        let model = controller.model, list = model.filmList, check = SelfTest.check
        guard let window = controller.window else { return SelfTest.finish() }
        func pause(_ seconds: Double) async { try? await Task.sleep(for: .seconds(seconds)) }
        func things() -> [MouseTest.Thing] { MouseTest.things(in: window) }
        func thing(_ label: String) -> MouseTest.Thing? { things().first { $0.label == label && $0.frame.minX > 150 } }
        func click(_ label: String) async {
            guard let found = thing(label) else { return check(false, "“\(label)” isn't there to click; there is \(things().map(\.label).filter { !$0.isEmpty }.suffix(40))") }
            await MouseTest.click(NSPoint(x: found.frame.midX, y: found.frame.midY), in: window)
            await pause(0.6)
        }
        /// The first posters on the page, as they stand there.
        func posters() -> [String] {
            things().filter { $0.role == "AXButton" && $0.frame.height > 200 && $0.frame.minX > 150 }.sorted { (-($0.frame.maxY / 40).rounded(), $0.frame.minX) < (-($1.frame.maxY / 40).rounded(), $1.frame.minX) }
                .map { String($0.label.prefix { $0 != "," }) }
        }
        func press(_ code: UInt16) async {
            let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber, context: nil,
                                         characters: "", charactersIgnoringModifiers: "", isARepeat: false, keyCode: code)
            _ = event.map(controller.pressed)
            await pause(0.35)
        }
        var ring: String? { model.keys.ring(on: nil) }
        PosterTest.speak()
        model.section = .films
        await pause(1)

        // By mouse.
        check(list.shown.count == model.films.count && thing("\(model.films.count) films") != nil, "all \(model.films.count) films, and the page says how many")
        let beside = things().filter { $0.role == "AXButton" && $0.frame.height > 200 }.max { $0.frame.maxX < $1.frame.maxX }?.frame ?? .zero // (a poster the menu doesn't reach)
        await click("Genre, all")
        check(model.menus.open == .genre && thing("Drama, 3") != nil, "a click opens Genre, with its counts")
        await click("Drama, 3")
        await click("Thriller, 2")
        check(model.menus.open == .genre && list.shown.count == 5, "two are picked and the menu stays: \(list.shown.map(\.title))")
        check(thing("Not Watched") == nil, "VoiceOver stays in the menu") // (what's behind it isn't there to click, for it)
        // Beside the menu, on a poster: that only closes it.
        await MouseTest.click(NSPoint(x: beside.midX, y: beside.midY), in: window)
        await pause(0.5)
        check(beside.width > 100 && model.menus.open == nil && model.pages.isEmpty, "a click beside it closes it, and opens nothing")
        check(thing("5 of \(model.films.count)") != nil, "the page says 5 of \(model.films.count)")
        check(posters().first == list.shown.first?.title, "the page shows them (\(posters().prefix(3)))")
        await click("Sorted by Title, A to Z")
        await click("Year, Newest first")
        check(model.menus.open == nil && list.order == .year && list.shown.map { $0.year ?? 0 } == list.shown.map { $0.year ?? 0 }.sorted(by: >), "Year puts the newest first, and its menu closes")
        await click("Clear Genre")
        check(!list.isFiltered && list.shown.count == model.films.count, "the cross lets go of Genre")
        await click("Not Watched")
        check(list.notWatched && !list.shown.contains { $0.title == "The Last Lighthouse" }, "Not Watched leaves out what was watched")
        await click("Not Watched")
        check(!list.isFiltered, "and once more brings it back")

        // The first film ever finished brings the button for it.
        let done = model.films.filter(model.isWatched)
        model.setWatched(done, false)
        await pause(0.4)
        let gone = thing("Not Watched") == nil
        model.setWatched(done, true)
        await pause(0.4)
        check(!done.isEmpty && gone && thing("Not Watched") != nil, "Not Watched is there once something was watched")

        // By keyboard: the ring begins on a poster, goes up to the line, into a menu and back out to its button.
        controller.takePage()
        await pause(0.3)
        check(ring == list.shown.first.map { "poster-\($0.id)" }, "the ring begins on the first film (\(ring ?? "nothing"))")
        await press(126)
        check(ring == "line-genre", "up goes to the line (\(ring ?? "nothing"))")
        await press(36)
        check(model.menus.open == .genre && ring?.hasPrefix("menu-genre") == true, "Return opens the menu, with the ring in it (\(ring ?? "nothing"))")
        await press(49)
        let left = list.shown.count
        check(left < model.films.count && model.menus.open == .genre, "Space picks one: \(left) left")
        await press(123)
        check(model.menus.open == .genre && model.keys.focused, "left stays in the menu")
        await press(53)
        check(model.menus.open == nil && ring == "line-genre" && list.shown.count == left, "Escape closes it, with the ring back on its button (\(ring ?? "nothing"))")
        await press(125)
        check(ring == list.shown.first.map { "poster-\($0.id)" }, "down goes to the posters (\(ring ?? "nothing"))")
        await press(36)
        await pause(0.6)
        check(model.pages.count == 1, "Return opens the film")
        await press(53)
        await pause(0.8)
        check(model.pages.isEmpty && list.shown.count == left, "and back, with what was picked still so")

        // Nothing fits.
        if let year = list.choices(in: .year).joined().first(where: { $0.count == 0 }) {
            list.toggle(year.name, in: .year)
            await pause(0.6)
            check(list.shown.isEmpty && thing("No film fits all of that.") != nil, "nothing left is said in words")
            await click("Show All")
            check(!list.isFiltered && list.shown.count == model.films.count, "Show All brings them back")
        } else { check(false, "every year still has films") }

        // A poster that has gone up behind the line doesn't open there.
        let line = model.lineBottom(on: nil)
        LivePosters.pointer = { window.convertPoint(toScreen: NSPoint(x: 400, y: window.frame.height - line + 20)) }
        let hidden = await model.live.rested(on: CGRect(x: 300, y: 0, width: 200, height: 400), below: line)
        LivePosters.pointer = { window.convertPoint(toScreen: NSPoint(x: 400, y: window.frame.height - line - 20)) }
        let seen = await model.live.rested(on: CGRect(x: 300, y: 0, width: 200, height: 400), below: line)
        check(line > 60 && !hidden && seen, "nothing opens behind the line (it ends at \(Int(line)))")
        LivePosters.pointer = { NSPoint(x: -9999, y: -9999) }

        // Another section, and back.
        model.menus.show(.genre)
        model.section = .shows
        await pause(0.8)
        check(model.menus.open == nil, "a menu closes with its page")
        check(posters().first.map { name in model.shows.contains { $0.name == name } } == true, "Shows shows shows (\(posters().prefix(3)))")
        for kind in ["films", "shows"] { ViewerMemory.defaults.removeObject(forKey: "order-\(kind)") }
        SelfTest.finish()
    }
}
