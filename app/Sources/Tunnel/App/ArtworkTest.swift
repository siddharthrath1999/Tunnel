// "Change Artwork…" (D127): the rules with made-up files, called from the self-test's other rules; then
// TUNNEL_SELFTEST=library-demo TUNNEL_PROBE=artwork TUNNEL_DEMO=testdata/artwork, in a corner of the screen (TUNNEL_SLOT):
// the page by mouse and by keyboard, and what it changes. That library is made by scripts/make-artwork-clips.sh. For
// pictures, TUNNEL_DEMO_ART=1 puts the stand-in for TMDB there, and TUNNEL_DEMO_PAGE="artwork:Northbound" opens the page.
import AppKit
import SwiftUI

@MainActor
enum ArtworkTest {
    // MARK: The rules, with made-up files

    static func rules() {
        let check = SelfTest.check
        let names = ["Film.mkv", "zebra.jpg", "poster.jpg", "FANART.PNG", "clearlogo.png", "Film-thumb.jpg", "banner.jpg", ".hidden.jpg", "cover.webp", "notes.txt", "disc.heic"]
        check(Artwork.pictures(among: names, alone: true, stems: ["Film"]) == ["poster.jpg", "cover.webp", "FANART.PNG", "disc.heic", "zebra.jpg"],
              "a film's own folder: its pictures, posters first, without logos and strips: \(Artwork.pictures(among: names, alone: true, stems: ["Film"]))")
        check(Artwork.pictures(among: ["Film 2-poster.jpg", "film (2020) other.jpg", "holiday.jpg"], alone: false, stems: ["Film (2020)"]) == ["film (2020) other.jpg"],
              "a folder it shares: only those with its name")
        check(Artwork.kind(width: 2, height: 3) == .poster && Artwork.kind(width: 16, height: 9) == .wide && Artwork.kind(width: 1, height: 1) == .poster && Artwork.kind(width: 10, height: 1) == nil,
              "a picture's shape says which it is")
        check(Artwork.name(ofTMDB: "/../../x/abc.jpg") == "chosen-abc.jpg", "one of TMDB's is kept by its name alone")

        func file(_ id: Int64, _ path: String, tmdb: Int? = nil, extra: Bool = false) -> LibraryEntry {
            let url = URL(filePath: "/made-up/" + path, directoryHint: .notDirectory), name = MediaName.parse(url)
            let episode = name.episode.map { EpisodeNumber(show: name.title.lowercased(), season: name.season ?? 1, episode: $0) }
            var entry = LibraryEntry(id: id, url: url, path: path, title: name.titles.0, episode: episode, duration: 100, added: 0, drive: "Drive", driveID: 1, size: 1, connected: true, missing: false,
                                     kind: .thisMac, isAway: false, streams: nil, lookup: TMDB.Lookup(kind: episode == nil ? .movie : .tv, title: name.title, year: name.year))
            entry.tmdbID = tmdb
            let old = URL(filePath: "/made-up/old.jpg")
            if episode == nil { entry.poster = old } else { entry.showPoster = old }
            return entry
        }
        var other = file(2, "Film Two (2020).mkv", tmdb: 7)
        other.group = 1
        let files = [file(1, "Film (2020).mkv", tmdb: 7), other, file(3, "Else (2020).mkv"), file(4, "Show/Season 1/Show S01E01.mkv"), file(5, "Show/Season 1/Show S01E02.mkv")]
        let film = files[1].lookup.key, show = files[3].lookup.key, mine = ArtChoice(picture: "mine.jpg"), theirs = ArtChoice(tmdb: 7, picture: "/abc.jpg")
        func shown(_ chosen: [String: [ArtKind: ArtChoice]], tmdb: Set<String> = ["chosen-abc.jpg"], own: Set<String> = ["mine.jpg"]) -> [LibraryEntry] {
            Artwork.applied(chosen, to: files, tmdb: tmdb, own: own)
        }
        let own = shown([film: [.poster: mine], show: [.poster: mine]])
        check(own.map { ($0.poster ?? $0.showPoster)?.lastPathComponent } == ["mine.jpg", "mine.jpg", "old.jpg", "mine.jpg", "mine.jpg"] && own[0].originalArt[.poster]?.lastPathComponent == "old.jpg",
              "chosen for one file of a title, it's on all of them, and on no other title")
        check(shown([film: [.poster: mine]], own: [])[0].poster?.lastPathComponent == "old.jpg", "its copy gone, the original shows")
        check(shown([film: [.poster: theirs]])[0].poster?.lastPathComponent == "chosen-abc.jpg", "one of TMDB's")
        let away = shown([film: [.poster: theirs]], tmdb: [])[0]
        check(away.poster?.lastPathComponent == "old.jpg" && away.artToFetch.map(\.width) == ["w500"], "one of TMDB's that isn't here: the original shows until it is")
        check(shown([film: [.poster: ArtChoice(tmdb: 8, picture: "/abc.jpg")]])[0].poster?.lastPathComponent == "old.jpg", "one of another title's doesn't count")
    }

