// TUNNEL_SELFTEST=library TUNNEL_PROBE=match: posters and details from TMDB, and putting a wrong
// match right ("Fix the Match…"), with a stand-in for TMDB, so nothing goes online. Works while the
// screen is locked. TUNNEL_SHOTS=<folder> keeps pictures of the sheet.
import AppKit
import SwiftUI

@MainActor
enum MatchTest {
    /// What the stand-in was asked.
    private final class Log: @unchecked Sendable {
        private let lock = NSLock()
        private var asked: [String] = []
        private var away = false
        var paths: [String] { lock.withLock { asked } }
        var isAway: Bool { get { lock.withLock { away } } set { lock.withLock { away = newValue } } }
        func note(_ path: String) { lock.withLock { asked.append(path) } }
    }

    private nonisolated static func answer(_ path: String, _ query: [String: String]) throws -> [String: Any] {
        func film(_ id: Int, _ title: String, _ date: String, _ votes: Int) -> [String: Any] {
            ["id": id, "title": title, "release_date": date, "overview": "The story of \(title), \(date.prefix(4)).", "vote_count": votes, "poster_path": "/\(id).jpg",
             "vote_average": 8.2, "belongs_to_collection": ["id": 9, "name": "Quiet Ships Collection"],
             "credits": ["crew": [["id": 71, "name": "Noor Vance", "job": "Director", "profile_path": "/71.jpg"], ["id": 72, "name": "Someone Else", "job": "Editor"]],
                         "cast": [["id": 73, "name": "Bea Lunde", "character": "The Pilot", "order": 1], ["id": 71, "name": "Noor Vance", "character": "The Voice", "order": 0]]]]
        }
        func show(_ id: Int, _ name: String, _ date: String, _ votes: Int) -> [String: Any] {
            ["id": id, "name": name, "first_air_date": date, "overview": "The story of \(name), \(date.prefix(4)).", "vote_count": votes, "poster_path": "/\(id).jpg"]
        }
        let films = [film(348, "Alien", "1979-05-25", 9000), film(8077, "Alien³", "1992-05-22", 5000),
                     film(1640, "Crash", "2005-05-06", 3000), film(884, "Crash", "1996-07-17", 1000), film(55, "Tide: Part Two", "2020-01-02", 5),
                     film(61, "Grey Coast: The Making Of", "2016-03-01", 0), film(62, "Grey Coast", "2017-02-01", 9000), film(63, "Harbour Lanterns", "2014-02-01", 800),
                     film(64, "The Keepers' Daughter: Part 2", "2011-07-07", 15000), film(65, "Copper Sky", "2011-03-04", 16000),
                     film(66, "Night Tide 2071", "2017-10-04", 6000), film(67, "Paper Queen 1984", "2020-12-16", 7000), film(68, "Paper Queen", "2017-05-30", 21000)]
        let shows = [show(2316, "The Office", "2005-03-24", 4000), show(2996, "The Office (UK)", "2001-07-09", 900),
                     show(4001, "Long Pier", "2010-01-01", 300), show(4002, "Long Pier Nights", "2014-01-01", 40),
                     show(4003, "Grand Pier Nights", "2016-01-01", 700),
                     show(4004, "Low Harbour", "2005-01-01", 900), show(4005, "Low Harbour 1992: The Long Storm", "2020-10-09", 300)]
        let parts = path.split(separator: "/").map(String.init)
        if parts[0] == "search" {
            let wanted = TMDB.normalized(query["query"] ?? "")
            let all = parts[1] == "movie" ? films : shows
            let year = query["year"] ?? query["first_air_date_year"]
            return ["results": all.filter { item in
                TMDB.normalized((item["title"] ?? item["name"]) as! String).hasPrefix(wanted)
                    && (year == nil || ((item["release_date"] ?? item["first_air_date"]) as! String).hasPrefix(year!))
            }]
        }
        if parts[0] == "discover" { // the best known of a year
            let year = query["primary_release_year"] ?? query["first_air_date_year"] ?? "none"
            return ["results": (parts[1] == "movie" ? films : shows).filter { (($0["release_date"] ?? $0["first_air_date"]) as! String).hasPrefix(year) }
                .sorted { $0["vote_count"] as! Int > $1["vote_count"] as! Int }]
        }
        if parts.count == 4 { return ["episodes": [["episode_number": 1, "name": "\(parts[1]) one", "overview": "What happens in \(parts[1]) one.", "still_path": "/still1.jpg"],
                                                       ["episode_number": 2, "name": "\(parts[1]) two", "still_path": "/still2.jpg"]]] }
        guard let item = (parts[0] == "movie" ? films : shows).first(where: { $0["id"] as? Int == Int(parts[1]) }) else { throw URLError(.badServerResponse) }
        let imdb = ["imdb_id": "tt\(9_000_000 + (item["id"] as! Int))"]
        return item.merging(parts[0] == "movie" ? imdb : query["append_to_response"]?.contains("external_ids") == true ? ["external_ids": imdb] : [:]) { a, _ in a }
            .merging(["genres": [["name": "Drama"]]]) { a, _ in a }
    }

