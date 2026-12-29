// TUNNEL_SELFTEST=library-demo TUNNEL_PROBE=posters TUNNEL_DEMO=testdata/demo, in a corner of the screen (TUNNEL_SLOT):
// posters that open under the pointer, colour from the artwork, and pictures flying between pages (D86). The pointer is
// the test's own (LivePosters.pointer), so the real one can go on doing something else.
// For pictures: TUNNEL_DEMO_OPEN=<title> opens that poster on whatever page TUNNEL_DEMO_PAGE shows.
import AppKit
import SwiftUI

@MainActor
enum PosterTest {
    /// A card's frame, found where VoiceOver would find it: its box in the window from the top left, as SwiftUI counts.
    static func card(_ title: String, in window: NSWindow) -> CGRect? {
        MouseTest.things(in: window).first { ($0.label == title || $0.label.hasPrefix(title + ",")) && $0.frame.height > 120 && $0.frame.minX > 200 }
            .map { CGRect(x: $0.frame.minX, y: window.frame.height - $0.frame.maxY, width: $0.frame.width, height: $0.frame.height) }
    }

    /// A point of the window, counted as SwiftUI does, on the screen.
    static func onScreen(_ point: CGPoint, _ window: NSWindow) -> NSPoint {
        window.convertPoint(toScreen: NSPoint(x: point.x, y: window.frame.height - point.y))
    }

    static func speak() { NSApp.accessibilitySetValue(true as NSNumber, forAttribute: NSAccessibility.Attribute(rawValue: "AXEnhancedUserInterface")) }

    /// Opens a title's card as the pointer would, resting on the middle of its poster.
    @discardableResult
    static func open(_ title: String, _ controller: LibraryWindowController) -> Bool {
        let model = controller.model
        guard let window = controller.window, let frame = card(title, in: window),
              let entry = model.films.first(where: { $0.title == title }) ?? model.show(named: title)?.episodes.first else { return false }
        let isWide = frame.width > frame.height * 0.95 // (one of Home's)
        let picture = CGRect(x: frame.minX, y: frame.minY, width: frame.width, height: isWide ? frame.width * 9 / 16 : frame.width * 1.5)
        LivePosters.pointer = { onScreen(CGPoint(x: picture.midX, y: picture.midY), window) }
        // (The banner's film isn't in the row of Continue Watching.)
        let carriedOn = isWide ? model.continueWatching.first { $0.title == title && $0.id != model.bannerFilms.first?.id } : nil
        Task {
            await model.pictures.getReady(entry)
            model.live.show(carriedOn ?? entry, carriedOn != nil ? .still : isWide ? .wide : .poster, on: model.pages.last, from: picture)
        }
        return true
    }

    /// For pictures: a poster is clicked, and its page left again after two and a half seconds.
    static func thereAndBack(_ title: String, _ model: LibraryModel) {
        guard let window = model.live.window, let frame = card(title, in: window), let film = model.films.first(where: { $0.title == title }) else { return }
        LivePosters.pointer = { NSPoint(x: -500, y: -500) }
        model.flights.picked(film, CGRect(x: frame.minX, y: frame.minY, width: frame.width, height: frame.width * 1.5))
        model.open(.film(film.id))
        Task {
            try? await Task.sleep(for: .seconds(2.5))
            model.back()
        }
    }

    /// From the opened poster to its page, for pictures.
    static func goOn(_ model: LibraryModel) {
        guard let window = model.live.window, let button = MouseTest.things(in: window).last(where: { $0.label == "More Info" }) else { return }
        Task { await MouseTest.click(NSPoint(x: button.frame.midX, y: button.frame.midY), in: window) }
    }

