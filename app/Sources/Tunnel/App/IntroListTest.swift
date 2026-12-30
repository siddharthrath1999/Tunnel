// Skip Intro (D122): the rules that need no film, and IntroDB's list.
// TUNNEL_SELFTEST=library-demo TUNNEL_PROBE=intro-list TUNNEL_NO_CHAPTERS=1 TUNNEL_DEMO=testdata/demo
// TUNNEL_DEMO_MORE=testdata/episodes, in a corner of the screen (TUNNEL_SLOT), about a minute: an episode nobody knows
// the intro of is played from the library, its show's page asks about the list, once, and after a yes the episode has a
// Skip button that waits for the viewer. The list is a made-up one: IntroDB is never asked (TUNNEL_INTRODB=real only
// fetches the real one, and says how long looking in it takes).
import AppKit
import Compression
import CryptoKit

@MainActor
enum IntroListTest {
    // MARK: A pretend IntroDB

    private final class Pretend: @unchecked Sendable {
        private let lock = NSLock()
        private var list = Data(), sum = "", asked: [String] = [], isAway = false

        func serve(_ text: String, sum other: String? = nil, away: Bool = false) {
            let packed = IntroListTest.packed(Data(text.utf8))
            lock.withLock { (list, sum, isAway) = (packed, other ?? SHA256.hash(data: packed).map { String(format: "%02x", $0) }.joined(), away) }
        }
        var orders: [String] { lock.withLock { defer { asked = [] }; return asked } }
        func answer(_ file: String) throws -> Data {
            try lock.withLock {
                asked.append(file)
                if isAway { throw IntroList.Problem.unreachable }
                return file == "manifest.json" ? Data(#"{"schema_version": 1, "generated_at": "2026-12-30T04:00:00Z", "files": [{"name": "segments.csv.gz", "rows": 4, "bytes": \#(list.count), "sha256": "\#(sum)"}]}"#.utf8) : list
            }
        }
    }

    /// A .gz file, with a name in its beginning as gzip writes one.
    nonisolated private static func packed(_ text: Data) -> Data {
        var file = Data([0x1f, 0x8b, 8, 8, 0, 0, 0, 0, 0, 3]) + Data("segments.csv".utf8) + Data([0])
        if let filter = try? OutputFilter(.compress, using: .zlib, writingTo: { file.append($0 ?? Data()) }) {
            try? filter.write(text)
            try? filter.finalize()
        }
        return file + Data(count: 8) // (the check at the end isn't looked at: the whole file has its own)
    }

    nonisolated private static let head = "imdb_id,is_movie,season,episode,segment,start_ms,end_ms,confidence,submission_count,updated_at\n"
    nonisolated private static let made = head + """
        tt0000001,t,0,0,outro,5400000,5700000,1.000,1,2026-09-24T12:12:20Z
        tt0000001,t,0,0,post-credits,5500000,5560000,1.000,1,2026-09-24T12:12:20Z
        tt99999010,f,1,1,intro,40000,90000,1.000,1,2026-09-24T12:12:20Z
        tt9999901,f,1,1,intro,8000,23000,1.000,1,2026-09-24T12:12:20Z
        tt9999901,f,1,1,outro,95000,120000,1.000,1,2026-09-24T12:12:20Z
        tt9999901,f,1,1,recap,1000,7000,1.000,1,2026-09-24T12:12:20Z
        tt9999901,f,1,2,intro,30000,31000,1.000,1,2026-09-24T12:12:20Z
        tt9999901,f,2,1,intro,60000,50000,1.000,1,2026-09-24T12:12:20Z

        """

    // MARK: The rules

