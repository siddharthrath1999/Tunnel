// TUNNEL_PROBE=opening, on testdata/library/Films/The Quiet Orchard (2026).mkv: the opening card comes once as the
// film starts, says what the library knows (or only the year, for a film opened without it), goes by itself and
// never comes back after a pause.
// TUNNEL_PROBE=subtitle-look, on testdata/p3-sdr-srt.mkv: font, colour, edge, box and height chosen in Settings show in
// the film at once, and its last row in the Audio and Subtitles panel opens them. (TUNNEL_SHOTS=<folder> keeps a picture of
// the Subtitles page.)
// TUNNEL_PROBE=pause, on testdata/episodes/Harbour Lights S01E01.mkv: the pause screen comes a while after a pause, says
// what the library knows, leaves at a touch or as the film plays on, and speaks of the next episode once that plays. All work in a corner of the screen (TUNNEL_SLOT) while somebody uses the Mac.
import AppKit
import SwiftUI

extension SelfTest {
    /// How dark the player makes the picture at the window's very top left and top right, under its title bar (0: not at all).
    private static func shade(_ player: PlayerWindowController) -> (left: Double, right: Double, inset: Double) {
        guard let overlay = player.window?.contentView?.subviews.compactMap({ $0 as? OverlayHostingView<PlayerOverlay> }).first else { return (-1, -1, 0) }
        func dark(_ x: Double) -> Double {
            let spot = NSRect(x: x, y: overlay.isFlipped ? 3 : overlay.bounds.height - 7, width: 4, height: 4)
            guard let bitmap = overlay.bitmapImageRepForCachingDisplay(in: spot) else { return -1 }
            overlay.cacheDisplay(in: spot, to: bitmap)
            return (bitmap.colorAt(x: 2, y: 2)?.alphaComponent).map(Double.init) ?? -1
        }
        return (dark(20), dark(overlay.bounds.width - 40), overlay.safeAreaInsets.top)
    }

    static func probeOpening(_ player: PlayerWindowController) async {
        let model = player.model
        guard let delegate = NSApp.delegate as? AppDelegate else { return finish() }
        func pause(_ seconds: Double) async { try? await Task.sleep(for: .seconds(seconds)) }
        /// How many pixels in the window's top left are in the strip's amber.
        func amber(_ player: PlayerWindowController) -> Int {
            guard let overlay = player.window?.contentView?.subviews.compactMap({ $0 as? OverlayHostingView<PlayerOverlay> }).first else { return -1 }
            let corner = NSRect(x: 0, y: 0, width: 90, height: overlay.bounds.height / 2) // (the overlay counts from the top)
            guard let bitmap = overlay.bitmapImageRepForCachingDisplay(in: corner) else { return -1 }
            overlay.cacheDisplay(in: corner, to: bitmap)
            var count = 0
            for y in 0..<bitmap.pixelsHigh {
                for x in 0..<bitmap.pixelsWide {
                    guard let c = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) else { continue }
                    if c.alphaComponent > 0.9, c.redComponent > 0.9, (0.38...0.75).contains(c.greenComponent), c.blueComponent < 0.35 { count += 1 }
                }
            }
            return count
        }
        var edge = (left: 0.0, right: 0.0, inset: 0.0)
        /// Waits for the card: how long until it came (nil: it didn't), and how long it stayed.
        func watch(_ player: PlayerWindowController, for seconds: Double) async -> (came: Double, stayed: Double, lines: [String], amber: Int)? {
            let model = player.model
            let started = Date()
            while !model.showsOpeningCard { if Date().timeIntervalSince(started) > seconds { return nil }; await pause(0.05) }
            let came = Date(), lines = model.openingFacts?.lines ?? []
            await pause(1.2)
            // (AppKit's own picture of the overlay leaves parts out while "Carrying on from…" shows its glass; on screen both are there.)
            if model.resumedFrom != nil { model.dismissResume(); await pause(1) }
            let seen = amber(player)
            edge = shade(player)
            while model.showsOpeningCard, Date().timeIntervalSince(came) < 12 { await pause(0.05) }
            return (came.timeIntervalSince(started), Date().timeIntervalSince(came), lines, seen)
        }
        func told(_ card: (came: Double, stayed: Double, lines: [String], amber: Int)?) -> String {
            card.map { String(format: "after %.1f s, for %.1f s, %d amber pixels: %@", $0.came, $0.stayed, $0.amber, $0.lines.joined(separator: " | ")) } ?? "none"
        }