    static func run(_ controller: LibraryWindowController) async {
        let model = controller.model, live = model.live, check = SelfTest.check
        guard let window = controller.window else { return SelfTest.finish() }
        func pause(_ seconds: Double) async { try? await Task.sleep(for: .seconds(seconds)) }
        func wait(_ seconds: Double, for done: () -> Bool) async -> Bool {
            let until = Date().addingTimeInterval(seconds)
            while !done(), Date() < until { await pause(0.02) }
            return done()
        }
        func things() -> [MouseTest.Thing] { MouseTest.things(in: window) }
        var played: [(URL, PlayStart)] = []
        let real = model.onPlay
        model.onPlay = { url, start in played.append((url, start)) }
        defer { model.onPlay = real }
        speak()

        // Resting: long enough, and only where the pointer has moved to by itself.
        var place = NSPoint(x: 10, y: 10)
        LivePosters.pointer = { place }
        var began = Date()
        let first = await live.rested()
        check(first && (0.5...0.8).contains(Date().timeIntervalSince(began)), String(format: "a pointer that rests for %.2f s opens a poster", Date().timeIntervalSince(began)))
        live.hold() // the page scrolled under it
        began = Date()
        let waiting = Task { await live.rested() }
        await pause(1.4)
        place.x += 3
        let moved = await waiting.value
        check(moved && Date().timeIntervalSince(began) > 1.4, String(format: "after a scroll, only once it has moved (%.1f s)", Date().timeIntervalSince(began)))
        let leaving = Task { await live.rested() }
        await pause(0.2)
        leaving.cancel()
        let left = await leaving.value
        check(!left, "a pointer passing over opens nothing")
        let elsewhere = await live.rested(on: CGRect(x: 400, y: 200, width: 150, height: 225))
        check(!elsewhere, "nor does one that isn't really there")

        // Films: each opens around its own poster and inside the page.
        model.section = .films
        await pause(1.2)
        let films = model.films.prefix(8).filter { card($0.title, in: window) != nil }
        check(films.count >= 4, "\(films.count) posters on the page")
        for film in films {
            guard let poster = card(film.title, in: window), open(film.title, controller) else { continue }
            let came = await wait(2) { live.open?.entry.id == film.id && live.place != nil }
            await pause(0.5)
            guard came, let box = live.place, let layer = layer(in: window) else { check(false, "“\(film.title)” opens"); continue }
            let whole = box.offsetBy(dx: layer.minX, dy: layer.minY)
            let picture = CGRect(x: poster.minX, y: poster.minY, width: poster.width, height: min(poster.width * 1.5, layer.maxY - poster.minY))
            check(whole.minX <= picture.minX + 1 && whole.maxX >= picture.maxX - 1 && layer.insetBy(dx: 10, dy: 10).contains(whole),
                  "“\(film.title)” opens over its poster, inside the page (\(Int(whole.minX)),\(Int(whole.minY)) \(Int(whole.width))×\(Int(whole.height)))")
        }
        // It stays while the pointer is on it, and closes soon after it has left.
        if let film = films.first, let box = await opened(film.title, controller), let layer = layer(in: window) {
            LivePosters.pointer = { onScreen(CGPoint(x: layer.minX + box.maxX - 6, y: layer.minY + box.maxY - 6), window) }
            await pause(0.7)
            check(live.open != nil, "it stays while the pointer goes around on it")
            LivePosters.pointer = { onScreen(CGPoint(x: layer.minX + box.maxX + 30, y: layer.minY + box.maxY + 30), window) }
            let from = Date()
            let closed = await wait(1.5) { live.open == nil }
            let after = Date().timeIntervalSince(from)
            check(closed && after < 0.4, String(format: "and closes %.2f s after it has left", after))
            check(await wait(1) { live.cards.isEmpty }, "back into its poster")
        }

        // Its buttons, really clicked.
        func click(_ name: String) async -> Bool {
            guard let button = things().last(where: { $0.role == "AXButton" && $0.label.hasPrefix(name) && $0.frame.width < 420 && $0.frame.height < 60 && $0.frame.minX > 200 }) else { return false }
            await MouseTest.click(NSPoint(x: button.frame.midX, y: button.frame.midY), in: window)
            return true
        }
        if let film = films.dropFirst().first {
            ViewerMemory.remember((film.duration ?? 0) * 0.4, duration: film.duration ?? 0, for: film.url)
            await withCheckedContinuation { done in model.reload { done.resume() } }
            await pause(0.3)
            _ = await opened(film.title, controller)
            var there = await click("Resume")
            check(await wait(2) { played.last?.0 == film.url && played.last?.1 == .resume } && there, "Resume on it resumes")
            check(live.open == nil, "and closes it")
            _ = await opened(film.title, controller)
            there = await click("Start Over")
            check(await wait(2) { played.count == 2 && played.last?.1 == .beginning } && there, "Start Over starts over")
            _ = await opened(film.title, controller)
            let watched = model.isWatched(film)
            there = await click("Mark as Watched")
            check(await wait(2) { model.isWatched(film) != watched } && there && live.open != nil, "its tick marks it watched, and leaves it open")
            model.setWatched([film], false)

            // More Info: its wide picture spreads into the page's; back, and the poster flies home.
            _ = await opened(film.title, controller)
            there = await click("More Info")
            check(await wait(2) { model.pages == [.film(film.id)] } && there && live.cards.isEmpty, "More Info opens its page")
            check(await wait(0.6) { model.flights.current?.to != nil } && model.flights.current?.isWide == true && model.flights.current?.page == .film(film.id), "with its picture spreading over the page’s")
            check(await wait(2) { model.flights.current == nil }, "then only the page is there")
            model.pages = []
            await pause(1)
        }

        // A poster clicked flies to its page and back.
        if let film = films.last, let poster = card(film.title, in: window) {
            let picture = CGRect(x: poster.minX, y: poster.minY, width: poster.width, height: poster.width * 1.5)
            model.flights.picked(film, picture)
            model.pages = [.film(film.id)]
            var spots: [CGRect] = []
            let began = Date()
            let flew = await wait(1) { if let to = model.flights.current?.to { spots.append(to) }; return !spots.isEmpty && model.flights.current == nil }
            let took = Date().timeIntervalSince(began)
            check(flew && took < 0.9 && abs((spots.last?.width ?? 0) - 150) < 1, String(format: "“\(film.title)” flies to its place on the page (%.2f s, to %.0f,%.0f)", took, spots.last?.minX ?? 0, spots.last?.minY ?? 0))
            await pause(0.8)
            model.back()
            let back = model.flights.current
            check(back?.goesBack == true && back?.to == picture && model.flights.isLanding(film, on: nil), "and back to where it was")
            check(await wait(1.5) { model.flights.current == nil }, "and is gone")
            // Back again and again, quickly: nothing is left in the air.
            for _ in 0..<4 { model.pages = [.film(film.id)]; await pause(0.05); model.back(); await pause(0.05) }
            check(await wait(1.5) { model.flights.current == nil } && model.pages.isEmpty, "opened and closed quickly, nothing is left over the page")
        }

        // The page closes what's open.
        if let film = films.first {
            _ = await opened(film.title, controller)
            model.section = .home
            check(live.cards.isEmpty, "another section, and nothing of it is left")
            model.section = .films
            await pause(1)
            _ = await opened(film.title, controller)
            if let event = CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 1, wheel1: -40, wheel2: 0, wheel3: 0).flatMap(NSEvent.init(cgEvent:)) {
                _ = controller.scrolled(event)
                check(live.open == nil, "a scroll closes it")
            }
            await pause(0.4)
        }