    static func rules() {
        let check = SelfTest.check
        // The list, unpacked and looked through.
        let text = Data(made.utf8), file = packed(text)
        check(IntroList.unpacked(file) == text, "a .gz file unpacks to what went in")
        var damaged = file
        for at in 40..<60 { damaged[at] ^= 0x5a }
        check(IntroList.unpacked(damaged) != text && IntroList.unpacked(Data("not a list".utf8)) == nil && IntroList.unpacked(Data()) == nil, "one that's damaged, or none at all, doesn't")
        func times(_ imdb: String, _ season: Int? = nil, _ episode: Int? = nil) -> IntroList.Times? { IntroList.times(of: imdb, season: season, episode: episode, in: text) }
        check(times("tt9999901", 1, 1) == .init(recap: 1...7, intro: 8...23, credits: 95...120), "an episode's recap, intro and credits: \(times("tt9999901", 1, 1).map { "\($0)" } ?? "none")")
        check(times("tt0000001") == .init(credits: 5400...5700, scenes: [5500...5560]), "a film's credits, and the scene after them")
        check(times("tt9999901", 1, 9) == nil && times("tt999990", 1, 1) == nil && times("tt9999901", 2, 1) == nil && times("9999901", 1, 1) == nil,
              "nothing for an episode it hasn't, half a number, or times that run backwards")
        let turned = Data("imdb_id,segment,episode,season,end_ms,start_ms\r\ntt0000001,intro,4,3,9000,2000\r\n".utf8)
        check(IntroList.times(of: "tt0000001", season: 3, episode: 4, in: turned) == .init(intro: 2...9), "its columns are found by their names")
        check(IntroList.times(of: "tt0000001", season: 3, episode: 4, in: Data("<html>".utf8)) == nil, "a page instead of a list says nothing")

        // Only what can be true of the file that's playing.
        check(times("tt9999901", 1, 1)?.fitting(120) == times("tt9999901", 1, 1), "times that fit are used")
        check(times("tt9999901", 1, 1)?.fitting(100) == nil, "none are, when some go past the end: it's another cut")
        check(times("tt9999901", 1, 2)?.fitting(120) == nil, "an intro of one second isn't one")
        check(IntroList.Times(intro: 700...760, credits: 300...900).fitting(1200) == nil, "nor is one in the second half, nor credits from the first")

        // IMDb's number, in names and files.
        for (place, episode, wanted) in [("Films/Northbound (2024) {imdb-tt1234567}/Northbound.mkv", false, "tt1234567"), ("Films/Northbound.2024.[TT12345678].mkv", false, "tt12345678"),
                                         ("Shows/Tide {imdb-tt7654321}/Season 1/Tide S01E01 [tt1111111].mkv", true, "tt7654321"), ("Films/Butt1234567.mkv", false, nil),
                                         ("Films/tt12.mkv", false, nil), ("Films/tt12345678901.mkv", false, nil)] as [(String, Bool, String?)] {
            check(IntroList.number(inPath: place, ofEpisode: episode) == wanted, "“\(place)”: \(wanted ?? "no number")")
        }
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("tunnel-imdb-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for (inside, wanted) in [(#"<uniqueid type="tmdb" default="true">77</uniqueid><uniqueid type="imdb">tt1234567</uniqueid>"#, "tt1234567"), ("<imdbid>tt7654321</imdbid>", "tt7654321"),
                                 ("<id>tt2222222</id>", "tt2222222"), ("<id>1234567</id>", nil)] as [(String, String?)] {
            let nfo = folder.appendingPathComponent("movie.nfo")
            try? Data("<movie><title>Slow Water</title>\(inside)</movie>".utf8).write(to: nfo)
            check(NFO.read(nfo)?.extra.imdb == wanted, "an NFO file with \(inside.prefix(24))…: \(wanted ?? "no number")")
        }

        // Chapters and Tunnel's own ears come first; what only the list says is marked.
        let list = times("tt9999901", 1, 1)
        func chapters(_ named: [(String, Double, Double)]) -> Markers? { Markers.from(chapters: named.map { Chapter(start: $0.1, end: $0.2, title: $0.0) }, duration: 120) }
        let alone = Markers.filling(nil, from: list, looked: false)
        check(alone?.intro == 8...23 && alone?.recap == 1...7 && alone?.credits == 95 && alone?.unsure == [.intro, .recap, .credits] && alone?.source == .list, "the list alone: all of it, unsure")
        let some = Markers.filling(chapters([("Intro", 10, 24)]), from: list, looked: false)
        check(some?.intro == 10...24 && some?.unsure == [.recap, .credits], "a file whose chapters name the intro keeps it")
        let clash = Markers.filling(chapters([("Intro", 2, 20)]), from: list, looked: false)
        check(clash?.recap == nil, "a recap that lies over the intro is left out")
        let heard = Markers.filling(Markers.merging(nil, IntroFinder.Found(intro: 7.5...22.5, credits: nil)), from: list, looked: false)
        check(heard?.intro == 7.5...22.5 && heard?.unsure == [.recap, .credits], "and so is one Tunnel heard")
        check(Markers.filling(nil, from: nil, looked: false) == nil && Markers.filling(some, from: nil, looked: false) == some, "without the list, nothing changes")

        // When two neighbours agree, and what's best when they don't.
        check(Listening.agree([10...70, 200...220, 11...70.5]) && !Listening.agree([10...70, 12...70]) && !Listening.agree([10...70]), "two that say the same, to a second and a half, are enough")
        check(Listening.best(of: [10...70, 200...220, 12...69, 11...71]) == 11...70 && Listening.best(of: []) == nil, "else the one most of them overlap with")
    }

