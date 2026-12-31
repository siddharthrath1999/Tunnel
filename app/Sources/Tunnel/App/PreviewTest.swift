// Checks of the silent previews (D85). `TUNNEL_SELFTEST=previews TUNNEL_PREVIEW_DIR=<folder> Tunnel <films…>` makes
// one for each film named, without any window, and says what it chose and how long it took. TUNNEL_PROBE=previews with
// TUNNEL_SELFTEST=library-demo TUNNEL_DEMO=testdata/previews (scripts/make-preview-clips.sh) checks them in the library.
// TUNNEL_PREVIEW_READ=sparingly makes them as for a film in the cloud (D113), "here" only from what's on this Mac.
import AVFoundation
import CTunnel

@MainActor
enum PreviewTest {
    static func make(_ films: [String]) {
        let folder = URL(fileURLWithPath: ProcessInfo.processInfo.environment["TUNNEL_PREVIEW_DIR"] ?? NSTemporaryDirectory())
        DispatchQueue.global(qos: .utility).async {
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            for path in films {
                let name = URL(fileURLWithPath: path).deletingPathExtension().lastPathComponent
                let output = folder.appendingPathComponent(name + ".mp4")
                // (As it would be made from the cloud: with a yes, or only of what's on this Mac.)
                let how = ProcessInfo.processInfo.environment["TUNNEL_PREVIEW_READ"]
                let reading: PreviewMaker.Reading = how == "sparingly" ? .sparingly(most: Previews.mostFetched) : how == "here" ? .whatIsHere : .freely
                let maker = PreviewMaker(path: path, duration: reading == .freely ? length(of: path) : 0, reading: reading), began = Date()
                let preview = maker.make(at: output)
                let size = (try? FileManager.default.attributesOfItem(atPath: output.path)[.size] as? Int) ?? nil
                print(String(format: "qa: %@: %@ in %.1f s, %d scenes, %.1f s long, %.1f MB\nqa:   %@", name, preview == nil ? "nothing" : "made", Date().timeIntervalSince(began),
                             preview?.scenes.count ?? 0, preview?.scenes.last?.to ?? 0, Double(size ?? 0) / 1e6, maker.report))
            }
            print("self-test: done")
            fflush(stdout)
            exit(0)
        }
    }

    nonisolated private static func length(of path: String) -> Double {
        var handle: OpaquePointer?
        guard tn_demuxer_open(path, &handle) == 0, let handle else { return 0 }
        defer { tn_demuxer_close(handle) }
        return tn_demuxer_duration(handle)
    }

    // MARK: In the library