        // Opened by itself, with nothing in the library: its name still says the year.
        let bare = await watch(player, for: 6)
        check(bare?.lines == ["2026"] && (bare?.amber ?? 0) > 40 && (5.5...8).contains(bare?.stayed ?? 0), "a film the library doesn't know: \(told(bare))")
        check(edge.left > 0.35, String(format: "its soft darkness reaches the window's top edge (%.2f there, %.0f points of title bar)", edge.left, edge.inset))
        await pause(1.2)
        check(amber(player) == 0 && model.openingFacts == nil, "then it's gone (\(amber(player)) amber pixels)")
        model.togglePlay()
        await pause(0.8)
        model.togglePlay()
        let again = await watch(player, for: 3)
        check(again == nil && model.isPlaying, "paused and played on: no card (\(told(again)))")

        // The same film in the library, with its own details: read from the library's records on disk.
        var added: (library: Library, folders: [Int64])?
        do {
            let library = try Library(path: LibraryModel.databaseURL.path)
            _ = try library.addFolder(model.url.deletingLastPathComponent())
            added = (library, try library.knownFolders().map(\.id))
        } catch { check(false, "a library to look in: \(error)") }
        model.seek(to: 0)
        delegate.tellAbout(model.url, to: model)
        let known = await watch(player, for: 6)
        check(known?.lines == ["Rated 12A", "Drama, Mystery", "2026"] && (known?.amber ?? 0) > 60, "one it knows: \(told(known))")

        // Carrying on in the middle of a film: with its card too, beside "Carrying on from…".
        let half = (0..<3).reduce(model.url) { url, _ in url.deletingLastPathComponent() }.appendingPathComponent("credits/The Night Ferry (2024).mkv")
        ViewerMemory.remember(40, duration: 240, for: half)
        delegate.open(half, start: .resume)
        for _ in 0..<50 where delegate.players.last === player { try? await Task.sleep(for: .seconds(0.1)) } // (its window is there first, D138)
        if let second = delegate.players.last, second !== player {
            second.model.setMuted(true)
            let resumed = second.model.resumedFrom, card = await watch(second, for: 6)
            check(resumed == 40 && card?.lines.first?.hasPrefix("2024") == true && (card?.amber ?? 0) > 40 && second.model.time > 40, "a film carried on from 0:40: \(told(card))")
            second.window?.close()
        } else { check(false, "a second film opens") }
        ViewerMemory.remember(0, duration: 240, for: half) // forgotten again

        // Paused before it came, it doesn't come in the middle later; switched off, it never does.
        model.seek(to: 0)
        await pause(1)
        delegate.tellAbout(model.url, to: model)
        await pause(0.4)
        model.togglePlay()
        await pause(0.8)
        model.togglePlay()
        let late = await watch(player, for: 3)
        check(late == nil && model.isPlaying, "paused before it came: no card later (\(told(late)))")
        Preferences.shared.openingCard = false
        model.seek(to: 0)
        delegate.tellAbout(model.url, to: model)
        let off = await watch(player, for: 3)
        check(off == nil, "switched off in Settings: none (\(told(off)))")
        Preferences.shared.openingCard = true

