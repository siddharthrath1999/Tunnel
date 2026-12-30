// Several files as one title, and what comes with a film (D125): the rules with made-up files, called from the self-test's
// other rules; then TUNNEL_SELFTEST=library-demo TUNNEL_PROBE=versions TUNNEL_DEMO=testdata/versions, in a corner of the
// screen (TUNNEL_SLOT): the menu beside Play and the row of extras by mouse and by keyboard. That library is made by
// scripts/make-version-clips.sh.
import AppKit
import SwiftUI

@MainActor
enum VersionTest {
    // MARK: The rules, with made-up files

    private static var number: Int64 = 0

    /// A file as the library would list it: what its name and folders say.
    private static func file(_ path: String, minutes: Double? = nil, gigabytes: Double = 4, tmdb: Int? = nil, here: Bool = true, drive: Int64 = 1, kind: SourceKind = .thisMac) -> LibraryEntry {
        number += 1
        let url = URL(filePath: "/made-up/" + path, directoryHint: .notDirectory), name = MediaName.parse(url)
        let episode = name.episode.map { EpisodeNumber(show: name.title.lowercased(), season: name.season ?? 1, episode: $0) }
        var entry = LibraryEntry(id: number, url: url, path: path, title: name.titles.0, episode: episode, duration: minutes.map { $0 * 60 }, added: Double(number), drive: "Drive \(drive)", driveID: drive,
                                 size: Int64(gigabytes * 1_000_000_000), connected: here, missing: false, kind: kind, isAway: false, streams: nil,
                                 lookup: TMDB.Lookup(kind: episode == nil ? .movie : .tv, title: name.title, year: name.year))
        entry.year = episode == nil ? name.year : nil
        entry.tmdbID = tmdb
        return entry
    }

    private static func sorted(_ files: [LibraryEntry]) -> [LibraryEntry] { Versions.grouped(Extras.apart(files)) }
    /// "Dune ×2, Heat" and, for extras, "Dune: Trailer".
    private static func said(_ files: [LibraryEntry]) -> [String] {
        let all = sorted(files), own = all.filter { $0.extra == nil }
        let titles = Dictionary(grouping: own, by: \.titleID).values.map { some in
            some[0].title + (some[0].episode.map { " " + $0.code } ?? "") + (some.count > 1 ? " ×\(some.count)" : "")
        }
        let extras = all.filter { $0.extra != nil }.map { extra in
            let owner = switch extra.extra!.owner { case .film(let id): own.first { $0.titleID == id }?.title ?? "nobody"; case .show(let name): name }
            return "\(owner): \(extra.title) (\(extra.extra!.kind.name))"
        }
        return (titles + extras).sorted()
    }