    // MARK: TMDB's part

    /// What TMDB would say of the films and the show in testdata/artwork, with the demo library's artwork as its pictures.
    static func standIn() {
        let titles: [(id: Int, title: String, kind: String, year: Int)] = [(101, "Northbound", "movie", 2026), (102, "Paper Moons", "movie", 2024), (103, "Paper Moons Rising", "movie", 2025), (201, "The Cartographers", "tv", 2024)]
        let films = ["Midnight Ferry (2026)", "Salt and Copper (2023)", "The Glass Garden (2024)", "Golden Hour Diner (2023)", "The Last Lighthouse (2025)", "Signal Fires (2022)", "Paper Moons (2024)", "Northbound (2026)", "The Cartographers"]
        let art = URL(fileURLWithPath: ProcessInfo.processInfo.environment["TUNNEL_DEMO"] ?? "testdata/artwork").deletingLastPathComponent().appendingPathComponent("demo/art")
        TMDB.standInPictures = { path in // "/3-poster.jpg", "/13-poster.jpg": the third film's
            let parts = (path as NSString).lastPathComponent.split(separator: "-")
            guard let number = parts.first.flatMap({ Int($0) }), number < 90 else { return nil } // (one that TMDB has lost)
            return try? Data(contentsOf: art.appendingPathComponent("\(films[number % 10 % films.count])-\(parts[1])"))
        }
        TMDB.standIn = { path, query in
            let parts = path.split(separator: "/").map(String.init)
            func answer(_ one: (id: Int, title: String, kind: String, year: Int)) -> [String: Any] {
                ["id": one.id, "title": one.title, "name": one.title, "release_date": "\(one.year)-02-11", "first_air_date": "\(one.year)-02-11", "vote_count": 900, "vote_average": 7.9,
                 "poster_path": "/\(one.id % 10 + 4)-poster.jpg", "backdrop_path": "/\(one.id % 10 + 4)-fanart.jpg"]
            }
            switch parts[0] {
            case "search": return ["results": titles.filter { $0.kind == parts[1] && TMDB.normalized($0.title) == TMDB.normalized(query["query"] ?? "") }.map(answer)]
            case "discover": return ["results": [Any]()]
            default:
                guard let one = titles.first(where: { String($0.id) == parts[1] }) else { throw URLError(.badServerResponse) }
                guard parts.last == "images" else { return answer(one) }
                func pictures(_ what: String, _ languages: [Any]) -> [[String: Any]] { languages.enumerated().map { ["file_path": "/\($0.offset + 10)-\(what).jpg", "iso_639_1": $0.element] } }
                return ["posters": pictures("poster", ["fr", NSNull(), "en", "en", "ja", "en", NSNull(), "en"]) + [["file_path": "/99-poster.jpg", "iso_639_1": "en"]],
                        "backdrops": pictures("fanart", ["en", NSNull(), NSNull(), NSNull(), NSNull(), "de"])]
            }
        }
    }

    // MARK: The page