        // Ratings in words, and what they're for.
        let words = ["R", "PG-13", "16", "0", "NR", "US:R", "Rated PG", "", "US:TV-MA / US:TV-14", "FSK 12"].map { OpeningFacts.rating($0) ?? "-" }
        check(words == ["Rated R", "Rated PG-13", "Rated 16+", "For all ages", "-", "Rated R", "Rated PG", "-", "Rated TV-MA", "Rated FSK 12"],
              "ratings in words: \(words.joined(separator: ", "))")
        func film(_ countries: [String: [String]]) -> [String: Any] {
            ["release_dates": ["results": countries.map { ["iso_3166_1": $0.key, "release_dates": [["certification": "12", "descriptors": $0.value]]] }]]
        }
        let boards = film(["DE": ["Threat"], "NL": ["Violence", "Fear"], "TR": ["Violence / Horror", "Negative examples"]])
        let here = TMDB.ratingNotes(boards, kind: .movie, region: "DE") ?? [], abroad = TMDB.ratingNotes(boards, kind: .movie, region: "IN") ?? []
        let turkish = TMDB.ratingNotes(film(["TR": ["Violence / Horror", "Negative examples"], "BR": []]), kind: .movie, region: "IN") ?? []
        let none = TMDB.ratingNotes(film([:]), kind: .movie, region: "IN")
        check(here == ["Threat"] && abroad == ["Violence", "Fear"] && turkish == ["Violence", "Horror"] && none == nil
              && OpeningFacts.sentence(["Violence", "Strong Language"]) == "Violence, strong language",
              "what a film is rated for: \(OpeningFacts.sentence(here)); \(OpeningFacts.sentence(abroad)); \(OpeningFacts.sentence(turkish))")
        // Which are for adults, for previews: by the viewer's country, else America's, else anyone's.
        let adults = ["R", "US:R", "Rated R", "NC-17", "TV-MA", "18", "18+", "R18+", "FSK 18", "A", "21+", "III"], others = ["PG-13", "16", "TV-14", "FSK 12", "15+", "U/A 16+", "G", "12A", "M"]
        check(adults.allSatisfy { AgeRating.isForAdults($0) == true } && others.allSatisfy { AgeRating.isForAdults($0) == false } && AgeRating.isForAdults("NR") == nil && AgeRating.isForAdults(nil) == nil,
              "ratings for adults: \(adults.filter { AgeRating.isForAdults($0) != true } + others.filter { AgeRating.isForAdults($0) != false }) wrong")
        func rated(_ countries: [String: String]) -> [String: Any] {
            ["release_dates": ["results": countries.map { ["iso_3166_1": $0.key, "release_dates": [["certification": ""], ["certification": $0.value]]] }]]
        }
        let found = [rated(["IN": "", "US": "R"]), rated(["IN": "UA", "US": "R"]), rated(["DE": "18", "FR": "12"]), rated(["DE": "12"]), rated([:])]
        check(found.map { TMDB.certification($0, kind: .movie, region: "IN") ?? "-" } == ["R", "UA", "-", "-", "-"]
              && found.map { TMDB.forAdults($0, kind: .movie, region: "IN") } == [true, false, true, false, nil],
              "a rating from here, else America; for adults if either says so, else if anyone does")
        for folder in added?.folders ?? [] { _ = try? added?.library.removeFolder(folder) } // the next run starts without it again
        finish()
    }

    static func probePause(_ player: PlayerWindowController) async {
        guard let delegate = NSApp.delegate as? AppDelegate else { return finish() }
        func pause(_ seconds: Double) async { try? await Task.sleep(for: .seconds(seconds)) }
        /// How long until the pause screen is there; nil: it didn't come.
        func comes(within seconds: Double) async -> Double? {
            let from = Date()
            while !player.model.showPauseScreen { if Date().timeIntervalSince(from) > seconds { return nil }; await pause(0.05) }
            return Date().timeIntervalSince(from)
        }
        func told() -> String { player.model.story.map { "\($0.title) | \($0.episode ?? "-") | \($0.facts.joined(separator: ", ")) | \($0.plot ?? "-")" } ?? "nothing" }
        guard let library = try? Library(path: LibraryModel.databaseURL.path), (try? library.addFolder(player.model.url.deletingLastPathComponent())) != nil else {
            check(false, "a library to look in")
            return finish()
        }
        let folders = ((try? library.knownFolders()) ?? []).map(\.id)
        delegate.tellAbout(player.model.url, to: player.model, opening: false)
        await pause(1)
        check(told() == "Harbour Lights | S1 · E1  Low Tide | 2025, Drama | The keeper finds something the sea gave back.", "it knows what's on: \(told())")
        check(await comes(within: 0.5) == nil, "not while the film plays")
        player.model.togglePlay()
        player.model.touch()
        let came = await comes(within: 9) ?? 0
        check((5.5...7.5).contains(came), String(format: "%.1f s after a pause it comes", came))
        await pause(0.5)
        check(!player.model.controlsVisible, "and the controls make way")
        await pause(0.7)
        let edge = shade(player)
        check(edge.left > 0.6 && edge.right > 0.15, String(format: "the picture is dimmed up to the window's top edge (%.2f, %.2f; %.0f points of title bar)", edge.left, edge.right, edge.inset))
        player.model.touch()
        check(!player.model.showPauseScreen && player.model.controlsVisible, "a touch brings them back")
        let again = await comes(within: 9)
        player.model.togglePlay()
        await pause(0.4)
        check(again != nil && !player.model.showPauseScreen && player.model.isPlaying, "it comes again, and goes as the film plays on")
        player.model.playNext(from: "the check")
        await pause(2)
        check(player.model.story?.episode == "S1 · E2" && player.model.story?.plot?.isEmpty == false, "the next episode has its own: \(told())")
        for folder in folders { _ = try? library.removeFolder(folder) }

        // The controls fit every window: nothing white in its outermost 16 points, where a bar too wide for it would be cut off.
        if let window = player.window {
            var cut: [Int] = []
            for width in [480.0, 520, 566, 640, 760, 1000] {
                window.setContentSize(NSSize(width: width, height: width * 9 / 16))
                player.model.touch()
                await pause(0.6)
                if edges(player) > 0 { cut.append(Int(width)) }
            }
            check(cut.isEmpty, "the controls fit in windows from 480 points wide\(cut.isEmpty ? "" : ", but not in \(cut)")")
        }
        finish()
    }

    /// How many white pixels the player's controls have in the window's outermost 16 points, left and right.
    private static func edges(_ player: PlayerWindowController) -> Int {
        guard let overlay = player.window?.contentView?.subviews.compactMap({ $0 as? OverlayHostingView<PlayerOverlay> }).first else { return -1 }
        return [0, overlay.bounds.width - 16].reduce(0) { sum, x in
            let strip = NSRect(x: x, y: 40, width: 16, height: overlay.bounds.height - 40)
            guard let bitmap = overlay.bitmapImageRepForCachingDisplay(in: strip) else { return sum }
            overlay.cacheDisplay(in: strip, to: bitmap)
            var count = 0
            for y in 0..<bitmap.pixelsHigh {
                for x in 0..<bitmap.pixelsWide where (bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB)).map({ $0.alphaComponent > 0.7 && $0.greenComponent > 0.7 }) == true { count += 1 }
            }
            return sum + count
        }
    }

    static func probeSubtitleLook(_ player: PlayerWindowController) async {
        let model = player.model, prefs = Preferences.shared
        guard let window = player.window, let content = window.contentView, let delegate = NSApp.delegate as? AppDelegate,
              let video = content.subviews.compactMap({ $0 as? VideoView }).first else { return finish() }
        func pause(_ seconds: Double) async { try? await Task.sleep(for: .seconds(seconds)) }
        /// The line on screen: its picture's pixels, and its letters' foot as a share of the film's picture.
        struct Line { var width = 0, height = 0, stride = 0, bytes = Data(), foot = 0.0
            func at(_ x: Int, _ y: Int) -> [UInt8] { (0..<4).map { bytes[y * stride + x * 4 + $0] } } // blue, green, red, how solid
            func has(_ rgb: UInt32) -> Bool {
                let wanted = [UInt8(rgb & 255), UInt8(rgb >> 8 & 255), UInt8(rgb >> 16 & 255), 255]
                return (0..<height).contains { y in (0..<width).contains { at($0, y) == wanted } }
            }
        }
        func line(letters rgb: UInt32 = 0xFFFFFF) async -> Line {
            await pause(0.35)
            guard let shown = video.shownSubtitle, let data = shown.image.dataProvider?.data as Data?, let place = video.subtitlePlaceNow else { return Line() }
            var line = Line(width: shown.image.width, height: shown.image.height, stride: shown.image.bytesPerRow, bytes: data)
            let green = UInt8(rgb >> 8 & 255), red = UInt8(rgb >> 16 & 255)
            let last = (0..<line.height).last { y in (0..<line.width).contains { line.at($0, y)[1...] == [green, red, 255] } } ?? 0
            line.foot = (place.minY + Double(line.height - 1 - last) / Double(line.height) * place.height) / content.bounds.height
            return line
        }
        if model.selectedSubtitle == nil { model.toggleSubtitles() }
        window.setFrame(NSRect(x: window.frame.minX, y: window.frame.minY, width: 960, height: 540), display: true)
        model.togglePlay()
        model.seek(to: 20.4)
        await pause(1)
        model.hideControlsForTest()
        await pause(0.6)
        let standard = await line()
        check(standard.width > 100 && standard.has(0xFFFFFF) && (0.05...0.075).contains(standard.foot),
              String(format: "Tunnel's own look: white, %d pixels wide, its letters' foot %.1f%% up the picture", standard.width, standard.foot * 100))
        prefs.subtitleColour = 0xFFD93B
        let yellow = await line(letters: 0xFFD93B)
        check(yellow.has(0xFFD93B) && !yellow.has(0xFFFFFF) && yellow.width == standard.width, "yellow, at once, in a paused film")
        prefs.subtitleColour = 0xFFFFFF
        prefs.subtitleHeight = 0.32
        let high = await line()
        check(abs(high.foot - standard.foot - (0.32 - SubtitleLook.standard.height)) < 0.004, String(format: "moved up to 32%%: %.1f%%", high.foot * 100))
        model.touch()
        await pause(0.7)
        let shown = await line()
        check(abs(shown.foot - high.foot) < 0.003, String(format: "the controls come: it was clear of them already, and stays (%.1f%%)", shown.foot * 100))
        model.hideControlsForTest()
        prefs.subtitleHeight = SubtitleLook.standard.height
        prefs.subtitleBox = 1
        await pause(0.5)
        let boxed = await line()
        let middle = (boxed.width / 2, boxed.height / 2)
        check(boxed.width > standard.width && boxed.at(0, 0)[3] == 0 && boxed.at(middle.0, 0) == [0, 0, 0, 255] && boxed.at(0, middle.1) == [0, 0, 0, 255],
              "a solid box behind it, its corners round")
        prefs.subtitleBox = 0
        prefs.subtitleEdge = .none
        let plain = await line()
        check(!plain.bytes.isEmpty && !plain.has(0x000000) && plain.has(0xFFFFFF), "no edge: letters and nothing else")
        prefs.subtitleEdge = .outline
        prefs.subtitleFont = "Georgia"
        prefs.subtitleBold = true
        let georgia = await line()
        check(georgia.width != standard.width, "Georgia in bold: \(georgia.width) pixels wide instead of \(standard.width)")
        prefs.load()
        check(prefs.subtitleFont == "Georgia" && prefs.subtitleBold && prefs.subtitleEdge == .outline, "kept for next time")
        prefs.subtitleLook = .standard
        let back = await line()
        check(back.bytes == standard.bytes && back.foot == standard.foot, "Back to Standard: the same as it was, to the pixel")

        // The engine finds every font on the short list by its name (one it can't find is drawn in Helvetica).
        let example = SubtitleExample(), size = CGSize(width: 1280, height: 720)
        func drawn(_ font: String) -> Data? { example.picture(SubtitleLook(font: font), size: size)?.image.dataProvider?.data as Data? }
        let unknown = drawn("No Such Font Anywhere"), missing = SubtitleLook.goodFonts.filter { drawn($0) == unknown || drawn($0) == nil }
        let asked = Date(), others = await SubtitleLook.otherFonts.value, took = Date().timeIntervalSince(asked)
        check(missing.isEmpty && Set(SubtitleLook.goodFonts.map { drawn($0) }).count == SubtitleLook.goodFonts.count,
              "all \(SubtitleLook.goodFonts.count) fonts on the short list are found\(missing.isEmpty ? "" : ", but not \(missing.joined(separator: ", "))")")
        check(others.count > 40 && !others.contains { drawn($0) == unknown }, String(format: "and %d others, listed in %.1f s in the background", others.count, took))

        // The panel's last row opens Settings at Subtitles, with the film still there and no library in the way.
        model.menuOpen = true
        model.menuCursor = nil
        for _ in 0..<12 { model.menuMove(rows: 1) }
        model.menuChoose()
        let settings = NSApp.windows.first { $0.windowController is SettingsWindowController }
        if inCorner { settings?.alphaValue = 0.02; settings?.ignoresMouseEvents = true }
        let pages = (settings?.windowController as? SettingsWindowController)?.model
        let library = NSApp.windows.contains { $0.windowController is LibraryWindowController && $0.isVisible }
        check(settings?.isVisible == true && pages?.page == .subtitles && !library && !model.menuOpen,
              "“Font, Size and Position…” opens Settings at Subtitles, beside the film")
        if let folder = ProcessInfo.processInfo.environment["TUNNEL_SHOTS"], let pages { // pictures of these pages
            for page in [SettingsPage.subtitles, .playback] {
                pages.page = page
                await pause(1.5)
                guard let view = settings?.contentView, let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { continue }
                view.cacheDisplay(in: view.bounds, to: bitmap)
                try? bitmap.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: folder).appendingPathComponent("settings-\(page.rawValue.lowercased()).png"))
                print("self-test: \(page.rawValue) is \(Int(view.bounds.width)) × \(Int(view.bounds.height))")
            }
        }
        settings?.close()
        finish()
    }
}
