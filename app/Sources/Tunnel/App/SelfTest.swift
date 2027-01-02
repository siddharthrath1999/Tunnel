// A scripted check of the player, run only when TUNNEL_SELFTEST is set:
//   TUNNEL_SELFTEST=1 build/Tunnel.app/Contents/MacOS/Tunnel <film>      checks
//   TUNNEL_SELFTEST=sound ...   whether the sound runs seamlessly
//   TUNNEL_SELFTEST=qa ...      measurements, or drawings of the controls
//   TUNNEL_TEST_VOLUME0=1       plays at volume zero instead of muted: a muted
//                               renderer skips sound, so only this shows Apple's
//                               real audio schedule (log stream --level debug)
// It drives the first player window the way a viewer would, prints what it
// sees and quits. It plays muted, uses its own preferences and needs no
// screen recording.
import AppKit
import CTunnel
import CoreImage
import CoreMedia
import MediaPlayer
import SwiftUI

/// Every piece of sound as it's made: each should start exactly where the
/// last one ended, except after a seek.
final class SoundTrace: @unchecked Sendable {
    private let lock = NSLock()
    private var end = CMTime.invalid
    private var counts = (pieces: 0, breaks: 0)
    private var worstGap = 0.0
    private var examples: [String] = []
    /// Changes that didn't take over where the last piece ends.
    private(set) var elsewhere = 0

    func add(_ start: CMTime, _ length: CMTime) {
        lock.lock(); defer { lock.unlock() }
        guard start.isValid else { end = .invalid; return } // a seek
        guard length.isValid else { // another sound from here on (Dialogue Boost, Night Mode, Lip Sync)
            if !end.isValid || abs((start - end).seconds) > 0.000001 { elsewhere += 1 }
            end = start
            return
        }
        counts.pieces += 1
        if end.isValid {
            let gap = (start - end).seconds * 1000
            if abs(gap) > 0.001 {
                counts.breaks += 1
                worstGap = max(worstGap, abs(gap))
                if examples.count < 4 { examples.append(String(format: "%+.3f ms", gap)) }
            }
        }
        end = start + length
    }

    var summary: (pieces: Int, breaks: Int, text: String) {
        lock.lock(); defer { lock.unlock() }
        let text = counts.breaks == 0 ? "\(counts.pieces) pieces, all seamless"
            : String(format: "\(counts.pieces) pieces, \(counts.breaks) breaks (worst %.3f ms; e.g. \(examples.joined(separator: ", ")))", worstGap)
        return (counts.pieces, counts.breaks, text)
    }
}

@MainActor
enum SelfTest {
    nonisolated static var mode: String? { ProcessInfo.processInfo.environment["TUNNEL_SELFTEST"] }
    nonisolated static let enabled = mode != nil
    static let trace = SoundTrace()
    /// TUNNEL_NO_CHAPTERS=1: a film's chapters say nothing of its intro and credits, so that they're listened for.
    nonisolated static let withoutChapters = enabled && ProcessInfo.processInfo.environment["TUNNEL_NO_CHAPTERS"] != nil
    private(set) static var failures = 0
    /// This test's window goes in a corner of the screen (`takeCorner`), over whatever is there. Only
    /// an app without a Dock icon may put one over another app's full screen, and it doesn't take the
    /// focus from whoever is using the Mac.
    static var inCorner: Bool { enabled && ProcessInfo.processInfo.environment["TUNNEL_SLOT"] != nil }

    /// Before the player starts: watch every piece of sound as it's made.
    static func prepare(_ player: PlayerWindowController) {
        // Tests never play sound out loud, and this runs before playback starts.
        // Muted by default; TUNNEL_TEST_VOLUME0 plays at volume zero instead,
        // which still renders every piece of sound the way a viewer hears it.
        if ProcessInfo.processInfo.environment["TUNNEL_TEST_VOLUME0"] != nil {
            player.model.setVolume(0) // carried into any new session (track switches) too
        } else {
            player.model.setMuted(true)
        }
        if inCorner { takeCorner(player) }
        let trace = self.trace
        player.model.session.traceAudio = { time, length, _ in trace.add(time, length) }
        // The matching probe starts with no fingerprints kept (the tests' own folder, never the viewer's).
        if ProcessInfo.processInfo.environment["TUNNEL_PROBE"] == "matching" { try? FileManager.default.removeItem(at: IntroFinder.cacheFolder) }
    }

    /// Set while a player self-test runs: it moves and clicks a pointer of its own, and the player
    /// sets the real mouse aside (so someone using the Mac meanwhile changes nothing). Library and
    /// demo copies leave it unset, as they're looked at and worked by hand.
    static var ownsPointer = false
    /// The event number a test's own pointer events carry, telling them from the real mouse's.
    nonisolated static let testEventNumber = 0x7E57
    nonisolated static func isTestEvent(_ event: NSEvent) -> Bool { event.eventNumber == testEventNumber }

    static func run(_ player: PlayerWindowController) {
        ownsPointer = true
        switch mode {
        case "qa": measure(player)
        case "sound": sound(player)
        default: checks(player)
        }
    }

    static func check(_ ok: Bool, _ text: String) {
        if !ok { failures += 1 }
        print("self-test \(ok ? "PASS" : "FAIL"): \(text)")
    }

    static func after(_ seconds: Double, _ step: @escaping @MainActor () -> Void) {
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { MainActor.assumeIsolated { step() } }
    }

    static func finish() {
        print("self-test: \(failures == 0 ? "all passed" : "\(failures) failed")")
        NSApp.terminate(nil)
    }