    static func run(_ controller: LibraryWindowController) async {
        let model = controller.model, check = SelfTest.check
        guard let window = controller.window else { return SelfTest.finish() }
        func pause(_ seconds: Double) async { try? await Task.sleep(for: .seconds(seconds)) }
        func until(_ seconds: Double = 8, _ done: () -> Bool) async { for _ in 0..<Int(seconds * 20) where !done() { await pause(0.05) } }
        func things() -> [MouseTest.Thing] { MouseTest.things(in: window.attachedSheet ?? window) }
        func thing(_ label: String) -> MouseTest.Thing? { things().first { $0.label.hasPrefix(label) } }
        /// Brings the pictures under the first row into sight.
        func scrollDown() async {
            func scrolls(_ view: NSView) -> [NSScrollView] { ((view as? NSScrollView).map { [$0] } ?? []) + view.subviews.flatMap(scrolls) }
            guard let list = window.attachedSheet?.contentView.map(scrolls)?.first(where: { $0.frame.width > 500 }), let document = list.documentView else { return check(false, "nothing to scroll") }
            list.contentView.scroll(to: NSPoint(x: 0, y: document.frame.height - list.contentView.bounds.height))
            list.reflectScrolledClipView(list.contentView)
            await pause(0.4)
        }
        func click(_ label: String) async {
            if thing(label) == nil, window.attachedSheet != nil { await scrollDown() }
            guard let found = thing(label) else { return check(false, "“\(label)” isn't there to click; there is \(things().map(\.label).filter { !$0.isEmpty }.suffix(30))") }
            await MouseTest.click(NSPoint(x: found.frame.midX, y: found.frame.midY), in: window.attachedSheet ?? window)
            await pause(0.3)
            await until { model.artwork?.busy == nil }
            await pause(0.3)
        }
        func press(_ codes: UInt16...) async {
            for code in codes {
                let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: (window.attachedSheet ?? window).windowNumber,
                                             context: nil, characters: "", charactersIgnoringModifiers: "", isARepeat: false, keyCode: code)
                _ = event.map(controller.pressed)
                await pause(0.12)
            }
        }
        let (left, right, down, up, enter, escape): (UInt16, UInt16, UInt16, UInt16, UInt16, UInt16) = (123, 124, 125, 126, 36, 53)
        func film(_ title: String) -> LibraryEntry { model.films.first { $0.title == title }! }
        func files(_ title: String) -> [LibraryEntry] { model.entries.filter { $0.title == title } }
        func kept() -> [String] { ((try? FileManager.default.contentsOfDirectory(atPath: Artwork.folder.path)) ?? []).sorted() }
        func chosenOnline() -> [String] { ((try? FileManager.default.contentsOfDirectory(atPath: TMDB.pictures.path)) ?? []).filter { $0.hasPrefix("chosen-") }.sorted() }
        func inUse() -> [String] { things().filter { $0.label.hasSuffix(", used now") }.map(\.label) }
        let demo = URL(fileURLWithPath: ProcessInfo.processInfo.environment["TUNNEL_DEMO"]!), folder = demo.appendingPathComponent("Films/Northbound (2026)")
        func beside() -> [String] {
            ((try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []).map { url in
                let facts = try? FileManager.default.attributesOfItem(atPath: url.path)
                return "\(url.lastPathComponent) \(facts?[.size] ?? 0) \(facts?[.modificationDate] ?? 0)"
            }.sorted()
        }
        try? FileManager.default.removeItem(at: Artwork.folder)
        try? FileManager.default.removeItem(at: TMDB.pictures)
        PosterTest.speak()
        let before = beside()

        // From a film's page, offline.
        check(files("Northbound").count == 2 && film("Northbound").poster?.lastPathComponent == "poster.jpg", "two files of Northbound, with its folder's poster")
        model.section = .films
        model.open(.film(film("Northbound").titleID))
        await pause(1.2)
        controller.takePage()
        for _ in 0..<12 where model.keys.ring(on: model.pages.last)?.hasPrefix("foot-") != true { await press(down) }
        await press(right)
        check(model.keys.ring(on: model.pages.last) == "foot-artwork", "the arrow keys reach Change Artwork (\(model.keys.ring(on: model.pages.last) ?? "nothing"))")
        await pause(0.4)
        check(thing("Change Artwork…").map { $0.frame.minY > 0 } == true, "and the page brings it into sight")
        await click("Change Artwork…")
        await until { model.artwork?.beside.count == 4 }
        await pause(0.8)
        check(window.attachedSheet != nil && inUse() == ["Original poster, used now"], "a click opens it, with the original in use: \(inUse())")
        let sheet = window.attachedSheet ?? window
        let outside = things().filter { $0.role == "AXButton" && ($0.frame.minX < 0 || $0.frame.maxX > sheet.frame.width + 0.5) }.map(\.label)
        check(outside.isEmpty && sheet.frame.height <= 600, "everything is inside it: \(outside) \(Int(sheet.frame.width)) × \(Int(sheet.frame.height))")
        check(things().filter { $0.label.hasPrefix("Poster ") }.map(\.label) == ["Poster Northbound (2026) second poster.jpg"], "the folder's other poster is there, without the strip, the file that's no picture and the one in use")
        check(thing("Looking things up online is switched off") != nil, "TMDB's wait for the viewer's yes")

        // One from the folder.
        await click("Poster Northbound (2026) second poster.jpg")
        check(Set(files("Northbound").map { $0.poster?.deletingLastPathComponent().path }) == [Artwork.folder.path] && kept().count == 1, "a click puts it on both files, from Tunnel's own copy: \(kept().count)")
        check(inUse() == ["Poster Northbound (2026) second poster.jpg, used now"], "and it has the tick: \(inUse())")
        await click("Wide Picture")
        check(inUse() == ["Original wide picture, used now"], "the wide picture is still the original: \(inUse())")
        let tone = await model.pictures.tone(of: film("Northbound"))
        await click("Wide picture still 4.png")
        let toneNow = await model.pictures.tone(of: film("Northbound"))
        check(film("Northbound").backdrop.map(Artwork.isKept) == true && film("Northbound").poster.map(Artwork.isKept) == true && kept().count == 2, "the wide one changes alone")
        check(tone?.page != toneNow?.page, "and the page takes its colour")
        check(beside() == before, "nothing in the film's folder changed")

        // One of their own, one that isn't a picture, and the original again.
        model.artwork?.kind = .poster
        model.artwork?.take(demo.appendingPathComponent("Mine/My poster.png"))
        await until { model.artwork?.busy == nil && model.artwork?.choice?.origin?.hasSuffix("My poster.png") == true }
        await pause(0.5)
        check(inUse() == ["Your picture, used now"] && kept().count == 2, "one from elsewhere on the Mac; the copy before it is gone: \(inUse()) \(kept().count)")
        let mine = film("Northbound").poster
        model.artwork?.take(demo.appendingPathComponent("Mine/Broken.jpg"))
        await until { model.artwork?.busy == nil }
        await pause(0.4)
        check(thing("Tunnel can’t read “Broken.jpg” as a picture.") != nil && film("Northbound").poster == mine, "a file that isn't a picture says so, and changes nothing")
        await click("Original poster")
        check(film("Northbound").poster == folder.appendingPathComponent("poster.jpg") && inUse() == ["Original poster, used now"] && kept().count == 1, "one click puts the original back: \(film("Northbound").poster?.path ?? "nothing")")
        check(files("Northbound").allSatisfy { $0.chosenArt[.poster] == nil && $0.chosenArt[.wide] != nil }, "and leaves the wide one")

        // Online.
        model.tmdbOn = true
        await until { model.artwork?.online == .here }
        await pause(0.8)
        check(thing("Poster 1 from TMDB") != nil, "the first of them are in sight under the others")
        await scrollDown()
        let order = things().filter { $0.label.hasSuffix("from TMDB") }.map(\.label)
        check(model.artwork?.fromTMDB[.poster]?.map(\.language) == ["en", "en", "en", "en", "en", nil, nil, "fr", "ja"] && model.artwork?.fromTMDB[.wide]?.prefix(4).allSatisfy { $0.language == nil } == true,
              "TMDB's: posters in the viewer's language first, wide ones without words first")
        check(order.count == 9, "all of them are there: \(order)")
        check(film("Northbound").poster == folder.appendingPathComponent("poster.jpg"), "the folder's poster still goes first by itself")
        await click("Poster 2 from TMDB")
        check(film("Northbound").poster?.lastPathComponent == "chosen-13-poster.jpg" && inUse() == ["Poster 2 from TMDB, used now"], "a click puts one of them there: \(film("Northbound").poster?.lastPathComponent ?? "")")

        // By keyboard.
        await press(down)
        check(model.artwork?.ring == "art-tmdb-/13-poster.jpg", "the first arrow key begins at the one in use (\(model.artwork?.ring ?? "nothing"))")
        await press(right, down)
        check(model.artwork?.ring == "art-tmdb-/10-poster.jpg", "down goes a row on (\(model.artwork?.ring ?? "nothing"))")
        await press(left, left, up, left, left, left)
        check(model.artwork?.ring == "art-tmdb-/12-poster.jpg", "and up and left back to the first (\(model.artwork?.ring ?? "nothing"))")
        await press(enter)
        await until { model.artwork?.busy == nil }
        check(film("Northbound").poster?.lastPathComponent == "chosen-12-poster.jpg" && chosenOnline() == ["chosen-12-poster.jpg"], "Return chooses: \(chosenOnline())")
        for _ in 0..<8 where model.artwork?.ring != "art-poster" { await press(up) }
        await press(right, enter)
        check(model.artwork?.kind == .wide && model.artwork?.ring == "art-wide", "the two kinds are reached too")
        await press(escape)
        await pause(0.8)
        check(model.artwork == nil && window.attachedSheet == nil && model.pages.count == 1, "Escape closes it, and only it")

        // One TMDB has lost, and one from the right-click menu's film without anything of its own.
        await until { film("Paper Moons").poster != nil }
        let found = film("Paper Moons").poster
        model.artwork = ArtworkPage(model: model, entry: film("Paper Moons"))
        await until { model.artwork?.online == .here }
        await pause(0.8)
        check(found?.lastPathComponent == "102-poster.jpg" && inUse() == ["Original poster, used now"], "without one of its own, the original is TMDB's: \(found?.lastPathComponent ?? "nothing")")
        await click("Poster 5 from TMDB")
        check(thing("TMDB can’t be reached") != nil && film("Paper Moons").poster == found, "one that doesn't come changes nothing, and says so")
        await click("Poster 3 from TMDB")
        await click("Done")
        await pause(0.6)
        check(film("Paper Moons").poster?.lastPathComponent == "chosen-15-poster.jpg" && window.attachedSheet == nil, "another one does")

        // Six months on, it's fetched again; another title's pictures don't count.
        let old = Date(timeIntervalSinceNow: -TMDB.keepFor - 86_400), file = TMDB.pictures.appendingPathComponent("chosen-15-poster.jpg")
        try? FileManager.default.setAttributes([.modificationDate: old], ofItemAtPath: file.path)
        await withCheckedContinuation { done in model.forgetOldTMDB { done.resume() } }
        await until { film("Paper Moons").poster?.lastPathComponent == "chosen-15-poster.jpg" }
        let made = (try? FileManager.default.attributesOfItem(atPath: file.path))?[.modificationDate] as? Date
        check(film("Paper Moons").poster?.lastPathComponent == "chosen-15-poster.jpg" && made.map { $0 > old + 86_400 } == true, "after six months it's fetched anew")
        _ = await model.setMatch(film("Paper Moons"), .chosen(103))
        await until { model.films.contains { $0.title == "Paper Moons Rising" } }
        check(film("Paper Moons Rising").poster?.lastPathComponent == "103-poster.jpg", "matched with another film, it gets that one's: \(film("Paper Moons Rising").poster?.lastPathComponent ?? "nothing")")
        _ = await model.setMatch(film("Paper Moons Rising"), .automatic)
        await until { model.films.contains { $0.title == "Paper Moons" && $0.poster?.lastPathComponent == "chosen-15-poster.jpg" } }
        check(film("Paper Moons").poster?.lastPathComponent == "chosen-15-poster.jpg", "and back, the choice is there still")

        // A show; and two films in one folder.
        model.section = .shows
        model.open(.show("The Cartographers"))
        await pause(1)
        model.artwork = ArtworkPage(model: model, entry: model.show(named: "The Cartographers")!.episodes[0])
        await until { model.artwork?.online == .here }
        await pause(0.6)
        await click("Poster 1 from TMDB")
        let episodes = files("The Cartographers")
        check(episodes.count == 4 && episodes.allSatisfy { $0.showPoster?.lastPathComponent == "chosen-12-poster.jpg" && $0.showBackdrop?.lastPathComponent == "fanart.jpg" }, "a show's is on all its episodes")
        await click("Done")
        await pause(0.6)
        model.artwork = ArtworkPage(model: model, entry: film("Golden Hour Diner"))
        await until { model.artwork?.beside.isEmpty == false }
        await pause(0.6)
        check(model.artwork?.beside.map(\.url.lastPathComponent) == ["Golden Hour Diner (2023) other.jpg"], "in a folder with other films, only what has its name")
        check(thing("TMDB doesn’t know which film this is.") != nil, "a film TMDB doesn't know says so")
        await press(down, down)
        check(model.artwork?.ring == "art-online", "and what to do about it is reached by keyboard (\(model.artwork?.ring ?? "nothing"))")
        await press(enter)
        await pause(0.8)
        check(model.artwork == nil && model.fixing?.title == "Golden Hour Diner" && window.attachedSheet != nil, "and leads to Fix the Match")
        model.fixing = nil
        await pause(0.6)

        // Switched off, and everything of TMDB's gone: the viewer's own stay.
        model.tmdbOn = false
        await withCheckedContinuation { done in model.forgetTMDB { done.resume() } }
        await pause(0.4)
        check(film("Northbound").poster == folder.appendingPathComponent("poster.jpg") && film("Northbound").backdrop.map(Artwork.isKept) == true && film("Paper Moons").poster == nil,
              "without TMDB its pictures go, and the viewer's own stay")
        check(beside() == before, "and the film's folder is as it was")
        (TMDB.standIn, TMDB.standInPictures) = (nil, nil)
        SelfTest.finish()
    }
}