        // A show: its next episode.
        if let show = model.shows.first {
            model.section = .shows
            await pause(1)
            _ = await opened(show.name, controller)
            let next = model.nextUp(in: show), before = played.count, there = await click(next.flatMap(model.progress) == nil ? "Play" : "Resume")
            check(await wait(2) { played.count == before + 1 && played.last?.0 == next?.url } && there, "a show’s Play plays its next episode (\(next?.episode?.code ?? "-"))")
        }

        // Home: the banner changes to the film whose small picture is clicked, and the light behind the page with it.
        model.section = .home
        await pause(1.2)
        let banner = model.bannerFilms
        if banner.count > 1 {
            func shows(_ film: LibraryEntry) -> Bool { things().contains { $0.label == film.title && $0.role != "AXButton" && $0.frame.minX > 200 && $0.frame.height > 24 && $0.frame.minY > window.frame.height * 0.3 } }
            check(shows(banner[0]), "Home’s banner has “\(banner[0].title)”")
            var clicked = await click("Show \(banner[1].title) here"), came = await wait(2) { shows(banner[1]) }
            check(clicked && came, "a click on a small picture in it brings “\(banner[1].title)”")
            check(await wait(2) { model.pictures.cachedGlow(of: banner[1]) != nil }, "whose colours light the page")
            clicked = await click("More Info")
            came = await wait(2) { model.pages == [model.page(of: banner[1])] }
            check(clicked && came, "and More Info opens that one’s page")
            check(await wait(0.6) { model.flights.current?.isWide == true && model.flights.current?.to != nil }, "with the banner’s picture spreading over it")
            _ = await wait(2) { model.flights.current == nil }
            model.back()
            check(model.flights.current == nil, "back, nothing flies: no poster was there")
            await pause(0.8)
        } else { check(false, "the banner has more than one film") }
        // A wide card further down: it opens over its picture, and a click goes to its page.
        func scrolls(_ view: NSView) -> [NSScrollView] { ((view as? NSScrollView).map { [$0] } ?? []) + view.subviews.flatMap(scrolls) }
        let page = window.contentView.map(scrolls)?.filter { $0.frame.width > 500 && !$0.isHiddenOrHasHiddenAncestor }.max { ($0.documentView?.frame.height ?? 0) < ($1.documentView?.frame.height ?? 0) }
        if let page, let document = page.documentView {
            page.contentView.scroll(to: NSPoint(x: 0, y: max(0, document.frame.height - page.contentView.bounds.height)))
            page.reflectScrolledClipView(page.contentView)
        }
        await pause(0.8)
        if let film = model.recentlyAdded.first(where: { film in film.episode == nil && !model.continueWatching.contains { $0.title == film.title } && card(film.title, in: window) != nil }),
           let place = card(film.title, in: window) {
            if let box = await opened(film.title, controller), let layer = layer(in: window) {
                let whole = box.offsetBy(dx: layer.minX, dy: layer.minY)
                check(live.open?.kind == .wide && whole.minX <= place.minX + 1 && whole.maxX >= place.maxX - 1 && layer.insetBy(dx: 10, dy: 10).contains(whole),
                      "a wide card on Home opens over its picture, inside the page (\(Int(whole.width))×\(Int(whole.height)))")
            } else { check(false, "a wide card on Home opens") }
            let clicked = await click("More Info"), came = await wait(2) { model.pages == [.film(film.id)] }
            check(clicked && came, "and its More Info opens the page")
            model.pages = []
            await pause(0.8)
        } else {
            let seen = things().filter { $0.frame.height > 60 && $0.frame.minX > 200 }.map { "\($0.label.prefix(24)) \(Int($0.frame.width))×\(Int($0.frame.height))" }
            check(false, "a wide card in Recently Added (there: \(seen.joined(separator: "; ")); watching \(model.continueWatching.map(\.title)))")
        }
        for width in [640, 940, 1220, 1460, 2300] as [CGFloat] {
            let size = RowSize(width: width).card, looksIn = (width - RowSize.margin + RowSize.spacing).truncatingRemainder(dividingBy: size + RowSize.spacing)
            check((230...400).contains(size) && looksIn > 30, "in \(Int(width)) points Home’s cards are \(Int(size)) wide, and \(Int(looksIn)) of the next one shows")
        }