    static func run(_ controller: LibraryWindowController) async {
        let model = controller.model, previews = model.previews, prefs = Preferences.shared
        func wait(_ seconds: Double, for done: () -> Bool) async -> Bool {
            let until = Date().addingTimeInterval(seconds)
            while !done(), Date() < until { try? await Task.sleep(for: .milliseconds(50)) }
            return done()
        }
        func pause(_ seconds: Double) async { try? await Task.sleep(for: .seconds(seconds)) }
        func film(_ title: String) -> LibraryEntry? { model.films.first { $0.title == title } }
        func exists(_ entry: LibraryEntry) -> Bool { FileManager.default.fileExists(atPath: Previews.file(entry.id).path) }
        func seen(_ entry: LibraryEntry, _ share: Double?) async {
            if let share { ViewerMemory.remember((entry.duration ?? 0) * share, duration: entry.duration ?? 0, for: entry.url) } else { model.setWatched([entry], false) }
            await withCheckedContinuation { done in model.reload { done.resume() } }
        }
        func playing() -> PreviewPlayer? { PreviewPlayer.current.flatMap { $0.stopped ? nil : $0 } }
        let check = SelfTest.check

        previews.forget(Array(previews.kept.keys))
        guard let hero = model.recentlyAdded.first.map(model.previewed), let adult = film("Tears of Steel"), let plain = film("Spring"), let show = model.shows.first else {
            check(false, "the test library holds its films and show")
            return SelfTest.finish()
        }
        // Home, where nobody asks for anything.
        let began = Date()
        previews.want(hero)
        check(await wait(40) { previews.kept[hero.id] != nil }, "Home’s banner gets a preview by itself (\(String(format: "%.0f", Date().timeIntervalSince(began))) s)")
        check(await wait(6) { (playing()?.player.currentTime().seconds ?? 0) > 1 }, "it plays, once the page has rested")
        check(playing()?.player.isMuted == true && playing()?.player.preventsDisplaySleepDuringVideoPlayback == false, "without sound, and without keeping the screen awake")
        check(await wait(2) { playing()?.isShaded == true }, "under the shades the words lie on (\(playing()?.around ?? "no preview"))")
        if let folder = ProcessInfo.processInfo.environment["TUNNEL_SHOTS"] { print("qa: picture now (\(folder))"); fflush(stdout); await pause(4) }

        // A film opens: it has the Mac to itself.
        previews.filmOpen = true
        check(await wait(2) { playing() == nil }, "a film that opens stops it")
        previews.filmOpen = false

        // Only what the viewer has seen.
        model.section = .films
        model.pages = [.film(plain.id)]
        check(await wait(40) { previews.kept[plain.id] != nil }, "a film’s page gets one when it’s opened")
        // A page that opened over it and closed again: AppKit sorts the window's views anew.
        model.artwork = ArtworkPage(model: model, entry: plain)
        await pause(1.2)
        model.artwork = nil
        // (It exists a moment before it's on the page, unseen: the looks start after that.)
        var bare = 0, looked = 0, story = ""
        _ = await wait(8) { playing() != nil }
        if playing()?.isOnPage == false { story = ", met before it was on the page" }
        if await wait(2, for: { playing()?.isOnPage == true }) {
            for _ in 0..<60 where playing()?.isOnPage == true {
                looked += 1
                if playing()?.isShaded != true { bare += 1; story += " · look \(looked): \(playing()?.around ?? "gone")" }
                try? await Task.sleep(for: .milliseconds(30))
            }
        }
        check(looked > 20 && bare == 0, "and plays under the page's shades, also after another page lay over it (\(looked) looks, \(bare) bare\(story))")
        let whole = model.previewClip(plain)?.length ?? 0, scenes = previews.kept[plain.id]?.preview.scenes ?? []
        check(scenes.count >= 2 && whole > 6 && scenes.allSatisfy { $0.until < (plain.duration ?? 0) * 0.45 }, "not started: every scene, all from the film’s early part (\(scenes.count) scenes, \(String(format: "%.1f", whole)) s)")
        if scenes.count >= 3, let length = plain.duration {
            await seen(plain, (scenes[1].until + 1) / length)
            let part = model.previewClip(plain)?.length ?? 0
            check(part > 0 && part < whole && part <= scenes[1].to + 0.01, "part-way: only the scenes already watched (\(String(format: "%.1f of %.1f", part, whole)) s)")
            await seen(plain, (scenes[0].until + 1) / length)
            check(model.previewClip(plain) == nil, "barely started: the picture stays still")
            await seen(plain, 1)
            check(model.isWatched(plain) && model.previewClip(plain)?.length == whole, "watched: every scene again")
        }

        // Films for adults stay still.
        check(adult.forAdults == true && plain.forAdults != true, "the film rated R is known to be for adults")
        model.pages = [.film(adult.id)]
        await pause(3)
        check(previews.kept[adult.id] == nil && !exists(adult) && playing() == nil, "its page keeps a still picture, and none is made")
        prefs.adultPreviews = true
        previews.want(adult)
        check(await wait(40) { previews.kept[adult.id] != nil }, "unless the viewer asks for those too")
        check(await wait(6) { (playing()?.player.currentTime().seconds ?? 0) > 0.5 }, "then it plays")
        prefs.adultPreviews = false
        check(await wait(3) { previews.kept[adult.id] == nil && !exists(adult) && playing() == nil }, "switched off again, it stops and is thrown away")

        // A show: the first episode, then the last one watched, never the next.
        check(model.previewed(show.episodes[0]).id == show.episodes[0].id, "a show not started is shown by its first episode")
        await seen(show.episodes[0], 1)
        check(model.nextUp(in: show)?.id == show.episodes[1].id && model.previewed(show.episodes[1]).id == show.episodes[0].id,
              "with the next episode waiting, by the last one watched")

        // To its end, then away.
        model.pages = []
        model.section = .home
        if await wait(25, for: { (playing()?.player.currentTime().seconds ?? 0) > 1 }), let player = playing() {
            check(await wait(player.length + 4) { playing() == nil }, "it plays to its end once and makes way for the picture (\(String(format: "%.1f", player.length)) s)")
            await pause(3)
            check(playing() == nil, "and stays away")
        } else {
            check(false, "Home’s plays again on coming back")
        }

        // The film's file is let go of at once when its drive is ejected.
        previews.forget([plain.id])
        previews.want(plain)
        let opened = await wait(5) { isOpen(plain.url) }
        if let other = model.films.first(where: { $0.id != plain.id && $0.forAdults != true }) {
            previews.forget([other.id])
            previews.want(other, byPointer: true)
            try? await Task.sleep(for: .seconds(0.2))
            check(previews.making == plain.id, "a poster that opens under the pointer doesn't stop the page's own being made")
        }
        let asked = Date()
        previews.work.letGo(of: URL(fileURLWithPath: "/" + plain.url.pathComponents.dropFirst().prefix(2).joined(separator: "/")))
        let took = Date().timeIntervalSince(asked)
        check(opened && !isOpen(plain.url), String(format: "its drive ejected while it’s being made: the file is closed (after %.2f s)", took))

        // Off means off.
        prefs.previews = false
        check(await wait(3) { previews.kept.isEmpty && playing() == nil }, "switched off in Settings: nothing plays")
        await pause(0.5)
        let left = ((try? FileManager.default.contentsOfDirectory(atPath: Previews.folder.path)) ?? []).filter { $0.hasSuffix(".mp4") }
        check(left.isEmpty, "and every one of them is deleted (\(left.count) left)")
        prefs.previews = true
        SelfTest.finish()
    }

    /// Whether this app has a file open.
    private static func isOpen(_ url: URL) -> Bool {
        (0..<256).contains { number in
            var name = [CChar](repeating: 0, count: Int(MAXPATHLEN))
            return fcntl(Int32(number), F_GETPATH, &name) == 0 && String(cString: name).hasSuffix("/" + url.lastPathComponent)
        }
    }
}
