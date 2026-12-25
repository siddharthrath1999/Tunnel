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
            ["id": id, "title": title, "release_date": date, "overview": "The story of \(title), \(date.prefix(4)).", "vote_count": votes, "poster_path": "/\(id).jpg"]
        }
        func show(_ id: Int, _ name: String, _ date: String, _ votes: Int) -> [String: Any] {
            ["id": id, "name": name, "first_air_date": date, "overview": "The story of \(name), \(date.prefix(4)).", "vote_count": votes, "poster_path": "/\(id).jpg"]
        }
        let films = [film(348, "Alien", "1979-05-25", 9000), film(8077, "Alien³", "1992-05-22", 5000),
                     film(1640, "Crash", "2005-05-06", 3000), film(884, "Crash", "1996-07-17", 1000)]
        let shows = [show(2316, "The Office", "2005-03-24", 4000), show(2996, "The Office (UK)", "2001-07-09", 900)]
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
        if parts.count == 4 { return ["episodes": [["episode_number": 1, "name": "\(parts[1]) one"], ["episode_number": 2, "name": "\(parts[1]) two"]]] }
        guard let item = (parts[0] == "movie" ? films : shows).first(where: { $0["id"] as? Int == Int(parts[1]) }) else { throw URLError(.badServerResponse) }
        return item.merging(["genres": [["name": "Drama"]]]) { a, _ in a }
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
        for name in ["Alien.mkv", "Crash.mkv", "The Office/The.Office.S01E01.mkv", "The Office/The.Office.S01E02.mkv"] {
            let file = folder.appendingPathComponent(name)
            try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? FileManager.default.copyItem(at: testdata.appendingPathComponent("tmdb/Qzxv Lumbering Teapot (2031).mkv"), to: file)
        }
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

            // 1. Asking comes to an end: after an older version's answers, and without the internet.
            await withCheckedContinuation { done in model.forgetCreditsForTests { done.resume() } }
            var before = log.paths.count
            model.reload()
            await pause(3)
            SelfTest.check(log.paths.count - before == 4, "films matched by a version before 1.1 are asked about once more, not over and over (\(log.paths.count - before) questions in 3 s)")
            log.isAway = true
            before = log.paths.count
            await withCheckedContinuation { done in model.forgetTMDB { done.resume() } }
            await pause(3)
            SelfTest.check(log.paths.count - before == 1, "without the internet Tunnel asks once, then waits (\(log.paths.count - before) questions in 3 s)")
            log.isAway = false
            model.retryOnline()
            await settle()
            SelfTest.check(film("Alien.mkv")?.poster != nil && film("Crash.mkv")?.poster != nil, "Try Again brings everything back at once")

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
                           && film("Alien.mkv").flatMap { PlayerModel.chosenTitle?($0.url) } == "Alien³" && film("Crash.mkv").flatMap { PlayerModel.chosenTitle?($0.url) } == "Crash",
                           "a film matched to another title takes that title and year, in the player too")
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

            // 7. Switched off: nothing goes out.
            model.tmdbOn = false
            before = log.paths.count
            await scan()
            if let crash = film("Crash.mkv") { shoot(FixMatchView(model: model, entry: crash), "off") }
            await pause(1.5)
            SelfTest.check(log.paths.count == before, "with online details switched off, nothing is asked")
            try? FileManager.default.removeItem(at: folder)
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