    // MARK: The library and the player

    static func run(_ controller: LibraryWindowController) async {
        let check = SelfTest.check, model = controller.model, prefs = Preferences.shared, list = IntroList.shared
        func pause(_ seconds: Double) async { try? await Task.sleep(for: .seconds(seconds)) }
        func settled() async { for _ in 0..<100 where list.isFetching { await pause(0.05) } }
        if ProcessInfo.processInfo.environment["TUNNEL_INTRODB"] == "real" {
            list.use(true)
            for _ in 0..<600 where list.isFetching { await pause(0.1) }
            check(list.kept != nil, "IntroDB's own list came: \(list.state)")
            let clock = Date(), times = await Task.detached { IntroList.times(of: "tt0903747", season: 1, episode: 2) }.value
            print(String(format: "self-test: looked through in %.2f s: %@", Date().timeIntervalSince(clock), times.map { "\($0)" } ?? "nothing"))
            list.use(false)
            return SelfTest.finish()
        }
        let pretend = Pretend()
        IntroList.standIn = { try pretend.answer($0) }

        // Fetching: only after a yes, only when there's another, and only one that is what it says.
        list.refresh()
        check(!list.isFetching && pretend.orders.isEmpty, "before the viewer has answered, nothing is fetched")
        pretend.serve(made, away: true)
        list.use(true)
        await settled()
        check(list.kept == nil && list.state == "Couldn’t be fetched" && pretend.orders == ["manifest.json"], "without a connection it says so")
        list.refresh()
        check(!list.isFetching, "and it's left for an hour")
        pretend.serve(made, sum: String(repeating: "0", count: 64))
        list.use(true)
        await settled()
        check(list.kept == nil, "a list that isn't what IntroDB says it is isn't kept")
        pretend.serve("<html>Closed for today</html>")
        list.use(true)
        await settled()
        check(list.kept == nil, "nor is a page that isn't a list")
        _ = pretend.orders
        pretend.serve(made)
        list.use(true)
        await settled()
        check(list.kept != nil && list.state == "From " + Date(timeIntervalSince1970: 1_798_603_200).formatted(.dateTime.day().month(.abbreviated)) && pretend.orders == ["manifest.json", "segments.csv.gz"], "then it comes: \(list.state)")
        list.refresh(asked: true)
        check(!list.isFetching && pretend.orders.isEmpty, "and is left alone for a week")
        list.use(false)
        check(IntroList.times(of: "tt9999901", season: 1, episode: 1) == nil && list.kept == nil, "switched off, it's gone from the Mac")

        // An episode nobody knows the intro of.
        prefs.introList = nil
        prefs.skipIntros = true
        PosterTest.speak()
        guard let window = controller.window, let show = model.shows.first(where: { $0.name == "Harbour Lights" }), let episode = show.episodes.first(where: { $0.episode?.episode == 1 }) else {
            check(false, "Harbour Lights is in the library: \(model.shows.map(\.name))")
            return SelfTest.finish()
        }
        check(episode.imdb == "tt9999901", "its NFO file has the show's number (\(episode.imdb ?? "none"))")
        func button(_ label: String) -> MouseTest.Thing? { MouseTest.things(in: window).first { $0.label == label } }
        func click(_ label: String) async {
            guard let found = button(label) else { return check(false, "“\(label)” is there to click") }
            await MouseTest.click(NSPoint(x: found.frame.midX, y: found.frame.midY), in: window)
            await pause(1)
        }
        func player() -> PlayerWindowController? { NSApp.windows.filter(\.isVisible).compactMap { $0.windowController as? PlayerWindowController }.first }
        model.open(.show(show.name))
        await pause(1.5)
        check(button("Use the List") == nil, "a show's page asks nothing before there's a reason")
        ViewerMemory.forgetAllPlaces()
        model.play(episode)
        await NetworkTest.expect("the episode plays, and Tunnel has listened", within: 45) { player().map { $0.model.time > 1 && !$0.model.listening } ?? false }
        check(player()?.model.markers?.intro == nil, "it found no intro (\(player()?.model.markers?.intro.map { "\($0)" } ?? "none"))")
        player()?.window?.close()
        await pause(1.5)
        await NetworkTest.photograph(window, "question")
        check(button("Use the List") != nil && button("No Thanks") != nil && pretend.orders.isEmpty, "now the show's page asks about the list, and fetches nothing yet")
        await click("No Thanks")
        check(prefs.introList == false && button("Use the List") == nil && pretend.orders.isEmpty, "“No Thanks” is kept, and the question is gone")
        prefs.introList = nil
        await pause(1)
        await click("Use the List")
        await settled()
        check(prefs.introList == true && list.kept != nil && button("Use the List") == nil && pretend.orders == ["manifest.json", "segments.csv.gz"], "a yes fetches the whole list, whatever was played")

        // Played again, it has a button that waits for the viewer, though intros skip themselves.
        ViewerMemory.forgetAllPlaces()
        model.play(episode)
        await NetworkTest.expect("the episode has its intro from the list", within: 15) { player()?.model.markers?.intro == 8...23 }
        guard let first = player()?.model else { return SelfTest.finish() }
        check(first.markers?.unsure == [.recap, .intro, .credits], "all of it unsure")
        await NetworkTest.expect("in the recap there's Skip Recap", within: 10) { first.time > 2.5 && first.time < 7 && first.shownSkip?.label == "Skip Recap" }
        await NetworkTest.expect("in the intro there's Skip Intro, and it isn't skipped by itself", within: 15) { first.time > 12 && first.time < 21 && first.shownSkip?.label == "Skip Intro" }
        first.takeSkip()
        await NetworkTest.expect("the button goes to the end of the intro", within: 5) { first.time > 22.9 && first.time < 26 && first.shownSkip == nil }
        first.seek(to: 96)
        await pause(5)
        check(first.upNextProgress == 0 && first.isPlaying, "at the credits Up Next shows, but doesn't count (\(first.upNextProgress.map { "\($0)" } ?? "not showing"))")
        first.seek(to: 108.5)
        await NetworkTest.expect("at the very end it counts down", within: 8) { (first.upNextProgress ?? 0) > 0.2 }
        await NetworkTest.expect("and the next episode plays, looked up in the list as well", within: 15) { player()?.model.url.lastPathComponent == "Harbour Lights S01E02.mkv" && player()?.model.imdb == "tt9999901" }
        check(player()?.model.markers?.intro == nil, "which has an intro of a second for it: not used")
        player()?.window?.close()
        await pause(0.5)

        // Switched off while it plays, what the list said goes.
        ViewerMemory.forgetAllPlaces()
        model.play(episode)
        await NetworkTest.expect("the first episode again, with the list's times", within: 15) { player()?.model.markers?.unsure.isEmpty == false }
        list.use(false)
        await pause(0.5)
        check(player()?.model.markers == nil, "switched off in Settings, they're gone from the film that plays")
        SelfTest.finish()
    }
}