    /// The rules that need no film: titles, languages, where to carry on.
    private static func rules() {
        IntroListTest.rules()
        VersionTest.rules()
        SeriesTest.rules()
        ArtworkTest.rules()
        // Asking to keep Tunnel up to date (D73): what they said about looking, opened before, asked before, downloads already on.
        for (looks, before, asked, on, wanted) in [(true, false, false, false, true), (nil, false, false, false, false), (nil, true, false, false, true),
                                                   (false, true, false, false, false), (true, true, true, false, false), (true, true, false, true, false)] as [(Bool?, Bool, Bool, Bool, Bool)] {
            check(Updates.shouldAsk(looks: looks, openedBefore: before, asked: asked, downloads: on) == wanted,
                  "looks: \(looks.map { "\($0)" } ?? "never asked"), opened before: \(before), asked: \(asked), downloads: \(on): \(wanted ? "asks" : "doesn't ask") about updates")
        }
        let names: [(String, String, String?)] = [
            ("The Odyssey (2026).mkv", "The Odyssey", "2026"),
            ("The.Odyssey.2026.1080p.WEB-DL.DDP5.1.Atmos.H.265-GRP.mkv", "The Odyssey", "2026"),
            ("Blade.Runner.2049.2017.2160p.UHD.BluRay.x265.mkv", "Blade Runner 2049", "2017"),
            ("blade.runner.2049.2160p.mkv", "blade runner 2049", nil), // (nothing was made in a year still to come)
            ("Blade Runner 2049 (2017).mkv", "Blade Runner 2049", "2017"),
            ("Show.Name.S01E02.Low.Tide.1080p.mkv", "Show Name", "S1 · E2  Low Tide"),
            ("1917.mkv", "1917", nil),
            ("p1-hdr10-hevc-eac3-2160p24.mkv", "p1", nil),
        ]
        for (file, title, detail) in names {
            let got = PlayerModel.titles(for: URL(fileURLWithPath: "/films/\(file)"))
            check(got.0 == title && got.1 == detail, "“\(file)” reads as “\(got.0)”\(got.1.map { " · \($0)" } ?? "")")
        }
        // Real-world names (MediaName, D43): shows with a year, anime numbering, editions, folders that know better.
        let paths: [(String, String, String?)] = [
            ("/tv/Doctor.Who.2005.S01E01.Rose.1080p.mkv", "Doctor Who", "S1 · E1  Rose"),
            ("/anime/[SubsPlease] Frieren - 01 (1080p) [A1B2C3D4].mkv", "Frieren", "S1 · E1"),
            ("/anime/Frieren S2 - 03.mkv", "Frieren", "S2 · E3"),
            ("/tv/Show.Name.1x02.Low.Tide.mkv", "Show Name", "S1 · E2  Low Tide"),
            ("/films/Night.of.the.Living.Dead.Remastered.1968.1080p.mkv", "Night of the Living Dead", "1968"),
            ("/films/Charlotte's Web (2006).mkv", "Charlotte's Web", "2006"),
            ("/films/Star.Wars.Episode.4.A.New.Hope.1977.1080p.mkv", "Star Wars Episode 4 A New Hope", "1977"),
            ("/films/www.Site.com - Inception (2010) [1080p].mkv", "Inception", "2010"),
            ("/films/Big Buck Bunny (2008)/bbb_sunflower_1080p_30fps_normal.mkv", "Big Buck Bunny", "2008"),
            ("/tv/Harbour Lights (2019)/Season 2/03 - Night Ferry.mkv", "Harbour Lights", "S2 · E3  Night Ferry"),
            ("/films/Movies 2019/Inception.mkv", "Inception", nil),
            // A year that belongs to the title, as it's still to come (issue 18).
            ("/films/Night Tide 2071/night tide.mkv", "Night Tide 2071", nil),
            ("/films/Night Tide 2071 (2017)/night.tide.2071.2160p.mkv", "Night Tide 2071", "2017"),
            ("/tv/Harbour 2077/Season 1/S01E03.mkv", "Harbour 2077", "S1 · E3"),
            ("/tv/Harbour.2077.S01E03.1080p.mkv", "Harbour 2077", "S1 · E3"),
            ("/films/Night Tide (2071).mkv", "Night Tide", "2071"), // (in brackets it's meant as one)
            // As people really name them (D100).
            ("/tv/Night Ferry Season 6/Night Ferry-S6:E1.mkv", "Night Ferry", "S6 · E1"),
            ("/tv/The Quiet Orchard/EP.01.1080p.mp4", "The Quiet Orchard", "S1 · E1"),
            ("/tv/Saltwater Season 1 /S01E09 - Low Tide.mkv", "Saltwater", "S1 · E9  Low Tide"),
            ("/tv/Harbour Lights Season 3 (2019)/E05.mkv", "Harbour Lights", "S3 · E5"),
            ("/TV Shows/Naruto/01 - Enter Naruto.mkv", "Naruto", "S1 · E1  Enter Naruto"),
            ("/tv/The.Wire.S02.E03.Hindi.1080p.mkv", "The Wire", "S2 · E3"),
            ("/films/Northbound . Netflix . (UHD) . 2017.mkv.mkv", "Northbound", "2017"),
            ("/films/The Last Lantern full movie in english HD - Family movies - YouTube.mp4", "The Last Lantern", nil),
            // And films that only look like episodes, or like something from a website.
            ("/TV Shows/Lost/720p Lost Special.mkv", "720p Lost Special", nil),
            ("/films/Episode 50 (2011).mkv", "Episode 50", "2011"),
            ("/films/300.mkv", "300", nil),
            ("/films/Open Season 2 (2008).mkv", "Open Season 2", "2008"),
            ("/films/Not Another Teen Movie (2001).mkv", "Not Another Teen Movie", "2001"),
            ("/films/Full Metal Jacket 1987.mkv", "Full Metal Jacket", "1987"),
            ("/films/E.T. the Extra-Terrestrial (1982).mkv", "E T the Extra-Terrestrial", "1982"),
        ]
        for (path, title, detail) in paths {
            let got = PlayerModel.titles(for: URL(fileURLWithPath: path))
            check(got.0 == title && got.1 == detail, "“\((path as NSString).lastPathComponent)” reads as “\(got.0)”\(got.1.map { " · \($0)" } ?? "")")
        }
        check(MediaName.parse(URL(fileURLWithPath: "/tv/Doctor.Who.2005.S01E01.mkv")).year == 2005
              && MediaName.parse(URL(fileURLWithPath: "/anime/[SubsPlease] Frieren - 01 (1080p).mkv")).looksLikeAnime,
              "a show's year and anime naming are noticed, to look up the right show")
        // A year that nothing sets apart may be the title's own; one in brackets never is.
        for (path, title, year, withYear) in [
            ("/films/Paper.Queen.1984.1080p.mkv", "Paper Queen", 1984, "Paper Queen 1984"), ("/films/Paper Queen (1984).mkv", "Paper Queen", 1984, nil),
            ("/films/Paper.Queen.1984.2020.1080p.mkv", "Paper Queen 1984", 2020, "Paper Queen 1984 2020"), ("/films/Paper Queen 1984/film.mkv", "film", nil, nil),
            ("/films/Paper Queen 1984/Paper Queen.mkv", "Paper Queen", 1984, "Paper Queen 1984"), ("/tv/Low Harbour 1992/Season 1/S01E01.mkv", "Low Harbour", 1992, "Low Harbour 1992"),
            ("/tv/Low Harbour 1992/Season 1/01 - Tide.mkv", "Low Harbour", 1992, "Low Harbour 1992"), ("/tv/Low.Harbour.1992.S01E01.mkv", "Low Harbour", 1992, "Low Harbour 1992"),
            ("/tv/Low Harbour (1992)/Season 1/S01E01.mkv", "Low Harbour", 1992, nil), ("/tv/Low Harbour 1992 (2020)/Season 1/S01E01.mkv", "Low Harbour 1992", 2020, nil),
            ("/films/1984.mkv", "1984", nil, nil),
        ] as [(String, String, Int?, String?)] {
            let got = MediaName.parse(URL(fileURLWithPath: path))
            check(got.title == title && got.year == year && got.withYear == withYear,
                  "“\(path)” is “\(got.title)”, \(got.year.map(String.init) ?? "no year")\(got.withYear.map { ", or “\($0)”" } ?? "")")
        }
        let asBefore = MediaName.parse(URL(fileURLWithPath: "/films/night.tide.2071.2160p.mkv"), version: 3)
        check(asBefore.title == "night tide" && asBefore.year == 2071 && asBefore.withYear == nil, "and a name still reads as an older Tunnel read it, to find what was chosen for it")
        let frieren = TMDB.bestMatch([["id": 2, "name": "Frieren Fan Club", "first_air_date": "2024-01-01", "vote_count": 3],
                                      ["id": 1, "name": "Frieren: Beyond Journey's End", "first_air_date": "2023-09-29", "vote_count": 900]],
                                     kind: .tv, title: "Frieren", year: nil)
        let aliens = TMDB.bestMatch([["id": 3, "title": "Alien", "release_date": "1979-05-25", "vote_count": 9000]], kind: .movie, title: "Aliens", year: 1986)
        check(frieren?.result["id"] as? Int == 1 && aliens == nil, "a title with its subtitle left out finds the show most people know; a year that disagrees finds nothing")
        // Which of several answers is believed (TitleMatch, D100): (title, year, answers with their year and votes, the right one).
        let answers: [(String, Int?, [(String, Int, Int)], String?)] = [
            ("Wonder Woman", 2016, [("Wonder Woman: Grace & Power", 2016, 0), ("Wonder Woman", 2017, 21534), ("Wonder Woman 1984", 2020, 9462)], "Wonder Woman"),
            ("KGF", nil, [("K.G.F: Chapter 1", 2018, 326), ("K.G.F: Chapter 2", 2022, 900)], "K.G.F: Chapter 1"),
            ("Furious 6", 2013, [("Fast & Furious 6", 2013, 11581), ("The Fast and the Furious", 2001, 9000)], "Fast & Furious 6"),
            ("Ford vs Ferrari", 2019, [("Ford v Ferrari", 2019, 9650)], "Ford v Ferrari"),
            ("My Best Friends Wedding", 1997, [("My Best Friend's Wedding", 1997, 3033)], "My Best Friend's Wedding"),
            ("Edge Of Tommorrow", nil, [("Edge of Tomorrow", 2014, 15974), ("Edge of Darkness", 2010, 1866)], "Edge of Tomorrow"),
            ("The Lord of the Rings Fellowship of the Ring", 2001, [("The Lord of the Rings: The Fellowship of the Ring", 2001, 26000)], "The Lord of the Rings: The Fellowship of the Ring"),
            ("Rocky 2", 1979, [("Rocky II", 1979, 6000), ("Rocky", 1976, 8000)], "Rocky II"),
            ("Alien 3", 1992, [("Alien³", 1992, 5000)], "Alien³"),
            ("Avengers 4 Endgame", 2019, [("Avengers: Endgame", 2019, 27000)], "Avengers: Endgame"),
            ("Dune Part One", 2021, [("Dune", 2021, 14000), ("Dune: Part Two", 2024, 8000)], "Dune"),
            ("Oceans 11", 2001, [("The Ocean's 11 Story", 2001, 3), ("Ocean's Eleven", 2001, 12000)], "Ocean's Eleven"),
            ("Nine", 2009, [("9", 2009, 3500), ("Nine", 2009, 700)], "Nine"),
            // Nothing is better than a wrong one.
            ("Iron Man 3", nil, [("Iron Man", 2008, 27000)], nil),
            ("Aliens", 1986, [("Alien", 1979, 9000)], nil),
            ("Family Videos", nil, [("Family", 1976, 900)], nil),
            ("Holiday Videos", 2019, [("Holiday", 2019, 30), ("Holiday", 2018, 900)], nil),
            ("Tide", 2020, [("Tides", 2020, 40)], nil),
        ]
        for (title, year, films, right) in answers {
            let found = TMDB.bestMatch(films.map { ["title": $0.0, "release_date": "\($0.1)-05-05", "vote_count": $0.2] }, kind: .movie, title: title, year: year)?.result["title"] as? String
            check(found == right, "“\(title)”\(year.map { " (\($0))" } ?? "") is \(found.map { "“\($0)”" } ?? "none of what came")")
        }
        // What a title nobody clearly knows may be, for the viewer to say (D102): the best of several, or none.
        for (title, year, answers, wanted) in [
            ("Seven", 1995, [("Se7en", 1995, 22000), ("Toy Story", 1995, 19000), ("Seven Pounds", 2008, 7000)], "Se7en"),
            ("Harry Potter 7 Part 2", 2011, [("Harry Potter and the Deathly Hallows: Part 1", 2010, 19000), ("Harry Potter and the Deathly Hallows: Part 2", 2011, 21000),
                                             ("The Hangover Part II", 2011, 11000)], "Harry Potter and the Deathly Hallows: Part 2"),
            ("Hobbit 1", 2012, [("The Hobbit", 1977, 700), ("The Hobbit: An Unexpected Journey", 2012, 19000), ("The Hobbit: The Desolation of Smaug", 2013, 14000)], "The Hobbit: An Unexpected Journey"),
            ("Home Video 14", nil, [("Home Alone", 1990, 11000), ("Video Killed the Radio Star", 2010, 100)], nil),
            ("Birthday 2019", nil, [("The Birthday Party", 1968, 60), ("Boyhood", 2014, 5000)], nil),
        ] as [(String, Int?, [(String, Int, Int)], String?)] {
            let best = answers.compactMap { answer in TitleMatch.guess(title, [answer.0], year: year, theirYear: answer.1, votes: answer.2).map { ($0, answer.0) } }.max { $0.0 < $1.0 }
            check(best?.1 == wanted, "“\(title)” may be \(wanted.map { "“\($0)”" } ?? "nothing Tunnel should offer") (\(best.map { "\($0.1), \(String(format: "%.2f", $0.0))" } ?? "no guess"))")
        }
        // A film's quality (D105): by its picture's size, and before its file was read by what its name says.
        for (width, height, hdr, wanted) in [
            (3840, 2160, "Dolby Vision", "4K · Dolby Vision"), (3840, 1600, nil, "4K"), (7680, 4320, nil, "8K"), (2560, 1440, nil, "1440p"), (1920, 804, nil, "1080p"), (1440, 1080, "HDR10", "1080p · HDR10"),
            (1280, 536, nil, "720p"), (720, 1280, nil, "720p"), (720, 576, nil, "576p"), (720, 304, nil, "480p"), (640, 360, nil, "360p"), (320, 180, nil, "320 × 180"),
        ] as [(Int, Int, String?, String)] {
            let found = FilmQuality(width: width, height: height, hdr: hdr)?.text
            check(found == wanted, "\(width) × \(height) is “\(wanted)” (\(found ?? "nothing"))")
        }
        for (path, wanted) in [
            ("Films/Harbour.Lights.2024.2160p.WEB-DL.DDP5.1.DV.HDR.H.265.mkv", "4K · Dolby Vision"), ("Films/Harbour Lights (2024) 4K HDR10+.mkv", "4K · HDR10"), ("Films/Harbour_Lights_1080p_x264.mp4", "1080p"),
            ("Films/Harbour Lights (2024) [1080p]/film.mkv", "1080p"), ("Shows/Harbour Lights/Season 1 720p/S01E02.mkv", "720p"), ("Films/Harbour Lights 1920x800.avi", "1080p"), ("Films/Harbour Lights HDRip 480p.avi", "480p"),
            ("Films/Harbour Lights 1080p60 HLG.mp4", "1080p · HLG"), ("Films/Harbour Lights UHD BluRay 1080p HDR.mkv", "1080p · HDR"), ("Films/Harbour Lights (4K Remastered) 1080p.mkv", "1080p"), ("Films/Harbour Lights DoVi 2160p.mkv", "4K · Dolby Vision"),
            ("Films/Harbour Lights (4K Remastered).mkv", nil), ("Films/Harbour Lights 2160p from 1080p.mkv", nil), ("Films/Harbour Lights (2024).mkv", nil), ("Films/Harbour Lights DV 2003.avi", nil), ("Films/2012.mkv", nil), ("Films/1080 Harbour Road.mkv", nil),
        ] as [(String, String?)] {
            let found = FilmQuality(path: path)?.text
            check(found == wanted, "“\(path)” says \(wanted.map { "“\($0)”" } ?? "nothing of its quality") (\(found ?? "nothing"))")
        }
        check(TitleMatch.written("Edge Of Tommorrow", found: "Edge of Tomorrow") == "Edge of Tomorrow" && TitleMatch.written("Star Wars Episode IV", found: "Star Wars") == "Star Wars Episode IV"
              && TitleMatch.written("Your Name", found: "Kimi no Na wa") == "Your Name", "a found title is written as it should be, unless the file's says more or another language's")
        let codes = ["eng": "en", "fre": "fr", "spa": "es", "en": "en", "und": nil, "": nil] as [String: String?]
        check(codes.allSatisfy { PlayerModel.languageCode($0.key) == $0.value }, "language tags: eng → en, fre → fr, spa → es, und → none")
        check(!ViewerMemory.isWorthResuming(10, duration: 6000) && ViewerMemory.isWorthResuming(600, duration: 6000)
              && !ViewerMemory.isWorthResuming(5900, duration: 6000), "carry on only between the first half minute and the credits")
        let film = URL(fileURLWithPath: "/films/Not There.mkv")
        ViewerMemory.remember(1234, duration: 6000, for: film)
        let kept = ViewerMemory.resumePoint(for: film, duration: 6000)
        let tickedEarly = ViewerMemory.watched[ViewerMemory.key(for: film)] != nil
        ViewerMemory.remember(5990, duration: 6000, for: film)
        check(kept == 1234 && ViewerMemory.resumePoint(for: film, duration: 6000) == nil, "a film's place is kept, and forgotten once it's finished")
        check(!tickedEarly && ViewerMemory.watched[ViewerMemory.key(for: film)] != nil, "a film left part-way has no tick; one watched to the credits gets one")
        let servers = ["https://image.tmdb.org/t/p/w500/a.jpg", "https://static.tvmaze.com/uploads/images/a.jpg", "https://s4.anilist.co/file/a.jpg"]
        let elsewhere = ["http://image.tmdb.org/a.jpg", "https://example.com/a.jpg", "https://image.tmdb.org.example.com/a.jpg",
                         "https://evil-anilist.co/a.jpg", "file:///etc/hosts", "https://192.168.1.1/a.jpg"]
        check(servers.allSatisfy { Online.isPictureServer(URL(string: $0)!) } && !elsewhere.contains { Online.isPictureServer(URL(string: $0)!) },
              "pictures come only from TMDB's, TVmaze's and AniList's own servers, over HTTPS")
        check(!ViewerMemory.isFinished(30, duration: 60) && ViewerMemory.isFinished(55, duration: 60)
              && !ViewerMemory.isFinished(6000 - 400, duration: 6000) && ViewerMemory.isFinished(6000 - 300, duration: 6000),
              "watched means at the credits, and nine tenths of a short clip")

        // Skip Intro and Up Next: chapter names, and the next episode in a folder.
        let anime = Markers.from(chapters: [Chapter(start: 0, end: 60, title: "Previously on"), Chapter(start: 60, end: 150, title: "OP"),
                                            Chapter(start: 150, end: 1300, title: "Part A"), Chapter(start: 1300, end: 1390, title: "ED: Moonlight")], duration: 1440)
        check(anime?.recap == 0...60 && anime?.intro == 60...150 && anime?.credits == 1300, "chapter names: Previously on, OP, ED → recap, intro, credits")
        let numbered = (0..<8).map { Chapter(start: Double($0) * 600, end: Double($0 + 1) * 600, title: "Chapter \($0 + 1)") }
        check(Markers.from(chapters: numbered, duration: 4800) == nil && Markers.from(chapters: [Chapter(start: 0, end: 300, title: "Editor's note")], duration: 4800) == nil,
              "numbered chapters, or names that only start like one (Editor), say nothing")
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("tunnel-episodes-\(UUID().uuidString)")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for name in ["Show.Name.S01E01.mkv", "Show.Name.S01E02.Low.Tide.mkv", "Show.Name.S01E10.mkv", "Show.Name.S02E01.mkv",
                     "Other.Show.S01E03.mkv", "Show.Name.S01E03.srt"] {
            FileManager.default.createFile(atPath: folder.appendingPathComponent(name).path, contents: Data())
        }
        let next = { (name: String) in Episodes.next(after: folder.appendingPathComponent(name))?.lastPathComponent }
        check(next("Show.Name.S01E01.mkv") == "Show.Name.S01E02.Low.Tide.mkv" && next("Show.Name.S01E02.Low.Tide.mkv") == "Show.Name.S01E10.mkv"
              && next("Show.Name.S01E10.mkv") == "Show.Name.S02E01.mkv" && next("Show.Name.S02E01.mkv") == nil,
              "the next episode: E1, E2, E10, then season 2, then none (other shows and subtitle files left out)")
        try? FileManager.default.removeItem(at: folder)
    }

    /// The viewer's side: clicks, skipping, pausing, media keys, full screen,
    /// tracks, the sound itself and the controls fading.
    private static func checks(_ player: PlayerWindowController) {
        let model = player.model
        var controlPoint = NSPoint(x: 0, y: 80)
        print("self-test: \(model.url.lastPathComponent): \(model.audioTracks.count) audio, \(model.subtitleTracks.count) subtitle tracks; " +
              "title “\(model.title)”\(model.detail.map { ", “\($0)”" } ?? ""); sound \(model.session.audioPath ?? "none")")
        print("self-test: subtitles at the start: \(model.subtitleTracks.first { $0.id == model.selectedSubtitle }?.name ?? "off")")
        rules()

        after(2.5) {
            check(model.isPlaying && model.time > 0.5, String(format: "playing after start (%.1f s)", model.time))
            check(model.session.isShowingPicture && !model.loading, "the picture is up and the loading light is off")
            let sound = trace.summary
            if !model.audioTracks.isEmpty { check(sound.pieces > 20 && sound.breaks == 0, "sound runs seamlessly: \(sound.text)") }
            model.touch() // wherever the real pointer rests, the controls show; their click areas settle a moment later
            after(0.4) { if let container = player.window?.contentView {
                let name = { (view: NSView?) in view.map { String(describing: type(of: $0)) } ?? "nothing" }
                let middle = container.hitTest(NSPoint(x: container.bounds.midX, y: container.bounds.midY))
                check(middle is VideoView, "a click in the middle of the picture reaches the picture (hit \(name(middle)))")
                model.touch()
                // The middle of the glass bar (26 pt up from the bottom, 70 pt tall), in window coordinates.
                controlPoint = NSPoint(x: container.bounds.midX, y: 26 + 35)
                // No dead spots: every point of the controls' strip, edge to edge and bottom to top, belongs to
                // the controls, and the picture refuses a click there even if one reaches it.
                let band = model.controlsBandHeight
                let video = container.subviews.compactMap { $0 as? VideoView }.first
                var misses = 0
                for y in stride(from: 1.0, to: band, by: 3) {
                    for x in stride(from: 1.0, to: container.bounds.width, by: 6) {
                        let p = NSPoint(x: x, y: y)
                        if container.hitTest(p) is VideoView || video?.ignoresClick?(container.convert(p, to: nil)) != true { misses += 1 }
                    }
                }
                check(misses == 0, "every point of the controls' strip (every 6 × 3 pt) belongs to the controls" + (misses > 0 ? " (\(misses) misses)" : ""))
                let above = container.hitTest(NSPoint(x: container.bounds.midX, y: band + 20))
                check(above is VideoView, "a click just above the controls' strip still reaches the picture")
                if !inCorner { check(video?.acceptsFirstMouse(for: nil) == false, "a first click on the picture of a background window only brings it forward") }
                let strip = player.titlebarStripShowing
                check(strip.showing == 0, "with the controls showing, the top has no frosted strip (\(strip.found) title-bar pieces, \(strip.showing) showing)")
                // Real clicks on the bar where there's no button must not pause the film: its left end, and its edge.
                if let window = player.window {
                    let barWidth = min(container.bounds.width - 56, 1040)
                    let point = NSPoint(x: (container.bounds.width - barWidth) / 2 + 6, y: 26 + 35)
                    let make = { (type: NSEvent.EventType) in
                        NSEvent.mouseEvent(with: type, location: point, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                                           windowNumber: window.windowNumber, context: nil, eventNumber: testEventNumber, clickCount: 1,
                                           pressure: type == .leftMouseDown ? 1 : 0)!
                    }
                    let before = model.isPlaying
                    NSApp.postEvent(make(.leftMouseUp), atStart: false)
                    window.sendEvent(make(.leftMouseDown))
                    after(0.5) {
                        check(model.isPlaying == before, "a click on an empty part of the bar leaves the film playing")
                        if model.isPlaying != before { model.togglePlay() }
                    }
                }
            } }
            let target = min(20, model.duration / 4)
            model.seek(to: target)
            var seen: [Double] = []
            var lit = false
            for i in 0..<20 { after(Double(i) * 0.05) { seen.append(model.time); lit = lit || model.loading } }
            after(1.0) {
                check(seen.allSatisfy { $0 >= target - 0.05 && $0 < target + 2 },
                      "after a seek the time never jumps back (\(seen.prefix(6).map { String(format: "%.1f", $0) }.joined(separator: " ")) …)")
                check(!lit, "a quick seek doesn't flash the loading light")
            }
        }
        var before = 0.0
        let roomForPresses = model.duration >= 90
        after(4) {
            let target = min(20, model.duration / 4)
            check(abs(model.time - target) < 2.5, String(format: "seek to %.0f s lands at %.1f s", target, model.time))
            before = model.time
            guard roomForPresses else { return print("self-test: quick presses skipped: the clip is too short") }
            model.skip(10)
            after(0.05) { model.skip(10) }
            after(0.10) { model.skip(10) }
        }
        after(6) {
            if roomForPresses {
                check(abs(model.time - (before + 32)) < 2.5, String(format: "three quick presses of +10 from %.1f s land at %.1f s", before, model.time))
            }
            model.seek(to: min(20, model.duration / 4)) // room for the rest, even in a short clip
            model.togglePlay()
        }
        after(6.8) {
            check(!model.isPlaying, "pause")
            NowPlaying.shared.press("playPause")
        }
        after(7.6) {
            check(model.isPlaying, "the play/pause media key plays again")
            let info = MPNowPlayingInfoCenter.default().nowPlayingInfo
            check(info?[MPMediaItemPropertyTitle] as? String == model.title, "Now Playing shows “\(model.title)”")
            player.windowWillEnterFullScreen(Notification(name: NSWindow.willEnterFullScreenNotification))
            let entered = model.isFullScreen
            player.windowDidExitFullScreen(Notification(name: NSWindow.didExitFullScreenNotification))
            check(entered && !model.isFullScreen, "the full-screen button switches to “exit” in full screen and back after")
            if model.subtitleTracks.contains(where: { $0.enabled }) {
                let before = model.selectedSubtitle
                model.toggleSubtitles()
                print("self-test: subtitles \(before.map(String.init) ?? "off") → \(model.selectedSubtitle.map(String.init) ?? "off")")
            }
        }
        var timeBeforeSwitch = 0.0
        after(9) {
            check(model.isPlaying, "still playing after the subtitle switch")
            if model.audioTracks.count > 1, let other = model.audioTracks.first(where: { $0.id != model.selectedAudio && $0.enabled }) {
                timeBeforeSwitch = model.time
                model.selectAudio(other.id)
                print("self-test: audio → \(other.name) (\(other.detail))")
            }
        }
        after(11.5) {
            if timeBeforeSwitch > 0 {
                check(model.isPlaying && model.time >= timeBeforeSwitch,
                      String(format: "after the audio switch it carries on from %.1f s (now %.1f s)", timeBeforeSwitch, model.time))
            }
        }
        after(15.5) {
            check(!model.controlsVisible, "controls hide after 3 s without movement")
            if let container = player.window?.contentView {
                let strip = container.hitTest(controlPoint)
                check(strip is VideoView, "with the controls hidden, a click where they were reaches the picture")
            }
            if model.isPlaying { // (D70)
                let shown = model.shownTime, behind = model.time - shown
                model.touch()
                check(behind > 0.15 && abs(model.shownTime - model.time) < 0.05,
                      String(format: "hidden, their time stands still (%.1f s behind); as they come back it's right", behind))
            }
            // Opening the film again carries on where this one is.
            model.seek(to: min(model.duration / 2, 600))
            after(1.0) {
                model.togglePlay() // pausing keeps the place
                guard ViewerMemory.isWorthResuming(model.time, duration: model.duration),
                      let again = try? PlayerModel(url: model.url) else { return finish() }
                again.setMuted(true)
                again.start()
                after(1.5) {
                    check(abs((again.resumedFrom ?? -1) - model.time) < 1 && abs(again.time - model.time) < 3,
                          String(format: "opening it again carries on from %@ (left at %@)", timeText(again.time), timeText(model.time)))
                    again.stop()
                    finish()
                }
            }
        }
    }

    /// TUNNEL_PROBE=chapters, on testdata/episodes/Harbour Lights S01E01.mkv: its names, the keys and
    /// the menu through them, and the gaps in the timeline.
    private static func probeChapters(_ player: PlayerWindowController) {
        let model = player.model
        func key(_ forward: Bool) { // ⇧→ and ⇧←, as the keyboard sends them
            let text = String(UnicodeScalar(UInt32(forward ? NSRightArrowFunctionKey : NSLeftArrowFunctionKey))!)
            guard let window = player.window,
                  let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [.shift, .function, .numericPad],
                                               timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber, context: nil,
                                               characters: text, charactersIgnoringModifiers: text, isARepeat: false, keyCode: forward ? 124 : 123) else { return }
            window.sendEvent(event)
        }
        func at(_ seconds: Double, _ what: String) {
            check(abs(model.time - seconds) < 1.2 && model.seekTarget == nil, String(format: "\(what) (at %.1f s)", model.time))
        }
        let names = model.chapters.map { $0.title ?? "-" }
        check(names == ["Cold open", "Intro", "Part 1", "Credits"], "the film's chapters: \(names.joined(separator: ", "))")
        model.seek(to: 12)
        after(1) {
            key(true)
            after(1) {
                at(23, "⇧→ goes to the next chapter, Part 1")
                key(false)
                after(1) {
                    at(8, "⇧← just after its start goes to the one before, Intro")
                    model.seek(to: 60)
                    after(1) {
                        key(false)
                        after(1) {
                            at(23, "⇧← further in goes to its start")
                            key(true); key(true) // (there's none after Credits)
                            after(1) {
                                at(95, "⇧→ twice stops at the last one, Credits")
                                let menu = NSMenu()
                                menu.addItem(withTitle: "Next Chapter", action: nil, keyEquivalent: "")
                                for _ in 0..<2 { ChaptersMenu.shared.fill(menu, for: player) } // (opened twice)
                                let rows = menu.items.map { "\($0.state == .on ? "✓" : "")\($0.title) \($0.badge?.stringValue ?? "")" }
                                check(rows == ["Next Chapter ", " ", "Cold open 0:00", "Intro 0:08", "Part 1 0:23", "✓Credits 1:35"],
                                      "the menu lists them with their times and a tick: \(rows.dropFirst(2).joined(separator: ", "))")
                                player.chooseChapter(menu.items[3])
                                after(1) {
                                    at(8, "the menu's second chapter is Intro")
                                    check(model.chapter(at: 8)?.title == "Intro" && model.chapter(at: 7.9)?.title == "Cold open", "each second belongs to one chapter")
                                    check(ChapterGaps.places(model.chapters, duration: 120, width: 600).map { $0.rounded() } == [40, 115, 475], "three gaps in the timeline, where chapters start")
                                    let many = Chapter.forViewing((0..<90).map { Chapter(start: Double($0) * 60, end: 0, title: "00:\($0):00.000") }, duration: 5400)
                                    check(many[4].title == "Chapter 5" && ChapterGaps.places(many, duration: 5400, width: 400).isEmpty,
                                          "chapters named by their time get a number, and too many leave the timeline whole")
                                    finish()
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    /// TUNNEL_PROBE=steps, on a film from testdata/formats whose numbers count its pictures (or one from
    /// testdata/tv, with TUNNEL_ORIGINAL naming the original its pictures are compared with): 100 jumps
    /// and steps at random while paused, and whether each lands on the very picture it should.
    private static func probeSteps(_ player: PlayerWindowController) {
        let model = player.model, context = CIContext()
        let original = ProcessInfo.processInfo.environment["TUNNEL_ORIGINAL"].flatMap { OriginalFilm($0) }
        let rate = original?.rate ?? 24
        func shown() -> Int? {
            model.session.videoRenderer.displayedPixelBuffer().flatMap { buffer in
                if let original { return original.number(of: buffer, near: model.session.currentTime - model.session.startTime.seconds) }
                let image = CIImage(cvPixelBuffer: buffer)
                return context.createCGImage(image, from: image.extent).flatMap(pictureNumber)
            }
        }
        var random = SystemRandomNumberGenerator(), wrong: [String] = [], flashes: [String] = [], waits: [Double] = [], offset: Int?
        let count = 100
        model.session.setPlaying(false)
        func one(_ i: Int) {
            guard i < count else {
                check(wrong.isEmpty, "\(count) jumps and steps landed on the right picture\(wrong.isEmpty ? "" : ", but for \(wrong.count): \(wrong.joined(separator: "; "))")")
                let slowest = waits.sorted().dropLast(waits.count / 10).last ?? 9
                // (scripts/check-tv.sh plays three full HD recordings at once, decoded without the video chip.)
                check(slowest < 0.6, String(format: "nine of ten came within %.2f s (%.2f s on average, %.2f s at worst)", slowest, waits.reduce(0, +) / Double(max(1, waits.count)), waits.max() ?? 0))
                check(flashes.count <= 4, "no other picture flashes by on the way, or hardly ever (\(flashes.count) of \(count)\(flashes.isEmpty ? "" : ": \(flashes.prefix(12).joined(separator: "; "))"))")
                return finish()
            }
            // (The first step, given plenty of time, says how the film's clock and the pictures' numbers line up:
            // read a moment too soon, every step after it looks one picture out.)
            let kind = i % 10 == 0 ? "jump" : i > 1 && Bool.random(using: &random) ? "on" : "back"
            let before = shown()
            var passing: [Int] = [] // every picture on screen on the way
            switch kind {
            case "jump": model.seek(to: Double.random(in: 1.5...(model.duration - 2.5), using: &random))
            default: model.stepFrame(forward: kind == "on")
            }
            let asked = CACurrentMediaTime()
            var came: Double? // when the right picture did, and stayed
            func look() {
                let clock = model.session.currentTime * rate, number = shown(), passed = CACurrentMediaTime() - asked
                if let number, number != passing.last { passing.append(number) }
                // (A film's own clock may start part of a picture late. A jump may land on a full
                // picture up to three later.)
                let gap = number.map { Double($0) - clock } ?? -99
                if offset == nil, i == 1, passed > 2.2 { offset = Int((gap * 100).rounded()) }
                let right = kind == "jump" ? gap > -1.6 && gap < 3.2 : offset.map { abs(gap - Double($0) / 100) < 0.3 } ?? false
                came = right ? came ?? passed : nil
                if passed < 0.3 || (!right && passed < (i == 1 ? 2.5 : 1.5)) { return after(0.01) { look() } }
                if let came { if i != 1 { waits.append(came) } } else { wrong.append(String(format: "%@ to %.2f shows %@", kind, clock, number.map(String.init) ?? "none")) }
                let strays = passing.filter { $0 != before && $0 != number }
                // (A long jump may show the pictures that were next for a moment: nobody could tell.)
                if !strays.isEmpty, kind != "jump" { flashes.append("\(kind) \(before ?? -1) to \(number ?? -1): \(strays.map(String.init).joined(separator: " "))") }
                one(i + 1)
            }
            after(0.01) { look() }
        }
        after(0.5) { one(0) }
    }

    /// TUNNEL_PROBE=speeds, on any film: twice as fast, half as fast, and through a pause, a jump and
    /// a change of subtitles.
    private static func probeSpeeds(_ player: PlayerWindowController) {
        let model = player.model
        model.seek(to: min(10, model.duration / 6))
        /// How fast the clock really runs.
        func measure(_ what: String, _ then: @escaping @MainActor () -> Void) {
            after(0.7) {
                let from = (model.session.currentTime, CACurrentMediaTime())
                after(1) {
                    let rate = (model.session.currentTime - from.0) / (CACurrentMediaTime() - from.1)
                    check(model.isPlaying && abs(rate - model.speed) < 0.05, String(format: "%@ the film runs at %.2f× (asked for %.2f×)", what, rate, model.speed))
                    then()
                }
            }
        }
        model.setSpeed(2)
        measure("sped up,") {
            model.togglePlay()
            after(0.7) {
                check(!model.isPlaying, "it pauses")
                model.togglePlay()
                measure("playing again,") {
                    model.changeSpeed(faster: false)
                    model.skip(-5) // (back: the shortest test films would end)
                    measure("one step slower and after a skip,") {
                        if model.subtitleTracks.contains(where: { $0.enabled }) { model.toggleSubtitles() }
                        model.setSpeed(0.5)
                        measure("at half speed with other subtitles,") {
                            check(endsAtText(remaining: 60 / model.speed) == endsAtText(remaining: 120), "a minute at half speed ends two minutes from now")
                            model.setSpeed(1)
                            measure("back to normal,") { finish() }
                        }
                    }
                }
            }
        }
    }

    /// TUNNEL_PROBE=menu, on testdata/tracks/Many Tracks.mkv (scripts/make-track-clips.sh: 24 subtitle
    /// files beside it): the Audio and Subtitles panel stays within the screen, its lists scrolling; the
    /// arrow keys move through it (not the film's place or volume), Return chooses, Escape closes. Keys
    /// go to the window in front, as macOS sends them.
    private static func probeMenu(_ player: PlayerWindowController) {
        let model = player.model
        func press(_ code: UInt16, _ character: Int, panel: NSWindow?) {
            let text = String(UnicodeScalar(UInt32(character))!)
            guard let target = NSApp.keyWindow ?? panel ?? player.window,
                  let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                                               windowNumber: target.windowNumber, context: nil, characters: text,
                                               charactersIgnoringModifiers: text, isARepeat: false, keyCode: code) else { return }
            target.sendEvent(event)
        }
        /// The speed panel by keyboard, then the keys that need no panel.
        func speedsByKeyboard() {
            model.speedOpen = true
            after(0.8) {
                let panel = NSApp.windows.first { $0.isVisible && String(describing: type(of: $0)).contains("Popover") }
                let time = model.time
                check(panel != nil, "the speeds open")
                for _ in 0..<2 { press(124, NSRightArrowFunctionKey, panel: panel) }
                after(0.4) {
                    check(model.speed == 1.5 && abs(model.time - time) < 1, "→ twice goes to 1.5×, not on in the film (\(speedText(model.speed)))")
                    press(53, 27, panel: panel) // escape
                    after(0.5) {
                        check(!model.speedOpen, "Escape closes the speeds")
                        press(47, Int(UnicodeScalar(">").value), panel: player.window)
                        press(47, Int(UnicodeScalar(">").value), panel: player.window) // already the fastest
                        after(0.3) {
                            check(model.speed == 2, "> goes one faster, and no further than 2× (\(speedText(model.speed)))")
                            for _ in 0..<3 { press(43, Int(UnicodeScalar("<").value), panel: player.window) }
                            let from = model.time
                            press(47, Int(UnicodeScalar(".").value), panel: player.window)
                            after(0.5) {
                                let on = model.time
                                check(model.speed == 1 && on > from && on - from < 0.1, String(format: "< goes back to normal, and . is one picture on (%+.3f s)", on - from))
                                press(43, Int(UnicodeScalar(",").value), panel: player.window)
                                after(0.5) {
                                    check(model.time < on && on - model.time < 0.1, String(format: ", is one picture back (%+.3f s)", model.time - on))
                                    finish()
                                }
                            }
                        }
                    }
                }
            }
        }
        after(2) {
            check(model.subtitleTracks.count >= 20, "the film has \(model.subtitleTracks.count) subtitle tracks")
            if model.isPlaying { model.togglePlay(from: "the menu probe") }
            after(0.5) {
                let time = model.time, volume = model.volume
                player.showAudioAndSubtitles(nil) // as the menu command does: controls up, then the panel
                after(1) {
                    let panel = NSApp.windows.first { $0.isVisible && String(describing: type(of: $0)).contains("Popover") }
                    let screen = player.window?.screen?.visibleFrame.height ?? NSScreen.main?.visibleFrame.height ?? 800
                    let tall = panel?.frame.height ?? 0
                    check(panel != nil && tall > 0 && tall <= min(640, screen),
                          String(format: "the panel stays within the screen: %.0f pt tall (its lists scroll past %.0f pt)", tall, TrackMenu.listHeight))
                    check(model.menuCursor == MenuSpot(column: .subtitles, row: 0), "the keyboard starts on the subtitles in use (Off)")
                    for _ in 0..<3 { press(125, NSDownArrowFunctionKey, panel: panel) }
                    after(0.4) {
                        check(model.menuCursor == MenuSpot(column: .subtitles, row: 3),
                              "↓ three times moves three rows down (\(model.menuCursor.map { "row \($0.row)" } ?? "nowhere"))")
                        press(36, 13, panel: panel) // return
                        after(0.6) {
                            let third = model.subtitleTracks.count > 2 ? model.subtitleTracks[2].id : nil
                            check(third != nil && model.selectedSubtitle == third,
                                  "Return chooses that track (\(model.subtitleTracks.first { $0.id == model.selectedSubtitle }?.name ?? "none"))")
                            check(abs(model.time - time) < 1 && model.volume == volume, "the arrows moved in the panel, not the film's place or volume")
                            for _ in 0..<30 { press(125, NSDownArrowFunctionKey, panel: panel) }
                            after(0.6) {
                                let bottom = model.menuCursor
                                check(bottom?.column == .subtitles && (bottom?.row ?? 0) > 20,
                                      "the keyboard reaches the bottom of the long list (row \(bottom?.row ?? 0)), scrolling it along")
                                press(53, 27, panel: panel) // escape
                                after(0.5) {
                                    check(!model.menuOpen, "Escape closes the panel")
                                    speedsByKeyboard()
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    /// TUNNEL_SELFTEST=sound: plays a little, seeks, plays on, and counts any
    /// piece of sound that doesn't start exactly where the last one ended.
    private static func sound(_ player: PlayerWindowController) {
        let model = player.model
        after(2) {
            if let problem = model.session.soundProblem {
                check(model.notice?.title.contains("can’t play") == true, "can't play \(problem): the viewer is told (“\(model.notice?.title ?? "nothing")”)")
            }
        }
        after(4) { model.seek(to: min(60, model.duration / 3)) }
        after(8) {
            let sound = trace.summary
            let path = model.session.audioPath ?? "no sound"
            print("sound: \(model.url.lastPathComponent): \(path): \(sound.text)")
            let renderer = model.session.audioRenderer
            let rendering = renderer.status == .rendering
            if model.session.audio != nil, !rendering {
                print("sound: Apple's renderer is not playing it: status \(renderer.status.rawValue), \(renderer.error.map { "\($0)" } ?? "no error")")
            }
            check(model.session.audio == nil || (sound.pieces > 50 && sound.breaks == 0 && rendering),
                  "\(model.url.lastPathComponent) sound plays\(model.session.audio == nil ? " (none to play)" : ", seamlessly")")
            finish()
        }
    }

    static func measure(_ player: PlayerWindowController) {
        let model = player.model
        func after(_ seconds: Double, _ step: @escaping @MainActor () -> Void) {
            DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { MainActor.assumeIsolated { step() } }
        }
        let environment = ProcessInfo.processInfo.environment
        // Only plays, as it does for a viewer, for scripts/compare-vlc.py; TUNNEL_SOUND=shaped has Dialogue Boost
        // and Night Mode on, to see what they cost.
        if environment["TUNNEL_PROBE"] == "watch" {
            ownsPointer = false
            if environment["TUNNEL_SOUND"] == "shaped" { (Preferences.shared.dialogueBoost, Preferences.shared.nightMode) = (.high, true) }
            return
        }
        if environment["TUNNEL_PROBE"] == "clicks" { return probeClicks(player) }
        if environment["TUNNEL_PROBE"] == "rested" { return after(0.1) { Task { await OneClickTest.rested(player) } } }
        if environment["TUNNEL_PROBE"] == "titlebar" { return probeTitlebar(player) }
        if environment["TUNNEL_PROBE"] == "loading" { return probeLoading(player) }
        if environment["TUNNEL_PROBE"] == "episodes" { return probeEpisodes(player) }
        if environment["TUNNEL_PROBE"] == "credits" { return probeCredits(player) }
        if environment["TUNNEL_PROBE"] == "credits-look" { return probeCreditsLook(player) }
        if environment["TUNNEL_PROBE"] == "pause" { return after(1.5) { Task { await probePause(player) } } }
        if environment["TUNNEL_PROBE"] == "menu" { return probeMenu(player) }
        if environment["TUNNEL_PROBE"] == "said" { return after(1) { Task { await probeSaid(player) } } }
        if environment["TUNNEL_PROBE"] == "closes" { return probeCloses(player) }
        if environment["TUNNEL_PROBE"] == "network" { return after(1) { Task { await NetworkTest.play(player) } } }
        if environment["TUNNEL_PROBE"] == "choices" { return after(1) { probeChoices(player) } }
        if environment["TUNNEL_PROBE"] == "chapters" { return after(1.5) { probeChapters(player) } }
        if let folder = environment["TUNNEL_SNAPSHOT_HALVES"] {
            print("qa: \(HalvesTest.draw(model.url.path, to: URL(filePath: folder)))")
            return finish()
        }
        if environment["TUNNEL_PROBE"] == "halves" {
            model.session.setPlaying(false)
            return HalvesTest.run(model.url.path, original: environment["TUNNEL_ORIGINAL"] ?? "") { results in
                for (text, ok) in results { check(ok, text) }
                finish()
            }
        }
        if environment["TUNNEL_PROBE"] == "sound-panel" { return after(1) { Task { await ShapedSoundTest.panel(player); finish() } } }
        if environment["TUNNEL_PROBE"] == "tv-player" { return after(1.5) { Task { await TVTest.player(player); finish() } } }
        if environment["TUNNEL_PROBE"] == "shaped" { return after(1) { Task { await ShapedSoundTest.play(player); finish() } } }
        if environment["TUNNEL_PROBE"] == "speakers" { return after(1) { Task { await ShapedSoundTest.otherSpeakers(player); finish() } } }
        if environment["TUNNEL_PROBE"] == "steps" { return after(1.5) { probeSteps(player) } }
        if environment["TUNNEL_PROBE"] == "speeds" { return after(1.5) { probeSpeeds(player) } }
        if environment["TUNNEL_PROBE"] == "matching" { return probeMatching(player) }
        if environment["TUNNEL_PROBE"] == "subtitles" { return probeSubtitles(player) }
        if environment["TUNNEL_PROBE"] == "subtitle-seek" { return probeSubtitleSeek(player) }
        if environment["TUNNEL_PROBE"] == "outside" { return after(1.5) { Task { await probeOutside(player) } } }
        if environment["TUNNEL_PROBE"] == "opening" { return after(0.1) { Task { await probeOpening(player) } } }
        if environment["TUNNEL_PROBE"] == "subtitle-look" { return after(1.5) { Task { await probeSubtitleLook(player) } } }
        if environment["TUNNEL_PROBE"] == "subtitle-place" { return after(1.5) { Task { await probeSubtitlePlace(player) } } }
        if environment["TUNNEL_PROBE"] == "disc-subtitles" { return probeDiscSubtitles(player) }
        if environment["TUNNEL_PROBE"] == "long-run" { return probeLongRun(player) }
        if environment["TUNNEL_PROBE"] == "damaged-play" { return probeDamagedPlay(player) }
        if environment["TUNNEL_PROBE"] == "picture" { return probePicture(player) }
        if environment["TUNNEL_PROBE"] == "subtitles-make" { return probeMakingSubtitles(player) }
        if environment["TUNNEL_PROBE"] == "subtitles-translate" { return probeTranslatingSubtitles(player) }
        if let folder = environment["TUNNEL_THUMBS_DIR"] { // preview pictures at three points, saved as images
            let reader = Thumbnails(path: model.url.path)
            for (i, fraction) in [0.2, 0.5, 0.8].enumerated() {
                after(0.5 + Double(i) * 0.8) {
                    let started = CACurrentMediaTime()
                    reader.picture(at: model.duration * fraction) { image in
                        let ms = Int((CACurrentMediaTime() - started) * 1000)
                        guard let image else { return print("qa: no preview at \(Int(fraction * 100))% (\(ms) ms)") }
                        let url = URL(fileURLWithPath: folder).appendingPathComponent("\(model.url.deletingPathExtension().lastPathComponent)-\(Int(fraction * 100)).png")
                        try? NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])?.write(to: url)
                        print("qa: preview at \(Int(fraction * 100))%: \(image.width)×\(image.height) in \(ms) ms")
                    }
                }
            }
            after(4) { NSApp.terminate(nil) }
            return
        }
        if let folder = environment["TUNNEL_SNAPSHOT_MOTION"], let frame = environment["TUNNEL_SNAPSHOT_FRAME"] {
            after(2) { motion(model, frame: URL(fileURLWithPath: frame), scene: environment["TUNNEL_MOTION_SCENE"] ?? "play",
                              to: URL(fileURLWithPath: folder)) }
            return
        }
        if let folder = environment["TUNNEL_SNAPSHOT_DIR"], let frame = environment["TUNNEL_SNAPSHOT_FRAME"] {
            if let stories = environment["TUNNEL_SNAPSHOT_STORIES"] {
                after(1) { Task { await pauseScreens(model, of: URL(fileURLWithPath: stories), frame: URL(fileURLWithPath: frame), to: URL(fileURLWithPath: folder)) } }
                return
            }
            after(2) { snapshot(model, frame: URL(fileURLWithPath: frame), to: URL(fileURLWithPath: folder)) }
            after(5) { NSApp.terminate(nil) }
            return
        }
        print("qa: title “\(model.title)”\(model.detail.map { ", detail “\($0)”" } ?? "")")
        for t in model.audioTracks { print("qa: audio track “\(t.name)” · \(t.detail)") }
        for t in model.subtitleTracks { print("qa: subtitle track “\(t.name)” · \(t.detail)") }
        func trace(_ label: String, from start: Double) {
            var samples: [String] = []
            for i in 0...24 {
                after(Double(i) * 0.05) {
                    samples.append(String(format: "%.1f", model.time))
                    if i == 24 { print("qa: \(label) (from \(String(format: "%.1f", start)) s), time on screen every 50 ms: \(samples.joined(separator: " "))") }
                }
            }
        }
        after(3) {
            let start = model.time
            model.skip(10)
            trace("one press of +10", from: start)
        }
        after(6) {
            let start = model.time
            model.skip(10)
            after(0.15) { model.skip(10) }
            after(0.30) { model.skip(10) }
            after(2.0) { print(String(format: "qa: three quick presses of +10 from %.1f s: now %.1f s (2 s later; three presses should give about %.1f s)", start, model.time, start + 32)) }
        }
        after(10) {
            let start = model.time
            model.skip(-10)
            trace("one press of −10", from: start)
        }
        after(13) { NSApp.terminate(nil) }
    }

    /// Draws the controls as the window does, over a still from the film, so
    /// they can be looked at without screen recording.
    /// TUNNEL_PROBE=clicks: the controls' strip checked point by point, where
    /// every control is, and real clicks (sent through the window, as a mouse or
    /// trackpad sends them) on the bar's empty parts and on the skip buttons'
    /// very edges. Only the play button may pause the film.
    static func probeClicks(_ player: PlayerWindowController) {
        let model = player.model
        guard let window = player.window, let container = window.contentView,
              let overlay = container.subviews.compactMap({ $0 as? OverlayHostingView<PlayerOverlay> }).first,
              let video = container.subviews.compactMap({ $0 as? VideoView }).first else { return }
        window.level = .floating // nothing hovers in a window that others cover
        func after(_ seconds: Double, _ step: @escaping @MainActor () -> Void) {
            DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { MainActor.assumeIsolated { step() } }
        }
        var failures = 0
        func report(_ ok: Bool, _ what: String) {
            if !ok { failures += 1 }
            print("qa: \(ok ? "ok  " : "FAIL") \(what)")
        }
        /// For checks that a person's own pointer or click upsets: one that fails while somebody is
        /// using the Mac is passed over, and says so. (A test's own events don't count: they never
        /// leave the app.)
        func reportAlone(_ ok: Bool, _ what: String) {
            let kinds: [CGEventType] = [.mouseMoved, .leftMouseDown, .leftMouseDragged, .scrollWheel, .keyDown]
            let quiet = kinds.map { CGEventSource.secondsSinceLastEventType(.hidSystemState, eventType: $0) }.min() ?? .infinity
            if !ok, quiet < 6 { return print("qa: skip \(what): somebody is using the Mac") }
            report(ok, what)
        }
        /// A pointer event put on the app's own queue, so it takes the same path as one from a real mouse or trackpad.
        func post(_ type: NSEvent.EventType, _ point: NSPoint) {
            NSApp.postEvent(NSEvent.mouseEvent(with: type, location: point, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                                               windowNumber: window.windowNumber, context: nil, eventNumber: testEventNumber,
                                               clickCount: type == .mouseMoved ? 0 : 1, pressure: type == .leftMouseDown ? 1 : 0)!,
                            atStart: false)
        }
        /// A click like a person's: the pointer arrives, settles, presses, holds for 0.15 s and lets go.
        func click(_ point: NSPoint) { // window coordinates, from the bottom left
            post(.mouseMoved, point)
            after(0.25) {
                Trace.note("test click down at \(Int(point.x)),\(Int(point.y)) (from the bottom left), hit \(container.hitTest(point).map { String(describing: type(of: $0)).components(separatedBy: "<").first! } ?? "nothing")")
                post(.leftMouseDown, point)
                after(0.15) { Trace.note("test click up"); post(.leftMouseUp, point) }
            }
        }
        after(2.5) {
            model.seek(to: min(60, model.duration / 2)) // room to skip both ways
            model.touch()
        }
        after(3.5) {
            model.touch()
            let size = container.bounds.size, band = model.controlsBandHeight
            print("qa: window content \(Int(size.width)) × \(Int(size.height)) pt, title-bar inset \(Int(overlay.safeAreaInsets.top)) pt, controls' strip \(Int(band)) pt")
            var misses = 0
            for y in stride(from: 1.0, to: band, by: 2) {
                for x in stride(from: 1.0, to: size.width, by: 4) {
                    let p = NSPoint(x: x, y: y)
                    if container.hitTest(p) is VideoView || video.ignoresClick?(container.convert(p, to: nil)) != true { misses += 1 }
                }
            }
            report(misses == 0, "every point of the strip (every 4 × 2 pt) belongs to the controls" + (misses > 0 ? " (\(misses) misses)" : ""))
            let above = stride(from: 10.0, to: size.width, by: 20).filter { !(container.hitTest(NSPoint(x: $0, y: band + 4)) is VideoView) }.count
            report(above == 0, "just above the strip, every click reaches the picture")
            // Real clicks: the bar's empty parts and edges, and buttons at their edges, where the old click
            // areas (measured 32 pt too high, the height of the title bar) had a dead strip.
            // Where things are, from the layout: the bar is 70 pt tall, 26 pt up, at most 1040 pt wide, with
            // 10 pt inside each end and 4 pt between items; play 58 pt, the skips 52, the rest 50. From the right: full
            // screen, picture in picture, the TV, audio and subtitles, speed.
            let barWidth = min(size.width - 56, 1040), x0 = (size.width - barWidth) / 2, cy = 26.0 + 35
            enum Expect { case carriesOn, jumps(Double), opensMenu, opensSpeed }
            let hasSpeed = barWidth >= 874 // a smaller window's bar leaves the speed out
            var steps: [(String, NSPoint, Expect)] = [
                ("the bar's left end", NSPoint(x: x0 + 8, y: cy), .carriesOn),
                ("the bar's right end", NSPoint(x: x0 + barWidth - 8, y: cy), .carriesOn),
                ("the bar's bottom-left corner", NSPoint(x: x0 + 22, y: 26 + 3), .carriesOn),
                ("the margin below the bar", NSPoint(x: x0 + 22, y: 10), .carriesOn),
                ("the space beside the title", NSPoint(x: size.width / 2, y: 26 + 70 + 30), .carriesOn),
            ]
            let buttons: [(String, CGFloat, CGFloat, Expect)] = [ // name, centre, radius, what it does
                ("Back 10 seconds", x0 + 10 + 58 + 4 + 26, 26, .jumps(-10)),
                ("Forward 10 seconds", x0 + 10 + 58 + 4 + 52 + 4 + 26, 26, .jumps(10)),
                ("Audio and subtitles", x0 + barWidth - 10 - 3 * 50 - 3 * 4 - 25, 25, .opensMenu),
            ] + (hasSpeed ? [("Speed", x0 + barWidth - 10 - 4 * 50 - 4 * 4 - 25, 25, .opensSpeed)] : [])
            for (name, x, r, expect) in buttons {
                steps.append(("\(name), its bottom edge", NSPoint(x: x, y: cy - r + 2), expect))
                steps.append(("\(name), its bottom-left corner", NSPoint(x: x - r + 3, y: cy - r + 3), expect))
                steps.append(("\(name), its middle", NSPoint(x: x, y: cy), expect))
                steps.append(("\(name), its top edge", NSPoint(x: x, y: cy + r - 2), expect))
            }
            // What else happens during each click: real pointer moves from the queue, and menus still on screen.
            var realMoves = 0
            let watcher = NSEvent.addLocalMonitorForEvents(matching: [.mouseMoved, .leftMouseDragged]) { event in
                realMoves += 1
                return event
            }
            _ = watcher
            @MainActor func menusShowing() -> Int { NSApp.windows.filter { $0.isVisible && String(describing: type(of: $0)).contains("Popover") }.count }
            var at = 0.0
            for (label, point, expect) in steps {
                after(at) {
                    model.touch()
                    let before = (playing: model.isPlaying, time: model.time)
                    realMoves = 0
                    let menusAtClick = menusShowing()
                    let pointer = window.convertPoint(fromScreen: NSEvent.mouseLocation)
                    let pointerNote = window.contentView!.bounds.contains(pointer) ? "pointer in the window at \(Int(pointer.x)),\(Int(pointer.y))" : "pointer outside"
                    defer { after(1.0) { if realMoves > 1 || menusAtClick > 0 { print("qa:      during it: \(realMoves) real pointer moves, \(menusAtClick) menus showing, \(pointerNote)") } } }
                    click(point)
                    after(1.0) {
                        var ok = model.isPlaying == before.playing
                        var note = ok ? "film carried on" : "FILM \(model.isPlaying ? "PLAYED" : "PAUSED")"
                        switch expect {
                        case .carriesOn: break
                        case .jumps(let jump):
                            let moved = model.time - before.time
                            ok = ok && abs(moved - jump) < 2.5
                            note += String(format: ", jumped %+.1f s", moved)
                        case .opensMenu:
                            ok = ok && model.menuOpen
                            note += model.menuOpen ? ", menu opened" : ", NO MENU"
                            model.menuOpen = false
                        case .opensSpeed:
                            ok = ok && model.speedOpen
                            note += model.speedOpen ? ", speeds opened" : ", NO SPEEDS"
                            model.speedOpen = false
                        }
                        report(ok, "a click on \(label) (\(Int(point.x)),\(Int(point.y))): \(note)")
                        if model.isPlaying != before.playing { model.togglePlay() }
                    }
                }
                at += 1.4
            }
            // Hover, with pointer moves sent through the app: the speaker opens the volume
            // level, the level stays open while the pointer travels up into it, and closes once it leaves.
            @MainActor func move(_ point: NSPoint) {
                let event = NSEvent.mouseEvent(with: .mouseMoved, location: point, modifierFlags: [],
                                               timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                                               context: nil, eventNumber: testEventNumber, clickCount: 0, pressure: 0)!
                NSApp.postEvent(event, atStart: false) // through the app's queue, like a real pointer move
            }
            let speaker = NSPoint(x: x0 + barWidth - 10 - (hasSpeed ? 5 : 4) * 54 - 25, y: cy)
            // Waits until `condition` holds or `within` seconds pass, then says which: a busy Mac can
            // take a while to deliver the pointer's moves, so no fixed wait decides a check.
            @MainActor func waitFor(_ condition: @escaping @MainActor () -> Bool, within: Double,
                                    then: @escaping @MainActor (Bool) -> Void) {
                if condition() { return then(true) }
                guard within > 0 else { return then(false) }
                after(0.1) { waitFor(condition, within: within - 0.1, then: then) }
            }
            // Nothing hovers while the screen is locked or another app is in front (clicks still
            // arrive): the hover checks can't run then, and say so instead of failing. To run them,
            // open the copy with `open`, without -g, on a Mac nobody is using.
            let locked = (CGSessionCopyCurrentDictionary() as? [String: Any])?["CGSSessionScreenIsLocked"] as? Bool == true
            // Nor with the Mac's real pointer resting on the Dock. On a Mac nobody is using, it waits
            // over the picture during these checks, and then goes back to where it was.
            let rested = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: .mouseMoved) > 20
            let inside = window.frame.contains(NSEvent.mouseLocation)
            let hovers = !locked && NSApp.isActive && (inside || rested)
            if !hovers {
                print("qa: skip the volume level's hover checks: \(locked ? "the screen is locked" : NSApp.isActive ? "somebody's pointer is elsewhere" : "another app is in front")")
            }
            let pointer = CGEvent(source: nil)?.location
            let middle = CGPoint(x: window.frame.midX, y: (NSScreen.screens.first?.frame.maxY ?? 0) - window.frame.midY)
            after(at + 0.3) {
                if hovers && !inside { CGWarpMouseCursorPosition(middle) }
                model.touch()
                move(NSPoint(x: size.width / 2, y: size.height / 2))
                after(0.3) { move(speaker) }
                waitFor({ !hovers || model.volumeOpen }, within: 3) { opened in
                if hovers { reportAlone(opened, "resting on the speaker opens the volume level") }
                // Up into the level (it sits 72 pt above the speaker's bottom, 150 pt tall), 6 pt at a time.
                let steps = Array(stride(from: cy, through: 26 + 9 + 72 + 75, by: 6))
                for (i, y) in steps.enumerated() {
                    after(Double(i) * 0.03) { move(NSPoint(x: speaker.x, y: y)) }
                }
                after(Double(steps.count) * 0.03 + 0.4) {
                waitFor({ !hovers || model.volumeOpen }, within: 1.5) { stayed in
                if hovers { reportAlone(stayed, "moving up into the level keeps it open") }
                move(NSPoint(x: size.width / 2, y: size.height / 2))
                waitFor({ !model.volumeOpen }, within: 3) { closed in
                    if hovers { reportAlone(closed, "leaving the level closes it") }
                    if hovers, !inside, let pointer, let now = CGEvent(source: nil)?.location, hypot(now.x - middle.x, now.y - middle.y) < 2 {
                        CGWarpMouseCursorPosition(pointer) // (unless somebody took it meanwhile)
                    }
                    let picture = NSPoint(x: size.width / 2, y: size.height / 2)
                    guard NSApp.isActive else {
                        // Someone else's app is in front, so macOS won't bring a window forward for a test's
                        // click (that takes the real mouse). Tunnel's own part, checked directly: the picture
                        // turns a first click away, and a click it's given pauses the film.
                        report(inCorner || video.acceptsFirstMouse(for: nil) == false, inCorner ? "(first clicks are looked at in front)" :
                               "a first click on the picture of a window that isn't in front only brings it forward: the picture turns it away (another app is in front, so macOS's part wasn't run)")
                        let before = model.isPlaying
                        @MainActor func event(_ type: NSEvent.EventType) -> NSEvent {
                            NSEvent.mouseEvent(with: type, location: picture, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                                               windowNumber: window.windowNumber, context: nil, eventNumber: testEventNumber,
                                               clickCount: 1, pressure: type == .leftMouseDown ? 1 : 0)!
                        }
                        NSApp.postEvent(event(.leftMouseUp), atStart: false) // what the picture waits for after the press
                        video.mouseDown(with: event(.leftMouseDown))
                        after(1.0) {
                            report(model.isPlaying != before, "then a click on the picture \(before ? "pauses" : "plays") the film")
                            if model.isPlaying != before { model.togglePlay() }
                            print("qa: clicks and hover: \(failures == 0 ? "all passed" : "\(failures) failed")")
                            NSApp.terminate(nil)
                        }
                        return
                    }
                    // Another window takes the focus; then a first click on the picture only brings the
                    // player forward, and a second one pauses as usual.
                    let other = NSWindow(contentRect: NSRect(x: 40, y: 40, width: 240, height: 120), styleMask: [.titled],
                                         backing: .buffered, defer: false)
                    other.isReleasedWhenClosed = false
                    other.makeKeyAndOrderFront(nil)
                    after(0.5) {
                        reportAlone(!window.isKeyWindow, "another window took the focus")
                        let before = model.isPlaying
                        click(picture)
                        after(1.0) {
                            reportAlone(model.isPlaying == before && window.isKeyWindow,
                                   "a first click on the picture of a window that isn't in front brings it forward and leaves the film playing")
                            if model.isPlaying != before { model.togglePlay() }
                            let now = model.isPlaying
                            click(picture)
                            after(1.0) {
                                reportAlone(model.isPlaying != now, "then a click on the picture \(now ? "pauses" : "plays") the film")
                                if model.isPlaying != now { model.togglePlay() }
                                other.close()
                                print("qa: clicks and hover: \(failures == 0 ? "all passed" : "\(failures) failed")")
                                NSApp.terminate(nil)
                            }
                        }
                    }
                }
                }
                }
                }
            }
        }
    }

    /// TUNNEL_PROBE=episodes, on testdata/episodes/Harbour Lights S01E01.mkv (scripts/make-episode-clips.sh):
    /// the chapters, a click on Skip Intro, Up Next at the credits, Watch credits, Up Next again after
    /// seeking back (its buttons taking clicks with the controls hidden), and the countdown playing
    /// the next episode in the same window.
    static func probeEpisodes(_ player: PlayerWindowController) {
        guard let window = player.window, let container = window.contentView else { return }
        func post(_ type: NSEvent.EventType, _ point: NSPoint) { // through the app's queue, like a real mouse
            NSApp.postEvent(NSEvent.mouseEvent(with: type, location: point, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                                               windowNumber: window.windowNumber, context: nil, eventNumber: testEventNumber,
                                               clickCount: type == .mouseMoved ? 0 : 1, pressure: type == .leftMouseDown ? 1 : 0)!,
                            atStart: false)
        }
        func click(_ point: NSPoint) { // window coordinates, from the bottom left
            post(.mouseMoved, point)
            after(0.25) { post(.leftMouseDown, point); after(0.15) { post(.leftMouseUp, point) } }
        }
        // The corner's buttons, from the layout: ending where the bar ends, bottom 124 pt up, about 42 pt tall;
        // Skip Intro 140 pt wide; Next episode 184 and Watch credits 150, 10 pt apart.
        let row = PlayerModel.cornerBottom + 20
        func right(_ inset: CGFloat) -> NSPoint {
            NSPoint(x: container.bounds.width - PlayerModel.cornerTrailing(in: container.bounds.width) - inset, y: row)
        }
        let first = player.model
        after(2) {
            check(first.markers?.intro == 8...23 && first.markers?.credits == 95, "chapters: the intro runs 8–23 s and the credits start at 95 s")
            check(first.nextEpisode?.lastPathComponent == "Harbour Lights S01E02.mkv", "the next episode is S01E02, from the folder")
            first.seek(to: 10)
        }
        after(3.5) {
            check(first.skippable?.label == "Skip Intro", "in the intro, Skip Intro shows")
            click(right(70))
        }
        after(5) {
            check(first.time > 22 && first.time < 26.5 && first.isPlaying,
                  String(format: "a click on Skip Intro jumps to the end of the intro and keeps playing (at %.1f s)", first.time))
            first.seek(to: 93)
        }
        after(8) {
            check(first.upNextProgress != nil, "at the credits, Up Next shows")
            click(right(184 + 10 + 75))
        }
        after(9.5) {
            check(first.upNextProgress == nil && first.isPlaying, "Watch credits puts Up Next away, and the credits play on")
            first.seek(to: 90)
        }
        after(16.5) {
            check(first.upNextProgress != nil, "seeking back before the credits brings Up Next back")
            first.setMuted(true) // the next episode must keep it
            let hidden = !first.controlsVisible
            let owned = !(container.hitTest(right(92)) is VideoView)
            check(owned, "Up Next's buttons take clicks" + (hidden ? " with the controls hidden" : " (the controls were showing)"))
        }
        after(28) {
            let now = player.model
            check(now !== first && now.url.lastPathComponent == "Harbour Lights S01E02.mkv" && now.isPlaying && window.isVisible,
                  "the countdown plays the next episode, in the same window")
            check(now.muted && now.volume == first.volume, "the next episode keeps the sound as it was left: muted, at the same volume")
            check(now.markers?.intro == 8...23 && now.nextEpisode?.lastPathComponent == "Harbour Lights S01E03.mkv",
                  "the next episode has its own chapters and its own next episode")
            // Skip Intro with the controls faded away: the pointer rests on the picture, then a click on the button.
            now.seek(to: 9)
            post(.mouseMoved, NSPoint(x: container.bounds.midX, y: container.bounds.midY))
        }
        after(33.5) {
            let now = player.model
            check(!now.controlsVisible && now.skippable != nil, "in the next episode's intro, Skip Intro shows with the controls hidden")
            click(right(70))
        }
        after(35) {
            let now = player.model
            check(now.time > 22 && now.time < 26.5 && now.isPlaying,
                  String(format: "with the controls hidden, a click on Skip Intro still skips it, and the film plays on (at %.1f s)", now.time))
            // Settings: intros skipped by themselves, and Up Next waiting for a click.
            Preferences.shared.skipIntros = true
            Preferences.shared.playNextEpisode = false
            now.seek(to: 6)
        }
        after(40) {
            let now = player.model
            check(now.time > 22 && now.time < 28 && now.isPlaying,
                  String(format: "with “Skip intros automatically” on, the intro skips itself (at %.1f s)", now.time))
            now.seek(to: 12) // back into it: the viewer wants to see it
        }
        after(42.5) {
            let now = player.model
            check(now.time > 13 && now.time < 17 && now.skippable != nil,
                  String(format: "going back into an intro that skipped itself plays it, with Skip Intro on offer (at %.1f s)", now.time))
            now.seek(to: 96)
        }
        after(55) {
            let now = player.model
            check(now.url.lastPathComponent == "Harbour Lights S01E02.mkv",
                  "with “Play the next episode automatically” off, the episode stays (\(now.url.lastPathComponent))")
            check(now.upNextProgress == 0 || now.ended, "Up Next waits for a click: no countdown, and nothing plays by itself at the end")
            finish()
        }
    }

    /// TUNNEL_PROBE=credits, on testdata/credits/The Night Ferry (2024).mkv (scripts/make-credits-clips.sh:
    /// credits from 160 s, a scene at 195–215 s, credits again to 240 s, and no chapters): the credits and
    /// the scene are found; the corner's button goes to the scene, then out of the film, which is watched.
    static func probeCredits(_ player: PlayerWindowController) {
        guard let window = player.window, let container = window.contentView else { return }
        checkCreditsSearch()
        let model = player.model
        var closed = false
        player.onClose = { closed = true } // instead of going back to the library
        func post(_ type: NSEvent.EventType, _ point: NSPoint) {
            NSApp.postEvent(NSEvent.mouseEvent(with: type, location: point, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                                               windowNumber: window.windowNumber, context: nil, eventNumber: testEventNumber,
                                               clickCount: type == .mouseMoved ? 0 : 1, pressure: type == .leftMouseDown ? 1 : 0)!,
                            atStart: false)
        }
        let button = NSPoint(x: container.bounds.width - PlayerModel.cornerTrailing(in: container.bounds.width) - 70, y: PlayerModel.cornerBottom + 20)
        let middle = NSPoint(x: container.bounds.midX, y: container.bounds.midY)
        func click() {
            post(.mouseMoved, button)
            after(0.25) { post(.leftMouseDown, button); after(0.15) { post(.leftMouseUp, button) } }
        }
        func whenLooked(_ tries: Int, _ then: @escaping @MainActor () -> Void) {
            if model.lookedForCredits != nil || tries == 0 { then() } else { after(0.5) { whenLooked(tries - 1, then) } }
        }
        whenLooked(80) {
            print("qa: \(model.lookedForCredits ?? "never looked for the credits")")
            let credits = model.markers?.credits ?? 0, scene = model.markers?.scenes.first
            check(credits >= 160 && credits <= 166, String(format: "the credits are found where they start, 160 s (%.1f s)", credits))
            check(model.markers?.scenes.count == 1 && (scene?.lowerBound ?? 0) > 188 && (scene?.lowerBound ?? 0) <= 195.1 && (scene?.upperBound ?? 0) >= 212,
                  "the scene between them too, from its start (\(scene.map { "\($0)" } ?? "none"))")
            check(model.skippable == nil, "nothing to skip before the credits")
            model.seek(to: 157)
            post(.mouseMoved, middle)
            after(11) {
                check(model.skippable == PlayerModel.Skip(label: "Skip to Scene", end: scene?.lowerBound, note: "There’s one more scene to come")
                      && !model.controlsVisible, "as the credits start, the button offers the scene to come, with the controls hidden")
                model.seek(to: 180)
                post(.mouseMoved, middle)
            }
            after(12.5) { check(model.skippable != nil, "later in the credits, the button comes with the controls") }
            after(17) {
                check(model.skippable == nil && !model.controlsVisible, "and goes with them: nothing sits on the credits")
                post(.mouseMoved, middle)
                after(0.3) { click() }
            }
            after(19.5) {
                check(model.time >= (scene?.lowerBound ?? 0) && model.time < (scene?.lowerBound ?? 0) + 4 && model.isPlaying,
                      String(format: "a click goes to the start of the scene, and it plays (at %.1f s)", model.time))
                model.seek(to: 201)
            }
            after(20.5) {
                check(model.skippable == nil, "nothing to skip in the scene")
                model.seek(to: 218)
            }
            after(22) {
                check(model.skippable == PlayerModel.Skip(label: "Skip Credits"), "in the last credits, Skip Credits (\(model.skippable?.label ?? "nothing"))")
                let film = ViewerMemory.key(for: model.url)
                check(ViewerMemory.watched[film] == nil, "not watched yet")
                click()
                after(1.5) {
                    check(closed && !window.isVisible, "Skip Credits closes the film")
                    check(ViewerMemory.watched[film] != nil && ViewerMemory.resumePoint(for: model.url, duration: model.duration) == nil,
                          "and it’s watched, with nothing to resume")
                    finish()
                }
            }
        }
    }

    /// TUNNEL_PROBE=credits-look, on any film: only says where its credits were found, to compare by eye.
    /// With TUNNEL_CREDITS_PICTURES=1, also what it sees in each picture: its time, how dark, how many lines of writing.
    static func probeCreditsLook(_ player: PlayerWindowController) {
        if ProcessInfo.processInfo.environment["TUNNEL_CREDITS_PICTURES"] != nil {
            let (path, duration) = (player.model.url.path, player.model.duration)
            let reader = Thumbnails(path: path, width: CreditsFinder.width)
            let step = max(2, duration * 0.4 / 75)
            print("qa: pictures: " + stride(from: duration * 0.6, to: duration, by: step).map { time in
                guard let seen = reader.look(at: time) else { return "\(Int(time)):none" }
                let (dark, lines) = CreditsFinder.measure(seen.picture)
                return "\(Int(time))→\(Int(seen.time)):\(Int(dark * 100))%/\(lines)"
            }.joined(separator: " "))
        }
        func wait(_ tries: Int) {
            if let words = player.model.lookedForCredits {
                print("qa: \(player.model.url.lastPathComponent): \(words)")
                check(true, "looked")
                finish()
            } else if tries == 0 {
                check(false, "\(player.model.url.lastPathComponent): never finished looking")
                finish()
            } else {
                after(0.5) { wait(tries - 1) }
            }
        }
        wait(200)
    }

    /// The search for the credits, on films told rather than made: a two-hour one, one with cards of
    /// writing in it, one without credits, one whose studio's logo ends it, and one that can't be read.
    private static func checkCreditsSearch() {
        func search(_ duration: Double, known: Double? = nil, gop: Double = 4,
                    _ film: @escaping (Double) -> CreditsFinder.Look?) -> (found: CreditsFinder.Found?, looks: Int) {
            var looks = 0
            let found = CreditsFinder.search(duration: duration, known: known) { time in
                looks += 1
                let full = (time / gop).rounded(.down) * gop // full pictures come every `gop` seconds
                return film(full).map { ($0, full) }
            }
            return (found, looks)
        }
        // Credits at 1:52:00, a scene at 1:55:00–1:55:50, more credits, a last scene at 1:59:20.
        let long = search(7_200, gop: 10) { t in
            t < 6_720 ? .picture : t < 6_900 ? .credits : t < 6_950 ? .picture : t < 7_160 ? .credits : .picture
        }
        let scenes = long.found?.scenes ?? []
        check((6_720...6_732).contains(long.found?.credits ?? 0) && scenes.count == 2
              && (6_885...6_900).contains(scenes.first?.lowerBound ?? 0) && (7_145...7_160).contains(scenes.last?.lowerBound ?? 0),
              "a two-hour film: its credits, the scene between them and the one after (\(long.looks) pictures looked at)")
        let cards = search(5_400) { t in (4_000..<4_020).contains(t) || (4_500..<4_530).contains(t) ? .credits : t < 5_100 ? .picture : .credits }
        check((5_100...5_106).contains(cards.found?.credits ?? 0) && cards.found?.scenes.isEmpty == true,
              "cards of writing in the film aren't its credits (\(cards.found?.credits ?? 0) s)")
        check(search(5_400) { _ in .picture }.found == CreditsFinder.Found(), "a film without credits has none")
        check(search(5_400) { t in (4_000..<4_200).contains(t) ? .credits : .picture }.found == CreditsFinder.Found(),
              "a page read for minutes in the middle of a film isn't its credits")
        check(search(5_400) { t in Int(t / 60) % 4 == 0 ? .picture : .credits }.found == CreditsFinder.Found(),
              "a lecture, with writing all along, has none")
        let logo = search(5_400) { t in t < 5_000 ? .picture : t < 5_388 ? .credits : .picture }
        check(logo.found?.credits != nil && logo.found?.scenes.isEmpty == true, "a studio's logo at the end isn't a scene")
        let black = search(5_400, known: 5_000) { t in t < 5_100 ? .credits : t < 5_200 ? .black : t < 5_300 ? .picture : .credits }
        check(black.found?.credits == 5_000 && black.found?.scenes.count == 1 && (5_185...5_200).contains(black.found?.scenes[0].lowerBound ?? 0),
              "credits its chapters name are kept, and the scene after a long black found")
        check(search(5_400) { _ in nil }.found == nil, "a film that can't be read is left for another time")
        check(TMDB.sceneAfterCredits(["keywords": ["keywords": [["id": 1, "name": "superhero"], ["id": 2, "name": "aftercreditsstinger"]]]])
              && !TMDB.sceneAfterCredits(["keywords": ["keywords": [["id": 1, "name": "superhero"]]]]) && !TMDB.sceneAfterCredits([:]),
              "TMDB's keywords say when a scene comes after the credits")
    }

    // MARK: The library

    /// Before the library opens for TUNNEL_SELFTEST=library: its own database and pictures, empty.
    static func emptyLibrary() {
        let database = LibraryModel.databaseURL.path
        for file in [database] + ["spare", "damaged"].map({ LibrarySpare.place(database, $0) }) {
            for suffix in ["", "-wal", "-shm"] { try? FileManager.default.removeItem(atPath: file + suffix) }
        }
        try? FileManager.default.removeItem(at: CardPictures.folder)
        try? FileManager.default.removeItem(at: Previews.folder)
        try? FileManager.default.removeItem(at: ServerFiles.kept)
        if ProcessInfo.processInfo.environment["TUNNEL_PROBE"] == "spare" { SpareTest.prepare() }
    }

    /// TUNNEL_SELFTEST=library, with no film: the first-run screen; adding testdata/library/Films and
    /// testdata/episodes (scripts/make-library-clips.sh and make-episode-clips.sh); films and shows sorted
    /// out; a card picture made and kept; then prototype 6's drive image plugged in (read-only), its films
    /// added, and pulled out like a cable: they stay, say which drive to connect, and are back when it is.
    static func library(_ controller: LibraryWindowController) {
        if ProcessInfo.processInfo.environment["TUNNEL_PROBE"] == "tmdb" { return libraryTMDB(controller) }
        if ProcessInfo.processInfo.environment["TUNNEL_PROBE"] == "match" { return MatchTest.run(controller) }
        if ProcessInfo.processInfo.environment["TUNNEL_PROBE"] == "spare" { return SpareTest.run(controller) }
        if ProcessInfo.processInfo.environment["TUNNEL_PROBE"] == "titles" { return TitleTest.run() }
        if ProcessInfo.processInfo.environment["TUNNEL_PROBE"] == "new-files" { return NewFilesTest.run(controller) }
        if ProcessInfo.processInfo.environment["TUNNEL_PROBE"] == "network-library" { return NetworkTest.library(controller) }
        if ProcessInfo.processInfo.environment["TUNNEL_PROBE"] == "cloud" { return CloudTest.library(controller) }
        if ProcessInfo.processInfo.environment["TUNNEL_PROBE"] == "web" { return WebTest.run() }
        if ProcessInfo.processInfo.environment["TUNNEL_PROBE"] == "servers" { return ServerTest.run() }
        if ProcessInfo.processInfo.environment["TUNNEL_PROBE"] == "server-library" { return ServerLibraryTest.run(controller) }
        if ProcessInfo.processInfo.environment["TUNNEL_PROBE"] == "server-ftp" { return FTPTest.run(controller) }
        if ProcessInfo.processInfo.environment["TUNNEL_PROBE"] == "smooth" { return librarySmooth(controller) }
        if ProcessInfo.processInfo.environment["TUNNEL_PROBE"] == "odd-files" { return libraryOddFiles(controller) }
        let model = controller.model
        let testdata = Bundle.main.bundleURL.deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("testdata")
        func driveAway() {
            let image = testdata.appendingPathComponent("p6/drive-a.dmg").path
            let attached = hdiutil(["attach", "-nobrowse", "-readonly", image])
            guard let mount = mountPoint(attached),
                  mount.hasPrefix("/Volumes/") else {
                check(false, "prototype 6's drive image plugs in (\(attached.trimmingCharacters(in: .whitespacesAndNewlines)))")
                return finish()
            }
            let name = (mount as NSString).lastPathComponent
            model.addFolders([URL(fileURLWithPath: mount).appendingPathComponent("Movies")]) {
                let before = model.entries.count
                let onDrive = model.entries.filter { $0.drive == name }
                check(onDrive.count >= 2 && onDrive.allSatisfy(\.connected),
                      "a drive's films join the library: \(onDrive.map(\.title).joined(separator: ", ")) on “\(name)”")
                check(onDrive.first { $0.title == "Film One" }?.year == 2024, "a film in a “Title (Year)” folder takes its year from the folder")
                _ = hdiutil(["detach", "-force", mount]) // like a cable coming out
                after(2) {
                    model.reload {
                        let away = model.entries.filter { $0.drive == name }
                        check(model.entries.count == before && away.count == onDrive.count && away.allSatisfy { !$0.connected },
                              "pulled out, its films stay in the library, marked not connected")
                        check(model.drives.first { $0.name == name }?.connected == false, "the sidebar shows “\(name)” as not connected")
                        guard let film = away.first else { return finish() }
                        model.play(film)
                        after(1) {
                            check(model.away?.headline.hasPrefix("Connect '\(name)'") == true && model.away?.facts.hasPrefix("Last connected on") == true,
                                  "playing one opens the drive-away page: “\(model.away?.headline ?? "nothing")” (\(model.away?.facts ?? ""))")
                            check(model.away?.headline.hasSuffix("to play '\(film.title)'.") == true,
                                  "the page names the film as the library does (“\(film.title)”), not its file")
                            // "Play when it's connected": caught here, so nothing really plays.
                            var played: URL?
                            model.onPlay = { url, _ in played = url }
                            if let away = model.away { model.playWhenConnected(away.entry) }
                            _ = hdiutil(["attach", "-nobrowse", "-readonly", image])
                            after(2) {
                                model.reload {
                                    check(model.entries.filter { $0.drive == name }.allSatisfy(\.connected), "plugged back in, they can play again")
                                    check(played?.lastPathComponent == film.url.lastPathComponent, "“Play when it’s connected” plays it as soon as the drive is back")
                                    model.searchText = "orchard"
                                    check(model.searchResults.map(\.title) == ["The Quiet Orchard"], "searching “orchard” finds The Quiet Orchard")
                                    model.searchText = "lighthouse keeper"
                                    check(model.searchResults.map(\.title) == ["Harbour Lights"], "searching a show's story finds the show")
                                    model.searchText = ""
                                    manage(model, drive: name, testdata: testdata) {
                                        _ = hdiutil(["detach", "-force", "/Volumes/\(name)"])
                                        finish()
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
        after(1.5) {
            check(model.loaded && model.isEmpty, "an empty library opens on the first-run screen")
            model.addFolders([testdata.appendingPathComponent("library/Films"), testdata.appendingPathComponent("episodes")]) {
                let films = model.films.map(\.title)
                check(films == ["Long Way Home", "Saltwater", "The Quiet Orchard"], "three films, by title: \(films.joined(separator: ", "))")
                let shows = model.shows
                check(shows.count == 1 && shows[0].name == "Harbour Lights" && shows[0].episodes.compactMap { $0.episode?.episode } == [1, 2, 3],
                      "one show, Harbour Lights, its episodes 1 to 3 in order")
                check(model.drives.contains { $0.folders.map(\.name).sorted() == ["Films", "episodes"] }, "the folders' drive is listed with both folders")
                // The viewer's own details and artwork (scripts/make-library-clips.sh and make-episode-clips.sh write them).
                let orchard = model.films.first { $0.title == "The Quiet Orchard" }
                check(orchard?.plot?.hasPrefix("Two sisters") == true && orchard?.year == 2026 && orchard?.genres == ["Drama", "Mystery"]
                      && orchard?.certification == "12A" && orchard?.poster != nil && orchard?.backdrop != nil,
                      "a film's own NFO file and artwork are read: story, year, genres, rating, poster and backdrop")
                let saltwater = model.films.first { $0.title == "Saltwater" }
                check(saltwater?.plot == nil && saltwater?.poster == nil && saltwater?.year == 2019,
                      "a film without them keeps the title and year from its name, and gets a frame for a poster")
                let pilot = model.shows.first?.episodes.first
                check(pilot?.detail == "S1 · E1  Low Tide" && pilot?.showPlot != nil && pilot?.showPoster != nil,
                      "a show's own tvshow.nfo and poster are read, and an episode's own title: \(pilot?.detail ?? "none")")
                Task { @MainActor in
                    var poster: NSImage?, frame: NSImage?
                    if let orchard { poster = await model.pictures.art("\(orchard.id)-poster", from: orchard.poster, longestSide: 720) }
                    if let first = model.films.first { frame = await model.pictures.frame(for: first) }
                    after(1) { // the kept copies are written off the main thread
                        let id = model.films.first?.id ?? -1
                        check(frame != nil && model.pictures.cachedFrame(id) != nil
                              && FileManager.default.fileExists(atPath: CardPictures.folder.appendingPathComponent("\(id).jpg").path),
                              "a card's picture is made from the film, and kept")
                        let key = "\(orchard?.id ?? -1)-poster"
                        check(poster != nil && model.pictures.cachedArt(key, from: orchard?.poster) != nil
                              && FileManager.default.fileExists(atPath: CardPictures.folder.appendingPathComponent(key + ".jpg").path),
                              "a film's own poster is shown, and kept for when its drive is away")
                        watchedMarks(model) { driveAway() }
                    }
                }
            }
        }
    }

    /// Ticks and the next episode: Mark as Watched and Unwatched on a film; an episode watched to
    /// the end, whose next one then waits in Continue Watching until it's set aside; an episode
    /// under way, which comes first; and a whole show marked unwatched, which starts afresh.
    private static func watchedMarks(_ model: LibraryModel, then done: @escaping @MainActor () -> Void) {
        guard let saltwater = model.films.first(where: { $0.title == "Saltwater" }), let show = model.shows.first, show.episodes.count == 3 else {
            check(false, "Saltwater and Harbour Lights' three episodes are in the library")
            return done()
        }
        let first = show.episodes[0], second = show.episodes[1], third = show.episodes[2]
        ViewerMemory.remember(1000, duration: 6000, for: saltwater.url) // left part-way
        after(1) { // the library hears of a place a moment later
            check(model.progress(saltwater) != nil && model.continueWatching.contains(saltwater) && !model.isWatched(saltwater),
                  "a film left part-way is in Continue Watching, without a tick")
            model.setWatched([saltwater], true)
            check(model.isWatched(saltwater) && model.progress(saltwater) == nil && !model.continueWatching.contains(saltwater),
                  "“Mark as Watched” ticks it and takes it out of Continue Watching")
            model.setWatched([saltwater], false)
            check(!model.isWatched(saltwater), "“Mark as Unwatched” takes the tick away")
            check(model.nextUp(in: show) == first && !model.continueWatching.contains { $0.title == show.name },
                  "a show nobody has started offers its first episode, and isn't in Continue Watching")
            ViewerMemory.remember(3000, duration: 3000, for: first.url) // watched to the end
            after(1) {
                check(model.isWatched(first) && model.nextUp(in: show) == second && model.continueWatching.first == second && model.isUpNext(second),
                      "an episode watched to the end gets its tick, and the next one waits first in Continue Watching")
                model.forgetPlace(second)
                check(!model.continueWatching.contains(second) && model.nextUp(in: show) == second,
                      "“Remove from Continue Watching” sets the next episode aside; the show's page still offers it")
                ViewerMemory.remember(1130, duration: 3000, for: third.url) // part-way through the third
                after(1) {
                    check(model.nextUp(in: show) == third && model.continueWatching.first == third && !model.isUpNext(third),
                          "an episode under way is the one the show offers, and comes first")
                    model.setWatched(show.episodes, false)
                    check(show.episodes.allSatisfy { !model.isWatched($0) && model.progress($0) == nil } && model.continueWatching.isEmpty
                          && model.nextUp(in: show) == first, "“Mark All as Unwatched” starts the show afresh")
                    done()
                }
            }
        }
    }

    /// The viewer tidying their library: a film removed and put back; the episodes folder removed
    /// (its show goes, its files stay, its pictures go); Films changed to the folder around it (the
    /// same films, with their history); a drive removed; then the last folder, which forgets its
    /// drive and brings back the first-run screen.
    private static func manage(_ model: LibraryModel, drive name: String, testdata: URL, then done: @escaping @MainActor () -> Void) {
        guard let orchard = model.films.first(where: { $0.title == "The Quiet Orchard" }) else {
            check(false, "The Quiet Orchard is in the library, to remove")
            return done()
        }
        // The films from this Mac's folders (the drive image's two are in the library too).
        func ours() -> [LibraryEntry] { model.films.filter { $0.drive != name } }
        model.hide([orchard]) {
            check(ours().count == 2 && model.hiddenCount == 1 && !model.films.contains { $0.id == orchard.id },
                  "“Remove from Library” takes a film out, and Settings can count it")
            model.unhideAll {
                check(ours().count == 3 && model.hiddenCount == 0, "“Put back” brings it back")
                guard let episodes = model.drives.flatMap(\.folders).first(where: { $0.name == "episodes" }),
                      let episode = model.shows.first?.episodes.first else {
                    check(false, "the episodes folder is listed")
                    return done()
                }
                // A stand-in for the card picture made for one of its episodes: it must go with it.
                let picture = CardPictures.folder.appendingPathComponent("\(episode.id).jpg")
                try? FileManager.default.createDirectory(at: CardPictures.folder, withIntermediateDirectories: true)
                FileManager.default.createFile(atPath: picture.path, contents: Data([0xFF]))
                let folderPath = testdata.appendingPathComponent("episodes").path
                let filesBefore = try? FileManager.default.contentsOfDirectory(atPath: folderPath).count
                model.removeFolder(episodes.id) {
                    let filesAfter = try? FileManager.default.contentsOfDirectory(atPath: folderPath).count
                    check(model.shows.isEmpty && ours().count == 3 && model.folder(episodes.id) == nil,
                          "removing the episodes folder takes its show out of the library; the films stay")
                    check(filesBefore != nil && filesBefore == filesAfter, "no file in that folder was touched (\(filesAfter ?? 0) still there)")
                    after(1) {
                        check(!FileManager.default.fileExists(atPath: picture.path), "the removed episodes' card pictures are deleted too")
                        guard let films = model.drives.flatMap(\.folders).first(where: { $0.name == "Films" }) else {
                            check(false, "the Films folder is listed")
                            return done()
                        }
                        let ids = Set(model.films.map(\.id))
                        model.changeFolder(films.id, to: testdata.appendingPathComponent("library")) {
                            let folders = model.drives.flatMap(\.folders).map(\.name)
                            check(Set(model.films.map(\.id)) == ids && folders.contains("library") && !folders.contains("Films"),
                                  "changing Films to the folder around it keeps the same three films, with their history")
                            guard let away = model.drives.first(where: { $0.name == name }) else {
                                check(false, "“\(name)” is listed")
                                return done()
                            }
                            model.removeDrive(away.id) {
                                check(!model.drives.contains { $0.name == name } && !model.entries.contains { $0.drive == name },
                                      "removing “\(name)” takes the drive and its films out of the library")
                                guard let library = model.drives.flatMap(\.folders).first(where: { $0.name == "library" }) else {
                                    check(false, "the library folder is listed")
                                    return done()
                                }
                                model.removeFolder(library.id) {
                                    check(model.drives.isEmpty && model.entries.isEmpty && model.isEmpty,
                                          "removing the last folder forgets its drive too, and the first-run screen is back")
                                    done()
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // MARK: Odd files

    /// TUNNEL_SELFTEST=library TUNNEL_PROBE=odd-files: a folder of things named like films that
    /// aren't (an empty file, text, a picture, a folder, a pipe that never answers, links that loop)
    /// beside real films with a very long name, an emoji and right-to-left name, and a link to a
    /// film. Adding it finishes promptly, takes the three films, and leaves the rest out. Then a
    /// folder added through a shortcut on the same disk: in with its film, and out again without a trace.
    static func libraryOddFiles(_ controller: LibraryWindowController) {
        let model = controller.model
        let testdata = Bundle.main.bundleURL.deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("testdata")
        let film = testdata.appendingPathComponent("library/Films/Saltwater (2019).mkv")
        let folder = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("tunnel-odd-files", isDirectory: true)
        let files = FileManager.default
        try? files.removeItem(at: folder)
        try? files.createDirectory(at: folder, withIntermediateDirectories: true)
        func at(_ name: String) -> URL { folder.appendingPathComponent(name) }
        files.createFile(atPath: at("Empty (2020).mkv").path, contents: Data())
        files.createFile(atPath: at("Not a Film (2021).mkv").path, contents: Data("just some words\n".utf8))
        files.createFile(atPath: at("A Picture (2022).mp4").path, contents: Data([0xFF, 0xD8, 0xFF, 0xE0] + Array(repeating: 0x42, count: 4096)))
        files.createFile(atPath: at(".Hidden (2019).mkv").path, contents: Data())
        try? files.createDirectory(at: at("A Folder (2024).mkv"), withIntermediateDirectories: true)
        mkfifo(at("A Pipe (2023).mkv").path, 0o644) // opening it for reading waits for a writer, forever
        try? files.createSymbolicLink(atPath: at("Loop A (2025).mkv").path, withDestinationPath: at("Loop B (2025).mkv").path)
        try? files.createSymbolicLink(atPath: at("Loop B (2025).mkv").path, withDestinationPath: at("Loop A (2025).mkv").path)
        let long = String(repeating: "A Very Long Title ", count: 13) + "(2019).mkv" // about 230 bytes
        let unusual = "دمعة القمر 🌙 Moon Tears (2019).mkv"
        for name in [long, unusual] { try? files.copyItem(at: film, to: at(name)) }
        try? files.createSymbolicLink(atPath: at("Linked (2019).mkv").path, withDestinationPath: film.path)
        let started = Date()
        var finished = false
        after(60) {
            guard !finished else { return }
            check(false, "adding a folder of odd files finishes (still going after 60 s: something waits forever)")
            finish()
        }
        after(1.5) {
            model.addFolders([folder]) {
                finished = true
                let took = Date().timeIntervalSince(started) - 1.5
                let byName = Dictionary(model.entries.map { ($0.url.lastPathComponent, $0) }, uniquingKeysWith: { first, _ in first })
                let films: Set = [long, unusual, "Linked (2019).mkv"]
                let waiting: Set = ["Empty (2020).mkv", "Not a Film (2021).mkv", "A Picture (2022).mp4"]
                check(took < 30, String(format: "adding a folder of odd files finishes promptly (%.1f s)", took))
                // Files the engine can't read yet wait in the library, by design: a film still
                // being copied plays once it's whole.
                check(Set(byName.keys) == films.union(waiting) && films.allSatisfy { (byName[$0]?.duration ?? 0) > 0 }
                      && waiting.allSatisfy { byName[$0]?.streams?.hasPrefix("can't be read yet") == true },
                      "the long, the emoji and right-to-left, and the linked film play; the empty file, text and picture wait as “can't be read yet”; the folder, pipe, loops and hidden file are left out (\(byName.count) in)")
                // The same disk again, by a shortcut to another folder: its film comes in, and goes
                // when the folder is removed, while the first folder's stay.
                let place = folder.deletingLastPathComponent().appendingPathComponent("tunnel-real-folder", isDirectory: true)
                let shortcut = folder.deletingLastPathComponent().appendingPathComponent("tunnel-shortcut")
                for url in [place, shortcut] { try? files.removeItem(at: url) }
                try? files.createDirectory(at: place, withIntermediateDirectories: true)
                try? files.copyItem(at: film, to: place.appendingPathComponent("Shortcut (2020).mkv"))
                try? files.createSymbolicLink(atPath: shortcut.path, withDestinationPath: place.path)
                model.addFolders([shortcut]) {
                    let names = Set(model.entries.map { $0.url.lastPathComponent })
                    check(names == Set(byName.keys).union(["Shortcut (2020).mkv"]), "a folder added through a shortcut brings its film in")
                    let added = model.drives.flatMap(\.folders).first { $0.name == place.lastPathComponent }
                    model.removeFolder(added?.id ?? -1) {
                        check(added != nil && Set(model.entries.map { $0.url.lastPathComponent }) == Set(byName.keys),
                              "removing it takes its film out again, and only that one")
                        for url in [folder, place, shortcut] { try? files.removeItem(at: url) }
                        finish()
                    }
                }
            }
        }
    }

    // MARK: How smooth the library is

    /// Counts the window's frames: the longest gap between two is how long it froze.
    @MainActor final class FrameClock: NSObject {
        private var link: CADisplayLink?
        private var last: CFTimeInterval = 0
        private(set) var worst: Double = 0
        /// Frames that came more than 50 ms after the one before (a stutter anyone sees).
        private(set) var late = 0

        init(_ view: NSView) {
            super.init()
            link = view.displayLink(target: self, selector: #selector(tick(_:)))
            link?.add(to: .main, forMode: .common)
        }

        @objc func tick(_ link: CADisplayLink) {
            let now = CACurrentMediaTime()
            if last > 0 {
                worst = max(worst, now - last)
                if now - last > 0.05 { late += 1 }
            }
            last = now
        }

        func reset() { worst = 0; late = 0; last = CACurrentMediaTime() }
        func stop() { link?.invalidate() }
    }

    private final class Lines { var all: [String] = [] }

    /// TUNNEL_SELFTEST=library TUNNEL_PROBE=smooth: a big library (400 films and 4 shows of 50
    /// episodes, APFS clones of one test film, so they take no space; 60 part-watched), then how long
    /// adding it takes, the longest the window freezes while moving between Home, Films, Shows and a
    /// search and while scrolling, and how long Play waits while every folder is looked through again.
    /// TUNNEL_BIG=8 makes eight times as many.
    static func librarySmooth(_ controller: LibraryWindowController) {
        let model = controller.model
        let testdata = Bundle.main.bundleURL.deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("testdata")
        let source = testdata.appendingPathComponent("library/Films/Saltwater (2019).mkv")
        let big = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("tunnel-big-library")
        let films = big.appendingPathComponent("Films"), shows = big.appendingPathComponent("Shows")
        let files = FileManager.default
        try? files.removeItem(at: big)
        try? files.createDirectory(at: films, withIntermediateDirectories: true)
        try? files.createDirectory(at: shows, withIntermediateDirectories: true)
        let words = ["Quiet", "Harbour", "Long", "Silver", "Night", "Paper", "Glass", "Winter", "Hidden", "Last",
                     "Red", "Salt", "River", "Northern", "Distant", "Golden", "Small", "Broken", "Open", "Wild"]
        let nouns = ["Orchard", "Lights", "Road", "Ferry", "Garden", "Signal", "House", "Island", "Letters", "Summer",
                     "Tide", "Season", "Station", "Bridge", "Kingdom", "Machine", "Voices", "Coast", "Hours", "Dream"]
        var made = 0
        // (Every film is another size, as real ones are: Tunnel tells a film that moved by its size.)
        func film(_ place: URL) -> Bool {
            guard (try? files.copyItem(at: source, to: place)) != nil, let file = try? FileHandle(forWritingTo: place) else { return false }
            made += 1
            _ = try? file.seekToEnd()
            try? file.write(contentsOf: Data(count: made))
            return (try? file.close()) != nil
        }
        let places = ["", " of Ash", " in Lisbon", " by Moonlight", " for Two", " Below Zero", " at Noon", " and After", " Without Sleep", " on Fire"]
        let times = min(places.count, max(1, Int(ProcessInfo.processInfo.environment["TUNNEL_BIG"] ?? "") ?? 1))
        for place in places.prefix(times) {
            for i in 0..<400 { _ = film(films.appendingPathComponent("\(words[i % 20]) \(nouns[i / 20])\(place) (\(1960 + i % 60)).mkv")) }
        }
        for show in places.prefix(times).flatMap({ place in ["Alpha", "Bravo", "Charlie", "Delta"].map { $0 + place } }) {
            for episode in 0..<50 {
                let name = String(format: "Show %@ S%02dE%02d.mkv", show, episode / 10 + 1, episode % 10 + 1)
                _ = film(shows.appendingPathComponent(name))
            }
        }
        guard made == 600 * times, let view = controller.window?.contentView else {
            check(false, "the big library is made (\(made) of \(600 * times) files)")
            return finish()
        }
        let clock = FrameClock(view)
        let lines = Lines()
        func report(_ line: String) { lines.all.append(line); print("smooth: \(line)") }
        func done() {
            clock.stop()
            try? files.removeItem(at: big)
            finish()
        }
        // Each step, then a second and a half for the window to settle, measured.
        func walk(_ steps: [(String, @MainActor () -> Void)], then next: @escaping @MainActor () -> Void) {
            guard let (name, action) = steps.first else { return next() }
            clock.reset()
            action()
            after(1.5) {
                report(String(format: "%@: longest freeze %.0f ms, %d stutters", name, clock.worst * 1000, clock.late))
                walk(Array(steps.dropFirst()), then: next)
            }
        }
        func type(_ text: String) {
            for count in 1...text.count {
                after(0.12 * Double(count - 1)) { model.searchText = String(text.prefix(count)) }
            }
        }
        /// Scrolls the biggest scroll view in the window down, a little every frame, like a trackpad.
        func scroll() {
            func all(_ view: NSView) -> [NSView] { [view] + view.subviews.flatMap(all) }
            guard let scroller = all(view).compactMap({ $0 as? NSScrollView })
                .max(by: { ($0.documentView?.frame.height ?? 0) < ($1.documentView?.frame.height ?? 0) }) else { return }
            for frame in 0..<75 {
                after(Double(frame) / 60) {
                    let clip = scroller.contentView
                    clip.scroll(to: NSPoint(x: clip.bounds.origin.x, y: clip.bounds.origin.y + 40))
                    scroller.reflectScrolledClipView(clip)
                }
            }
        }
        let started = Date()
        clock.reset()
        model.addFolders([films, shows]) {
            report(String(format: "adding %d films and episodes took %.1f s (longest freeze meanwhile %.0f ms)",
                          model.entries.count, Date().timeIntervalSince(started), clock.worst * 1000))
            for entry in model.entries.filter({ $0.episode == nil }).prefix(40) + model.entries.filter({ $0.episode != nil }).prefix(20) {
                ViewerMemory.remember(1000, duration: 6000, for: entry.url)
            }
            let reading = Date()
            model.reload {
                report(String(format: "reading the library back took %.0f ms", Date().timeIntervalSince(reading) * 1000))
                after(3) {
                    walk([("Films", { model.section = .films }),
                          ("scrolling Films", { scroll() }),
                          ("Shows", { model.section = .shows }),
                          ("Home", { model.section = .home }),
                          ("Films again", { model.section = .films }),
                          ("a film's page", { if let film = model.films.dropFirst(7).first { model.pages = [.film(film.id)] } }),
                          ("back to Films", { model.pages = [] }),
                          ("typing a search", { type("Silver") }),
                          ("clearing the search", { model.searchText = "" }),
                          ("Home again", { model.section = .home })]) {
                        // Play while every folder is looked through again (as when any disk is plugged in).
                        guard let film = model.films.first(where: \.connected) else { return done() }
                        var asked = Date(), opened = false
                        model.onPlay = { _, _ in
                            guard !opened else { return }
                            opened = true
                            report(String(format: "Play while every folder is looked through again: the film opened after %.2f s", Date().timeIntervalSince(asked)))
                            after(0.5) { done() }
                        }
                        model.refresh()
                        after(0.3) {
                            asked = Date()
                            model.play(film)
                        }
                        after(90) {
                            guard !opened else { return }
                            report("Play while every folder is looked through again: nothing opened in 90 s")
                            done()
                        }
                    }
                }
            }
        }
    }

    /// Where hdiutil mounted an image: the line naming a folder in /Volumes (its lines come in any
    /// order, and macOS 27 adds a warning that the command is old).
    private static func mountPoint(_ output: String) -> String? {
        output.split(separator: "\n").lazy.compactMap { line in
            line.split(separator: "\t").last.map { String($0).trimmingCharacters(in: .whitespaces) }
        }.first { $0.hasPrefix("/Volumes/") }
    }

    /// Runs hdiutil (to plug a drive image in, or pull it out like a cable) and says what it said.
    private static func hdiutil(_ arguments: [String]) -> String {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/hdiutil")
        process.arguments = arguments
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        try? process.run()
        process.waitUntilExit()
        return String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
    }

    /// TUNNEL_SELFTEST=library-demo TUNNEL_DEMO=<testdata/demo>: the demo library from
    /// scripts/make-demo-library.sh, with a film and an episode part-watched, for pictures of Tunnel.
    /// With TUNNEL_DEMO_AWAY=<a drive image with a Films folder>, that drive then plugs in, its films
    /// join the library, it's pulled out like a cable, and one of its films (TUNNEL_DEMO_AWAY_FILM,
    /// or the first) is asked for: the drive-away page, for the website's picture of it.
    static func libraryDemo(_ controller: LibraryWindowController) {
        guard let folder = ProcessInfo.processInfo.environment["TUNNEL_DEMO"] else { return print("demo: set TUNNEL_DEMO") }
        let model = controller.model, demo = URL(fileURLWithPath: folder)
        ViewerMemory.resetForTests()
        for list in [model.filmList, model.showList, model.myTitles] { list.startOverForTests() }
        if ProcessInfo.processInfo.environment["TUNNEL_DEMO_KEYS"] != nil { PageKeys.restingAt = NSEvent.mouseLocation } // for a picture
        LivePosters.pointer = { NSPoint(x: -9999, y: -9999) } // wherever the real one happens to be, it opens no poster (PosterTest has one of its own)
        let ferry = demo.appendingPathComponent("Films/Midnight Ferry (2026)/Midnight Ferry (2026).mkv")
        let episode = demo.appendingPathComponent("Shows/The Cartographers/Season 1/The Cartographers S01E02.mkv")
        let pilot = demo.appendingPathComponent("Shows/The Cartographers/Season 1/The Cartographers S01E01.mkv")
        let lighthouse = demo.appendingPathComponent("Films/The Last Lighthouse (2025)/The Last Lighthouse (2025).mkv")
        ViewerMemory.remember(3000, duration: 3000, for: pilot) // watched
        ViewerMemory.remember(6720, duration: 6720, for: lighthouse)
        ViewerMemory.remember(2460, duration: 6900, for: ferry)
        ViewerMemory.remember(1130, duration: 3000, for: episode)
        if ProcessInfo.processInfo.environment["TUNNEL_DEMO_ONLINE"] == "1" { model.tmdbOn = true } // real titles, real answers
        if ProcessInfo.processInfo.environment["TUNNEL_DEMO_SERIES"] == "1" { SeriesTest.standIn(); model.tmdbOn = true } // testdata/series, with what TMDB would say
        if ProcessInfo.processInfo.environment["TUNNEL_DEMO_ART"] == "1" { ArtworkTest.standIn(); model.tmdbOn = true } // testdata/artwork, with TMDB's pictures
        if ProcessInfo.processInfo.environment["TUNNEL_PROBE"] == "artwork" { ArtworkTest.standIn(); model.tmdbOn = false } // (a run cut short may have left it on)
        if ProcessInfo.processInfo.environment["TUNNEL_DEMO_SCORES"] == "1" { // made-up scores, to see how they sit on a page
            MDBList.standIn = { _, body, _ in
                (body?["ids"] as? [Int] ?? []).map { ["id": $0, "ids": ["tmdb": $0], "ratings": [["source": "imdb", "score": 81], ["source": "tomatoes", "score": 88], ["source": "metacritic", "score": 77], ["source": "letterboxd", "score": 84]]] as [String: Any] }
            }
            Task { _ = await model.useScoresKey("made-up") }
        }
        let more = ProcessInfo.processInfo.environment["TUNNEL_DEMO_MORE"].map { URL(filePath: $0, directoryHint: .isDirectory) } // such as a pretend cloud folder's
        model.addFolders(([demo.appendingPathComponent("Films"), demo.appendingPathComponent("Shows")] + (more.map { [$0] } ?? [])).filter { FileManager.default.fileExists(atPath: $0.path) }) {
            print("demo: \(model.films.count) films, \(model.shows.count) shows, \(model.continueWatching.count) to carry on")
            demoPage(model)
            if ProcessInfo.processInfo.environment["TUNNEL_PROBE"] == "updates" { return UpdatesTest.run(controller) }
            if ProcessInfo.processInfo.environment["TUNNEL_PROBE"] == "whatsnew" { WhatsNewTest.run() }
            if ProcessInfo.processInfo.environment["TUNNEL_PROBE"] == "keys" { KeysTest.run(controller) }
            if ProcessInfo.processInfo.environment["TUNNEL_PROBE"] == "layout" { LayoutTest.run(controller) }
            if ProcessInfo.processInfo.environment["TUNNEL_PROBE"] == "previews" { Task { await PreviewTest.run(controller) } }
            if ProcessInfo.processInfo.environment["TUNNEL_PROBE"] == "mouse" { MouseTest.run(controller) }
            if ProcessInfo.processInfo.environment["TUNNEL_PROBE"] == "one-click" { Task { await OneClickTest.library(controller) } }
            if ProcessInfo.processInfo.environment["TUNNEL_PROBE"] == "lists" { after(1) { Task { await ListTest.run(controller) } } }
            if ProcessInfo.processInfo.environment["TUNNEL_PROBE"] == "shelves" { after(1) { Task { await ShelfTest.run(controller) } } }
            if ProcessInfo.processInfo.environment["TUNNEL_PROBE"] == "series" { after(1) { Task { await SeriesTest.run(controller) } } }
            if ProcessInfo.processInfo.environment["TUNNEL_PROBE"] == "artwork" { after(1) { Task { await ArtworkTest.run(controller) } } }
            if ProcessInfo.processInfo.environment["TUNNEL_PROBE"] == "versions" { after(1) { Task { await VersionTest.run(controller) } } }
            if ProcessInfo.processInfo.environment["TUNNEL_PROBE"] == "intro-list" { after(1) { Task { await IntroListTest.run(controller) } } }
            if ProcessInfo.processInfo.environment["TUNNEL_PROBE"] == "settings" { after(1) { Task { await SettingsTest.run(controller) } } }
            if ProcessInfo.processInfo.environment["TUNNEL_PROBE"] == "posters" { after(1) { Task { await PosterTest.run(controller) } } }
            guard let image = ProcessInfo.processInfo.environment["TUNNEL_DEMO_AWAY"] else { return }
            let attached = hdiutil(["attach", "-nobrowse", "-readonly", image])
            guard let mount = mountPoint(attached),
                  mount.hasPrefix("/Volumes/") else { return print("demo: the drive image didn't plug in: \(attached)") }
            let name = (mount as NSString).lastPathComponent
            model.addFolders([URL(fileURLWithPath: mount).appendingPathComponent("Films")]) {
                // A while plugged in first, as in life: their cards show, and their posters are kept.
                after(6) {
                _ = hdiutil(["detach", "-force", mount]) // like a cable coming out
                after(2) {
                    model.reload {
                        let away = model.entries.filter { $0.drive == name }
                        let wanted = ProcessInfo.processInfo.environment["TUNNEL_DEMO_AWAY_FILM"]
                        print("demo: \(away.count) films away on “\(name)”: \(away.map(\.title).joined(separator: ", "))")
                        guard let film = away.first(where: { $0.title == wanted }) ?? away.first else { return }
                        model.play(film)
                        after(1) { print("demo: \(model.away?.headline ?? "no drive-away page") \(model.away?.facts ?? "")") }
                    }
                }
                }
            }
        }
    }

    /// Has the library's first few titles wait on “Needs a Look” with made-up guesses (one with none), however well it
    /// knows them; TMDB isn't asked, and can't be reached.
    static func pretendUnplaced(_ model: LibraryModel) {
        TMDB.standIn = { _, _ in throw URLError(.notConnectedToInternet) }
        model.waitForTests { entries in
            func guess(_ id: Int, _ title: String, _ year: Int, _ story: String, _ kind: TMDB.Kind) -> TMDB.Candidate? {
                TMDB.Candidate(["id": id, "title": title, "name": title, "release_date": "\(year)-02-03", "first_air_date": "\(year)-02-03", "overview": story, "vote_count": 900], kind)
            }
            var asked = Set<String>() // (two files of one film are one question)
            let films = entries.filter { $0.episode == nil && !$0.missing }.sorted { $0.id < $1.id }.filter { asked.insert($0.lookup.key).inserted }.prefix(3), show = Dictionary(grouping: entries.filter { $0.episode != nil }, by: \.title).values.first
            let guesses = [guess(1, "A Rather Long Name for a Film That Nobody Would Ever Put in a File's Name: Part Two", 1987, "A keeper, a storm and a letter that comes forty years late. What was only a rumour in the harbour turns out to be true, and the whole town has to choose between the light and the sea.", .movie),
                           guess(2, "Saltwater", 2019, "", .movie)]
            return films.enumerated().map { place, film in Unplaced(id: film.lookup.key, entries: [film], guesses: place < 2 ? [guesses[place]].compactMap { $0 } : []) }
                + (show.map { [Unplaced(id: $0[0].lookup.key, entries: $0, guesses: [guess(3, "The Cartographers", 2024, "Three sisters map a coast that moves a little every night.", .tv)].compactMap { $0 })] } ?? [])
        }
    }

    /// For pictures of one page: TUNNEL_DEMO_PAGE="film:Northbound", "show:The Cartographers", "person:Ada Quill",
    /// "search:north", "settings:Privacy", "fix:Northbound", "away:Northbound", "movies" "shows", "mine" (My List, with TUNNEL_DEMO_LIST="Northbound|Paper Moons" on it), "genres", "genre:Drama", "look" (Needs a Look), "add" (Add Films and Shows) or "service:Box" (how to add it); TUNNEL_DEMO_PARTLY=<title> is one watched part of the way. With
    /// details from the internet, the page opens once they're in.
    private static func demoPage(_ model: LibraryModel) {
        let environment = ProcessInfo.processInfo.environment
        if model.tmdbOn, model.tmdbActivity == nil, !model.films.contains(where: { $0.info.scores.first != nil }) { return after(0.5) { demoPage(model) } }
        if model.tmdbActivity != nil || environment["TUNNEL_DEMO_SERIES"] == "1" && model.seriesByID.count < 2 { return after(0.5) { demoPage(model) } }
        for title in (environment["TUNNEL_DEMO_PARTLY"] ?? "").split(separator: "|") {
            guard let film = model.entries.first(where: { $0.title == title }), let duration = film.duration else { continue }
            ViewerMemory.remember(duration * 0.4, duration: duration, for: film.url)
        }
        // TUNNEL_DEMO_SEEN="Northbound|Salt & Copper": watched to the end, the first of them last, a week and more ago.
        let seen = (environment["TUNNEL_DEMO_SEEN"] ?? "").split(separator: "|").map(String.init)
        if !seen.isEmpty {
            var ticks: [String: Double] = [:]
            for (index, title) in seen.enumerated() {
                for entry in model.entries where entry.title == title { ticks[ViewerMemory.key(name: entry.url.lastPathComponent, size: entry.size)] = Date().timeIntervalSince1970 - Double(8 + index) * 86_400 }
            }
            (ViewerMemory.cachedWatched, _) = (ticks, ViewerMemory.defaults.set(ticks, forKey: "watched"))
        }
        for title in (environment["TUNNEL_DEMO_LIST"] ?? "").split(separator: "|").map(String.init).reversed() { // (the first is the latest)
            if let entry = model.films.first(where: { $0.title == title }) ?? model.show(named: title)?.episodes.first { model.setInMyList(entry, true) }
        }
        model.reload {
            model.suggest() // (Home was there before all that)
            guard let wanted = environment["TUNNEL_DEMO_PAGE"] else { return }
            let parts = wanted.split(separator: ":", maxSplits: 1).map(String.init)
            switch parts[0] {
            case "movies": model.section = .films
            case "shows": model.section = .shows
            case "mine": model.section = .mine
            case "genres": model.section = .genres
            case "genre": model.section = .genres; model.open(.genre(parts[1]))
            case "look":
                if !model.tmdbOn { pretendUnplaced(model) }
                after(0.5) { model.section = .needsALook }
            case "add": model.section = .addFilms
            case "service": model.addingService = CloudService.named(parts[1])
            case "search": model.searchText = parts[1]
            case "film": if let film = model.films.first(where: { $0.title == parts[1] }) { model.section = .films; model.pages = [.film(film.titleID)] }
            case "show": model.section = .shows; model.pages = [.show(parts[1])]
            case "artwork", "wide":
                guard let film = model.films.first(where: { $0.title == parts[1] }) ?? model.show(named: parts[1])?.episodes.first else { break }
                (model.section, model.pages) = film.episode == nil ? (.films, [.film(film.titleID)]) : (.shows, [.show(film.title)])
                let page = ArtworkPage(model: model, entry: film)
                if parts[0] == "wide" { page.kind = .wide }
                after(1) { model.artwork = page }
            case "fix": model.fixing = model.entries.first { $0.title == parts[1] }
            case "away": model.away = model.entries.first { $0.title == parts[1] }.map {
                AwayItem(entry: $0, headline: "Connect “Films 2026” to play “\($0.title)”.", facts: "Last connected on 12 December · 2 TB drive · Movies/\($0.title)")
            }
            case "settings":
                (NSApp.delegate as? AppDelegate)?.showSettings(nil)
                after(0.5) {
                    guard let settings = NSApp.windows.compactMap({ $0.windowController as? SettingsWindowController }).first else { return }
                    settings.show(page: parts[1])
                    if inCorner, let window = settings.window { takeCorner(window, size: window.frame.size) }
                }
            case "series": if let series = model.seriesByID.values.first(where: { $0.name.contains(parts[1]) }) { model.section = .films; model.pages = [.series(series.id)] }
            case "person": if let person = model.people(named: parts[1]).first { model.pages = [.person(person.credit.id)] }
            default: break
            }
            print("demo: showing \(wanted)")
            if let keys = environment["TUNNEL_DEMO_KEYS"] {
                after(2) { NSApp.windows.compactMap { $0.windowController as? LibraryWindowController }.first.map { KeysTest.press(keys, $0) } }
            }
            if let title = environment["TUNNEL_DEMO_OPEN"] {
                PosterTest.speak()
                // TUNNEL_DEMO_THEN=back: its page, as a click opens it, and back.
                if environment["TUNNEL_DEMO_THEN"] == "back" { return after(2) { PosterTest.thereAndBack(title, model) } }
                after(2) { NSApp.windows.compactMap { $0.windowController as? LibraryWindowController }.first.map { print("demo: \(title) \(PosterTest.open(title, $0) ? "opens" : "isn't there")") } }
                // TUNNEL_DEMO_THEN=page: then on to its page, as More Info does.
                if environment["TUNNEL_DEMO_THEN"] == "page" { after(5) { PosterTest.goOn(model) } }
            }
            guard let down = environment["TUNNEL_DEMO_SCROLL"].flatMap(Double.init) else { return }
            after(3) { // the page itself is the tallest thing that scrolls
                func scrolls(_ view: NSView) -> [NSScrollView] { ((view as? NSScrollView).map { [$0] } ?? []) + view.subviews.flatMap(scrolls) }
                let page = NSApp.windows.compactMap(\.contentView).flatMap(scrolls).filter { $0.frame.width > 500 }.max { ($0.documentView?.frame.height ?? 0) < ($1.documentView?.frame.height ?? 0) }
                page?.contentView.scroll(to: NSPoint(x: 0, y: down))
                page.map { $0.reflectScrolledClipView($0.contentView) }
            }
        }
    }

    /// TUNNEL_SELFTEST=library TUNNEL_PROBE=tmdb (needs this Mac's TMDB key and the internet): with
    /// TMDB switched on, testdata/tmdb's two real titles get TMDB's story, genres, year and poster, the
    /// made-up one gets nothing, and after six months everything from TMDB is forgotten with its pictures.
    static func libraryTMDB(_ controller: LibraryWindowController) {
        let model = controller.model
        let testdata = Bundle.main.bundleURL.deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("testdata")
        try? FileManager.default.removeItem(at: TMDB.pictures)
        // Untidy names, as real libraries have them (D43), made from one of the test films.
        let untidy = FileManager.default.temporaryDirectory.appendingPathComponent("tunnel-untidy-\(UUID().uuidString)")
        let source = testdata.appendingPathComponent("tmdb/Qzxv Lumbering Teapot (2031).mkv")
        for name in ["Big Buck Bunny (2008)/bbb_sunflower_1080p_30fps_normal.mkv", "Doctor.Who.2005.S01E01.Rose.1080p.WEB-DL.mkv",
                     "[SubsPlease] Frieren - 01 (1080p) [A1B2C3D4].mkv", "Blade.Runner.2049.2160p.mkv", "Wonder.Woman.1984.1080p.mkv", "Death Race 2000.mkv", "Space 1999/Season 1/S01E01.mkv"] {
            let file = untidy.appendingPathComponent(name)
            try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            if (try? FileManager.default.linkItem(at: source, to: file)) == nil { try? FileManager.default.copyItem(at: source, to: file) }
        }
        after(1.5) {
            check(model.tmdbAvailable, "this build carries a TMDB key")
            check(!model.tmdbOn, "TMDB is off until the viewer switches it on")
            model.tmdbOn = true
            model.addFolders([testdata.appendingPathComponent("tmdb"), untidy]) {
                let started = Date()
                @MainActor func waitForTMDB() {
                    if model.tmdbActivity != nil || Date().timeIntervalSince(started) < 2, Date().timeIntervalSince(started) < 60 {
                        return after(0.5, waitForTMDB)
                    }
                    let bunny = model.films.first { $0.title == "Big Buck Bunny" }
                    check(bunny?.plot != nil && bunny?.genres.contains("Animation") == true && bunny?.year == 2008
                          && bunny?.poster.map { $0.path.hasPrefix(TMDB.pictures.path) && FileManager.default.fileExists(atPath: $0.path) } == true,
                          String(format: "Big Buck Bunny gets TMDB's story, genres (%@) and poster, in %.1f s", bunny?.genres.joined(separator: ", ") ?? "none", Date().timeIntervalSince(started)))
                    let dead = model.films.first { $0.title == "Night of the Living Dead" }
                    check(dead?.poster != nil && dead?.genres.contains("Horror") == true, "Night of the Living Dead gets its poster and genres too")
                    let madeUp = model.films.first { $0.title == "Qzxv Lumbering Teapot" }
                    check(madeUp != nil && madeUp?.plot == nil && madeUp?.poster == nil, "a made-up title gets nothing: no wrong poster")
                    let foldered = model.entries.first { $0.url.lastPathComponent.hasPrefix("bbb_sunflower") }
                    check(foldered?.title == "Big Buck Bunny" && foldered?.poster != nil, "a tidy “Title (Year)” folder holding an untidy file name gets the film's poster")
                    let who = model.shows.first { $0.name == "Doctor Who" }?.episodes.first
                    check(who?.showPoster != nil && who?.year == 2005, "Doctor.Who.2005.S01E01 finds the 2005 show, with its poster (\(who?.year.map(String.init) ?? "nothing"))")
                    check(bunny?.imdb == "tt1254207" && who?.imdb == "tt0436992", "and IMDb's numbers for a film and a show (\(bunny?.imdb ?? "none"), \(who?.imdb ?? "none"))")
                    let anime = model.shows.first { $0.name.hasPrefix("Frieren") }?.episodes.first // (TMDB has a longer name for it)
                    check(anime?.showPoster != nil && anime?.showPlot != nil, "an anime release name ([SubsPlease] Frieren - 01) finds its show and story")
                    for (file, title, year) in [("Blade.Runner.2049.2160p.mkv", "Blade Runner 2049", 2017), ("Wonder.Woman.1984.1080p.mkv", "Wonder Woman 1984", 2020), ("Death Race 2000.mkv", "Death Race 2000", 1975),
                                                ("S01E01.mkv", "Space: 1999", 1975)] {
                        let entry = model.entries.first { $0.url.lastPathComponent == file }
                        check(entry?.title == title && entry?.year == year && (entry?.poster ?? entry?.showPoster) != nil, "“\(file)” is \(title), from \(year) (\(entry?.title ?? "none"), \(entry?.year.map(String.init) ?? "no year"))")
                    }
                    model.tmdbCounts { counts in
                        check(counts.found == 8 && counts.unknown == 1, "each title was asked about once: \(counts.found) found, \(counts.unknown) unknown")
                        Task { @MainActor in
                            // The backups, asked directly (they fill in when TMDB doesn't know a title).
                            let tv = try? await TVmaze.find(title: "Doctor Who", year: 2005, seasons: [1])
                            check(tv?.year == 2005 && tv?.posterPath != nil && tv?.episodes?["1x1"] == "Rose" && tv?.imdb == "tt0436992",
                                  "TVmaze knows Doctor Who (2005), its poster, IMDb's number and its first episode (\(tv?.episodes?["1x1"] ?? "none"))")
                            let fromAniList = try? await AniList.find(.tv, title: "Frieren", year: nil)
                            check(fromAniList?.posterPath != nil && fromAniList?.title.contains("Frieren") == true,
                                  "AniList knows Frieren, with its poster (\(fromAniList?.title ?? "none"))")
                            // "Fix the Match…": the 1990 film instead of the 1968 one.
                            let others = (try? await TMDB.search(.movie, "Night of the Living Dead 1990")) ?? []
                            if let dead, let remake = others.first {
                                let done = await model.setMatch(dead, .chosen(remake.id))
                                let now = model.films.first { $0.id == dead.id }
                                check(done && remake.year == 1990 && now?.year == 1990 && now?.plot != nil && now?.poster != nil && now?.poster != dead.poster,
                                      "a match put right by hand: Night of the Living Dead becomes the 1990 film")
                            } else { check(false, "TMDB finds the 1990 Night of the Living Dead") }
                            let picture = bunny?.poster
                            model.tmdbOn = false // nothing more goes out
                            model.ageTMDBForTests(by: TMDB.keepFor + 24 * 3600) {
                                model.forgetOldTMDB {
                                    model.tmdbCounts { after in
                                        let gone = model.films.first { $0.title == "Big Buck Bunny" }
                                        check(after.found == 0 && after.unknown == 0 && gone?.poster == nil && gone?.plot == nil
                                              && picture.map { !FileManager.default.fileExists(atPath: $0.path) } == true,
                                              "after six months, everything fetched is forgotten, its pictures too")
                                        try? FileManager.default.removeItem(at: untidy)
                                        finish()
                                    }
                                }
                            }
                        }
                    }
                }
                waitForTMDB()
            }
        }
    }

    /// TUNNEL_PROBE=matching, on testdata/season/Lighthouse S01E02.mkv (prototype 7's season, linked by
    /// scripts/make-episode-clips.sh; the theme plays at 95 s for 60 s, the end song from 1255 s): listening
    /// finds both while the episode plays on smoothly; with the fingerprints kept, finding them again is
    /// quick; and the special, which has no theme, gets no intro.
    static func probeMatching(_ player: PlayerWindowController) {
        let model = player.model
        let started = Date()
        func describe(_ range: ClosedRange<Double>?) -> String { range.map { String(format: "%.1f–%.1f s", $0.lowerBound, $0.upperBound) } ?? "none" }
        // TUNNEL_BUSY=<a big film>: read all the while, as a backup or a cloud service would (issue 15).
        if let film = ProcessInfo.processInfo.environment["TUNNEL_BUSY"] {
            Thread.detachNewThread {
                let file = Darwin.open(film, O_RDONLY), size = lseek(file, 0, SEEK_END), piece = 32_768
                guard file >= 0, size > 100 << 20, let room = malloc(piece) else { return print("self-test FAIL: \(film) can't keep the drive busy") }
                _ = fcntl(file, F_NOCACHE, 1)
                while true { pread(file, room, piece, off_t.random(in: 0..<size / Int64(piece)) * Int64(piece)) }
            }
        }
        model.imdb = "tt0000009" // (as the library tells it, while Tunnel is still listening)
        // (About 10 s, and not much more beside an app that keeps the drive busy.)
        func waitForListening() {
            if model.listening, Date().timeIntervalSince(started) < 90 { return after(0.2, waitForListening) }
            let took = Date().timeIntervalSince(started)
            check(model.heardFirst.map { $0 < 20 } == true, String(format: "the Skip Intro button had its times %.1f s after the episode opened", model.heardFirst ?? -1))
            let intro = model.markers?.intro, credits = model.markers?.credits
            check(intro.map { abs($0.lowerBound - 95) < 1.5 && abs($0.upperBound - 155) < 1.5 } == true,
                  String(format: "listening finds the intro at 95–155 s (%@), in %.1f s for five episodes read the first time", describe(intro), took))
            check(credits.map { abs($0 - 1255) < 1.5 } == true, String(format: "listening finds the credits at 1255 s (%@)", credits.map { String(format: "%.1f s", $0) } ?? "none"))
            check(model.markers?.source == .listening, "the episode has no chapters, so both come from listening")
            check(Preferences.shared.introList == nil && !IntroList.shared.asks(about: model.imdb), "with its intro found, its show's page has nothing to ask about IntroDB")
            let sound = trace.summary
            check(model.isPlaying && sound.breaks == 0, "the episode played on while Tunnel listened: \(sound.text)")
            let url = model.url, folder = url.deletingLastPathComponent()
            let special = folder.appendingPathComponent("Lighthouse S01E06.mkv"), fourth = folder.appendingPathComponent("Lighthouse S01E04.mkv")
            DispatchQueue.global(qos: .userInitiated).async {
                func find(_ url: URL) -> (IntroFinder.Found?, Double) {
                    let clock = Date(), found = Listening(url: url, filmIsShort: { false }).find(for: url)
                    return (found, Date().timeIntervalSince(clock))
                }
                let (found, reopened) = find(url), (none, _) = find(special), (next, matching) = find(fourth)
                DispatchQueue.main.async {
                    MainActor.assumeIsolated {
                        check(found == IntroFinder.Found(intro: intro, credits: credits) && reopened < 0.2,
                              String(format: "opening the episode again, the same intro and credits are there in %.2f s", reopened))
                        check(next?.intro.map { abs($0.lowerBound - 30) < 1.5 && abs($0.upperBound - 90) < 1.5 } == true && matching < 4,
                              String(format: "another episode, its neighbours' fingerprints kept: its intro at 30–90 s (%@) in %.1f s", describe(next?.intro), matching))
                        check(none != nil && none?.intro == nil && none.map { abs(($0.credits ?? 0) - 1255) < 1.5 } == true,
                              "the special, which has no theme, gets no intro, and its credits are found (\(describe(none?.intro)), \(none?.credits.map { String(format: "%.1f s", $0) } ?? "none"))")
                        finish()
                    }
                }
            }
        }
        after(1, waitForListening)
    }

    /// TUNNEL_PROBE=subtitles, on testdata/subs/Spoken Word.mkv (scripts/make-subtitle-clips.sh: prototype 7's
    /// spoken film, with a copy of its subtitles 2.4 s early beside it): the file beside the film is listed in
    /// its language; chosen, its lines show; Sync to the Speech moves them 2.4 s later, within a tenth of a second
    /// of the truth, straight away and remembered; and a file timed for a 25 fps release, added by hand, is
    /// stretched to fit as well.
    /// TUNNEL_PROBE=picture, on a film from testdata/formats (scripts/make-format-clips.sh): what's
    /// really on screen, not only what was queued. Each film's pictures carry their own number, so
    /// this pauses, reads the number off the picture Apple is showing and compares it with the
    /// clock: as it plays, after jumps on and back, after a jump while paused, near the end, and
    /// with captions drawn in (as picture in picture does); then the previews above the timeline.
    /// A film whose picture can't be shown must say so, and keep saying it, while its sound plays.
    static func probePicture(_ player: PlayerWindowController) {
        let model = player.model
        let name = model.url.deletingPathExtension().lastPathComponent
        var looks: [(what: String, clock: Double, number: Int?)] = []
        var hidden = 0
        func look(_ what: String, _ next: @escaping @MainActor () -> Void) {
            // Where macOS can't show this window it doesn't draw it at all: that's not the film's fault.
            if let window = player.window, !window.occlusionState.contains(.visible) {
                hidden += 1
                guard hidden < 15 else {
                    print("self-test: this window can't be seen (\(window.frame), on the space showing: \(window.isOnActiveSpace), alpha \(window.alphaValue))")
                    return finish()
                }
                window.orderFrontRegardless()
                return after(0.2) { look(what, next) }
            }
            hidden = 0
            model.session.setPlaying(false) // Apple hands over the picture on screen only while paused
            after(0.4) {
                let shown = model.session.videoRenderer.displayedPixelBuffer().flatMap { buffer in
                    let image = CIImage(cvPixelBuffer: buffer)
                    return CIContext().createCGImage(image, from: image.extent)
                }
                let number = shown.flatMap(pictureNumber)
                let clock = model.session.currentTime
                looks.append((what, clock, number))
                if let number, abs(clock - Double(number) / 24) > 0.2 { // for the log: a wrong picture, or a late one?
                    model.session.status { print("picture: “\(what)” shows \(Double(number) / 24) s at \(clock) s: \($0)") }
                }
                if let shown, let folder = ProcessInfo.processInfo.environment["TUNNEL_PICTURES_DIR"] { // to see for oneself
                    let file = URL(fileURLWithPath: folder).appendingPathComponent("\(name) \(looks.count).png")
                    try? NSBitmapImageRep(cgImage: shown).representation(using: .png, properties: [:])?.write(to: file)
                }
                model.session.setPlaying(true)
                next()
            }
        }
        let context = CIContext()
        func numberShown() -> Int? {
            model.session.videoRenderer.displayedPixelBuffer().flatMap { buffer in
                let image = CIImage(cvPixelBuffer: buffer)
                return context.createCGImage(image, from: image.extent)
            }.flatMap(pictureNumber)
        }
        /// Frame by frame: on and back, one at a time over a full picture, then as fast as a held key.
        func frameByFrame(_ next: @escaping @MainActor () -> Void) {
            let each = name.contains("interlaced") ? 2 : 1 // pictures that hold two numbers
            let uneven = name.contains("two fields") // 25 pictures a second, numbered 24 a second: one number comes twice
            let halves = each == 2 || uneven // each half is a picture of its own: every number comes twice
            let ways = [true, true, false, false, false, false, false, false]
            var seen: [Int?] = [], slowest = 0.0
            /// Waits for another picture than `old` (a second at most), and how long that took.
            func wait(past old: Int?, _ then: @escaping @MainActor (Int?) -> Void) {
                let asked = CACurrentMediaTime()
                func look() {
                    let number = numberShown()
                    guard number == old, CACurrentMediaTime() - asked < (halves ? 0.4 : 1) else {
                        slowest = max(slowest, CACurrentMediaTime() - asked)
                        // (Now and then macOS shows the picture after it first, until the film is read again
                        // 0.1 s later: here it counts where a step lands. probeSteps counts such flashes.)
                        return after(0.3) { then(numberShown()) }
                    }
                    after(0.02) { look() }
                }
                look()
            }
            func one(_ i: Int) {
                seen.append(numberShown())
                guard i < ways.count else { return held() }
                model.stepFrame(forward: ways[i])
                wait(past: seen.last!) { _ in one(i + 1) }
            }
            func held() {
                let numbers = seen.compactMap { $0 }
                let moves = zip(numbers, numbers.dropFirst()).map { $1 - $0 }
                let off = zip(moves, ways).filter { $0 != ($1 ? each : -each) }
                // (In halves, two steps move on by one number, and four pictures back in all by two, or by one where
                // it comes twice. scripts/check-tv.sh looks at each half.)
                let twoByTwo = off.allSatisfy { $0.0 == 0 } && zip(moves, moves.dropFirst()).dropFirst(2).allSatisfy { $0 != 0 || $1 != 0 || uneven }
                    && (numbers.first ?? 0) - (numbers.last ?? 0) >= (uneven ? 1 : 2 * each)
                check(numbers.count == seen.count && (halves ? twoByTwo : off.isEmpty),
                      "“\(name)”: frame by frame, two on and six back: \(numbers.map(String.init).joined(separator: " ")) (\(Int(slowest * 1000)) ms at most)")
                let from = numberShown()
                var on: Int?
                let started = model.session.currentTime
                for i in 0..<16 { after(Double(i) * 0.05) { model.stepFrame(forward: true, held: true) } }
                after(1.2) {
                    on = numberShown()
                    for i in 0..<5 { after(Double(i) * 0.15) { model.stepFrame(forward: false, held: true) } }
                    after(1.4) {
                        let back = numberShown()
                        // (A press that comes too soon after the last is passed over, as it is for a viewer.)
                        let steps = halves ? 2 : 1
                        let ahead = from.flatMap { f in on.map { ($0 - f) * steps / each } } ?? 0
                        let behind = on.flatMap { o in back.map { (o - $0) * steps / each } } ?? 0
                        check((10...15 + steps).contains(ahead) && (3...4 + steps).contains(behind),
                              "and with the key held, on by \(ahead) of sixteen and back by \(behind) of five")
                        if let from, let back {
                            // (By how much they moved: a film's own clock may start a little after 0.)
                            let gap = model.session.currentTime - started - Double(back - from) / 24
                            check(abs(gap) < (halves ? 0.09 : 0.045), String(format: "the clock moved with the picture (%+.3f s)", gap))
                        }
                        check(!model.isPlaying && !model.showPauseScreen, "the film stays paused, the picture clear")
                        model.session.setPlaying(true)
                        next()
                    }
                }
            }
            model.session.setPlaying(false)
            model.seek(to: 98.5 / 24)
            after(0.8) { one(0) }
        }
        func saysSo() {
            let title = model.notice?.title ?? "nothing"
            check(title.contains("picture can’t play"), "“\(name)”: the viewer is told (“\(title)” “\(model.notice?.message ?? "")”)")
            let from = model.time
            after(5) {
                check(model.notice?.title == title && model.time > from + 4, String(format: "still told 5 s later, and the sound plays on (%.1f s)", model.time))
                finish()
            }
        }
        func previews() {
            let reader = Thumbnails(path: model.url.path)
            let at = [0.2, 0.9].map { (model.duration * $0 / Thumbnails.step).rounded() * Thumbnails.step }
            let shift = looks.compactMap { l in l.number.map { l.clock - Double($0) / 24 } }.first ?? 0
            var seen: [String] = [], right = true
            func one(_ i: Int) {
                guard i < at.count else {
                    check(right, "previews show pictures from just before their time: \(seen.joined(separator: ", "))")
                    return finish()
                }
                reader.picture(at: at[i]) { image in
                    let time = image.flatMap(pictureNumber).map { Double($0) / 24 + shift }
                    seen.append(String(format: "%@ for %.0f s", time.map { String(format: "%.1f s", $0) } ?? "none", at[i]))
                    // A preview is the last full picture before its time, and the VP9 films have one every 5.3 s.
                    if let time { right = right && time < at[i] + 0.5 && time > at[i] - 5.5 } else { right = false }
                    one(i + 1)
                }
            }
            one(0)
        }
        func report() {
            for l in looks {
                print(String(format: "picture: %@: clock %.2f s, picture %@", l.what, l.clock, l.number.map { String(format: "%.2f s", Double($0) / 24) } ?? "none"))
            }
            let late = looks.compactMap { l in l.number.map { l.clock - Double($0) / 24 } }
            let spread = (late.max() ?? 0) - (late.min() ?? 0)
            check(late.count == looks.count && spread < 0.13, String(format: "“%@”: the right picture every time (%d of %d looks, within %.2f s of each other)", name, late.count, looks.count, spread))
            if !name.contains("cut mid-scene"), !name.contains("changes size") { // those two's numbers don't start with their clock
                check(late.allSatisfy { $0 > -0.05 && $0 < 0.15 }, String(format: "and in step with the clock (%.2f to %.2f s behind it)", late.min() ?? 0, late.max() ?? 0))
            }
            check(model.notice == nil && model.session.failedPictures == 0, "nothing failed to decode (\(model.session.failedPictures)), and no message is in the way (\(model.notice?.title ?? "none"))")
        }
        func theEnd() {
            let started = Date()
            func wait() {
                if !model.ended, Date().timeIntervalSince(started) < 6 { return after(0.2, wait) }
                report()
                check(model.ended, String(format: "and the film ends (%.1f s of %.1f s)", model.time, model.duration))
                previews()
            }
            wait()
        }
        func burnedIn(_ next: @escaping @MainActor () -> Void) {
            guard let file = model.subtitleFiles.first else { return next() }
            if model.selectedSubtitle == nil {
                model.selectSubtitle(file.id) // a new session: give it a moment
                return after(1) { burnedIn(next) }
            }
            model.session.setBurnIn(true) { on in
                MainActor.assumeIsolated {
                    check(on, "captions can be drawn into the picture")
                    model.seek(to: 4.6)
                    after(0.8) { look("captions drawn in") { after(1.2) { look("captions drawn in, at its new size") {
                        model.session.setBurnIn(false) { _ in MainActor.assumeIsolated { next() } }
                    } } } }
                }
            }
        }
        after(1.2) {
            if name.hasPrefix("sound only") || model.session.pictureProblem != nil || model.session.pictureNeverCame {
                check(!name.hasPrefix("plays"), "“\(name)”: its picture can’t be shown")
                return saysSo()
            }
            look("starting") { after(0.8) { look("playing") {
                model.seek(to: model.duration * 0.6)
                after(1) { look("after a jump on") { after(0.7) { look("playing on") {
                    model.seek(to: 1.5)
                    after(0.8) { look("after a jump back") {
                        model.session.setPlaying(false)
                        after(0.2) {
                            model.seek(to: model.duration * 0.45)
                            after(0.6) { look("after a jump while paused") { frameByFrame { burnedIn {
                                model.seek(to: model.duration - 2.5)
                                after(0.8) { look("near the end", theEnd) }
                            } } } }
                        }
                    } }
                } } } }
            } } }
        }
    }

    /// macOS stops drawing a window it can't see, so several tests at once each take their own
    /// corner of the screen, above everything else (TUNNEL_SLOT, 0 to 3), another app's full-screen
    /// window too. They're all but see-through and let every click by, so they're in nobody's way.
    static func takeCorner(_ player: PlayerWindowController) {
        // (TUNNEL_SLOT_WIDTH: a window as big as people have, for the checks that work the controls.)
        let width = Double(ProcessInfo.processInfo.environment["TUNNEL_SLOT_WIDTH"] ?? "") ?? 480
        if let window = player.window { takeCorner(window, size: NSSize(width: width, height: width * 9 / 16)) }
    }

    static func takeCorner(_ window: NSWindow, size: NSSize) {
        guard let slot = Int(ProcessInfo.processInfo.environment["TUNNEL_SLOT"] ?? ""),
              let screen = window.screen?.visibleFrame ?? NSScreen.main?.visibleFrame else { return }
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        // (TUNNEL_BEHIND=1: whole, but under every other window: for pictures of it in its real colours.)
        let behind = ProcessInfo.processInfo.environment["TUNNEL_BEHIND"] != nil
        window.level = behind ? NSWindow.Level(Int(CGWindowLevelForKey(.desktopIconWindow)) + 1) : .floating
        window.alphaValue = behind ? 1 : 0.02
        window.ignoresMouseEvents = true
        window.setFrame(NSRect(x: slot % 2 == 0 ? screen.minX : screen.maxX - size.width,
                               y: slot / 2 == 0 ? screen.minY : screen.maxY - size.height, width: size.width, height: size.height), display: true)
        window.orderFrontRegardless()
    }

    /// How many pictures Apple has really put on screen since the film opened.
    private static func framesShown(_ session: Session) -> Int {
        let done = DispatchSemaphore(value: 0)
        final class Box: @unchecked Sendable { var frames = 0 }
        let box = Box()
        session.videoRenderer.loadVideoPerformanceMetrics { metrics in
            if let metrics { box.frames = metrics.totalNumberOfFrames - metrics.numberOfDroppedFrames - metrics.numberOfCorruptedFrames }
            done.signal()
        }
        return done.wait(timeout: .now() + 1) == .success ? box.frames : 0
    }

    /// The number a test picture carries: ten blocks along its top, white for 1, the smallest first.
    static func pictureNumber(_ image: CGImage) -> Int? {
        let width = 200, height = 100
        var pixels = [UInt8](repeating: 0, count: width * height)
        let drawn = pixels.withUnsafeMutableBytes { bytes in
            guard let context = CGContext(data: bytes.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width,
                                          space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return false }
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        guard drawn else { return nil }
        var levels = (0..<10).map { Int(pixels[5 * width + $0 * 20 + 10]) }
        // An interlaced picture holds two in a row, every other line: they differ in the first block.
        if (70...185).contains(levels[0]) { levels[0] = 0 }
        guard levels.allSatisfy({ $0 < 70 || $0 > 185 }) else { return nil } // another kind of picture
        return levels.enumerated().reduce(0) { $0 + ($1.element > 128 ? 1 << $1.offset : 0) }
    }

    /// TUNNEL_PROBE=damaged-play, on a damaged film (scripts/make-damaged-clips.sh): it starts
    /// playing, keeps going after a jump into the middle, and a jump near the end plays on or ends
    /// the film; a picture really shows, or the viewer is told it can't; nothing hangs or closes. (One that can't open at all says why in plain words,
    /// from AppDelegate, and quits.)
    static func probeDamagedPlay(_ player: PlayerWindowController) {
        let model = player.model
        let name = model.url.lastPathComponent
        after(4) {
            let early = model.time
            let middle = model.duration * 0.5
            let shown = framesShown(model.session)
            let told = model.notice?.title.contains("picture can’t play") == true
            model.seek(to: middle)
            after(4) {
                let afterMiddle = model.time
                let nearEnd = max(0, model.duration - 6)
                model.seek(to: nearEnd)
                after(9) {
                    check(early > 1, String(format: "“%@” starts playing (%.1f s in 4 s)", name, early))
                    check(shown > 24 || told, "and its picture shows (\(shown) frames), or the viewer is told it can’t (\(told ? "told" : "not told"))")
                    check(afterMiddle > middle + 1 || model.ended, String(format: "and plays on after a jump to the middle (%.1f s, 4 s after jumping to %.1f s)", afterMiddle, middle))
                    check(model.ended || model.time > nearEnd + 1, String(format: "and near the end plays on or ends the film (%.1f s of %.1f s, ended: %@)", model.time, model.duration, model.ended ? "yes" : "no"))
                    finish()
                }
            }
        }
    }

    /// TUNNEL_PROBE=long-run (TUNNEL_LONG_MINUTES, default 120), on a long film: plays it and writes
    /// a line a minute (how far the film got against the clock, the renderers, what's queued, sound
    /// breaks, memory). At the end: no stall (the film kept pace with the clock, within a second an
    /// hour), every frame of the picture queued, the sound unbroken, memory steady (within 150 MB of
    /// where it was after five minutes), and neither renderer failed (#9).
    static func probeLongRun(_ player: PlayerWindowController) {
        let model = player.model
        let minutes = Int(ProcessInfo.processInfo.environment["TUNNEL_LONG_MINUTES"] ?? "") ?? 120
        let started = Date(), startTime = model.time
        var memoryAtFive: Double?, worstMemory = 0.0, failed = false, lastStatus = ""
        func footprint() -> Double {
            var info = task_vm_info_data_t()
            var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
            let result = withUnsafeMutablePointer(to: &info) {
                $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count) }
            }
            return result == KERN_SUCCESS ? Double(info.phys_footprint) / 1_048_576 : 0
        }
        func queuedFrames(_ status: String) -> Int {
            guard let range = status.range(of: #"enqueued (\d+)v"#, options: .regularExpression) else { return 0 }
            return Int(status[range].dropFirst(9).dropLast(1)) ?? 0
        }
        func end() {
            let clock = Date().timeIntervalSince(started), film = model.time - startTime
            let sound = SelfTest.trace.summary
            let frames = queuedFrames(lastStatus), expected = Int((model.time) * 24)
            check(abs(film - clock) <= 1 + clock / 3600, String(format: "over %.0f minutes the film kept pace with the clock: %.1f s of film in %.1f s", clock / 60, film, clock))
            check(abs(frames - expected) <= max(48, expected / 100), "every frame of the picture was queued: \(frames) for \(expected) at 24 fps")
            check(sound.breaks <= max(1, Int(clock / 3600)), "the sound stayed unbroken: \(sound.text)")
            let growth = worstMemory - (memoryAtFive ?? worstMemory)
            check(growth < 150, String(format: "memory stayed steady: %.0f MB after five minutes, at most %.0f MB (%.0f MB more)", memoryAtFive ?? 0, worstMemory, growth))
            check(!failed, "neither renderer failed (last: \(lastStatus))")
            // (Queued isn't shown: a picture this Mac can't decode is queued just the same.)
            let shown = framesShown(model.session)
            check(shown > expected * 95 / 100 && model.session.failedPictures == 0 && model.notice == nil,
                  "its picture really showed: \(shown) frames for \(expected), \(model.session.failedPictures) failed to decode")
            finish()
        }
        func minute(_ n: Int) {
            model.session.status { status in
                DispatchQueue.main.async {
                    MainActor.assumeIsolated {
                        let memory = footprint()
                        if n == 5 { memoryAtFive = memory }
                        if n >= 5 { worstMemory = max(worstMemory, memory) }
                        if status.contains("FAILED") { failed = true }
                        lastStatus = status
                        print(String(format: "long: %3d min · film %.1f s, clock %.1f s · ", n, model.time - startTime, Date().timeIntervalSince(started))
                              + status + " · sound breaks \(SelfTest.trace.summary.breaks)" + String(format: " · %.0f MB", memory))
                        if n >= minutes || model.ended { end() } else { after(60) { minute(n + 1) } }
                    }
                }
            }
        }
        after(60) { minute(1) }
    }

    /// TUNNEL_PROBE=choices, on testdata/choices (scripts/make-track-clips.sh): the sound and subtitles
    /// the viewer picks stay with that film, and with the whole show whatever order an episode's tracks
    /// are in; a show's subtitles don't follow them into films.
    static func probeChoices(_ player: PlayerWindowController) {
        let folder = player.model.url.deletingLastPathComponent()
        player.model.session.setPlaying(false)
        PlayerModel.viewerLanguageForTests = "en"
        func open(_ name: String) -> PlayerModel? {
            let model = try? PlayerModel(url: folder.appendingPathComponent(name + ".mkv"))
            model?.setMuted(true)
            return model
        }
        /// "ja Commentary / en Dialogue", as `name` would open now.
        func now(_ name: String) -> String {
            guard let model = open(name) else { return "can't open" }
            defer { model.stop() }
            return words(model)
        }
        func words(_ model: PlayerModel) -> String {
            func text(_ info: TNStreamInfo?) -> String {
                guard let info else { return "none" }
                return [PlayerModel.languageCode(cString(info.language)) ?? "?", cString(info.title)].filter { !$0.isEmpty }.joined(separator: " ")
            }
            return text(model.session.audio) + " / " + (model.selectedSubtitleFile.map { "file " + $0.url.lastPathComponent } ?? text(model.session.subtitle))
        }
        func pick(_ name: String, sound: (String, String)? = nil, subtitles: (String, String)? = nil, off: Bool = false, file: String? = nil) {
            guard let model = open(name) else { return check(false, "\(name) opens") }
            func track(_ tracks: [TNStreamInfo], _ wanted: (String, String)) -> Int32? {
                tracks.first { PlayerModel.languageCode(cString($0.language)) == wanted.0 && cString($0.title) == wanted.1 }?.index
            }
            if let sound, let id = track(model.session.audioTracks, sound) { model.selectAudio(id) }
            if let subtitles, let id = track(model.session.subtitleTracks, subtitles) { model.selectSubtitle(id) }
            if off { model.selectSubtitle(nil) }
            if let file { model.addSubtitleFile(folder.appendingPathComponent(file)) }
            model.stop()
        }
        func expect(_ name: String, _ wanted: String, _ message: String) {
            ViewerMemory.cachedTracks = nil // as kept, not as remembered this minute
            let got = now(name)
            check(got == wanted, message + (got == wanted ? " (\(got))" : ": \(got), not \(wanted)"))
        }
        let film = "Two Tongues (2020)", other = "Another Film (2021)", show = "Kitsune S01E0"
        expect(show + "1", "ja / en Signs & Songs", "untouched, an episode opens as its file says")
        expect(film, "en / none", "untouched, a film in the viewer's language has no subtitles")
        pick(show + "1", sound: ("en", ""))
        pick(show + "1", sound: ("ja", ""), subtitles: ("en", "Dialogue"))
        expect(show + "1", "ja / en Dialogue", "an episode keeps what was picked")
        expect(show + "2", "ja / en Dialogue", "so does the next, with its tracks in another order, and not the commentary")
        expect(show + "3", "ja / file Kitsune S01E03.en.srt", "an episode without that track takes the file beside it in that language")
        expect(show + "4", "en / en SDH", "an episode without that sound plays its own, with the nearest subtitles")
        expect(film, "en / none", "a show's subtitles don't follow the viewer into a film")
        pick(show + "2", off: true)
        expect(show + "3", "ja / none", "subtitles turned off stay off for the show")
        pick(film, sound: ("fr", ""), subtitles: ("en", ""))
        expect(film, "fr / en", "a film keeps its own sound and subtitles")
        expect(other, "en / en", "another film plays its own sound; subtitles picked in a film are a habit")
        pick(film, sound: ("en", "Director's Commentary"), off: true)
        expect(film, "en Director's Commentary / none", "a commentary picked for a film stays with it")
        expect(other, "en / none", "and only with it")
        pick(film, file: "Downloads/From Elsewhere.fr.srt")
        expect(film, "en Director's Commentary / file From Elsewhere.fr.srt", "a subtitle file added from elsewhere is still there next time")
        pick(show + "1", subtitles: ("en", "Dialogue"))
        pick(show + "1", file: "Downloads/From Elsewhere.fr.srt")
        expect(show + "1", "ja / file From Elsewhere.fr.srt", "one added for an episode too")
        expect(show + "2", "ja / fr", "the next episode doesn't get that file, but its own in that language")
        finish()
    }

    /// TUNNEL_PROBE=said: "What did they say?" goes back ten seconds with subtitles, which go again once
    /// the film is past where it was asked. On testdata/choices' Foreign Lines (its own foreign line
    /// comes back as before), or a film with no subtitles (testdata/subs/Short Talk: this Mac listens).
    /// A film whose window closes, playing or paused, is let go of: its file, and all that was read of it.
    /// First, 400 watchers of drives let go within moments of starting, as when a film is closed right after
    /// it opened: macOS's first message to each (it counts /home as a network drive) may still be on its way.
    static func probeCloses(_ player: PlayerWindowController) {
        for i in 0..<400 {
            let watcher = DriveWatcher(mounted: { _ in }, unmounting: { _ in })
            usleep(UInt32(i % 40) * 50)
            withExtendedLifetime(watcher) {}
        }
        after(1) { check(true, "400 watchers of drives came and went") }
        weak let session = player.model.session, model = player.model, window = player.window
        let environment = ProcessInfo.processInfo.environment, paused = environment["TUNNEL_PAUSED"] != nil
        after(3) { if paused { model?.togglePlay() } }
        after(5) {
            check(session != nil && model?.isPlaying == !paused, paused ? "the film is open, paused" : "the film is open and plays")
            window?.close()
        }
        after(10) {
            check(model == nil, "5 s after its window closed, its player is gone")
            check(session == nil, "and so is its session")
            if let folder = environment["TUNNEL_STUCK"], model != nil || session != nil { // who holds it (needs a copy signed for macOS's leaks)
                let who = Process()
                who.executableURL = URL(filePath: "/bin/bash")
                who.arguments = ["-c", "leaks \(getpid()) > '\(folder)/leaks.txt' 2>&1"]
                try? who.run()
                who.waitUntilExit()
            }
            finish()
        }
    }

    static func probeSaid(_ player: PlayerWindowController) async {
        let model = player.model, own = model.selectedSubtitle
        PlayerModel.viewerLanguageForTests = "en"
        func pause(_ seconds: Double) async { try? await Task.sleep(for: .seconds(seconds)) }
        /// Waits until the film gets to `time`, and says whether a line was on screen on the way.
        func reach(_ time: Double) async -> Bool {
            var seen = false
            let until = Date().addingTimeInterval(20)
            while model.time < time || model.seekTarget != nil, Date() < until {
                if model.seekTarget == nil, player.shownSubtitle != nil { seen = true }
                await pause(0.05)
            }
            return seen
        }
        let listens = model.session.subtitleTracks.isEmpty
        if listens { model.subtitleFiles = [] } // (one made by another check doesn't count)
        if !model.isPlaying { model.togglePlay() }
        model.seek(to: 22)
        await pause(0.4)
        _ = await reach(23)
        check(player.shownSubtitle == nil, "nothing on screen before asking")
        let asked = Date()
        model.whatDidTheySay()
        let from = model.saidAgain?.from ?? -1, until = model.saidAgain?.until ?? -1
        check(abs(until - 23) < 0.6 && abs(until - from - 10) < 0.01, String(format: "asked at %.1f s, it goes back to %.1f s", until, from))
        await pause(0.4)
        while player.shownSubtitle == nil, model.saidAgain != nil, model.time < until, Date().timeIntervalSince(asked) < 12 { await pause(0.02) }
        check(player.shownSubtitle != nil, String(format: "words on screen %.2f s after the key, at %.1f s", Date().timeIntervalSince(asked), model.time))
        check(model.selectedSubtitle == own, "the viewer's own choice of subtitles hasn't changed")
        if !listens { check(model.session.subtitle?.index != own, "they're the full subtitles, not only the foreign lines") }
        _ = await reach(until - 0.2)
        check(model.saidAgain != nil, "they stay until the film is back where it was")
        while model.saidAgain != nil, model.time < until + 8 { await pause(0.05) }
        check(model.saidAgain == nil && model.time < until + 6, String(format: "and go at %.1f s", model.time))
        await pause(0.3)
        check(model.session.subtitle?.index == own || listens && !model.session.hasSubtitles, "the viewer's own subtitles are back")
        if listens {
            _ = await reach(until + 6)
            check(player.shownSubtitle == nil, "nothing on screen after")
        } else {
            _ = await reach(26.6)
            check(player.shownSubtitle == nil, "nothing on screen after, though the full subtitles have a line at 24 s")
            check(await reach(28.5), "the foreign line at 27 s still shows, read before the full subtitles went")
            _ = await reach(31)
            check(player.shownSubtitle == nil, "and nothing at 31 s")
        }
        // Twice, quickly: further back; then somewhere else: over.
        model.seek(to: 32)
        await pause(0.5)
        model.whatDidTheySay()
        model.whatDidTheySay()
        check((model.saidAgain?.from ?? 99) < 13, String(format: "a second press goes back again, to %.1f s", model.saidAgain?.from ?? -1))
        await pause(0.8)
        model.seek(to: 55)
        await pause(0.8)
        check(model.saidAgain == nil && player.shownSubtitle == nil, "going somewhere else ends it")
        // Paused, it plays; and choosing subtitles keeps them.
        model.togglePlay()
        await pause(0.4)
        model.seek(to: 32)
        await pause(0.4)
        model.whatDidTheySay()
        await pause(0.8)
        check(model.isPlaying, "asked while paused, the film plays")
        if !listens {
            model.toggleSubtitles() // off, from the foreign lines
            check(model.saidAgain == nil, "choosing subtitles ends it")
        }
        finish()
    }

    /// TUNNEL_PROBE=subtitle-seek, on a film with its own subtitle track (testdata/p3-sdr-srt.mkv
    /// or p3-sdr-ass.mkv: a 5 s line every 5 s, a keyframe every half second): a jump into the
    /// middle of a line shows that line, though reading restarts after it began (#4), twice over,
    /// and no line is kept twice.
    static func probeSubtitleSeek(_ player: PlayerWindowController) {
        let model = player.model
        /// Jumps, and says how soon the picture and the line at `line` were there: 2 s at most.
        func jump(to target: Double, line: Double, _ message: String, then step: @escaping @MainActor () -> Void) {
            let started = Date()
            var picture: Double?, words: Double?
            model.seek(to: target)
            func look() {
                let passed = Date().timeIntervalSince(started)
                if picture == nil, model.seekTarget == nil, model.session.isShowingPicture { picture = passed }
                if words == nil, model.session.subtitlesShowing(at: line) { words = passed }
                if passed < 2 { return after(0.02) { look() } }
                func told(_ time: Double?) -> String { time.map { String(format: "after %.2f s", $0) } ?? "not in 2 s" }
                check(words != nil, "\(message) (the picture \(told(picture)), the line \(told(words)))")
                step()
            }
            look()
        }
        after(1.5) {
            guard let own = model.subtitleTracks.first else {
                check(false, "the film's own subtitle track is listed")
                return finish()
            }
            if model.selectedSubtitle != own.id { model.selectSubtitle(own.id) }
            after(1.5) {
                jump(to: 22, line: 22.5, "a jump to 22 s shows the line that began at 20 s, though reading starts again after it began") {
                    jump(to: 47, line: 47.5, "and a second jump, to 47 s, the line that began at 45 s") {
                        // Lines can share a start (a styled file's layers and signs), never a start and an end.
                        let cues = model.session.subtitleCueTimes().map { "\($0.0)-\($0.1)" }
                        check(!cues.isEmpty && Set(cues).count == cues.count, "no line is kept twice (\(cues.count) lines read so far)")
                        finish()
                    }
                }
            }
        }
    }

    /// TUNNEL_PROBE=disc-subtitles, on a film from testdata/disc-subs (scripts/make-disc-subtitle-clips.sh; what
    /// shows when is in scripts/disc-subtitles.swift): every track listed, the film's own and the files beside it,
    /// is chosen in turn, and what's on screen over the picture is looked at after jumps: a line low down at 3.5 s,
    /// nothing at 8.5 s, and a line again at 18.5 s; then the same drawn into the picture, as picture in picture does.
    static func probeDiscSubtitles(_ player: PlayerWindowController) {
        let model = player.model, folder = ProcessInfo.processInfo.environment["TUNNEL_PICTURES_DIR"]
        let name = model.url.deletingPathExtension().lastPathComponent
        func shownPicture() -> CGImage? {
            model.session.videoRenderer.displayedPixelBuffer().flatMap { buffer in
                let image = CIImage(cvPixelBuffer: buffer)
                return CIContext().createCGImage(image, from: image.extent)
            }
        }
        /// The picture with the subtitles over it, to see for oneself.
        func keep(_ what: String, _ picture: CGImage?, _ subtitle: (image: CGImage, place: CGRect)?) {
            guard let folder, let picture, let size = model.videoSize,
                  let context = CGContext(data: nil, width: Int(size.width), height: Int(size.height), bitsPerComponent: 8, bytesPerRow: 0,
                                          space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return }
            context.draw(picture, in: CGRect(origin: .zero, size: size))
            if let subtitle {
                let p = subtitle.place
                context.draw(subtitle.image, in: CGRect(x: p.minX * size.width, y: (1 - p.maxY) * size.height, width: p.width * size.width, height: p.height * size.height))
            }
            guard let image = context.makeImage() else { return }
            let file = URL(fileURLWithPath: folder).appendingPathComponent("\(model.url.lastPathComponent) \(what).png")
            try? NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])?.write(to: file)
        }
        /// Jumps, holds the film still, and hands over what's on screen once `ready` says so, or
        /// after three seconds: a line comes when the drive has read it, and the film can't go by
        /// meanwhile. Playing, as a viewer mostly jumps, it's held half a second on.
        func look(at time: Double, playing: Bool = true, until ready: @escaping @MainActor ((image: CGImage, place: CGRect)?) -> Bool,
                  _ step: @escaping @MainActor ((image: CGImage, place: CGRect)?, String) -> Void) {
            model.session.setPlaying(playing)
            model.seek(to: time)
            let asked = Date()
            func again() {
                let shown = player.shownSubtitle, waited = Date().timeIntervalSince(asked)
                if ready(shown) || waited > 3 { return step(shown, told(shown) + String(format: ", after %.1f s", waited)) }
                after(0.1) { again() }
            }
            after(playing ? 0.5 : 0.1) {
                model.session.setPlaying(false)
                again()
            }
        }
        func told(_ shown: (image: CGImage, place: CGRect)?) -> String {
            shown.map { String(format: "%.0f to %.0f%% down, %.0f%% wide", $0.place.minY * 100, $0.place.maxY * 100, $0.place.width * 100) } ?? "nothing"
        }
        func low(_ shown: (image: CGImage, place: CGRect)?) -> Bool {
            shown.map { $0.place.minY > 0.75 && $0.place.maxY <= 1.001 && abs($0.place.midX - 0.5) < 0.03 } ?? false
        }
        func burnedIn() {
            model.session.setBurnIn(true) { on in MainActor.assumeIsolated { drawnIn(on) } }
        }
        func drawnIn(_ on: Bool) {
            check(on, "“\(name)”: captions can be drawn into the picture")
            model.session.setPlaying(true)
            model.seek(to: 18)
            after(0.7) {
                model.session.setPlaying(false) // Apple hands over the picture on screen only while paused
                after(0.4) {
                    let picture = shownPicture()
                    keep("drawn in", picture, nil)
                    let white = picture.map { whiteParts($0) } ?? (low: 0, rest: 0)
                    check(white.low > 0.002 && white.rest < 0.0005,
                          String(format: "“%@”: the line is in the picture, low down (white: %.2f%% there, %.2f%% elsewhere)", name, white.low * 100, white.rest * 100))
                    finish()
                }
            }
        }
        func track(_ index: Int) {
            guard index < model.subtitleTracks.count else { return burnedIn() }
            let row = model.subtitleTracks[index], what = "\(row.name), \(row.detail)"
            check(row.enabled, "“\(name)”: listed, and can be chosen: \(what)")
            if model.selectedSubtitle != row.id { model.selectSubtitle(row.id) }
            after(1) {
                look(at: 3.5, until: low) { first, how in
                    check(low(first), "\(what): a line at 3.5 s (\(how))")
                    keep("\(index + 1) at 3.5", shownPicture(), first)
                    look(at: 8.5, until: { $0 == nil }) { none, how in
                        check(none == nil, "\(what): and none at 8.5 s (\(how))")
                        look(at: 18.5, playing: false, until: low) { paused, how in
                            check(low(paused), "\(what): a line that began 2.5 s before a jump in a paused film (\(how))")
                            look(at: 18.4, until: low) { last, how in
                                check(low(last), "\(what): and one while playing (\(how))")
                                track(index + 1)
                            }
                        }
                    }
                }
            }
        }
        after(1.2) {
            check(!model.subtitleTracks.isEmpty, "“\(name)”: its subtitles are listed (\(model.subtitleTracks.count))")
            track(0)
        }
    }

    /// How much of a picture's lowest quarter, and of the rest, is white.
    private static func whiteParts(_ image: CGImage) -> (low: Double, rest: Double) {
        let width = 640, height = 360
        var pixels = [UInt8](repeating: 0, count: width * height)
        pixels.withUnsafeMutableBytes { bytes in
            let context = CGContext(data: bytes.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width,
                                    space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)
            context?.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        }
        func part(_ rows: Range<Int>) -> Double {
            Double(pixels[rows.lowerBound * width..<rows.upperBound * width].count { $0 > 200 }) / Double(rows.count * width)
        }
        return (part(height * 3 / 4..<height), part(0..<height * 3 / 4))
    }

    static func probeSubtitles(_ player: PlayerWindowController) {
        let model = player.model
        let p7 = model.url.deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("p7")
        let truth = srtCues(SubtitleFiles.read(p7.appendingPathComponent("p7-film-true.srt")) ?? "")
        func error(_ fit: SubtitleSync.Fit) -> (mean: Double, worst: Double) {
            let starts = model.session.subtitleCueTimes().map { $0.0 * fit.scale + fit.offset }
            let errors = zip(starts, truth.map(\.start)).map { abs($0 - $1) }
            return errors.isEmpty ? (.infinity, .infinity) : (errors.reduce(0, +) / Double(errors.count), errors.max()!)
        }
        func waitForSync(_ started: Date, then step: @escaping @MainActor (Double) -> Void) {
            if model.subtitleWork != nil, Date().timeIntervalSince(started) < 600 { return after(0.5) { waitForSync(started, then: step) } }
            step(Date().timeIntervalSince(started))
        }
        after(1.5) {
            guard let beside = model.subtitleFiles.first(where: { $0.origin == .beside }) else {
                check(false, "a subtitle file beside the film is listed")
                return finish()
            }
            check(beside.language == "en" && model.subtitleTracks.contains { $0.id == beside.id && $0.name == "English" },
                  "a subtitle file beside the film is listed: “\(beside.name)”, \(beside.detail)")
            model.selectSubtitle(beside.id)
            after(1) {
                let lines = model.session.subtitleCueTimes().count
                check(model.selectedSubtitle == beside.id && lines == truth.count && model.session.subtitlesShowing(at: 1.0),
                      "chosen, its \(lines) lines show at their own times: the first at 0.6 s, 2.4 s early")
                // Settings' subtitle size reaches the film that's playing: the line grows (wider, or onto two lines).
                let standard = model.session.subtitleSize(at: 1.0)
                Preferences.shared.subtitleSize = 1.5
                after(0.3) {
                let largest = model.session.subtitleSize(at: 1.0)
                Preferences.shared.subtitleSize = 1
                let grew = standard.flatMap { s in largest.map { max($0.width / s.width, $0.height / s.height) } } ?? 0
                check(grew > 1.35, String(format: "the subtitle size in Settings reaches the playing film: %.0f × %.0f px, then %.0f × %.0f px at Largest",
                                         standard?.width ?? 0, standard?.height ?? 0, largest?.width ?? 0, largest?.height ?? 0))
                model.syncSubtitles()
                waitForSync(Date()) { took in
                    let fit = model.lastSync
                    let off = fit.map(error) ?? (.infinity, .infinity)
                    check(fit.map { $0.found && abs($0.offset - 2.4) < 0.05 && abs($0.scale - 1) < 0.0005 } == true && off.mean < 0.1,
                          String(format: "Sync to the Speech moves them %.2f s later (score %.2f), %.3f s from the truth on average, worst %.2f s, in %.1f s",
                                 fit?.offset ?? .nan, fit?.score ?? .nan, off.mean, off.worst, took))
                    check(!model.session.subtitlesShowing(at: 1.0) && model.session.subtitlesShowing(at: 3.5),
                          "the change shows straight away: nothing at 1.0 s, the first line at 3.5 s")
                    check(ViewerMemory.subtitleTiming(for: beside.url).map { abs($0.offset - 2.4) < 0.05 } == true, "and it's remembered for this file")
                    model.addSubtitleFile(p7.appendingPathComponent("p7-film-download-25fps.srt"))
                    after(1) {
                        let added = model.subtitleFiles.last
                        check(added?.origin == .added && model.selectedSubtitle == added?.id,
                              "a file added by hand is listed and shown: \(added?.detail ?? "none")")
                        model.syncSubtitles()
                        waitForSync(Date()) { took in
                            let fit = model.lastSync
                            let off = fit.map(error) ?? (.infinity, .infinity)
                            check(fit.map { $0.found && abs($0.scale - 25 / 23.976) < 0.001 } == true && off.mean < 0.1,
                                  String(format: "one timed for a 25 fps release is stretched to fit (scale %.4f, score %.2f): %.3f s from the truth on average, in %.1f s (the speech was kept)",
                                         fit?.scale ?? .nan, fit?.score ?? .nan, off.mean, took))
                            finish()
                        }
                    }
                }
                }
            }
        }
    }

    /// TUNNEL_PROBE=subtitles-make, on testdata/subs/Short Talk.mkv (prototype 7's film, its first 75 s):
    /// Make Subtitles in English (the film says nothing of its language) writes lines that match the spoken script (few wrong words), at the right
    /// times, in lines people can read, and shows them as a track.
    static func probeMakingSubtitles(_ player: PlayerWindowController) {
        let model = player.model
        let p7 = model.url.deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("p7")
        let truth = srtCues(SubtitleFiles.read(p7.appendingPathComponent("p7-film-true.srt")) ?? "").filter { $0.end < 74 }
        try? FileManager.default.removeItem(at: SubtitleFiles.madeFolder(for: model.url))
        PlayerModel.viewerLanguageForTests = "en"
        let started = Date()
        func waitForMaking() {
            if model.subtitleWork != nil, Date().timeIntervalSince(started) < 600 { return after(0.5, waitForMaking) }
            let took = Date().timeIntervalSince(started)
            guard let made = model.subtitleFiles.first(where: { $0.origin == .made }), let text = SubtitleFiles.read(made.url) else {
                check(false, "subtitles are made on this Mac (\(model.notice?.message ?? "no message"))")
                return finish()
            }
            check(model.selectedSubtitle == made.id, String(format: "%@ shows them as a track, “%@ · %@”, in %.1f s for 75 s of film", model.makeSubtitlesTitle, made.name, made.detail, took))
            let cues = srtCues(text)
            let words = wordErrorRate(reference: truth.map(\.text).joined(separator: " "), hypothesis: cues.map(\.text).joined(separator: " "))
            check(cues.count >= truth.count / 2 && words < 0.15, String(format: "%d lines, matching the script: %.0f%% of words wrong", cues.count, words * 100))
            let starts = truth.map { line in cues.map { abs($0.start - line.start) }.min() ?? .infinity }
            let late = starts.reduce(0, +) / Double(max(1, starts.count))
            check(late < 0.6, String(format: "at the right times: each spoken line has one starting %.2f s from it on average", late))
            let readable = cues.allSatisfy { cue in cue.text.split(separator: "\n").count <= 2 && cue.text.split(separator: "\n").allSatisfy { $0.count <= 44 } && cue.end - cue.start <= 6.5 }
            check(readable, "in lines people can read: at most two lines of about 42 characters, at most 6 seconds each")
            finish()
        }
        after(1.5) {
            model.makeSubtitles()
            after(1, waitForMaking)
        }
    }

    /// TUNNEL_PROBE=subtitles-translate, on testdata/subs/Quiet Words.mkv (scripts/make-subtitle-clips.sh: 75 s of
    /// prototype 7's film, its sound marked English, with Spanish subtitles inside it): lines read as plain text,
    /// from a styled file and from the film itself; sentences translated whole and shared back over their lines;
    /// then, with Spanish and English on this Mac, Make Subtitles in English translates the film's Spanish
    /// subtitles, and Make Subtitles in Spanish listens to the English and translates what it heard.
    static func probeTranslatingSubtitles(_ player: PlayerWindowController) {
        let model = player.model
        let subs = model.url.deletingLastPathComponent()
        let p7 = subs.deletingLastPathComponent().appendingPathComponent("p7")
        let truth = srtCues(SubtitleFiles.read(p7.appendingPathComponent("p7-film-true.srt")) ?? "").filter { $0.end < 74 }
        let spanish = srtCues(SubtitleFiles.read(subs.appendingPathComponent("source/quiet-words.es.srt")) ?? "")
        try? FileManager.default.removeItem(at: SubtitleFiles.madeFolder(for: model.url))

        let styled = FileManager.default.temporaryDirectory.appendingPathComponent("tunnel-probe-styled.ass")
        try? """
            [Script Info]
            ScriptType: v4.00+

            [Events]
            Format: Layer, Start, End, Style, Name, MarginL, MarginR, MarginV, Effect, Text
            Dialogue: 1,0:00:01.00,0:00:03.00,Default,,0,0,0,,{\\i1}Two{\\i0} layers,\\Nthe same words
            Dialogue: 0,0:00:01.00,0:00:03.00,Default,,0,0,0,,{\\bord6}Two layers,\\Nthe same words
            Dialogue: 0,0:00:04.00,0:00:05.00,Sign,,0,0,0,,{\\p1}m 0 0 l 10 10{\\p0}
            """.write(to: styled, atomically: true, encoding: .utf8)
        let plain = SubtitleTranslator.lines(inFile: styled)
        check(plain.map(\.text) == ["Two layers,\nthe same words"],
              "a styled file's lines read as plain text, once each, its drawings left out: \(plain.map(\.text))")
        let shared = SubtitleTranslator.share("We are not lost, we are just taking the long way.", over: [20, 31])
        check(shared == ["We are not lost,", "we are just taking the long way."], "a sentence over two lines is shared back where it pauses: \(shared)")
        let sentences = SubtitleTranslator.sentences(in: spanish)
        check(sentences.count == spanish.count - 1 && sentences.filter { $0.lines.count == 2 }.count == 1,
              "the \(spanish.count) Spanish lines are \(sentences.count) sentences: the one over two lines is translated whole")
        let speakers = SubtitleTranslator.sentences(in: [Cue(start: 0, end: 2, text: "- Hola.\n- Buenas."), Cue(start: 2.1, end: 3, text: "Pasa")])
        check(speakers.count == 2 && speakers[0].speakers && speakers[0].pieces == ["- Hola.", "- Buenas."], "a line with two speakers is translated row by row")
        let english = SubtitleText.wrap("The market sells the best apples in the county.")
        check(!english.split(separator: "\n")[0].hasSuffix(" the"), "a row doesn't end on a little word: \(english.replacingOccurrences(of: "\n", with: " / "))")
        let japanese = SubtitleText.wrap("これは日本語の字幕のテストです。とても長い文になります。", limit: 16)
        check(japanese == "これは日本語の字幕のテストです。\nとても長い文になります。",
              "Japanese breaks into two rows where words end, after its full stop: \(japanese.replacingOccurrences(of: "\n", with: " / "))")

        guard let stream = model.session.subtitleTracks.first(where: { cString($0.language) == "spa" }) else {
            check(false, "the film's own Spanish subtitles are listed")
            return finish()
        }
        let reading = Date()
        let read = (try? SubtitleTranslator.lines(inStream: stream.index, of: model.url, isCancelled: { false }, progress: { _ in })) ?? []
        check(read.count == spanish.count && zip(read, spanish).allSatisfy { abs($0.start - $1.start) < 0.01 && abs($0.end - $1.end) < 0.01 && $0.text == $1.text },
              String(format: "the film's own Spanish lines read in full, at their times: %d of %d, in %.2f s", read.count, spanish.count, Date().timeIntervalSince(reading)))
        PlayerModel.viewerLanguageForTests = "en"
        check(model.makeSubtitlesTitle == "Make Subtitles in English", "the panel offers “\(model.makeSubtitlesTitle)”")
        let sources = model.translationSources(into: "en", spoken: "en")
        check(sources.first?.kind == .stream(stream.index), "for English it would translate \(sources.first?.description ?? "nothing")")

        func waitForWork(_ started: Date, then step: @escaping @MainActor (Double) -> Void) {
            if model.subtitleWork != nil, Date().timeIntervalSince(started) < 1200 { return after(0.5) { waitForWork(started, then: step) } }
            step(Date().timeIntervalSince(started))
        }
        Task { @MainActor in
            let ready = await SubtitleTranslator.readiness(from: "es", to: "en"), back = await SubtitleTranslator.readiness(from: "en", to: "es")
            // TUNNEL_GET_LANGUAGES=1: when they aren't on this Mac, Make Subtitles asks macOS for them, as
            // it would for a viewer, and someone answers macOS's question on screen.
            let ask = ProcessInfo.processInfo.environment["TUNNEL_GET_LANGUAGES"] != nil
            guard (ready == .ready && back == .ready) || ask else {
                print("self-test: not checked: translating needs Spanish and English on this Mac (System Settings › General › Language & Region › Translation Languages)")
                return finish()
            }
            if ready != .ready { print("self-test: asking macOS for Spanish and English: answer its question on screen") }
            model.makeSubtitles()
            waitForWork(Date()) { took in
                guard let made = model.subtitleFiles.first(where: { $0.origin == .translated && $0.language == "en" }), let text = SubtitleFiles.read(made.url) else {
                    check(false, "the Spanish subtitles are translated (\(model.notice?.message ?? "no message"))")
                    return finish()
                }
                let cues = srtCues(text)
                check(model.selectedSubtitle == made.id && made.detail == "Translated from Spanish on this Mac",
                      String(format: "Make Subtitles in English translates the film's Spanish subtitles and shows them, “%@ · %@”, in %.1f s", made.name, made.detail, took))
                let found = wordsFound(reference: truth.map(\.text).joined(separator: " "), hypothesis: cues.map(\.text).joined(separator: " "))
                check(found > 0.6, String(format: "close to the English script: %.0f%% of its words found", found * 100))
                check(cues.count == spanish.count && zip(cues, spanish).allSatisfy { abs($0.start - $1.start) < 0.01 && abs($0.end - $1.end) < 0.01 },
                      "each line on its Spanish line's time, the sentence over two lines still over two: “\(cues.count > 9 ? cues[8].text + " / " + cues[9].text : "")”")
                print("self-test:   " + cues.prefix(5).map { $0.text.replacingOccurrences(of: "\n", with: " ") }.joined(separator: " · "))
                PlayerModel.viewerLanguageForTests = "es"
                model.makeSubtitles()
                waitForWork(Date()) { took in
                    let heard = model.subtitleFiles.first { $0.origin == .made && $0.language == "en" }
                    guard heard != nil, let made = model.subtitleFiles.first(where: { $0.origin == .translated && $0.language == "es" }),
                          let text = SubtitleFiles.read(made.url) else {
                        check(false, "the English is heard and translated (\(model.notice?.message ?? "no message"))")
                        return finish()
                    }
                    let cues = srtCues(text)
                    check(model.selectedSubtitle == made.id && made.detail == "Translated from English on this Mac",
                          String(format: "Make Subtitles in Spanish listens to the English, translates it and shows it, “%@ · %@”, in %.1f s, keeping what it heard", made.name, made.detail, took))
                    let found = wordsFound(reference: spanish.map(\.text).joined(separator: " "), hypothesis: cues.map(\.text).joined(separator: " "))
                    check(found > 0.6, String(format: "close to the Spanish script: %.0f%% of its words found", found * 100))
                    print("self-test:   " + cues.prefix(5).map { $0.text.replacingOccurrences(of: "\n", with: " ") }.joined(separator: " · "))
                    finish()
                }
            }
        }
    }

    /// The share of the reference's words found anywhere in the hypothesis, in any order.
    static func wordsFound(reference: String, hypothesis: String) -> Double {
        func words(_ text: String) -> [Substring] { text.lowercased().split { !$0.isLetter && !$0.isNumber } }
        let have = Set(words(hypothesis)), want = words(reference)
        return want.isEmpty ? 0 : Double(want.filter(have.contains).count) / Double(want.count)
    }

    /// The lines of an SRT file.
    static func srtCues(_ text: String) -> [Cue] {
        func time(_ s: String) -> Double? {
            let parts = s.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".").split(separator: ":")
            guard parts.count == 3, let h = Double(parts[0]), let m = Double(parts[1]), let sec = Double(parts[2]) else { return nil }
            return h * 3600 + m * 60 + sec
        }
        return text.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n\n").compactMap { block in
            let lines = block.split(separator: "\n", omittingEmptySubsequences: true).map(String.init)
            guard let timing = lines.firstIndex(where: { $0.contains("-->") }) else { return nil }
            let ends = lines[timing].components(separatedBy: "-->")
            guard ends.count == 2, let start = time(ends[0]), let end = time(ends[1]) else { return nil }
            return Cue(start: start, end: end, text: lines[(timing + 1)...].joined(separator: "\n"))
        }
    }

    /// The share of words a transcript gets wrong against what was said (from prototype 7).
    static func wordErrorRate(reference: String, hypothesis: String) -> Double {
        var ids: [Substring: Int32] = [:]
        func words(_ text: String) -> [Int32] {
            text.lowercased().split { !$0.isLetter && !$0.isNumber && $0 != "'" }.map { word in
                if let id = ids[word] { return id }
                let id = Int32(ids.count)
                ids[word] = id
                return id
            }
        }
        let r = words(reference), h = words(hypothesis)
        guard !r.isEmpty else { return h.isEmpty ? 0 : 1 }
        guard !h.isEmpty else { return 1 }
        var previous = [Int32](0...Int32(h.count)), current = [Int32](repeating: 0, count: h.count + 1)
        for i in 1...r.count {
            current[0] = Int32(i)
            for j in 1...h.count {
                current[j] = min(previous[j - 1] + (r[i - 1] == h[j - 1] ? 0 : 1), previous[j] + 1, current[j - 1] + 1)
            }
            swap(&previous, &current)
        }
        return Double(previous[h.count]) / Double(r.count)
    }

    /// TUNNEL_PROBE=loading: with the picture taken away (paused), the loading
    /// light comes on after half a second, not before; a seek brings the
    /// picture back and the light goes off.
    static func probeLoading(_ player: PlayerWindowController) {
        let model = player.model
        after(2) {
            model.togglePlay()
            after(0.5) {
                model.session.removePictureForTest()
                after(0.25) { check(!model.loading, "no loading light in the first half second") }
                after(1.2) {
                    check(!model.session.isShowingPicture && model.loading, "with no picture, the loading light comes on")
                    model.seek(to: model.time)
                    after(1.5) {
                        check(model.session.isShowingPicture && !model.loading, "a seek brings the picture back and the light goes off")
                        finish()
                    }
                }
            }
        }
    }

    /// TUNNEL_PROBE=titlebar: what draws in the window's top strip.
    static func probeTitlebar(_ player: PlayerWindowController) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) {
            MainActor.assumeIsolated {
                guard let window = player.window, let frame = window.contentView?.superview else { return }
                print("qa: titlebar transparent \(window.titlebarAppearsTransparent), separator \(window.titlebarSeparatorStyle.rawValue), toolbar \(window.toolbar != nil), style \(window.styleMask.rawValue)")
                func layers(_ layer: CALayer, _ depth: Int, _ indent: String) {
                    for sub in layer.sublayers ?? [] where depth < 6 {
                        let name = String(describing: type(of: sub))
                        if name != "CALayer" || sub.backgroundColor != nil || sub.filters?.isEmpty == false || sub.compositingFilter != nil {
                            print("qa: \(indent)  layer \(name) frame \(sub.frame.integral) hidden \(sub.isHidden) opacity \(sub.opacity)" +
                                  (sub.filters.map { " filters \($0)" } ?? "") + (sub.compositingFilter.map { " compositing \($0)" } ?? ""))
                        }
                        layers(sub, depth + 1, indent + "  ")
                    }
                }
                func walk(_ view: NSView, _ depth: Int) {
                    let r = view.convert(view.bounds, to: nil)
                    let top = window.frame.height - 80
                    let indent = String(repeating: "  ", count: depth)
                    if r.maxY > top, depth < 9 {
                        print("qa: " + indent + String(describing: type(of: view)) +
                              " frame \(r.integral) alpha \(view.alphaValue)\(view.isHidden ? " hidden" : "")" +
                              ((view as? NSVisualEffectView).map { " material \($0.material.rawValue) state \($0.state.rawValue)" } ?? ""))
                        if let layer = view.layer, !(view is OverlayHostingView<PlayerOverlay>), !(view is VideoView) { layers(layer, 0, indent) }
                    }
                    if !(view is OverlayHostingView<PlayerOverlay>) { view.subviews.forEach { walk($0, depth + 1) } }
                }
                walk(frame, 0)
                NSApp.terminate(nil)
            }
        }
    }

    /// TUNNEL_SNAPSHOT_STORIES=<folder of films and shows>, with the two below: the pause screen for each of them, in
    /// three sizes of window, and for one with a long story and no artwork.
    static func pauseScreens(_ model: PlayerModel, of folder: URL, frame: URL, to pictures: URL) async {
        defer { NSApp.terminate(nil) }
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("tunnel-stories-\(ProcessInfo.processInfo.processIdentifier).sqlite")
        defer { for end in ["", "-wal", "-shm"] { try? FileManager.default.removeItem(atPath: file.path + end) } }
        guard let image = NSImage(contentsOf: frame), let library = try? Library(path: file.path), (try? library.addFolder(folder)) != nil,
              let entries = try? library.entries() else { return print("qa: no library of stories") }
        var stories: [FilmStory] = [], seen = Set<String>()
        for entry in entries where seen.insert(entry.title).inserted {
            var story = FilmStory(entry)
            await story.readPictures(of: entry, from: CardPictures())
            stories.append(story)
        }
        if var long = stories.first(where: { $0.episode == nil }) {
            (long.title, long.lettering) = ("The Unlikely and Entirely True Adventures of a Film With a Long Name", nil)
            long.plot = Array(repeating: long.plot ?? "", count: 6).joined(separator: " ")
            stories.append(long)
        }
        (model.opening, model.openingFacts) = (.done, nil) // (the opening card is long gone by then)
        for story in stories {
            for (width, height) in [(1280.0, 720.0), (1512, 632), (700, 394), (1000, 430)] {
                write(ZStack {
                    Image(nsImage: image).resizable().aspectRatio(contentMode: .fill)
                    PlayerOverlay(model: model)
                }.frame(width: width, height: height).clipped().environment(\.glassRendering, .drawn)
                    .environment(\.overlayPreview, OverlayPreview(pauseScreen: true, story: story)),
                      to: pictures.appendingPathComponent("pause-\(story.title.prefix(20))-\(Int(width)).png"))
                model.touch() // (on a TV, its controls are there all the time)
                write(PlayerOverlay(model: model).background { Image(nsImage: image).resizable().aspectRatio(contentMode: .fill) }
                    .frame(width: width, height: height).clipped().environment(\.glassRendering, .drawn)
                    .environment(\.overlayPreview, OverlayPreview(onTV: true, story: story)),
                      to: pictures.appendingPathComponent("tv-\(story.title.prefix(20))-\(Int(width)).png"))
            }
        }
    }

    /// Draws every state of both looks over a still from the film, so they can
    /// be looked at without screen recording. Liquid Glass can't be drawn into
    /// a picture, so a drawn stand-in takes its place.
    static func snapshot(_ model: PlayerModel, frame: URL, to folder: URL) {
        guard let image = NSImage(contentsOf: frame) else { return print("qa: no frame at \(frame.path)") }
        model.touch()
        model.hoverTimeline(at: model.duration * 0.42) // fetch a preview picture first
        func scene(_ preview: OverlayPreview) -> some View {
            ZStack {
                Image(nsImage: image).resizable().aspectRatio(contentMode: .fill)
                PlayerOverlay(model: model)
            }
            .frame(width: 1280, height: 720)
            .clipped()
            .environment(\.glassRendering, .drawn)
            .environment(\.overlayPreview, preview)
        }
        after(1.5) {
            let states: [(String, OverlayPreview)] = [
                ("1-playing", OverlayPreview()),
                ("2-pointer", OverlayPreview(hover: true, scrubFraction: 0.42, volumeOpen: true)),
                ("3-resume", OverlayPreview(resumeFrom: 4323)),
                ("4-skip", OverlayPreview(pulse: Pulse(kind: .skip(30)))),
                ("5-volume", OverlayPreview(pulse: Pulse(kind: .volume(0.6, muted: false)))),
                ("6-paused", OverlayPreview(pauseScreen: true)),
                ("7-end", OverlayPreview(endScreen: true)),
                ("9-loading", OverlayPreview(loading: true)),
                ("10-skip-intro", OverlayPreview(skip: PlayerModel.Skip(label: "Skip Intro"))),
                ("11-up-next", OverlayPreview(upNext: 0.35)),
                ("12-skip-credits", OverlayPreview(skip: PlayerModel.Skip(label: "Skip Credits"))),
                ("19-opening", OverlayPreview(opening: OpeningFacts(rating: "Rated 12A", notes: ["Violence", "Threat"], genres: ["Science Fiction", "Thriller"],
                                                                    year: 2022, duration: 6840), controlsHidden: true)),
                ("20-opening-direct", OverlayPreview(opening: OpeningFacts(rating: "Rated R", genres: ["Romance", "Comedy"], year: 2016, duration: 6600))),
                ("13-skip-to-scene", OverlayPreview(skip: PlayerModel.Skip(label: "Skip to Scene", note: "There’s one more scene to come"),
                                                    controlsHidden: true)),
            ]
            for (name, preview) in states {
                write(scene(preview), to: folder.appendingPathComponent("player-\(name).png"))
            }
            model.session.onNotice?(PlaybackNotice(title: "“Samsung T7” was disconnected",
                                                   message: "Stopped at 1:12:03. Plug the drive back in and it carries on from there.",
                                                   detail: nil))
            after(0.3) {
                write(scene(OverlayPreview()), to: folder.appendingPathComponent("player-8-notice.png"))
                let films = [RecentFilm(url: model.url, title: model.title, detail: model.detail, time: 4323, duration: model.duration),
                             RecentFilm(url: URL(fileURLWithPath: "/b.mkv"), title: "Lighthouse Keepers", detail: "S2 · E3  Low Tide", time: 1500, duration: 3300)]
                write(WelcomeView(recent: films, open: {}, play: { _ in }, drop: { _ in })
                        .frame(width: 580, height: 470 + 2 * 64)
                        .background(Color(red: 9 / 255, green: 9 / 255, blue: 11 / 255))
                        .environment(\.glassRendering, .drawn),
                      to: folder.appendingPathComponent("welcome.png"))
                write(TrackMenu(model: model)
                        .background(RoundedRectangle(cornerRadius: 18).fill(Color(white: 0.13)))
                        .environment(\.colorScheme, .dark).environment(\.glassRendering, .drawn),
                      to: folder.appendingPathComponent("menu.png"))
                model.setSpeed(1.5)
                write(scene(OverlayPreview(pulse: Pulse(kind: .speed(1.5)))), to: folder.appendingPathComponent("player-14-speed.png"))
                write(scene(OverlayPreview(pulse: Pulse(kind: .frame(2465.208, forward: true)), controlsHidden: true)),
                      to: folder.appendingPathComponent("player-15-frame.png"))
                for (n, box) in SubtitleLook.boxes.enumerated() {
                    var look = SubtitleLook.standard
                    look.box = box.1
                    if n == 1 { (look.font, look.colour) = ("Georgia", 0xFFD93B) }
                    if n == 2 { (look.font, look.bold, look.size, look.height) = ("Avenir Next", true, 1.25, 0.2) }
                    guard let lines = SubtitleExample().picture(look, size: CGSize(width: 1280, height: 720)) else { continue }
                    write(ZStack(alignment: .topLeading) {
                        Image(nsImage: image).resizable().aspectRatio(contentMode: .fill).frame(width: 1280, height: 720).clipped()
                        Image(decorative: lines.image, scale: 1).offset(x: lines.frame.minX, y: lines.frame.minY)
                    }.frame(width: 1280, height: 720, alignment: .topLeading), to: folder.appendingPathComponent("subtitles-\(n).png"))
                }
                for (width, name) in [(860.0, "16-medium"), (700.0, "17-small"), (640.0, "18-smallest")] {
                    model.setSpeed(width == 640 ? 1.5 : 1)
                    write(PlayerOverlay(model: model).frame(width: width, height: width * 9 / 16).background(Color(white: 0.25))
                            .environment(\.glassRendering, .drawn).environment(\.overlayPreview, OverlayPreview()),
                          to: folder.appendingPathComponent("player-\(name).png"))
                }
                write(SpeedMenu(model: model)
                        .background(RoundedRectangle(cornerRadius: 18).fill(Color(white: 0.13)))
                        .environment(\.colorScheme, .dark),
                      to: folder.appendingPathComponent("speeds.png"))
            }
        }
    }

    /// TUNNEL_SNAPSHOT_MOTION=<folder> with TUNNEL_SNAPSHOT_FRAME=<picture> and TUNNEL_MOTION_SCENE=play,
    /// skip, upnext, sync or make: the real player controls, drawn frame by frame (30 a second, 1920 x 1080)
    /// over a slowly moving picture, for the website's loops. scripts/make-loops.sh turns them into video.
    /// sync and make show the subtitle superpowers: the Audio and Subtitles panel, drawn where its popover
    /// opens; the work's progress; how it went; and the subtitles themselves, drawn by libass as on screen.
    ///
    /// film, peek and credits draw the player over a film itself, for the website's player pictures
    /// (scripts/make-player-clips.sh): a picture for each frame (TUNNEL_MOTION_FRAMES, a folder of
    /// frame-0000.jpg on) at the film's own rate (TUNNEL_MOTION_FPS), the time on screen running from
    /// TUNNEL_MOTION_START, in a window of the film's shape (TUNNEL_MOTION_HEIGHT points high by 1280).
    /// film: the controls come up for a while, then leave the film be. peek: the pointer runs along
    /// the timeline, with the film's own picture under it. credits: Up Next as the credits roll.
    ///
    /// TUNNEL_MOTION_SCALE draws more dots to a point than 1.5, and TUNNEL_MOTION_POINTER=none leaves the
    /// pointer out: scripts/demo-camera.swift moves closer and draws one of its own.
    static func motion(_ model: PlayerModel, frame: URL, scene: String, to folder: URL) {
        guard let image = NSImage(contentsOf: frame) else { return print("qa: no frame at \(frame.path)") }
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        PlayerModel.viewerLanguageForTests = "en" // the scenes' subtitles are in English, whatever the Mac's language
        let environment = ProcessInfo.processInfo.environment
        let fps = Double(environment["TUNNEL_MOTION_FPS"] ?? "") ?? 30
        let filmFrames = environment["TUNNEL_MOTION_FRAMES"].map { URL(fileURLWithPath: $0) }
        let start = Double(environment["TUNNEL_MOTION_START"] ?? "")
        let width = 1280.0, height = Double(environment["TUNNEL_MOTION_HEIGHT"] ?? "") ?? 720
        let scale = Double(environment["TUNNEL_MOTION_SCALE"] ?? "") ?? 1.5, noPointer = environment["TUNNEL_MOTION_POINTER"] == "none"
        let windowed = ["film", "peek", "credits", "speed", "chapters", "said", "skip-credits"].contains(scene)
        let frameCount = filmFrames.map { frames in
            ((try? FileManager.default.contentsOfDirectory(atPath: frames.path)) ?? [])
                .filter { $0.hasPrefix("frame-") && $0.hasSuffix(".jpg") }.count
        } ?? 0
        if windowed && frameCount == 0 {
            print("qa: \(scene) needs the film's frames in TUNNEL_MOTION_FRAMES")
            return NSApp.terminate(nil)
        }
        if windowed, model.resumedFrom != nil { model.startOver() } // no "Carrying on from" over the website's films
        model.touch()
        model.hoverTimeline(at: model.duration * 0.42)
        // Where macOS puts the window's three buttons, read from the player window itself: they show
        // and hide with the controls, so the website's player pictures draw them too.
        let windowButtons: [CGRect] = {
            guard let window = NSApp.windows.first(where: { $0.standardWindowButton(.closeButton) != nil }),
                  let content = window.contentView else { return [] }
            return [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton].compactMap { kind in
                guard let button = window.standardWindowButton(kind) else { return nil }
                let box = button.convert(button.bounds, to: content)
                return CGRect(x: box.minX, y: content.isFlipped ? box.minY : content.bounds.height - box.maxY,
                              width: box.width, height: box.height)
            }
        }()
        if windowed { print("qa: window buttons at \(windowButtons.map { "\(Int($0.midX)),\(Int($0.midY)) \(Int($0.width))x\(Int($0.height))" })") }

        struct Beat {
            var preview: OverlayPreview?; var opacity = 1.0; var cursor: CGPoint?; var pressed = false; var pointer = 1.0
            var dip = 0.0; var shift = 0.0
            // The subtitle scenes: the panel and the action the pointer is on, the notice, and the
            // subtitles, raised clear of the bar while it shows.
            var panel = 0.0; var hovered: String?; var notice = 0.0; var caption = 0.0; var lift = 0.0
            var speeds = 0.0 // the row of speeds over its button
        }
        func ease(_ x: Double) -> Double { let t = min(max(x, 0), 1); return t * t * (3 - 2 * t) }
        func ramp(_ t: Double, _ a: Double, _ b: Double) -> Double { ease((t - a) / (b - a)) }
        func glide(_ from: CGPoint, _ to: CGPoint, _ k: Double) -> CGPoint {
            CGPoint(x: from.x + (to.x - from.x) * k, y: from.y + (to.y - from.y) * k)
        }
        // Places in the 1280 x 720 scene.
        let skipButton = CGPoint(x: 1082, y: 571) // Skip Intro
        let menuButton = CGPoint(x: 1017, y: 659) // Audio and Subtitles, on the bar
        // The timeline on the bar, from after the time so far to before the time left (1280 wide).
        let track = 379.5...800.5, barY = height - 61
        func onTrack(_ f: Double) -> CGPoint { CGPoint(x: track.lowerBound + f * (track.upperBound - track.lowerBound), y: barY) }
        let panelBottom = 612.0, panelRight = 1264.0 // the panel opens above that button
        let actionRows = ["Sync to the Speech": CGPoint(x: 1112, y: 549), model.makeSubtitlesTitle: CGPoint(x: 1124, y: 580)]

        // The subtitle scenes: what the viewer asks for, what Tunnel says when it's done (as
        // finishSync and finishMaking say it), and the moment in the film the subtitles are drawn at.
        // Making them, the viewer reads English and Signal Fires has only Spanish subtitles, so
        // Tunnel translates those.
        let action = scene == "sync" ? "Sync to the Speech" : model.makeSubtitlesTitle
        let viewer = PlayerModel.languageName(PlayerModel.viewerLanguage)
        let fit = SubtitleSync.Fit(scale: 1, offset: 2.4, score: 0.85, runnerUp: 0.31)
        let outcome = scene == "sync"
            ? PlaybackNotice(title: "Subtitles lined up with the speech", message: SubtitleSync.describe(fit) + ".", detail: nil, symbol: "waveform")
            : PlaybackNotice(title: "\(viewer) subtitles, translated on this Mac",
                             message: "From the Spanish subtitle file. They’re kept for this film, under Subtitles.", detail: nil, symbol: "captions.bubble")
        let moment = CMTime(seconds: scene == "sync" ? 13 : 20, preferredTimescale: 1000)
        var caption: Session.SubtitleFrame?
        func refreshCaption() {
            model.session.setSubtitleFrameSize(width: Int(width * scale), height: Int(720 * scale))
            _ = model.session.subtitleFrame(at: .zero) // nothing on screen then, so the next picture is always new
            if let fresh = model.session.subtitleFrame(at: moment) { caption = fresh }
        }
        func addSubtitles(named name: String, _ text: String, language: String = "en", from: String? = nil, origin: SubtitleFile.Origin) {
            let file = folder.appendingPathComponent(name)
            try? text.write(to: file, atomically: true, encoding: .utf8)
            let id = (model.subtitleFiles.map(\.id).max() ?? SubtitleFiles.firstID - 1) + 1
            model.subtitleFiles.append(SubtitleFile(id: id, url: file, language: language, origin: origin, from: from))
            model.selectSubtitle(id)
        }
        // Midnight Ferry's subtitle file runs 2.4 s early: at 0:13 it already shows the answer.
        let early = """
            1
            00:00:10,000 --> 00:00:12,200
            Is this the last ferry tonight?

            2
            00:00:12,400 --> 00:00:13,600
            Last one.

            3
            00:00:14,200 --> 00:00:16,000
            Then we wait.

            """
        // Signal Fires' Spanish subtitle file, and the English that Apple's translation makes of it.
        let spanish = """
            1
            00:00:18,600 --> 00:00:21,400
            Relé cuatro llamando. ¿Hay alguien ahí fuera?

            """
        let made = """
            1
            00:00:18,600 --> 00:00:21,400
            Relay four calling. Is there anyone out there?

            """

        // The stories of What's New (scripts/make-player-clips.sh), over films that jump or speed up:
        // how far into their pictures each is after `t` seconds.
        var film: (Double) -> Double = { $0 }
        let speedButton = CGPoint(x: 969, y: barY)
        let speedRow = Double(PlayerModel.speeds.count) * 60 - 4
        let fasterAt = PlayerModel.speeds.firstIndex(of: 1.5) ?? 0
        let faster = CGPoint(x: speedButton.x - speedRow / 2 + Double(fasterAt) * 60 + 28, y: height - 137)
        let asked = 4.0, credits = 4.6 // when the viewer asks what they said; when they skip the credits

        let length: Double
        let beat: (Double) -> Beat
        switch scene {
        case "speed":
            length = 11
            film = { t in t < 3.55 ? t : 3.55 + (t - 3.55) * 1.5 }
            beat = { t in
                var b = Beat(preview: OverlayPreview())
                if t < 0.5 || t >= 9.6 { b.preview = nil }
                b.opacity = ramp(t, 0.5, 0.9) * (1 - ramp(t, 9.2, 9.6))
                b.speeds = ramp(t, 2.15, 2.35) * (1 - ramp(t, 4.6, 4.9))
                if t >= 0.9 && t < 6 {
                    let start = CGPoint(x: 760, y: height * 0.45), away = CGPoint(x: faster.x - 160, y: faster.y - 130)
                    b.cursor = t < 2.4 ? glide(start, speedButton, ramp(t, 0.9, 1.9))
                        : t < 3.9 ? glide(speedButton, faster, ramp(t, 2.5, 3.3)) : glide(faster, away, ramp(t, 4.0, 5.0))
                    b.pressed = (t >= 2.0 && t < 2.15) || (t >= 3.45 && t < 3.6)
                    b.pointer = 1 - ramp(t, 5.3, 5.8)
                }
                return b
            }
        case "said":
            length = 13.5
            film = { t in t < asked ? 10 + t : t - asked + 4 } // ten seconds back
            beat = { t in
                var b = Beat(preview: OverlayPreview(controlsHidden: true))
                if t >= asked && t < asked + 1.3 { b.preview?.pulse = Pulse(kind: .sayAgain("What did they say?")) }
                b.opacity = t < asked + 0.9 ? 1 : 1 - ramp(t, asked + 0.9, asked + 1.3)
                b.caption = t < asked + 0.2 ? 0 : 1
                return b
            }
        case "skip-credits":
            length = 11
            film = { t in t < credits ? t : t - credits + 5 } // (its pictures come in two parts)
            beat = { t in
                var b = Beat(preview: OverlayPreview(skip: PlayerModel.Skip(label: "Skip to Scene", note: "There’s one more scene to come"), controlsHidden: true))
                if t < 1 || t >= credits { b.preview = nil }
                b.opacity = ramp(t, 1, 1.4)
                if t >= 1.8 && t < credits + 0.9 {
                    let button = CGPoint(x: skipButton.x, y: height - 149)
                    b.cursor = glide(CGPoint(x: 720, y: height * 0.5), button, ramp(t, 1.9, 3.4))
                    b.pressed = t >= credits - 0.15 && t < credits
                    b.pointer = 1 - ramp(t, credits + 0.4, credits + 0.9)
                }
                b.dip = t >= credits ? 0.8 * (1 - ramp(t, credits, credits + 0.45)) : 0
                return b
            }
        case "skip":
            length = 7
            beat = { t in
                var b = Beat(preview: OverlayPreview(skip: PlayerModel.Skip(label: "Skip Intro")))
                if t < 0.8 { b.preview = nil }
                b.opacity = t < 2.75 ? ramp(t, 0.8, 1.2) : 1 - ramp(t, 4.8, 5.2)
                if t >= 2.75 { b.preview = t < 5.2 ? OverlayPreview() : nil }
                if t >= 1.2 && t < 3.4 {
                    let start = CGPoint(x: 760, y: 760), k = ramp(t, 1.3, 2.4)
                    b.cursor = CGPoint(x: start.x + (skipButton.x - start.x) * k, y: start.y + (skipButton.y - start.y) * k)
                    b.pressed = t >= 2.5 && t < 2.75
                }
                b.dip = t >= 2.75 ? 0.55 * (1 - ramp(t, 2.75, 3.1)) : 0
                b.shift = t >= 2.75 ? 1 - ramp(t, 5.2, 7) : 0 // a new place in the episode, easing back for the loop
                return b
            }
        case "upnext":
            length = 6
            beat = { t in
                var b = Beat(preview: OverlayPreview(upNext: ramp(t, 0.9, 4.6) * 0.999))
                if t < 0.5 || t >= 5.3 { b.preview = nil }
                b.opacity = ramp(t, 0.5, 0.9) * (1 - ramp(t, 4.9, 5.3))
                return b
            }
        case "sync", "make":
            length = 10.2
            beat = { t in
                var b = Beat(preview: OverlayPreview())
                if t < 0.5 || t >= 9 { b.preview = nil }
                b.opacity = ramp(t, 0.5, 0.9) * (1 - ramp(t, 8.6, 9))
                b.lift = ramp(t, 0.5, 0.8) * (1 - ramp(t, 8.6, 8.9))
                // Making them, the Spanish subtitles give way to the English ones as the translation lands.
                let swap = scene == "make" ? (t < 5.3 ? 1 - ramp(t, 5.0, 5.3) : ramp(t, 5.3, 5.6)) : 1
                b.caption = ramp(t, 0, 0.3) * swap * (1 - ramp(t, 9.8, 10.2))
                // The pointer opens Audio and Subtitles and asks for the action, then moves off. The panel
                // closes as the sync lands, or after showing the new subtitles in its list.
                let row = actionRows[action] ?? menuButton
                let closing = scene == "sync" ? 5.35 : 5.8
                if t >= 0.9 && t < closing + 0.5 {
                    let start = CGPoint(x: 830, y: 450), away = CGPoint(x: row.x - 180, y: row.y - 90)
                    b.cursor = t < 2.2 ? glide(start, menuButton, ramp(t, 0.9, 1.85))
                        : t < 5.3 ? glide(menuButton, row, ramp(t, 2.2, 2.8)) : glide(row, away, ramp(t, 5.3, closing + 0.5))
                    b.pressed = (t >= 1.9 && t < 2.05) || (t >= 2.9 && t < 3.05)
                    b.pointer = 1 - ramp(t, closing + 0.2, closing + 0.5)
                }
                if t >= 2.7 && t < 3.05 { b.hovered = action }
                b.panel = ramp(t, 2.05, 2.25) * (1 - ramp(t, closing, closing + 0.3))
                b.notice = ramp(t, closing + 0.25, closing + 0.55) * (1 - ramp(t, 8.6, 9))
                return b
            }
        case "sound", "lips": // the panel opens and closes; what's chosen in it comes from prepare(_:)
            length = 10.2
            beat = { t in
                var b = Beat(preview: OverlayPreview())
                if t < 0.5 || t >= 9 { b.preview = nil }
                b.opacity = ramp(t, 0.5, 0.9) * (1 - ramp(t, 8.6, 9))
                b.panel = ramp(t, 2.05, 2.25) * (1 - ramp(t, 7.6, 7.9))
                return b
            }
        case "film":
            length = Double(frameCount) / fps
            beat = { t in
                var b = Beat(preview: OverlayPreview())
                if t < 0.9 || t >= length - 1.9 { b.preview = nil }
                b.opacity = ramp(t, 0.9, 1.3) * (1 - ramp(t, length - 2.3, length - 1.9))
                return b
            }
        case "peek", "chapters":
            length = Double(frameCount) / fps
            beat = { t in
                var b = Beat(preview: OverlayPreview())
                if t < 0.5 || t >= length - 1.4 { b.preview = nil }
                b.opacity = ramp(t, 0.5, 0.9) * (1 - ramp(t, length - 1.8, length - 1.4))
                let from = 0.14, to = 0.66
                if t >= 1.0 && t < length - 2.2 {
                    if t < 2.1 {
                        b.cursor = glide(CGPoint(x: 700, y: height * 0.45), onTrack(from), ramp(t, 1.0, 1.9))
                    } else if t < length - 3.5 {
                        let f = from + (to - from) * ramp(t, 2.1, length - 3.6)
                        b.preview = OverlayPreview(scrubFraction: f)
                        b.cursor = onTrack(f)
                    } else {
                        let last = onTrack(to)
                        b.cursor = glide(last, CGPoint(x: last.x + 90, y: barY - 150), ramp(t, length - 3.5, length - 2.6))
                    }
                    b.pointer = 1 - ramp(t, length - 2.8, length - 2.3)
                }
                return b
            }
        case "credits":
            length = Double(frameCount) / fps
            let shows = max(0.5, length - PlayerModel.upNextCountdown - 0.5) // so it counts its ten seconds, as on screen
            beat = { t in
                let progress = min(max((t - shows) / PlayerModel.upNextCountdown, 0), 0.999)
                var b = Beat(preview: OverlayPreview(upNext: progress, controlsHidden: true))
                if t < shows || t >= length - 0.25 { b.preview = nil }
                b.opacity = ramp(t, shows, shows + 0.35) * (1 - ramp(t, length - 0.55, length - 0.25))
                return b
            }
        default: // "play"
            length = 7
            beat = { t in
                var b = Beat(preview: OverlayPreview())
                if t < 1.0 || t >= 5.6 { b.preview = nil }
                b.opacity = ramp(t, 1.0, 1.4) * (1 - ramp(t, 5.2, 5.6))
                if t >= 1.8 && t < 4.0 {
                    b.preview = OverlayPreview(hover: true, scrubFraction: 0.18 + 0.44 * ramp(t, 1.8, 3.9))
                }
                return b
            }
        }

        // The model's side of the subtitle scenes, frame by frame: the work's progress, then the
        // sync itself (making them swaps in a new session, between the two halves of the drawing).
        func prepare(_ t: Double) {
            if scene == "speed" { model.setSpeed(t < 3.55 ? 1 : 1.5) }
            if scene == "sound" {
                Preferences.shared.dialogueBoost = t < 3.5 ? .off : t < 4.7 ? .medium : .high
                Preferences.shared.nightMode = t >= 6
            }
            if scene == "lips", model.lipSync.film < Double([3.5, 4.1, 4.7].filter { t >= $0 }.count) * LipSync.step - 0.001 { model.moveSound(later: true) }
            if scene == "said", let start {
                model.session.setSubtitleFrameSize(width: Int(width * scale), height: Int(height * scale))
                _ = model.session.subtitleFrame(at: .zero)
                caption = model.session.subtitleFrame(at: CMTime(seconds: start + film(t), preferredTimescale: 1000))
            }
            guard scene == "sync" || scene == "make" else { return }
            if t >= 3.05 && t < 5.3 {
                model.subtitleWork = SubtitleWork(title: scene == "sync" ? "Lining up with the speech…" : "Translating into \(viewer)…",
                                                  progress: min(max((t - 3.1) / 2.05, 0), 1))
            } else if t >= 5.3, model.subtitleWork != nil {
                model.subtitleWork = nil
                if scene == "sync" { model.session.setSubtitleTiming(scale: fit.scale, offset: fit.offset) }
            }
            refreshCaption()
        }

        struct Arrow: Shape { // the panel's arrow, pointing down at its button
            func path(in rect: CGRect) -> Path {
                Path { p in
                    p.addLines([CGPoint(x: rect.minX, y: rect.minY), CGPoint(x: rect.maxX, y: rect.minY), CGPoint(x: rect.midX, y: rect.maxY)])
                    p.closeSubpath()
                }
            }
        }
        func cursorShape() -> Path {
            Path { p in
                let points: [(Double, Double)] = [(0, 0), (0, 17), (4.2, 13.2), (7.2, 20), (9.8, 18.9), (6.9, 12.3), (12.6, 12.3)]
                p.addLines(points.map { CGPoint(x: $0.0 * 1.35, y: $0.1 * 1.35) })
                p.closeSubpath()
            }
        }
        func view(at t: Double, picture: NSImage) -> some View {
            let b = beat(t)
            // TUNNEL_MOTION_STILL=1 keeps the picture still (for GIFs, which can't compress a moving picture);
            // so does a film drawn frame by frame, which moves by itself.
            let still = ProcessInfo.processInfo.environment["TUNNEL_MOTION_STILL"] != nil || filmFrames != nil
            let zoom = still ? 1.0 : 1.04 + 0.022 * sin(2 * .pi * t / length) + 0.05 * b.shift
            let panelFill = Color(white: 0.1).opacity(0.94)
            let lights = [Color(red: 1, green: 0.373, blue: 0.341), Color(red: 0.996, green: 0.737, blue: 0.18),
                          Color(red: 0.157, green: 0.784, blue: 0.251)]
            return ZStack(alignment: .topLeading) {
                Image(nsImage: picture).resizable().aspectRatio(contentMode: .fill)
                    .frame(width: width, height: height)
                    .scaleEffect(zoom, anchor: UnitPoint(x: still ? 0.5 : 0.5 + 0.12 * b.shift, y: 0.5))
                if b.caption > 0, let picture = caption?.image, let rect = caption?.rect { // under the controls, as on screen
                    Image(decorative: picture, scale: scale)
                        .offset(x: rect.minX / scale, y: rect.minY / scale - 128 * b.lift)
                        .opacity(b.caption)
                }
                if let preview = b.preview {
                    PlayerOverlay(model: model).environment(\.overlayPreview, preview).opacity(b.opacity)
                    if windowed && !preview.controlsHidden {
                        ForEach(Array(windowButtons.prefix(3).enumerated()), id: \.offset) { index, box in
                            let size = min(box.width, box.height) - 2
                            Circle().fill(lights[index])
                                .overlay(Circle().stroke(.black.opacity(0.2), lineWidth: 0.5))
                                .frame(width: size, height: size)
                                .offset(x: box.midX - size / 2, y: box.midY - size / 2)
                                .opacity(b.opacity)
                        }
                    }
                }
                if b.notice > 0 {
                    NoticeCard(notice: outcome)
                        .scaleEffect(0.96 + 0.04 * b.notice)
                        .opacity(b.notice)
                        .frame(width: width, height: height)
                }
                if b.panel > 0 {
                    VStack(alignment: .trailing, spacing: 0) {
                        TrackMenu(model: model)
                            .environment(\.overlayPreview, OverlayPreview(hoveredAction: b.hovered))
                            .fixedSize()
                            .background {
                                RoundedRectangle(cornerRadius: 18, style: .continuous).fill(panelFill)
                                RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(.white.opacity(0.14), lineWidth: 1)
                            }
                        Arrow().fill(panelFill)
                            .frame(width: 24, height: 13)
                            .offset(y: -1)
                            .padding(.trailing, panelRight - menuButton.x - 12)
                    }
                    .shadow(color: .black.opacity(0.4), radius: 18, y: 8)
                    .scaleEffect(0.96 + 0.04 * b.panel, anchor: .bottomTrailing)
                    .opacity(b.panel)
                    .frame(width: panelRight, height: panelBottom + 13, alignment: .bottomTrailing)
                }
                if b.speeds > 0 {
                    VStack(spacing: 0) {
                        SpeedMenu(model: model).fixedSize()
                            .background {
                                RoundedRectangle(cornerRadius: 18, style: .continuous).fill(panelFill)
                                RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(.white.opacity(0.14), lineWidth: 1)
                            }
                        Arrow().fill(panelFill).frame(width: 24, height: 13).offset(y: -1)
                    }
                    .shadow(color: .black.opacity(0.4), radius: 18, y: 8)
                    .scaleEffect(0.96 + 0.04 * b.speeds, anchor: .bottom)
                    .opacity(b.speeds)
                    .frame(width: speedRow + 24)
                    .frame(height: height - 95, alignment: .bottom)
                    .offset(x: speedButton.x - speedRow / 2 - 12)
                }
                if b.dip > 0 { Color.black.opacity(b.dip) }
                if let cursor = b.cursor, !noPointer {
                    ZStack {
                        cursorShape().fill(Color.white)
                        cursorShape().stroke(Color.black, lineWidth: 1.2)
                    }
                    .frame(width: 18, height: 28, alignment: .topLeading)
                    .scaleEffect(b.pressed ? 0.86 : 1, anchor: .topLeading)
                    .shadow(color: .black.opacity(0.35), radius: 3, y: 1)
                    .opacity(b.pointer)
                    .offset(x: cursor.x - 2, y: cursor.y - 2)
                }
            }
            .frame(width: width, height: height)
            .clipped()
            .environment(\.glassRendering, .drawn)
        }

        let count = ["film", "peek", "chapters", "credits"].contains(scene) ? frameCount : Int(length * fps)
        func picture(_ index: Int) -> NSImage {
            guard let filmFrames else { return image }
            return NSImage(contentsOf: filmFrames.appendingPathComponent(String(format: "frame-%04d.jpg", index))) ?? image
        }
        func draw(_ index: Int) {
            let t = Double(index) / fps
            prepare(t)
            model.openingFacts = nil // no card with the year and length: these are moments in the middle of a film
            if windowed {
                model.touch() // the controls stay up while the scene wants them
                if let start { model.showTimeForPictures(start + film(t)) }
            }
            let renderer = ImageRenderer(content: view(at: t, picture: picture(Int((film(t) * fps).rounded()))))
            renderer.scale = scale
            guard let drawn = renderer.cgImage,
                  let jpeg = NSBitmapImageRep(cgImage: drawn).representation(using: .jpeg, properties: [.compressionFactor: 0.93])
            else { return print("qa: frame \(index) failed") }
            try? jpeg.write(to: folder.appendingPathComponent(String(format: "frame-%04d.jpg", index)))
        }
        func render(_ range: Range<Int>, then done: @escaping @MainActor () -> Void) {
            for index in range { draw(index) }
            done()
        }
        // The peek scene asks for the picture under the pointer as it moves, and waits for it to
        // come, as the timeline does on screen.
        func renderAsking(_ index: Int, asked: Double?, then done: @escaping @MainActor () -> Void) {
            var index = index
            while index < count {
                let t = Double(index) / fps
                if let f = beat(t).preview?.scrubFraction, asked.map({ abs($0 - f) >= 0.006 }) ?? true {
                    let before = model.previewImage, at = index
                    model.hoverTimeline(at: f * model.duration)
                    var waited = 0.0
                    func wait() {
                        if model.previewImage !== before || waited >= 1.5 {
                            draw(at)
                            renderAsking(at + 1, asked: f, then: done)
                        } else {
                            waited += 0.03
                            after(0.03, wait)
                        }
                    }
                    return after(0.03, wait)
                }
                draw(index)
                index += 1
            }
            done()
        }
        func finish() { print("qa: drew \(count) frames of \(scene)"); NSApp.terminate(nil) }
        after(1.5) {
            switch scene {
            case "skip":
                let jump = Int(2.75 * 30)
                render(0..<jump) {
                    model.seek(to: 212) // after the intro, as Skip Intro does
                    after(1.2) {
                        model.touch()
                        render(jump..<count, then: finish)
                    }
                }
            case "sync", "make":
                model.seek(to: moment.seconds)
                if scene == "sync" { addSubtitles(named: "Midnight Ferry (2026).en.srt", early, origin: .beside) }
                else { addSubtitles(named: "Signal Fires (2022).es.srt", spanish, language: "es", origin: .beside) }
                after(1.2) {
                    model.touch()
                    guard scene == "make" else { return render(0..<count, then: finish) }
                    let jump = Int(5.3 * 30)
                    render(0..<jump) {
                        model.subtitleWork = nil
                        // where Make Subtitles puts what it translated
                        addSubtitles(named: SubtitleFiles.madeName(language: "en", from: "es"), made, from: "es", origin: .translated)
                        after(1.2) {
                            model.touch()
                            render(jump..<count, then: finish)
                        }
                    }
                }
            case "peek":
                renderAsking(0, asked: nil, then: finish)
            case "chapters":
                // (The open films have none of their own.)
                let names = ["Into the Woods", "The Mushroom Ring", "Camp at Dusk", "The Elder Sprite", "Run"]
                model.chapters = Chapter.forViewing(names.enumerated().map { i, name in
                    Chapter(start: [0, 0.2, 0.37, 0.55, 0.74][i] * model.duration, end: 0, title: name)
                }, duration: model.duration)
                renderAsking(0, asked: nil, then: finish)
            case "said":
                // What this Mac really hears there, as when the film has no subtitles.
                guard let start, let audio = model.session.audio else { return finish() }
                Task {
                    let cues = try? await SubtitleMaker.hear(model.url, stream: audio.index, locale: Locale(identifier: "en"), from: start, until: start + 15)
                    print("qa: heard\n\(cues?.srt ?? "nothing")")
                    addSubtitles(named: "heard.en.srt", cues?.srt ?? "", origin: .made)
                    after(1.2) { render(0..<count, then: finish) }
                }
            default:
                render(0..<count, then: finish)
            }
        }
    }

    static func write<V: View>(_ view: V, to url: URL) {
        let renderer = ImageRenderer(content: view)
        renderer.scale = Double(ProcessInfo.processInfo.environment["TUNNEL_SNAPSHOT_SCALE"] ?? "") ?? 1 // 2 for pictures on the web
        guard let image = renderer.cgImage,
              let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
        else { return print("qa: could not draw \(url.lastPathComponent)") }
        try? png.write(to: url)
        print("qa: drew \(url.path)")
    }
}