        // Colour.
        func picture(_ colours: [(CGFloat, CGFloat, CGFloat)]) -> CGImage {
            let context = CGContext(data: nil, width: 90, height: 60, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            for (at, c) in colours.enumerated() {
                context.setFillColor(CGColor(srgbRed: c.0, green: c.1, blue: c.2, alpha: 1))
                context.fill(CGRect(x: 90 * at / colours.count, y: 0, width: 90 / colours.count + 1, height: 60))
            }
            return context.makeImage()!
        }
        func parts(_ colour: Color) -> (Double, Double, Double) {
            let c = NSColor(colour).usingColorSpace(.sRGB) ?? .black
            return (c.redComponent, c.greenComponent, c.blueComponent)
        }
        let grey = parts(ArtTone(picture([(0.5, 0.5, 0.5), (0.1, 0.1, 0.1)])).page), blue = parts(ArtTone(picture([(0.1, 0.25, 0.7), (0.05, 0.1, 0.3), (0.6, 0.3, 0.2)])).page)
        let red = parts(ArtTone(picture([(0.6, 0.08, 0.05), (0.2, 0.2, 0.2)])).page)
        check(max(grey.0, grey.1, grey.2) - min(grey.0, grey.1, grey.2) < 0.012, "a grey picture leaves the page grey")
        check(blue.2 > blue.0 * 1.5 && red.0 > red.2 * 1.5, String(format: "a blue one makes it blue (%.2f %.2f %.2f), a red one red (%.2f %.2f %.2f)", blue.0, blue.1, blue.2, red.0, red.1, red.2))
        func light(_ image: CGImage?) -> Double {
            guard let image, let data = image.dataProvider?.data as Data? else { return 1 }
            var most = 0.0
            for at in stride(from: 0, to: data.count - 4, by: 4) {
                let red = Double(data[at]), green = Double(data[at + 1]), blue = Double(data[at + 2])
                most = max(most, 0.2126 * red + 0.7152 * green + 0.0722 * blue)
            }
            return most / 255
        }
        let snow = light(Glow.make(picture([(0.95, 0.97, 1), (0.9, 0.95, 1)])))
        check(snow > 0.3 && snow <= Glow.brightest + 0.02, String(format: "a snow-white picture’s light stays dark enough for white words over it (%.2f of 1)", snow))
        let tones = model.films.compactMap { model.pictures.cachedTone(of: $0)?.page }
        let brightest = tones.map { let p = parts($0); return 0.2126 * pow(p.0, 2.2) + 0.7152 * pow(p.1, 2.2) + 0.0722 * pow(p.2, 2.2) }.max() ?? 1
        let contrast = 1.05 / (brightest + 0.05)
        check(!tones.isEmpty && contrast > 14, String(format: "white words stay easy to read on every page (%.1f to 1 at least, %d pages)", contrast, tones.count))

        // By the pointer's own events, as far as macOS lets a window in a corner have them; and off in Settings.
        model.section = .films
        await pause(1)
        func hover(_ film: LibraryEntry) async -> Bool {
            guard let poster = card(film.title, in: window) else { return false }
            let middle = CGPoint(x: poster.midX, y: poster.minY + poster.width * 0.7)
            LivePosters.pointer = { onScreen(middle, window) }
            for step in 0..<4 { MouseTest.move(NSPoint(x: middle.x + CGFloat(step), y: window.frame.height - middle.y), in: window); await pause(0.05) }
            let came = await wait(1.6) { live.open?.entry.id == film.id }
            live.hold()
            MouseTest.move(NSPoint(x: 215, y: 5), in: window)
            await pause(0.4)
            return came
        }
        if let film = films.first {
            if await hover(film) {
                check(true, "a pointer resting on a poster opens it")
                Preferences.shared.livePosters = false
                check(await !hover(film), "switched off in Settings, it doesn't")
                Preferences.shared.livePosters = true
            } else { print("qa: skip the pointer's own events: they didn't reach this window") }
        }
        SelfTest.finish()
    }

    /// Opens it and waits until it's whole: where it is on its page.
    private static func opened(_ title: String, _ controller: LibraryWindowController) async -> CGRect? {
        let live = controller.model.live
        live.close()
        try? await Task.sleep(for: .seconds(0.3))
        guard open(title, controller) else { return nil }
        for _ in 0..<60 where live.place == nil { try? await Task.sleep(for: .seconds(0.03)) }
        try? await Task.sleep(for: .seconds(0.5))
        return live.place
    }

    /// Where a page's layer for opened posters is in the window, from the top left.
    private static func layer(in window: NSWindow) -> CGRect? {
        func find(_ view: NSView) -> NSView? { String(describing: type(of: view)) == "Watch" ? view : view.subviews.lazy.compactMap(find).first }
        return window.contentView.flatMap(find).map { view in
            let frame = view.convert(view.bounds, to: nil)
            return CGRect(x: frame.minX, y: window.frame.height - frame.maxY, width: frame.width, height: frame.height)
        }
    }
}