    static func rules() {
        let check = SelfTest.check
        func holds(_ files: [LibraryEntry], _ wanted: [String], _ what: String) {
            let got = said(files)
            check(got == wanted.sorted(), "\(what): \(got.joined(separator: ", "))\(got == wanted.sorted() ? "" : " instead of \(wanted.sorted().joined(separator: ", "))")")
        }

        // Which files are one title.
        holds([file("Dune (2021)/Dune (2021) 2160p HDR.mkv"), file("Films/Dune.2021.1080p.BluRay-GRP.mkv", drive: 2), file("Films/Dune (1984).mkv")], ["Dune ×2", "Dune"], "one title and year, on two drives")
        holds([file("Films/Heat.mkv"), file("More/Heat.mkv")], ["Heat", "Heat"], "without a year they may only share a name")
        holds([file("Films/Dune Part Two (2024).mkv", minutes: 166, tmdb: 7), file("Films/Dune 2 (2024).mkv", minutes: 166, tmdb: 7)], ["Dune Part Two ×2"], "two names, one number on TMDB")
        holds([file("Films/Film One (2020).mkv", minutes: 120, tmdb: 8), file("Films/One Film (2020).mkv", minutes: 20, tmdb: 8)], ["Film One", "One Film"], "a number alone doesn't join a film with something short")
        holds([file("Gettysburg (1993)/Gettysburg (1993) CD1.avi"), file("Gettysburg (1993)/Gettysburg (1993) CD2.avi")], ["Gettysburg", "Gettysburg"], "a film in two parts isn't two versions")
        holds([file("Films/The Hours (2002).mkv", minutes: 114), file("Films/The Hours (2002) Extended.mkv", minutes: 131), file("Films/The Hours (2002) extra bit.mkv", minutes: 6)],
              ["The Hours ×2", "The Hours: Extra bit (Extra)"], "a longer cut is a version, six minutes are an extra")
        holds([file("Show/Season 1/Show S01E01 1080p.mkv"), file("Show/Season 1/Show.S01E01.2160p.mkv"), file("Show/Season 1/Show S01E02.mkv")], ["Show S1 · E1 ×2", "Show S1 · E2"], "an episode there twice")
        holds([file("Show/Specials/Show S00E01 The Party.mkv"), file("Show/Specials/Show S00E01 The Wedding.mkv")], ["Show Special 1", "Show Special 1"], "two specials under one number stay two")
        holds([file("Show/Show S02E01.mkv", minutes: 45), file("Show/Show S02E01-E02.mkv", minutes: 90)], ["Show S2 · E1", "Show S2 · E1"], "a double episode isn't a version of its first half")

        // What comes with a film or a show.
        let film = "Films/Northbound (2026)/Northbound (2026)"
        holds([file(film + ".mkv"), file("Films/Northbound (2026)/Trailers/Official Trailer.mkv", gigabytes: 0.1), file("Films/Northbound (2026)/Behind the Scenes/01 - The Last Sleeper North.mkv", gigabytes: 0.4),
               file("Films/Northbound (2026)/Other/The Song.mkv", gigabytes: 0.1), file(film + "-trailer.mkv", gigabytes: 0.1), file("Films/Northbound (2026)/The Dinner-deleted.mkv", gigabytes: 0.1),
               file("Films/Northbound (2026)/Northbound Making Of.mkv", gigabytes: 0.4)],
              ["Northbound", "Northbound: Official Trailer (Trailer)", "Northbound: The Last Sleeper North (Behind the scenes)", "Northbound: The Song (Extra)", "Northbound: Trailer (Trailer)",
               "Northbound: The Dinner (Deleted scene)", "Northbound: Making Of (Behind the scenes)"], "folders, endings and words")
        holds([file("Films/The Interview (2014).mkv"), file("Films/Trailer Park (2019).mkv"), file("Films/Interview (2007).mkv", gigabytes: 0.9), file("Films/Heat (1995).mkv", gigabytes: 30)],
              ["The Interview", "Trailer Park", "Interview", "Heat"], "films called so are films")
        holds([file("Films/Heat (1995).mkv", gigabytes: 9), file("Films/Dune (2021).mkv", gigabytes: 9), file("Films/Heat (1995) Trailer.mkv", gigabytes: 0.1), file("Films/Something Trailer.mkv", gigabytes: 0.1)],
              ["Heat", "Dune", "Heat: Trailer (Trailer)", "Something Trailer"], "beside many films only its name says whose it is; one nobody owns stays")
        holds([file("Films/Shorts/The Red Kite (2011).mkv"), file("Films/Other/Paper Boats (2015).mkv"), file("Films/Extras/Loose End.mkv")] + [file("Films/Heat (1995).mkv"), file("Films/Dune (2021).mkv")],
              ["The Red Kite", "Paper Boats", "Loose End", "Heat", "Dune"], "a folder of short films is a folder of films")
        holds([file("Extras/Season 1/Extras S01E01.mkv"), file("Extras/Season 1/Extras S01E02.mkv")], ["Extras S1 · E1", "Extras S1 · E2"], "the show called “Extras”")
        holds([file("Show/Season 1/Show S01E01.mkv"), file("Show/Season 1/Show S01E02.mkv"), file("Show/Extras/Gag Reel.mkv", gigabytes: 0.2), file("Show/Season 1/Featurettes/The Maps.mkv", gigabytes: 0.2)],
              ["Show S1 · E1", "Show S1 · E2", "Show: Gag Reel (Extra)", "Show: The Maps (Featurette)"], "a show's")
        let two = sorted([file(film + " 1080p.mkv"), file(film + " 2160p.mkv"), file("Films/Northbound (2026)/Trailers/Teaser.mkv", gigabytes: 0.1)])
        check(two[2].extra?.owner == .film(two[0].titleID) && two[0].titleID == two[1].titleID, "an extra belongs to every version")

        // Which one plays.
        let best = file(film + " 2160p HDR.mkv", minutes: 126, gigabytes: 40, drive: 2), plain = file(film + " 1080p.mkv", minutes: 126, gigabytes: 8), long = file(film + " 1080p Extended Cut.mkv", minutes: 141, gigabytes: 9),
            deep = file(film + " 2160p 3D HSBS.mkv", minutes: 126, gigabytes: 50)
        let all = Versions.ordered([long, deep, plain, best])
        check(all.map(\.id) == [best, plain, long, deep].map(\.id), "best first: 4K HDR, 1080p, the longer cut, 3D last")
        func away(_ gone: LibraryEntry) -> [LibraryEntry] { all.map { entry in entry.id == gone.id ? { var entry = entry; entry.missing = true; return entry }() : entry } }
        func pick(_ files: [LibraryEntry], _ memory: Versions.Memory, _ wanted: LibraryEntry, _ what: String) {
            let got = Versions.pick(files, memory)
            check(got.id == wanted.id, "\(what): \((got.path as NSString).lastPathComponent)")
        }
        pick(all, .init(), best, "the best picture")
        pick(away(best), .init(), plain, "the best of those that can play now")
        pick(all, .init(left: [plain.id: 50]), plain, "the one they're in the middle of")
        pick(all, .init(left: [plain.id: 50], finished: [best.id: 60]), best, "and not once it's been watched")
        pick(all, .init(chosen: [Versions.key(long): 70], left: [plain.id: 50]), long, "one chosen since")
        pick(away(long), .init(chosen: [Versions.key(long): 70]), best, "but not one that can't play")
        pick(away(best), .init(left: [best.id: 50]), plain, "one of the same length carries on for one that's away")
        pick(all.filter { $0.id != plain.id && $0.id != deep.id }.map { entry in entry.id == best.id ? { var entry = entry; entry.missing = true; return entry }() : entry }, .init(left: [best.id: 50]), best, "a longer cut doesn't")
        pick(all, .init(liked: Versions.kind(plain)), plain, "in a show, the kind chosen for another episode")

        // What they're called.
        func short(_ files: [LibraryEntry]) -> [String] { let names = Versions.names(files); return files.map { names[$0.id]!.short } }
        check(short([best, plain]) == ["4K", "1080p"], "told apart by their picture: \(short([best, plain]))")
        check(short([plain, long]) == ["Standard version", "Extended version"], "by their cut: \(short([plain, long]))")
        check(short([best, plain, long]) == ["4K", "1080p", "Extended version"], "by both: \(short([best, plain, long]))")
        let twin = file("More/Northbound (2026) 1080p.mkv", minutes: 126, gigabytes: 8, drive: 2, kind: .drive)
        check(short([plain, twin]) == ["This Mac", "Drive 2"] || Set(short([plain, twin])).count == 2, "or by where they are: \(short([plain, twin]))")
        let copy = file("Backup/Northbound (2026) 1080p.mkv", gigabytes: 8), other = file("Films/Northbound (2026) 1080p.mkv", gigabytes: 8, here: false, drive: 2)
        check(short([copy, file("Films/Northbound (2026) 1080p.mkv", gigabytes: 8)]) == ["1080p", "1080p"], "two copies on one drive still have a name")
        pick([other, copy], .init(left: [other.id: 50, copy.id: 50]), copy, "a copy carries on for the one that's away")
        check(Versions.names([best, plain])[best.id]?.full == "4K · HDR", "the menu says it whole: \(Versions.names([best, plain])[best.id]?.full ?? "nothing")")

        // The next episode in the same picture.
        let folder = URL(filePath: "/made-up/Show/"), names = ["Show S01E01 1080p WEB.mkv", "Show S01E01 2160p HDR.mkv", "Show S01E02 2160p HDR.mkv", "Show S01E02 1080p WEB.mkv"]
        let now = folder.appending(path: names[0]), next = names[2...].map { folder.appending(path: $0) }.max { Episodes.likeness($0, now) < Episodes.likeness($1, now) }
        check(next?.lastPathComponent == names[3], "after a 1080p episode comes the next one in 1080p: \(next?.lastPathComponent ?? "nothing")")

        // The folder's artwork.
        let test = URL(filePath: NSTemporaryDirectory()).appending(path: "tunnel.versions-\(ProcessInfo.processInfo.processIdentifier)"), its = test.appending(path: "Northbound (2026)"), many = test.appending(path: "Films")
        for (place, some) in [(its, ["Northbound (2026) - 1080p.mkv", "Northbound (2026) - 4K.mkv", "The Dinner-deleted.mkv", "Northbound (2026) Trailer.mkv", "poster.jpg"]), (many, ["Heat (1995).mkv", "Dune (2021).mkv", "poster.jpg"])] {
            try? FileManager.default.createDirectory(at: place, withIntermediateDirectories: true)
            for name in some { try? Data().write(to: place.appending(path: name)) }
        }
        check(LocalDetails.read(for: its.appending(path: "Northbound (2026) - 4K.mkv"), isEpisode: false).poster != nil, "poster.jpg is the film's, however many versions lie there")
        check(LocalDetails.read(for: many.appending(path: "Heat (1995).mkv"), isEpisode: false).poster == nil, "and nobody's in a folder of films")
        try? FileManager.default.removeItem(at: test)
    }