    static func run(_ controller: LibraryWindowController) {
        let model = controller.model, log = Log()
        try? FileManager.default.removeItem(at: TMDB.pictures)
        TMDB.standIn = { path, query in
            log.note(path + (query["query"].map { " " + $0 } ?? ""))
            if log.isAway { throw URLError(.notConnectedToInternet) }
            return try answer(path, query)
        }
        TMDB.standInPicture = picture()
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("tunnel-match-\(UUID().uuidString)")
        let testdata = Bundle.main.bundleURL.deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("testdata")
        for name in ["Alien.mkv", "Crash.mkv", "Tide - Part Two.mkv", "The Office/The.Office.S01E01.mkv", "The Office/The.Office.S01E02.mkv"] {
            let file = folder.appendingPathComponent(name)
            try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? FileManager.default.copyItem(at: testdata.appendingPathComponent("tmdb/Qzxv Lumbering Teapot (2031).mkv"), to: file)
        }
        // (The second episode is in the cloud.)
        setxattr(folder.appendingPathComponent("The Office/The.Office.S01E02.mkv").path, "app.tunnel.pretend-away", "1", 1, 0, 0)
        func film(_ file: String) -> LibraryEntry? { model.films.first { $0.url.lastPathComponent == file } }
        func episodes() -> [LibraryEntry] { model.entries.filter { $0.episode != nil } }
        func kept(_ id: Int) -> Bool { FileManager.default.fileExists(atPath: TMDB.pictures.appendingPathComponent("\(id)-poster.jpg").path) }
        func pause(_ seconds: Double) async { try? await Task.sleep(for: .seconds(seconds)) }
        func settle() async {
            await pause(0.4)
            for _ in 0..<100 where model.tmdbActivity != nil { await pause(0.1) }
            await pause(0.4)
        }
        func scan() async { await withCheckedContinuation { done in model.refresh { done.resume() } } }

        Task { @MainActor in
            await pause(1)
            model.tmdbOn = true
            await withCheckedContinuation { done in model.addFolders([folder]) { done.resume() } }
            await settle()
            SelfTest.check(film("Alien.mkv")?.year == 1979 && film("Crash.mkv")?.year == 2005 && model.shows.first?.name == "The Office" && model.shows.first?.episodes.first?.year == 2005,
                           "films and a show find their details by name; “Crash” gets the better known of the two")
            let asked = log.paths
            SelfTest.check(Set(asked).count == asked.count, "each title is asked about once (\(asked.count) questions)")

            for _ in 0..<30 where episodes().allSatisfy({ $0.thumb == nil }) { await pause(0.1) }
            let near = episodes().first { !$0.isFar }, far = episodes().first(where: \.isFar)
            SelfTest.check(far?.thumb.map { $0.path.hasPrefix(TMDB.pictures.path) && FileManager.default.fileExists(atPath: $0.path) } == true && near?.thumb == nil && near?.still == nil,
                           "an episode in the cloud gets TMDB's picture of it (\(far?.thumb?.lastPathComponent ?? "none")); one on this Mac needs none")

            // What the pages say about them (D75).
            let alien = film("Alien.mkv"), tide = film("Tide - Part Two.mkv")
            SelfTest.check(alien?.info.scores == [Score(site: .tmdb, hundredths: 82)] && tide?.info.scores == [], "a film gets TMDB's score, but not one that only five people gave")
            SelfTest.check(alien?.info.directors.map(\.name) == ["Noor Vance"] && alien?.info.cast.map(\.role) == ["The Voice", "The Pilot"], "its director and cast, in TMDB's order")
            SelfTest.check(alien?.info.directors.first?.picture != nil && alien?.info.cast.last?.picture == nil, "photos are fetched with the rest, for those TMDB has one of")
            SelfTest.check(tide?.title == "Tide: Part Two", "a title a file's name can't hold is written as it should be (\(tide?.title ?? "none"))")
            SelfTest.check(alien.map { Set(model.series(of: $0).map(\.title)) } == ["Crash", "Tide: Part Two"] && alien?.info.series == "Quiet Ships", "the others of its series in the library come with it")
            let noor = model.people(named: "noor").first
            SelfTest.check(noor?.titles.count == 3 && noor?.titles.first?.role == "Director, The Voice", "a person's page holds everything here they made or played in (\(noor?.titles.first?.role ?? "none"))")
            model.searchText = "lunde"
            SelfTest.check(model.searchResults.count == 3, "searching for an actor finds their films")
            model.searchText = ""
            SelfTest.check(model.shows.first?.episodes.first?.plot == "What happens in 2316 one.", "an episode gets its own story")

            // 1. Asking comes to an end: after an older version's answers, and without the internet.
            await withCheckedContinuation { done in model.forgetCreditsForTests { done.resume() } }
            var before = log.paths.count
            model.reload()
            await pause(3)
            SelfTest.check(log.paths.count - before == 5, "titles found by an older version are asked about once more, not over and over (\(log.paths.count - before) questions in 3 s)")
            log.isAway = true
            before = log.paths.count
            await withCheckedContinuation { done in model.forgetTMDB { done.resume() } }
            await pause(3)
            SelfTest.check(log.paths.count - before == 1, "without the internet Tunnel asks once, then waits (\(log.paths.count - before) questions in 3 s)")
            (model.section, model.pages) = (.shows, [.show("The Office")])
            await pause(1)
            @MainActor func pageSays() async -> [String] { // (SwiftUI only tells once it was asked)
                _ = MouseTest.things(in: controller.window!)
                await pause(0.6)
                return MouseTest.things(in: controller.window!).map(\.label)
            }
            let bareWords = await pageSays()
            log.isAway = false
            model.retryOnline()
            await settle()
            SelfTest.check(film("Alien.mkv")?.poster != nil && film("Crash.mkv")?.poster != nil, "Try Again brings everything back at once")
            let words = await pageSays()
            func tells(_ words: [String]) -> Bool { words.contains { $0.contains("The story of The Office") } }
            SelfTest.check(!tells(bareWords) && tells(words),
                           "a show's page that was open while its details came shows them")
            (model.section, model.pages) = (.home, [])

            // 2. Looking a title up.
            let byName = (try? await TMDB.search(.movie, "crash")) ?? [], byYear = (try? await TMDB.search(.movie, "Crash (1996)")) ?? []
            SelfTest.check(byName.map(\.id) == [1640, 884] && byYear.first?.id == 884, "both films called “Crash” come up, and a year puts its film first")

            // 3. Another film.
            guard let crash = film("Crash.mkv") else { return SelfTest.finish() }
            shoot(FixMatchView(model: model, entry: crash), "film")
            await pause(1.5)
            log.isAway = true
            let failed = await model.setMatch(crash, .chosen(884))
            SelfTest.check(!failed && film("Crash.mkv")?.year == 2005 && film("Crash.mkv")?.match == .automatic, "without the internet a choice changes nothing, and says so")
            log.isAway = false
            let fixed = await model.setMatch(crash, .chosen(884))
            @MainActor func isRight() -> Bool {
                let now = film("Crash.mkv")
                return now?.year == 1996 && now?.plot == "The story of Crash, 1996." && now?.poster?.lastPathComponent == "884-poster.jpg" && now?.match == .chosen(884)
            }
            SelfTest.check(fixed && isRight(), "choosing the other film changes its year, story and poster")
            SelfTest.check(kept(884) && !kept(1640), "the wrong film's poster is deleted")
            await scan()
            await settle()
            SelfTest.check(isRight(), "the choice stays after the folder is looked through again")
            await withCheckedContinuation { done in model.ageTMDBForTests(by: TMDB.keepFor + 24 * 3600) { done.resume() } }
            await withCheckedContinuation { done in model.forgetOldTMDB { done.resume() } }
            await settle()
            SelfTest.check(isRight(), "and after six months, when everything is asked about afresh")
            await withCheckedContinuation { done in model.forgetTMDB { done.resume() } }
            await settle()
            SelfTest.check(isRight(), "and after Remove Everything Fetched Online")

            // 4. Another title altogether: the film takes its name.
            if let alien = film("Alien.mkv") { _ = await model.setMatch(alien, .chosen(8077)) }
            SelfTest.check(film("Alien.mkv")?.title == "Alien³" && film("Alien.mkv")?.detail == "1992"
                           && film("Alien.mkv").flatMap { PlayerModel.chosenTitle?($0.url)?.title } == "Alien³" && film("Crash.mkv").flatMap { PlayerModel.chosenTitle?($0.url)?.title } == "Crash",
                           "a film matched to another title takes that title and year, in the player too")
            SelfTest.check(film("Alien.mkv")?.imdb == "tt9008077" && film("The.Office.S01E01.mkv") == nil && model.shows.first { $0.name.hasPrefix("The Office") }?.episodes.allSatisfy { $0.imdb == "tt9002316" } == true,
                           "and IMDb's number for that one, as a show's episodes have the show's (\(film("Alien.mkv")?.imdb ?? "none"))")
            before = log.paths.count
            model.reload()
            await settle()
            SelfTest.check(log.paths.count == before, "a chosen film isn't asked about again")

            // 5. A show: its page follows it to its new name.
            guard let first = episodes().first else { return SelfTest.finish() }
            model.section = .shows
            model.pages = [.show("The Office")]
            _ = await model.setMatch(first, .chosen(2996))
            let show = model.shows.first
            SelfTest.check(model.shows.count == 1 && show?.name == "The Office (UK)" && show?.episodes.count == 2 && show?.episodes.first?.detail == "S1 · E1  2996 one",
                           "a show chosen by hand changes its name and its episodes' titles, all together")
            SelfTest.check(model.pages == [.show("The Office (UK)")], "its open page stays open under the new name")
            shoot(FixMatchView(model: model, entry: show!.episodes[0]), "show")
            await pause(1.5)

            // 6. None at all, then back.
            if let crash = film("Crash.mkv") { _ = await model.setMatch(crash, .none) }
            await settle()
            let bare = film("Crash.mkv")
            SelfTest.check(bare?.poster == nil && bare?.plot == nil && bare?.year == nil && bare?.title == "Crash" && !kept(884), "“Use No Match” leaves only what the file says, and asks nothing more")
            if let crash = film("Crash.mkv") { _ = await model.setMatch(crash, .automatic) }
            await settle()
            SelfTest.check(film("Crash.mkv")?.year == 2005 && film("Crash.mkv")?.match == .automatic, "“Match Automatically” takes the choice back")

            // 7. Other sites' scores, with the viewer's own key.
            let scores = Log()
            MDBList.standIn = { path, body, key in
                scores.note(path + " " + ((body?["ids"] as? [Int])?.sorted().map(String.init).joined(separator: ",") ?? ""))
                guard key == "right" else { throw MDBList.Problem.wrongKey }
                return (body?["ids"] as? [Int] ?? []).map { id -> [String: Any] in
                    ["id": id, "ids": ["tmdb": id], "ratings": [["source": "tomatoes", "value": 94, "score": 94], ["source": "imdb", "value": 8.3, "score": 83, "votes": 900],
                                                                ["source": "letterboxd", "value": 4.1], ["source": "metacritic", "value": NSNull(), "score": NSNull()], ["source": "somewhere", "score": 50]]]
                }
            }
            let refused = await model.useScoresKey("wrong")
            SelfTest.check(refused != nil && model.scoresKey == nil && MDBList.savedKey() == nil, "a key MDBList doesn't know is refused, and not kept")
            let accepted = await model.useScoresKey("right")
            await pause(1.5)
            SelfTest.check(accepted == nil && film("Crash.mkv")?.info.scores.map(\.text) == ["8.3", "94%", "4.1", "8.2"],
                           "with a good key IMDb's score comes first, then the others (\(film("Crash.mkv")?.info.scores.map(\.text).joined(separator: ", ") ?? "none"))")
            SelfTest.check(model.shows.first?.episodes.first?.info.scores.first?.site == .imdb, "shows get theirs too")
            SelfTest.check(scores.paths == ["user ", "user ", scores.paths.dropFirst(2).first { $0.hasPrefix("tmdb/movie") } ?? "", "tmdb/show 2996"].sorted(by: { a, b in (scores.paths.firstIndex(of: a) ?? 0) < (scores.paths.firstIndex(of: b) ?? 0) }),
                           "one question for all films and one for all shows (\(scores.paths.dropFirst(2).joined(separator: "; ")))")
            let askedForScores = scores.paths.count
            await scan()
            await pause(1)
            SelfTest.check(scores.paths.count == askedForScores, "and they aren't asked for again within the week")
            model.removeScoresKey()
            await pause(1)
            SelfTest.check(film("Crash.mkv")?.info.scores.map(\.site) == [.tmdb] && MDBList.savedKey() == nil, "removing the key removes the scores that came with it")

            // 8. Names as people write them (D100), and what an older Tunnel made of them.
            let untidy = folder.deletingLastPathComponent().appendingPathComponent("tunnel-names-\(UUID().uuidString)")
            for name in ["Long Pier Season 1 /S01E01.mkv", "Long Pier Season 1 /S01E02.mkv", "Harbour Lantrens.mkv", "Grey Coast (2016)/Grey Coast (2016).mkv"] {
                let file = untidy.appendingPathComponent(name)
                try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
                try? FileManager.default.copyItem(at: testdata.appendingPathComponent("tmdb/Qzxv Lumbering Teapot (2031).mkv"), to: file)
            }
            try? Data(count: 900).write(to: untidy.appendingPathComponent("Grey Coast (2016)/Sample.mkv"))
            await withCheckedContinuation { done in model.addFolders([untidy]) { done.resume() } }
            await settle()
            let coast = film("Grey Coast (2016).mkv"), lanterns = film("Harbour Lantrens.mkv")
            SelfTest.check(lanterns?.title == "Harbour Lanterns" && lanterns?.poster != nil, "a misspelt title finds its film, and is written as it should be (\(lanterns?.title ?? "none"))")
            SelfTest.check(coast?.year == 2017 && coast?.tmdbID == 62, "a year that's one off finds the film people know, not an unknown one from that year")
            SelfTest.check(film("Sample.mkv") == nil, "the sample beside a film isn't a film of its own")
            let pier = model.shows.first { $0.name == "Long Pier" }
            SelfTest.check(pier?.episodes.count == 2, "a “Season 1” folder isn't part of its show's name (\(model.shows.map(\.name).joined(separator: ", ")))")
            // The viewer's choice, and a wrong match, as 1.7 kept them.
            if let episode = pier?.episodes.first { _ = await model.setMatch(episode, .chosen(4002)) }
            await withCheckedContinuation { done in
                model.changeForTests(["UPDATE matches SET key = 'tv|long pier season 1|0' WHERE key = 'tv|long pier|0'",
                                      "UPDATE tmdb SET key = 'tv|long pier season 1|0' WHERE key = 'tv|long pier|0'",
                                      "UPDATE tmdb SET json = json_set(json_remove(json, '$.matcher'), '$.id', 61, '$.title', 'Grey Coast: The Making Of', '$.year', 2016) WHERE key = 'movie|grey coast|2016'"]) { done.resume() }
            }
            log.isAway = true
            await withCheckedContinuation { done in model.readNamesAfresh { done.resume() } }
            await withCheckedContinuation { done in model.reload { done.resume() } }
            let followed = model.shows.first { $0.name == "Long Pier Nights" }
            SelfTest.check(followed?.episodes.count == 2 && followed?.episodes.first?.match == .chosen(4002) && followed?.episodes.first?.showPoster != nil,
                           "a match made by hand follows its show to its better name, without the internet")
            await settle()
            log.isAway = false
            // Another season comes later.
            let second = untidy.appendingPathComponent("Long Pier Season 2/EP.01.mkv")
            try? FileManager.default.createDirectory(at: second.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? FileManager.default.copyItem(at: testdata.appendingPathComponent("tmdb/Qzxv Lumbering Teapot (2031).mkv"), to: second)
            before = log.paths.count
            await scan()
            model.retryOnline()
            await settle()
            SelfTest.check(film("Grey Coast (2016).mkv")?.tmdbID == 62, "a wrong match an older Tunnel made is looked for once more, and put right")
            let both = model.shows.first { $0.name == "Long Pier Nights" }?.episodes
            SelfTest.check(both?.map(\.detail) == ["S1 · E1  4002 one", "S1 · E2  4002 two", "S2 · E1  4002 one"], "a new season joins its show with its episodes' titles, and the others keep theirs (\(both?.compactMap(\.detail).joined(separator: ", ") ?? "none"))")
            before = log.paths.count
            model.reload()
            await settle()
            SelfTest.check(log.paths.count == before, "and nothing is asked about again after that (\(log.paths.count - before) questions)")

            // 9. Needs a Look (D102): what nobody clearly knew, with a guess, on a page of its own.
            let puzzling = FileManager.default.temporaryDirectory.appendingPathComponent("tunnel-match-\(UUID().uuidString)")
            for name in ["Keepers 7 Part 2 (2011).mkv", "Zzyqv Wvx.mkv", "Zzyqv Holiday.mkv", "Grand Pier Stories/Grand.Pier.Stories.S01E01.mkv", "Grand Pier Stories/Grand.Pier.Stories.S01E02.mkv"] {
                let file = puzzling.appendingPathComponent(name)
                try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
                try? FileManager.default.copyItem(at: testdata.appendingPathComponent("tmdb/Qzxv Lumbering Teapot (2031).mkv"), to: file)
            }
            await withCheckedContinuation { done in model.addFolders([puzzling]) { done.resume() } }
            await settle()
            @MainActor func look(_ name: String) -> Unplaced? { model.needsALook.first { $0.name == name } }
            @MainActor func answer(_ name: String) -> Unplaced.Answer.Kind? { model.lookRows.first { $0.name == name }.flatMap { model.answers[$0.id]?.kind } }
            SelfTest.check(model.needsALook.map(\.name) == ["Grand Pier Stories", "Keepers 7 Part 2", "Zzyqv Holiday", "Zzyqv Wvx"],
                           "titles nobody clearly knew wait on one page, those with a guess first (\(model.needsALook.map(\.name).joined(separator: ", ")))")
            SelfTest.check(look("Keepers 7 Part 2")?.guesses.first?.id == 64 && look("Grand Pier Stories")?.guesses.first?.id == 4003 && look("Zzyqv Wvx")?.guesses == [],
                           "a film named another way gets its real name as a guess, a show too, and nonsense gets none (\(model.needsALook.map { $0.guesses.map(\.titled).joined(separator: " or ") }.joined(separator: "; ")))")
            SelfTest.check(look("Grand Pier Stories")?.entries.count == 2 && film("Keepers 7 Part 2 (2011).mkv")?.poster == nil, "a show is one row, and a guess changes nothing by itself")
            before = log.paths.count
            model.reload()
            await settle()
            SelfTest.check(log.paths.count == before, "they aren't asked about again")

            model.choose(.needsALook)
            shoot(NeedsALookView(model: model).frame(width: 1000, height: 900), "look")
            log.isAway = true
            if let item = look("Grand Pier Stories") { model.sayYes(item, to: item.guesses[0]) }
            await settle()
            SelfTest.check(answer("Grand Pier Stories") == .failed && look("Grand Pier Stories") != nil, "without the internet, yes changes nothing and says so")
            log.isAway = false
            // The moment its row says "In its place", the library has the new title: the row looks no second time.
            var onRow = "nothing"
            if let item = look("Grand Pier Stories") {
                model.sayYes(item, to: item.guesses[0])
                for _ in 0..<400 {
                    if case .placed = answer("Grand Pier Stories") { onRow = model.entry(item.entry.id)?.title ?? "nothing"; break }
                    await withCheckedContinuation { done in withObservationTracking { _ = model.answers } onChange: { Task { @MainActor in done.resume() } } }
                }
            }
            SelfTest.check(onRow == "Grand Pier Nights", "its row has the new title as soon as it says so (\(onRow))")
            await settle()
            let nights = model.shows.first { $0.name == "Grand Pier Nights" }
            SelfTest.check(nights?.episodes.count == 2 && nights?.episodes.allSatisfy { $0.match == .chosen(4003) && $0.showPoster != nil } == true && look("Grand Pier Stories") == nil,
                           "one yes puts a whole show right")
            SelfTest.check(answer("Grand Pier Stories") == .placed("Grand Pier Nights (2016)") && model.lookRows.count == 4 && model.lookRows.first?.name == "Grand Pier Stories",
                           "its row stays where it was, to be taken back")
            before = log.paths.count
            if let item = model.lookRows.first { model.takeBack([item]) }
            await settle()
            SelfTest.check(look("Grand Pier Stories")?.guesses.first?.id == 4003 && answer("Grand Pier Stories") == nil && !model.shows.contains { $0.name == "Grand Pier Nights" } && log.paths.count == before,
                           "Undo puts it back on the list with its guess, and asks nothing (\(log.paths.count - before) questions)")

            model.leave(model.needsALook.filter { $0.guesses.isEmpty })
            await settle()
            SelfTest.check(model.needsALook.count == 2 && answer("Zzyqv Wvx") == .left && answer("Zzyqv Holiday") == .left && model.leftTogether.count == 2, "several are left as they are with one click")
            model.takeBack(model.leftTogether)
            await settle()
            SelfTest.check(model.needsALook.count == 4 && model.leftTogether.isEmpty, "and taken back with one")
            if let item = look("Zzyqv Wvx") { model.leave([item]) }
            if let item = look("Keepers 7 Part 2") { model.sayYes(item, to: item.guesses[0]) }
            await settle()
            model.choose(.films)
            await scan()
            await settle()
            SelfTest.check(model.needsALook.map(\.name) == ["Grand Pier Stories", "Zzyqv Holiday"] && model.lookRows.count == 2 && model.films.contains { $0.title == "The Keepers' Daughter: Part 2" && $0.year == 2011 },
                           "what was answered stays so, and leaves the page once the viewer does (\(model.needsALook.map(\.name).joined(separator: ", ")))")
            // A miss as 1.7 kept it, without a guess.
            await withCheckedContinuation { done in model.changeForTests(["UPDATE tmdb SET json = NULL WHERE key LIKE 'tv|grand pier stories%'"]) { done.resume() } }
            before = log.paths.count
            await withCheckedContinuation { done in model.reload { done.resume() } }
            await settle()
            let more = log.paths.count - before
            before = log.paths.count
            model.reload()
            await settle()
            SelfTest.check(more > 0 && log.paths.count == before && look("Grand Pier Stories")?.guesses.first?.id == 4003, "a title an older Tunnel missed is asked about once more, for a guess (\(more) questions, then none)")

            // 10. Titles with a year in them (issue 18).
            let years = FileManager.default.temporaryDirectory.appendingPathComponent("tunnel-match-\(UUID().uuidString)")
            for name in ["night.tide.2071.2160p.mkv", "Paper.Queen.1984.1080p.mkv", "Copper.Sky.2011.1080p.mkv", "Low Harbour 1992/Season 1/S01E01.mkv"] {
                let file = years.appendingPathComponent(name)
                try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
                try? FileManager.default.copyItem(at: testdata.appendingPathComponent("tmdb/Qzxv Lumbering Teapot (2031).mkv"), to: file)
            }
            before = log.paths.count
            await withCheckedContinuation { done in model.addFolders([years]) { done.resume() } }
            await settle()
            let tide2071 = film("night.tide.2071.2160p.mkv"), queen = film("Paper.Queen.1984.1080p.mkv"), sky = film("Copper.Sky.2011.1080p.mkv")
            let harbour = model.shows.first { $0.name.hasPrefix("Low Harbour") }
            SelfTest.check(tide2071?.title == "Night Tide 2071" && tide2071?.year == 2017, "a year still to come is part of a film's name (\(tide2071?.title ?? "none"), \(tide2071?.year ?? 0))")
            SelfTest.check(queen?.title == "Paper Queen 1984" && queen?.year == 2020, "a film with a year in its title is found by it (\(queen?.title ?? "none"), \(queen?.year ?? 0))")
            SelfTest.check(harbour?.name == "Low Harbour 1992: The Long Storm" && harbour?.episodes.first?.tmdbID == 4005, "a show with a year in its title isn't another one without it (\(harbour?.name ?? "none"))")
            SelfTest.check(sky?.tmdbID == 65 && !log.paths[before...].contains { $0.hasSuffix("Copper.Sky 2011") || $0.hasSuffix("Copper Sky 2011") }, "a film found by its title and year is asked about no other way")
            // What the viewer chose under the name 1.11.1 read, and a show it took for another.
            if let tide2071 { _ = await model.setMatch(tide2071, .chosen(61)) }
            await withCheckedContinuation { done in
                model.changeForTests(["UPDATE matches SET key = 'movie|night tide|2071' WHERE key = 'movie|night tide 2071|0'", "DELETE FROM tmdb WHERE key = 'movie|night tide 2071|0'",
                                      "UPDATE tmdb SET json = json_set(json, '$.matcher', 3, '$.id', 4004, '$.title', 'Low Harbour', '$.year', 2005) WHERE key = 'tv|low harbour|1992'"]) { done.resume() }
            }
            await withCheckedContinuation { done in model.readNamesAfresh { done.resume() } }
            await withCheckedContinuation { done in model.reload { done.resume() } }
            await settle()
            let followedFilm = film("night.tide.2071.2160p.mkv")
            SelfTest.check(followedFilm?.match == .chosen(61) && followedFilm?.tmdbID == 61, "a match made by hand follows a film to the name it's read by now (\(followedFilm.map { "\($0.match), \($0.title)" } ?? "not there"))")
            SelfTest.check(model.shows.contains { $0.name == "Low Harbour 1992: The Long Storm" } && !model.shows.contains { $0.name == "Low Harbour" }, "a show an older Tunnel took for another is looked for once more, and put right")

            // 11. Switched off: nothing goes out.
            model.tmdbOn = false
            before = log.paths.count
            await scan()
            if let crash = film("Crash.mkv") { shoot(FixMatchView(model: model, entry: crash), "off") }
            await pause(1.5)
            SelfTest.check(log.paths.count == before, "with online details switched off, nothing is asked")
            SelfTest.check(model.needsALook.isEmpty, "and nothing waits for a look, as nothing could be placed")
            try? FileManager.default.removeItem(at: puzzling)
            try? FileManager.default.removeItem(at: years)
            try? FileManager.default.removeItem(at: folder)
            try? FileManager.default.removeItem(at: untidy)
            SelfTest.finish()
        }
    }

    /// A plain picture to stand in for a poster.
    private static func picture() -> Data? {
        let image = NSImage(size: NSSize(width: 185, height: 278), flipped: false) { rect in
            NSGradient(starting: .systemOrange, ending: .black)?.draw(in: rect, angle: 60)
            return true
        }
        return image.tiffRepresentation.flatMap { NSBitmapImageRep(data: $0)?.representation(using: .jpeg, properties: [:]) }
    }

    /// Draws a view as it would look, in a window that never comes on screen (TUNNEL_SHOTS).
    private static func shoot(_ view: some View, _ name: String) {
        guard let folder = ProcessInfo.processInfo.environment["TUNNEL_SHOTS"] else { return }
        let host = NSHostingView(rootView: view.background(Color(white: 0.12)).environment(\.colorScheme, .dark))
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: host.fittingSize), styleMask: [.titled], backing: .buffered, defer: false)
        window.appearance = NSAppearance(named: .darkAqua)
        window.isReleasedWhenClosed = false
        window.contentView = host
        SelfTest.after(1.2) {
            if let bitmap = host.bitmapImageRepForCachingDisplay(in: host.bounds) {
                host.cacheDisplay(in: host.bounds, to: bitmap)
                try? bitmap.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: folder).appendingPathComponent("match-\(name).png"))
            }
            window.contentView = nil
        }
    }
}
