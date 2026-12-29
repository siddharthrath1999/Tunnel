// TUNNEL_SELFTEST=library TUNNEL_PROBE=titles: what the pages of films and shows are made from (decision
// D75), without a network or a window: a file's picture and sound in words, NFO files, title artwork and
// scores. Works while the screen is locked.
import AppKit
import CTunnel

@MainActor
enum TitleTest {
    static func run() {
        let testdata = Bundle.main.bundleURL.deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("testdata")
        func facts(_ file: String) -> FileFacts? {
            var handle: OpaquePointer?
            guard tn_demuxer_open(testdata.appendingPathComponent(file).path, &handle) == 0, let handle else { return nil }
            defer { tn_demuxer_close(handle) }
            return FileFacts(handle)
        }

        // 1. Picture and sound.
        for (file, picture, sound) in [("p2-dv81-1080p24.mkv", "1080p · Dolby Vision", nil), ("p2-dv84-1080p24.mkv", "1080p · Dolby Vision", nil), ("p2-hdr10-1080p24.mkv", "1080p · HDR10", nil),
                                       ("p1-sdr-h264-aac-1080p24.mp4", "1080p", nil), ("p4-eac3-51-voice.mkv", nil, "Dolby Digital Plus 5.1"), ("p4-ac3-51-voice.mkv", nil, "Dolby Digital 5.1"),
                                       ("p4-truehd-51-voice.mkv", nil, "Dolby TrueHD 5.1"), ("p4-dts-51-voice.mkv", nil, "DTS 5.1"), ("p4-flac-71-voice.mkv", nil, "FLAC 7.1"), ("p4-aac-71-voice.mkv", nil, "7.1"),
                                       ("samples/ffmpeg-fate-audio/the_great_wall_7.1.mkv", nil, "Dolby Atmos"), ("samples/ffmpeg-fate-audio/atmos.mkv", nil, "Dolby Atmos"),
                                       ("samples/ffmpeg-fate-audio/master_audio_7.1_24bit.mkv", nil, "DTS-HD Master Audio 7.1"), ("samples/ffmpeg-fate-audio/dtsx_7.1.4_24bit.mkv", nil, "DTS:X")] as [(String, String?, String?)] {
            let found = facts(file)
            if let picture { SelfTest.check(found?.quality?.text == picture, "\(file): \(found?.quality?.text ?? "nothing")") }
            if let sound { SelfTest.check(found?.sounds.first?.text.hasPrefix(sound) == true, "\(file): \(found?.sounds.first?.text ?? "nothing")") }
        }
        var several = facts("p1-sdr-h264-aac-1080p24.mp4") ?? facts("p3-sdr-srt.mkv")!
        several.sounds = [.init(name: nil, channels: 2, language: "eng"), .init(name: "Dolby Atmos", channels: 6, language: "eng"), .init(name: nil, channels: 2, language: "fra"), .init(name: nil, channels: 2, language: "und")]
        several.subtitles = ["eng", "eng", "spa", ""]
        SelfTest.check(several.soundText == "English (Dolby Atmos), French (Stereo), Stereo" && several.subtitleText == "English, Spanish, Unnamed",
                       "each language once, by its fullest track: \(several.soundText ?? "") / \(several.subtitleText ?? "")")

        // What tracks are for (D113), whether the file marks it or only their names say so.
        if let marked = facts("choices/Marked Tracks (2023) Director's Cut.mkv"), let named = facts("choices/Named Tracks (2023).mkv") {
            SelfTest.check(marked.isDescribed && marked.hasCommentary && marked.isForDeaf && named.isDescribed && named.hasCommentary && named.isForDeaf, "audio description, a commentary and subtitles for the deaf are known, by marks and by names")
            SelfTest.check(marked.soundText == "English (Mono), French (Mono) · Audio description in English · Commentary" && marked.subtitleText == "English, French (only for lines in other languages) · For the deaf and hard of hearing",
                           "in words: \(marked.soundText ?? "nothing") / \(marked.subtitleText ?? "nothing")")
            SelfTest.check(marked.languageTag == "Sound in 2 languages" && marked.subtitleTag == "English subtitles" && named.languageTag == nil && named.soundTag == nil, "\(marked.languageTag ?? "nothing"), \(marked.subtitleTag ?? "nothing")")
        } else { SelfTest.check(false, "scripts/make-track-clips.sh made its films") }
        for (name, described, commentary, deaf) in [("English AD", true, false, false), ("Descriptive Audio", true, false, false), ("Audiodescription", true, false, false), ("Commentary with the director", false, true, false),
                                                    ("Commentaire", false, true, false), ("English SDH", false, false, true), ("CC", false, false, true), ("Radio play", false, false, false), ("Adagio", false, false, false)] {
            let name = name.lowercased()
            SelfTest.check(TrackMarks.isDescribed(name) == described && TrackMarks.isCommentary(name) == commentary && TrackMarks.isForDeaf(name) == deaf, "a track named “\(name)”")
        }

        // 2. An NFO file, as Kodi and others write them.
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("tunnel-titles-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        try? FileManager.default.createDirectory(at: folder.appendingPathComponent(".actors"), withIntermediateDirectories: true)
        try? Data("""
            <movie><title>Slow Water</title><year>2021</year>
              <ratings><rating name="metacritic" max="100"><value>71</value></rating><rating name="imdb" max="10" default="true"><value>7.7</value><votes>20</votes></rating></ratings>
              <set><name>River Collection</name><overview>Both of them.</overview></set>
              <director>Ida Marsh</director><director>Piet Kool</director>
              <actor><name>Second Name</name><role>The Aunt</role><order>1</order></actor><actor><name>Ida Marsh</name><role>Herself &amp; others</role><order>0</order><thumb>https://example.com/a.jpg</thumb></actor>
            </movie>
            """.utf8).write(to: folder.appendingPathComponent("movie.nfo"))
        for file in ["Slow Water.mkv", ".actors/Ida_Marsh.jpg", "clearlogo.png"] { try? Data("x".utf8).write(to: folder.appendingPathComponent(file)) }
        let own = LocalDetails.read(for: folder.appendingPathComponent("Slow Water.mkv"), isEpisode: false)
        SelfTest.check(own.extra.score == 7.7 && own.extra.series.map(TitleInfo.seriesName) == "River" && own.extra.directors.map(\.name) == ["Ida Marsh", "Piet Kool"],
                       "an NFO file's score, series and directors")
        SelfTest.check(own.extra.cast.map(\.name) == ["Ida Marsh", "Second Name"] && own.extra.cast.first?.role == "Herself & others" && own.extra.cast.first?.photo?.hasSuffix(".actors/Ida_Marsh.jpg") == true
                       && own.logo?.lastPathComponent == "clearlogo.png" && own.title == "Slow Water", "its cast in order, their photos and the title artwork beside the film")

        // 3. Title artwork: black letters turn white, and what couldn't be read is left out.
        func art(_ paint: (CGContext) -> Void) -> CGImage {
            let context = CGContext(data: nil, width: 400, height: 200, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            paint(context)
            return context.makeImage()!
        }
        func letters(_ red: CGFloat, _ green: CGFloat, _ blue: CGFloat) -> CGImage {
            art { c in c.setFillColor(CGColor(srgbRed: red, green: green, blue: blue, alpha: 1)); for x in 0..<5 { c.fill(CGRect(x: 100 + x * 40, y: 80, width: 20, height: 50)) } }
        }
        let black = LogoArt.prepare(letters(0, 0, 0)), white = LogoArt.prepare(letters(1, 1, 1))
        SelfTest.check(black.map { [$0.width, $0.height] } == [180, 50] && black.map(corner) == [255, 255, 255] && white.map(corner) == [255, 255, 255], "title artwork is cut to its letters, and black letters turn white")
        SelfTest.check(LogoArt.prepare(letters(0.45, 0, 0.02)) == nil && LogoArt.prepare(art { $0.setFillColor(CGColor(gray: 1, alpha: 1)); $0.fill(CGRect(x: 0, y: 0, width: 400, height: 200)) }) == nil,
                       "dark red letters and a plain box are left out: the title is written in words")

        // 4. Scores, as each site writes them.
        SelfTest.check([Score(site: .imdb, hundredths: 83), Score(site: .tomatoes, hundredths: 94), Score(site: .metacritic, hundredths: 79), Score(site: .letterboxd, hundredths: 82)].map(\.text) == ["8.3", "94%", "79", "4.1"],
                       "each site's score in its own way")

        // Specials come after every season, by their own name.
        let numbers = ["Show S02E01.mkv", "Show S00E02.mkv", "Show S01E03.mkv", "Show S00E01.mkv"].compactMap { EpisodeNumber.parse(URL(fileURLWithPath: "/tv/" + $0)) }
        let order = numbers.sorted { $0.place < $1.place }.map(\.code)
        SelfTest.check(order == ["S1 · E3", "S2 · E1", "Special 1", "Special 2"], "specials come last: \(order.joined(separator: ", "))")

        // 5. A library as Tunnel 1.3 left it opens, and learns what its files hold.
        let films = folder.appendingPathComponent("Old"), database = folder.appendingPathComponent("Library.sqlite").path
        try? FileManager.default.createDirectory(at: films, withIntermediateDirectories: true)
        try? FileManager.default.copyItem(at: testdata.appendingPathComponent("p4-eac3-51-voice.mkv"), to: films.appendingPathComponent("Old Film (1999).mkv"))
        do {
            do {
                let before = try Library(path: database)
                _ = try before.addFolder(films)
                try before.store.exec("DROP TABLE scores; ALTER TABLE items DROP COLUMN facts; ALTER TABLE details DROP COLUMN extra")
            }
            let now = try Library(path: database)
            _ = try now.refresh()
            let entry = try now.entries().first, waiting = try now.withoutFacts()
            SelfTest.check(entry?.title == "Old Film" && entry?.facts == nil && waiting == Set([entry?.id].compactMap { $0 }), "a library from Tunnel 1.3 opens, its films still there")
            _ = try waiting.map { try now.lookAtFacts($0) }
            let looked = try now.entries().first?.facts?.sounds.first?.text, left = try now.withoutFacts()
            SelfTest.check(looked == "Dolby Digital Plus 5.1" && left.isEmpty, "and learns what its files hold (\(looked ?? "nothing")), once")
            // One from 1.4 to 1.8 knew less about them.
            try now.store.run(#"UPDATE items SET facts = '{"version":1,"sounds":[],"subtitles":[]}'"#)
            let older = try now.withoutFacts()
            _ = try older.map { try now.lookAtFacts($0) }
            SelfTest.check(try older == waiting && now.withoutFacts().isEmpty && now.entries().first?.facts?.version == FileFacts.version, "what an older Tunnel learned is read again, once")
        } catch { SelfTest.check(false, "a library from Tunnel 1.3: \(error)") }
        SelfTest.finish()
    }

    private static func corner(_ image: CGImage) -> [UInt8] {
        let rep = NSBitmapImageRep(cgImage: image), colour = rep.colorAt(x: 5, y: 5)?.usingColorSpace(.sRGB)
        return [colour?.redComponent, colour?.greenComponent, colour?.blueComponent].map { UInt8((($0 ?? 0) * 255).rounded()) }
    }
}