    // MARK: On the page

    static func run(_ controller: LibraryWindowController) async {
        let model = controller.model, check = SelfTest.check
        guard let window = controller.window else { return SelfTest.finish() }
        func pause(_ seconds: Double) async { try? await Task.sleep(for: .seconds(seconds)) }
        func things() -> [MouseTest.Thing] { MouseTest.things(in: window) }
        func thing(_ label: String) -> MouseTest.Thing? { things().first { $0.label.hasPrefix(label) && $0.frame.midX > 215 } }
        func click(_ label: String) async {
            guard let found = thing(label) else { return check(false, "“\(label)” isn't there to click; there is \(things().map(\.label).filter { !$0.isEmpty }.suffix(40))") }
            await MouseTest.click(NSPoint(x: found.frame.midX, y: found.frame.midY), in: window)
            await pause(0.7)
        }
        func press(_ code: UInt16) async {
            let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber, context: nil,
                                         characters: "", charactersIgnoringModifiers: "", isARepeat: false, keyCode: code)
            _ = event.map(controller.pressed)
            await pause(0.35)
        }
        let (right, down, enter, escape): (UInt16, UInt16, UInt16, UInt16) = (124, 125, 36, 53)
        var ring: String? { model.keys.ring(on: model.pages.last) }
        var played: (url: URL, start: PlayStart)?
        let plays = model.onPlay
        model.onPlay = { played = ($0, $1) }
        defer { model.onPlay = plays }
        PosterTest.speak()
        func say(_ what: String) { print("self-test: \(what): \(things().filter { $0.frame.midX > 215 }.map { "\($0.label) [\(Int($0.frame.minX)),\(Int($0.frame.minY)) \(Int($0.frame.width))×\(Int($0.frame.height))]" }.filter { !$0.hasPrefix(" [") }.prefix(24))") }
        model.section = .home
        await pause(1.5)

        check(model.films.map(\.title) == ["Northbound", "Paper Moons"] && model.shows.map(\.name) == ["The Cartographers"], "two films and a show, not thirteen files: \(model.films.map(\.title)), \(model.shows.map(\.name))")
        check(model.shows.first?.episodes.count == 2 && model.recentlyAdded.count == 3 && model.continueWatching.isEmpty, "each once in every list")
        check(LibraryModel.describe(model.entries) == "2 films and 2 episodes", "counted so too: \(LibraryModel.describe(model.entries))")
        guard let film = model.films.first, let paper = model.films.last, let show = model.shows.first else { return SelfTest.finish() }
        check(film.path.contains("2160p") && film.poster != nil && film.info.logo != nil, "Northbound is its 4K file, with the folder's artwork")
        let files = model.versions(of: film)
        check(files.count == 3 && model.extras(of: film).map(\.title) == ["Official Trailer", "The Last Sleeper North", "Forty Years On", "The Violin Maker"], "three versions and four extras: \(model.extras(of: film).map(\.title))")

        // The menu, by mouse.
        let page = LibraryModel.Page.film(film.titleID)
        model.section = .films
        await pause(0.6)
        model.open(model.page(of: film))
        await pause(1.2)
        check(model.pages == [page] && thing("Version: 4K") != nil, "the button says which one it is")
        await click("Version: ")
        check(model.menus.opened(on: page) == .version && things().filter { $0.label.contains("GB") || $0.label.contains("MB") }.count >= 3, "a click opens the menu, with a line for each")
        let panel = model.menus.panel, button = model.menus.buttons[.init(page: page, menu: .version)] ?? .zero
        check(panel.minY >= button.maxY && panel.maxY <= window.frame.height && panel.maxX <= window.frame.width, "right under the button, all of it in the window")
        await click("Extended version")
        check(model.menus.open == nil && model.film(film.id)?.path.contains("Extended") == true && thing("Version: Extended version") != nil, "a click on the longer cut makes it the one, and closes the menu")
        await click("Play")
        check(played?.url.lastPathComponent.contains("Extended") == true, "Play starts it")
        check(model.films.count == 2 && model.pages == [page], "the page and the lists stay")
        await withCheckedContinuation { done in model.reload { done.resume() } }
        check(model.films.first?.path.contains("Extended") == true, "it's remembered")

        // By keyboard, on the same page.
        controller.takePage()
        await pause(0.2)
        for _ in 0..<6 where ring != "line-version" { await press(right) }
        check(ring == "line-version", "the keyboard reaches the button (\(ring ?? "nothing"))")
        await press(enter)
        check(model.menus.opened(on: page) == .version && ring?.hasPrefix("menu-version-") == true, "Return opens the menu, with the ring in it (\(ring ?? "nothing"))")
        await press(escape)
        check(model.menus.open == nil && ring == "line-version" && model.pages == [page], "Escape only closes it")
        await press(enter)
        for _ in 0..<3 where ring != "menu-version-\(files[0].id)" { await press(down) }
        for _ in 0..<3 where ring != "menu-version-\(files[0].id)" { await press(126) }
        await press(enter)
        check(model.film(film.id)?.id == files[0].id && model.menus.open == nil, "Return on the 4K one takes it")

        // In the middle of the 1080p one, it carries on there; watched in one, watched in all.
        let plain = files.first { $0.path.contains("1080p") && !$0.path.contains("Extended") }!
        ViewerMemory.remember(3000, duration: 126 * 60, for: plain.url)
        await pause(1.2)
        check(model.film(film.id)?.id == plain.id && model.continueWatching.map(\.id) == [plain.id] && thing("Version: 1080p") != nil, "begun in 1080p, it carries on in 1080p: \(model.film(film.id)?.path ?? "gone")")
        model.setWatched([model.film(film.id)!], true)
        await pause(1)
        check(files.allSatisfy(model.isWatched) && model.continueWatching.isEmpty && model.film(film.id)?.id == files[0].id, "watched is watched in every version, and the best one stands for it again")
        model.setWatched([model.film(film.id)!], false)
        await pause(1)
        check(files.allSatisfy { !model.isWatched($0) }, "and unwatched too")

        // Extras.
        let violin = model.extras(of: film).last!
        controller.takePage()
        for _ in 0..<6 where ring?.hasPrefix("extra-") != true { await press(down) }
        check(ring?.hasPrefix("extra-") == true, "down goes to the extras (\(ring ?? "nothing"))")
        await pause(0.6)
        for _ in 0..<3 where ring != "extra-\(violin.id)" { await press(right) }
        played = nil
        await press(enter)
        check(played?.url == violin.url, "Return plays one: \(played?.url.lastPathComponent ?? "nothing")")
        played = nil
        await click("The Last Sleeper North")
        check(played?.url.lastPathComponent == "The Last Sleeper North.mkv", "and so does a click")
        ViewerMemory.remember(60, duration: 240, for: violin.url)
        await pause(1)
        check(model.progress(violin) != nil && model.continueWatching.isEmpty, "one half seen isn't in Continue Watching")
        let title = PlayerModel.chosenTitle?(violin.url)
        check(title?.0 == "The Violin Maker" && title?.1 == "Northbound", "the player says whose it is: \(title?.0 ?? "nothing"), \(title?.1 ?? "nothing")")
        model.searchText = "Violin"
        check(model.searchResults.allSatisfy { $0.extra == nil }, "it isn't found as a film")
        model.searchText = ""

        // A film with nothing to choose has no menu; a show's page has one for the episode that's next.
        model.back()
        await pause(0.8)
        model.open(model.page(of: paper))
        await pause(1)
        check(thing("Version: ") == nil && model.extras(of: paper).map(\.title) == ["Trailer"], "Paper Moons has a trailer and no menu")
        model.section = .shows
        await pause(0.6)
        model.open(.show(show.name))
        await pause(1)
        check(thing("Version: 4K") != nil, "the show's first episode is there in 4K and 1080p")
        check(model.extras(of: show.episodes[0]).map(\.title) == ["Gag Reel"], "and its gag reel is an extra: \(model.extras(of: show.episodes[0]).map(\.title))")
        await click("Version: ")
        await click("1080p")
        check(model.nextUp(in: model.show(named: show.name)!)?.path.contains("1080p") == true && model.show(named: show.name)?.episodes.count == 2, "1080p it is")

        // Taking a film out takes all of it, and nothing turns up in its place.
        await withCheckedContinuation { done in model.hide([model.film(film.id)!]) { done.resume() } }
        await pause(0.8)
        check(model.films.map(\.title) == ["Paper Moons"] && model.entries.filter { $0.path.contains("Northbound") }.isEmpty, "Northbound removed: \(model.films.map(\.title))")
        SelfTest.finish()
    }
}
