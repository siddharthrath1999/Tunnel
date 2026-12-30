// TUNNEL_SELFTEST=library TUNNEL_PROBE=cloud: films in a cloud service's folder (D88), a pretend one that
// scripts/check-cloud.sh makes: "GoogleDrive-anna@example.com/My Drive/Films", whose files say they aren't on
// this Mac. TUNNEL_CLOUD is where it is; TUNNEL_CLOUD_SERVICE a script that closes the service ("close": its
// files go away, and reading an open one fails) and opens it again ("open"). macOS notes when a file was last
// read: that shows that Tunnel reads no film by itself. With TUNNEL_CLOUD_REAL, a real service's folder (see `real`).
import AppKit

@MainActor
enum CloudTest {
    private static let drive = URL(filePath: CloudDrive.storage, directoryHint: .isDirectory).appending(path: "GoogleDrive-anna@example.com", directoryHint: .isDirectory)
    private static let folder = drive.appending(path: "My Drive/Films", directoryHint: .isDirectory)

    @discardableResult private static func shell(_ command: String, _ arguments: String...) async -> Int32 {
        await Task.detached {
            let process = Process()
            process.executableURL = URL(filePath: command)
            process.arguments = arguments
            (process.standardOutput, process.standardError) = (FileHandle.nullDevice, FileHandle.nullDevice)
            guard (try? process.run()) != nil else { return -1 }
            process.waitUntilExit()
            return process.terminationStatus
        }.value
    }
    private nonisolated static func service(_ word: String) async { await shell(ProcessInfo.processInfo.environment["TUNNEL_CLOUD_SERVICE"] ?? "/usr/bin/false", word) }

    /// Whether anything has read a file since it was last forgotten.
    private static func wasRead(_ file: URL) -> Bool {
        var info = stat()
        return stat(file.path, &info) == 0 && info.st_atimespec.tv_sec > 1_600_000_000
    }
    private static func forgetReading(_ file: URL) { _ = utimes(file.path, [timeval(tv_sec: 1_500_000_000, tv_usec: 0), timeval(tv_sec: 1_550_000_000, tv_usec: 0)]) }
    private static func setAway(_ file: URL, _ away: Bool) {
        if away { setxattr(file.path, "app.tunnel.pretend-away", "1", 1, 0, 0) } else { removexattr(file.path, "app.tunnel.pretend-away", 0) }
    }
    private static func filmsRead() -> [String] {
        ((FileManager.default.enumerator(at: folder, includingPropertiesForKeys: nil)?.allObjects as? [URL]) ?? [])
            .filter { ["mkv", "mp4"].contains($0.pathExtension) && CloudFile.isAway($0.path) && wasRead($0) }.map(\.lastPathComponent)
    }

    /// TUNNEL_CLOUD_REAL=<a folder in a real cloud folder, with a film that isn't on this Mac>: adds it, sees that
    /// nothing comes down by itself, plays and jumps, and says how much of the film each step brought to this Mac.
    /// The service's app is only used as it is: never closed or opened.
    private static func real(_ folder: URL, _ controller: LibraryWindowController) {
        let model = controller.model
        func check(_ passed: Bool, _ message: String) { SelfTest.check(passed, message) }
        func here(_ file: URL) -> (bytes: Int64, size: Int64) {
            var info = stat()
            return stat(file.path, &info) == 0 ? (Int64(info.st_blocks) * 512, info.st_size) : (-1, 0)
        }
        func amount(_ file: URL) -> String { let (bytes, size) = here(file); return String(format: "%.1f of %.1f MB on this Mac", Double(bytes) / 1e6, Double(size) / 1e6) }
        Task { @MainActor in
            await withCheckedContinuation { done in model.addFolders([folder]) { done.resume() } }
            let service = model.drives.first(where: \.isCloud)?.name ?? "none"
            check(!model.films.isEmpty && model.films.allSatisfy { $0.kind == .cloud && $0.source?.words == "In \(service)" }, "added: “\(service)”, \(model.films.count) films, “\(model.films.first?.source?.words ?? "")”")
            for film in model.films { print("self-test: \(film.title): \(film.isAway ? "not here" : "here"), \(amount(film.url))") }
            guard let film = model.films.filter(\.isAway).max(by: { here($0.url).size < here($1.url).size }) else { check(false, "one of its films isn't on this Mac"); return SelfTest.finish() }
            let before = here(film.url).bytes, brings = CloudService.named(service)?.brings
            model.choose(.films)
            model.lookAtFacts(film)
            model.refresh()
            await NetworkTest.pause(6)
            if let look = ProcessInfo.processInfo.environment["TUNNEL_LOOK"], let window = controller.window {
                for (section, name) in [(LibraryModel.Section.films, "films"), (.addFilms, "add")] {
                    model.choose(section)
                    await NetworkTest.pause(1.5)
                    await shell("/usr/sbin/screencapture", "-x", "-o", "-l", "\(window.windowNumber)", "\(look)/\(name).png")
                }
            }
            check(CloudFile.isAway(film.url.path) && here(film.url).bytes == before, "looked at for a while, nothing of it came down: \(amount(film.url))")
            // With a yes, a page that's opened gets its preview from small pieces (D113), over the real network.
            // (TUNNEL_PREVIEW_SHORTEST=60 for the short films a test folder may hold.)
            if brings == .pieces, let looked = model.films.filter(\.isAway).min(by: { here($0.url).bytes < here($1.url).bytes }) {
                Preferences.shared.cloudPreviews = nil
                model.open(.film(looked.id))
                await NetworkTest.pause(3)
                let untouched = here(looked.url).bytes
                check(model.previews.asksAboutCloud(looked) && model.previews.making == nil, "\(looked.title)'s page asks about previews, and waits: \(amount(looked.url))")
                let opened = Date()
                model.previews.answerAboutCloud(true, for: looked)
                await NetworkTest.expect("after a yes, the page has its preview", within: 90) { model.previewClip(looked) != nil }
                print(String(format: "self-test: in %.1f s, %.1f MB fetched: ", Date().timeIntervalSince(opened), Double(here(looked.url).bytes - untouched) / 1e6) + model.previews.work.lastReport)
                Preferences.shared.cloudPreviews = false
                model.choose(.films)
            }
            model.play(film)
            if brings == .wholeFilms { // the small window says how far the film is
                var said: [Double] = [], opening = Date()
                await NetworkTest.expect("while it comes in, the small window says how far it is", within: 60) { (NetworkOpening.saying(film.url)?.part ?? 0) > 0.2 }
                if let window = NetworkOpening.saying(film.url)?.window, let look = ProcessInfo.processInfo.environment["TUNNEL_LOOK"] {
                    await shell("/usr/sbin/screencapture", "-x", "-o", "-l", "\(window.windowNumber)", "\(look)/coming-in.png")
                }
                while let part = NetworkOpening.saying(film.url)?.part, opening.timeIntervalSinceNow > -600 {
                    if said.last != part { said.append(part) }
                    await NetworkTest.pause(0.5)
                }
                opening = Date()
                check(said.count > 3 && said == said.sorted(), "and it only goes up (\(said.map { "\(Int($0 * 100))" }.joined(separator: ", ")) %)")
            }
            @MainActor func player() -> PlayerModel? { NSApp.windows.filter(\.isVisible).compactMap { $0.windowController as? PlayerWindowController }.first?.model }
            await NetworkTest.expect("it plays", within: 120) { (player()?.time ?? 0) > 0.5 }
            print("self-test: as it starts: \(amount(film.url))")
            guard let playing = player() else { return SelfTest.finish() }
            for part in [0.8, 0.3] {
                let place = playing.duration * part
                playing.seek(to: place)
                await NetworkTest.expect("a jump to \(Int(place)) s lands", within: 60) { playing.time > place + 0.5 && !playing.loading && playing.notice == nil }
                print("self-test: then: \(amount(film.url))")
            }
            let from = playing.time, looks = NewFiles.cloudLooks
            await NetworkTest.pause(10)
            check(NewFiles.cloudLooks == looks, "meanwhile its folder isn't read again (\(NewFiles.cloudLooks - looks) times)")
            check(playing.time - from > 9 && playing.notice == nil, String(format: "ten seconds of it play in ten seconds (%.1f)", playing.time - from))
            print("self-test: at the end: \(amount(film.url)), \(CloudFile.isAway(film.url.path) ? "macOS still counts it as not here" : "macOS counts it as here")")
            NSApp.windows.compactMap { $0.windowController as? PlayerWindowController }.forEach { $0.close() }
            SelfTest.finish()
        }
    }

    /// Films begun on another Mac, say: their cards have a picture though the films aren't here (D109). A backdrop, a
    /// poster alone, a show's for its episodes; one that has nothing keeps its quiet symbol, which shows the measure works.
    private static func cards(_ controller: LibraryWindowController, _ picture: (NSWindow?, String) async -> Void) async {
        let model = controller.model
        guard let window = controller.window, let view = window.contentView else { return }
        PosterTest.speak()
        /// How much colour the picture on something has, 0 to 1: the plain stand-in is grey.
        func colour(_ label: String) -> Double? {
            guard let thing = MouseTest.things(in: window).first(where: { $0.label.hasPrefix(label) && $0.frame.height > 90 }) else { return nil }
            let frame = view.convert(thing.frame, from: nil), size = CGSize(width: min(frame.width, 180), height: 90)
            let spot = CGRect(x: frame.minX + 4, y: view.isFlipped ? frame.minY + 10 : frame.maxY - 10 - size.height, width: size.width, height: size.height)
            guard let bitmap = view.bitmapImageRepForCachingDisplay(in: spot) else { return nil }
            view.cacheDisplay(in: spot, to: bitmap)
            var sum = 0.0, count = 0.0
            for x in stride(from: 2, to: bitmap.pixelsWide, by: 6) {
                for y in stride(from: 2, to: bitmap.pixelsHigh, by: 6) {
                    guard let dot = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) else { continue }
                    let parts = [dot.redComponent, dot.greenComponent, dot.blueComponent]
                    sum += parts.max()! - parts.min()!
                    count += 1
                }
            }
            return count > 0 ? sum / count : nil
        }
        // (The last one begun is Home's banner.)
        for title in ["Saltwater", "Harbour Lights", "The Quiet Orchard", "Paper Boats"] {
            guard let one = model.entries.first(where: { $0.title == title }) else { SelfTest.check(false, "“\(title)” is there"); continue }
            ViewerMemory.remember(300, duration: 1200, for: one.url)
            await NetworkTest.pause(0.05)
        }
        await withCheckedContinuation { done in model.reload { done.resume() } }
        model.choose(.home)
        await NetworkTest.pause(2.5)
        await picture(window, "home")
        SelfTest.check(model.continueWatching.map(\.title) == ["Paper Boats", "The Quiet Orchard", "Harbour Lights", "Saltwater"], "Continue Watching has them: \(model.continueWatching.map(\.title))")
        let orchard = colour("The Quiet Orchard"), show = colour("Harbour Lights"), plain = colour("Saltwater")
        print("self-test: colour on the cards: \([orchard, show, plain].map { $0.map { String(format: "%.3f", $0) } ?? "no card" })")
        SelfTest.check((orchard ?? 0) > 0.08 && (show ?? 0) > 0.08, "a film in the cloud, and an episode, show their artwork on Continue Watching")
        SelfTest.check((plain ?? 1) < 0.03, "one without any artwork has the quiet symbol")
        model.open(.show("Harbour Lights"))
        await NetworkTest.pause(2)
        await picture(window, "show")
        SelfTest.check((colour("Harbour Lights, season 1, episode 1") ?? 0) > 0.08, "and so does its row on the show's page")
        SelfTest.check(filmsRead().isEmpty, "without reading any of the films: \(filmsRead())")
        ViewerMemory.forgetAllPlaces()
        await withCheckedContinuation { done in model.reload { done.resume() } }
        model.choose(.films)
    }

    // MARK: Previews (D113)

    private static let long = "Tears of Steel (2012).mp4"

    /// Nothing is fetched for a preview before the viewer says yes, and "No Thanks" is taken for an answer.
    private static func question(_ controller: LibraryWindowController, _ picture: (NSWindow?, String) async -> Void) async {
        let model = controller.model, prefs = Preferences.shared
        guard let window = controller.window, let film = model.entries.first(where: { $0.url.lastPathComponent == long }) else { return SelfTest.check(false, "the long film is there") }
        PosterTest.speak()
        prefs.cloudPreviews = nil
        func button(_ label: String) -> MouseTest.Thing? { MouseTest.things(in: window).first { $0.label == label } }
        model.open(.film(film.id))
        await NetworkTest.pause(3)
        await picture(window, "question")
        SelfTest.check(button("Show Previews") != nil && button("No Thanks") != nil, "its page asks about previews of films in the cloud, once")
        SelfTest.check(filmsRead().isEmpty && model.previews.making == nil, "and reads nothing until there's an answer: \(filmsRead())")
        if let no = button("No Thanks") { await MouseTest.click(NSPoint(x: no.frame.midX, y: no.frame.midY), in: window) }
        await NetworkTest.pause(2)
        SelfTest.check(prefs.cloudPreviews == false && button("Show Previews") == nil && !model.previews.asksAboutCloud(film), "“No Thanks” is kept, and the question is gone")
        SelfTest.check(filmsRead().isEmpty && model.previews.kept[film.id] == nil, "nothing was read: \(filmsRead())")
        model.back()
    }

    /// After a yes, only the film being looked at is read, and only pieces of it.
    private static func afterYes(_ controller: LibraryWindowController) async {
        let model = controller.model, previews = model.previews, prefs = Preferences.shared
        func film() -> LibraryEntry? { model.entries.first { $0.url.lastPathComponent == long } }
        guard let first = film() else { return }
        prefs.cloudPreviews = true
        model.choose(.films)
        await NetworkTest.pause(3)
        SelfTest.check(filmsRead().isEmpty, "a yes alone fetches nothing: \(filmsRead())")
        model.open(.film(first.id))
        await NetworkTest.expect("a film whose page is open gets its preview", within: 45) { film().map { model.previewClip($0) != nil } == true }
        SelfTest.check(filmsRead() == [long], "no other film was read: \(filmsRead())")
        print("self-test: \(previews.work.lastReport)")
        await NetworkTest.expect("and what was read says how good the film is", within: 5) { film()?.facts != nil && film()?.duration ?? 0 > 700 }
        previews.forget([first.id])
        prefs.cloudPreviews = false
        model.choose(.films)
    }

    /// With a no, one that was played gets a preview from what that left on this Mac: of what the viewer has seen.
    private static func afterPlaying(_ controller: LibraryWindowController) async {
        let model = controller.model
        guard let film = model.entries.first(where: { $0.url.lastPathComponent == long }), let place = model.progress(film).map({ $0 * (film.duration ?? 0) }) else { return SelfTest.check(false, "the long film was begun") }
        model.open(.film(film.id))
        await NetworkTest.expect("one that was played gets its preview from what's here already, with nothing fetched", within: 45) { model.previewClip(film) != nil }
        let scenes = model.previews.kept[film.id]?.preview.scenes ?? []
        SelfTest.check(scenes.count >= 2 && scenes.filter { $0.until > place }.isEmpty && !model.previews.asksAboutCloud(film), "of what the viewer has seen (\(scenes.count) scenes before \(Int(place)) s)")
        model.choose(.films)
    }

    static func library(_ controller: LibraryWindowController) {
        if let folder = ProcessInfo.processInfo.environment["TUNNEL_CLOUD_REAL"] { return real(URL(filePath: folder, directoryHint: .isDirectory), controller) }
        let model = controller.model
        func entry(_ name: String) -> LibraryEntry? { model.entries.first { $0.url.lastPathComponent == name } }
        func players() -> [PlayerWindowController] { NSApp.windows.filter(\.isVisible).compactMap { $0.windowController as? PlayerWindowController } }
        func check(_ passed: Bool, _ message: String) { SelfTest.check(passed, message) }
        let pause = NetworkTest.pause
        /// A picture of a window as it is on screen, for whoever wants to look at it: TUNNEL_LOOK is a folder.
        func picture(_ window: NSWindow?, _ name: String) async {
            guard let look = ProcessInfo.processInfo.environment["TUNNEL_LOOK"], let window else { return }
            await shell("/usr/sbin/screencapture", "-x", "-o", "-l", "\(window.windowNumber)", "\(look)/\(name).png")
        }
        Task { @MainActor in
            for (path, name, account) in [("OneDrive-Personal", "OneDrive", nil), ("OneDrive-Contoso", "OneDrive", "Contoso"), ("Dropbox", "Dropbox", nil), ("Box-Box", "Box", nil),
                                          ("GoogleDrive-anna@example.com", "Google Drive", "anna"), ("pCloud-Anna", "pCloud", "Anna")] as [(String, String, String?)] {
                let read = CloudDrive.holding(CloudDrive.storage + "/" + path + "/Films/x.mkv")
                check(read?.service == name && read?.account == account, "“\(path)” is \(read?.service ?? "nothing")\(read?.account.map { ", " + $0 + "'s" } ?? "")")
            }
            check(CloudDrive.holding(CloudDrive.iCloud + "/Films")?.name == "iCloud Drive" && CloudDrive.holding(NSHomeDirectory() + "/Movies") == nil, "iCloud Drive is known, and Movies isn't in the cloud")
            check(CloudDrive.onThisMac().map(\.service) == ["Google Drive"], "the cloud folders on this Mac: \(CloudDrive.onThisMac().map(\.service))")

            // "Add Films and Shows" (D103): every service is there, whether this Mac has it or not.
            @MainActor func source(_ name: String) -> Source? { model.sourceGroups.flatMap(\.sources).first { $0.name == name } }
            await model.lookForSources()
            check(model.sourceGroups.map(\.sources.count).min() ?? 0 >= 2 && model.sourceGroups[1].sources.map(\.name) == ["Google Drive", "OneDrive", "Dropbox", "iCloud Drive", "Box", "Proton Drive"],
                  "the page for adding films lists every service (\(model.sourceGroups[1].sources.map(\.name).joined(separator: ", ")))")
            check(source("Google Drive")?.state == .ready && source("Google Drive")?.line == "Choose a folder", "the one on this Mac is ready")
            check(source("Dropbox")?.state == .missing && source("Dropbox")?.line == "How to add it" && source("Dropbox")?.picture == nil, "one that isn't here is grey, and says how to add it")
            source("Dropbox")?.act()
            check(model.addingService?.name == "Dropbox", "which opens its steps")
            model.addingService = nil
            CloudService.standIns = ["Dropbox": URL(filePath: "/System/Applications/TextEdit.app")]
            await model.lookForSources()
            check(source("Dropbox")?.state == .closed && source("Dropbox")?.line == "Open it and sign in" && source("Dropbox")?.picture != nil, "with its app here it has its picture, and wants signing in")
            let signedIn = URL(filePath: CloudDrive.storage).appending(path: "Dropbox")
            try? FileManager.default.createDirectory(at: signedIn, withIntermediateDirectories: true)
            for name in ["pCloud-Anna", "GoogleDrive-ben@example.com"] { try? FileManager.default.createDirectory(at: URL(filePath: CloudDrive.storage).appending(path: name), withIntermediateDirectories: true) }
            await model.lookForSources()
            check(source("Dropbox")?.state == .ready, "and once its folder is there, it's ready")
            check(source("pCloud")?.state == .ready && source("Google Drive (anna)") != nil && source("Google Drive (ben)") != nil, "a service Tunnel doesn't know shows too, and two accounts are told apart")
            for name in ["Dropbox", "pCloud-Anna", "GoogleDrive-ben@example.com"] { rmdir(CloudDrive.storage + "/" + name) }
            CloudService.standIns = [:]
            await model.lookForSources()
            check(source("Dropbox")?.state == .missing && source("Google Drive")?.state == .ready, "gone again, it's grey again")

            // A service that brings whole films (OneDrive): how far it is, and whether the film fits.
            let one = CloudService.named("OneDrive"), other = CloudService.named("Dropbox")
            let tooBig = CloudFile.trouble(bringing: 40 << 30, with: one, free: 12 << 30)?.forViewer ?? "nothing"
            check(tooBig.contains(sizeText(40 << 30)) && tooBig.contains(sizeText(12 << 30)), "a film too big for this Mac is told of before it starts: \(tooBig)")
            check(CloudFile.trouble(bringing: 4 << 30, with: one, free: 12 << 30) == nil && CloudFile.trouble(bringing: 40 << 30, with: other, free: 12 << 30) == nil && CloudFile.trouble(bringing: 40 << 30, with: nil, free: 0) == nil,
                  "one that fits isn't, nor one that comes in piece by piece")
            let film = folder.appending(path: "coming.mkv"), progress = Progress(totalUnitCount: 100)
            var told: [Double] = []
            let coming = FilmComingIn(film) { told.append($0) }
            (progress.kind, progress.fileURL) = (.file, film)
            progress.publish()
            for part in [10, 40, 70] as [Int64] { progress.completedUnitCount = part; await pause(1) }
            progress.unpublish()
            await pause(0.6)
            let count = told.count
            await pause(1.2)
            coming.stop()
            check(told.contains(0.4) && told.contains(0.7) && told == told.sorted() && told.count == count, "how far a film has come is told as macOS tells it (\(told))")

            // Added, and nothing brought down.
            await withCheckedContinuation { done in model.addFolders([folder]) { done.resume() } }
            check(!model.entries.isEmpty && model.entries.allSatisfy { $0.source?.words == "In Google Drive" && $0.source?.symbol == "cloud.fill" }, "their posters say “\(model.entries.first?.source?.words ?? "nothing")”")
            let cloud = model.drives.first(where: \.isCloud)
            check(source("Google Drive")?.state == .added(1) && source("Google Drive")?.line == "In your library", "and the page for adding films says it's in the library")
            check(cloud?.name == "Google Drive" && cloud?.connected == true && cloud?.free == nil && model.films.count == 5, "a cloud folder is added: “\(cloud?.name ?? "none")”, \(model.films.count) films")
            check(model.films.allSatisfy { $0.isAway && $0.kind == .cloud && $0.duration == nil && $0.facts == nil }, "its films are known by name and size, and not on this Mac")
            await NetworkTest.expect("the viewer's own notes are small: they come in", within: 8) { entry("The Quiet Orchard (2026).mkv")?.plot != nil }
            model.choose(.films)
            await pause(3)
            for film in model.films { model.lookAtFacts(film) }
            model.refresh()
            NotificationCenter.default.post(name: NSApplication.didBecomeActiveNotification, object: NSApp)
            await pause(4)
            await picture(controller.window, "films")
            if let orchard = entry("The Quiet Orchard (2026).mkv") {
                check(orchard.qualityText == LibraryEntry.qualityLater, "its page says when its quality is known, as its name doesn't say: “\(orchard.qualityText ?? "nothing")”")
                model.open(.film(orchard.id))
                await pause(2)
                await picture(controller.window, "page")
                check(orchard.place == "In Google Drive, not on this Mac yet", "its page says where it is: \(orchard.place)")
                let art = await model.pictures.art("\(orchard.id)", from: orchard.poster, longestSide: 400)
                check(art != nil, "its poster came in too")
            }
            await question(controller, picture)
            await cards(controller, picture)
            check(filmsRead().isEmpty, "Tunnel read none of the films by itself: \(filmsRead())")
            try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil).forEach { if $0.pathExtension == "mkv" { print("self-test: \($0.lastPathComponent) read: \(wasRead($0))") } }

            // Someone adds a film, and moves one.
            let late = drive.appending(path: "My Drive/Late Arrival (2021) 1080p.mkv")
            try? FileManager.default.moveItem(at: late, to: folder.appending(path: "Late Arrival (2021) 1080p.mkv"))
            await NetworkTest.expect("a film added to it is found by itself", within: 20) { entry("Late Arrival (2021) 1080p.mkv") != nil }
            check(entry("Late Arrival (2021) 1080p.mkv").map { $0.facts == nil && $0.title == "Late Arrival" && $0.qualityText == "1080p" } == true, "its quality is known from its name, without reading it")
            if let film = entry("Saltwater (2019).mkv") {
                model.setWatched([film], true)
                await pause(0.5)
                try? FileManager.default.createDirectory(at: folder.appending(path: "Sea"), withIntermediateDirectories: false)
                try? FileManager.default.moveItem(at: film.url, to: folder.appending(path: "Sea/Saltwater (2019).mkv"))
                await NetworkTest.expect("a film moved inside it keeps its history", within: 20) { entry("Saltwater (2019).mkv").map { $0.path.contains("Sea/") && $0.id == film.id && model.isWatched($0) } == true }
            }
            check(filmsRead().isEmpty, "still none was read: \(filmsRead())")

            // One comes to this Mac (the viewer had the service download it).
            let near = folder.appending(path: "Long Way Home (2024).mp4")
            setAway(near, false)
            model.refresh()
            await NetworkTest.expect("a film that has come to this Mac is looked at like any other", within: 20) { entry("Long Way Home (2024).mp4").map { $0.duration != nil && !$0.isAway } == true }

            await afterYes(controller)

            // Playing one that hasn't.
            guard let film = entry("Tears of Steel (2012).mp4") else { check(false, "the long film is there"); return SelfTest.finish() }
            model.play(film)
            await NetworkTest.expect("a film that isn't on this Mac plays", within: 20) { players().first?.model.isPlaying == true && (players().first?.model.time ?? 0) > 1 }
            guard let player = players().first?.model else { return SelfTest.finish() }
            check(player.session.drive?.cloud?.name == "Google Drive" && player.session.drive?.readsAhead == true, "read well ahead, from \(player.session.drive?.name ?? "nowhere")")
            await NetworkTest.expect("the library knows its length now", within: 5) { (entry("Tears of Steel (2012).mp4")?.duration ?? 0) > 700 }
            check(entry("Tears of Steel (2012).mp4").map { $0.facts != nil && $0.qualityText == player.quality } == true, "and its quality, from the film itself: \(player.quality ?? "nothing")")

            // As it comes down, the service touches it again and again: no reason to read its folder each time.
            let looks = NewFiles.cloudLooks
            for turn in 0..<24 {
                setxattr(film.url.path, "app.tunnel.pretend-piece", "\(turn)", "\(turn)".count, 0, 0)
                await pause(0.5)
            }
            check(NewFiles.cloudLooks == looks, "while it comes down, its folder isn't read over and over (\(NewFiles.cloudLooks - looks) times)")

            // The service is closed while it plays, and opened again.
            await service("close")
            model.lookForClouds()
            await NetworkTest.expect("closed, its films stay and say so: \(film.notHere)", within: 8) { entry("Late Arrival (2021) 1080p.mkv")?.connected == false }
            await pause(2)
            check(player.isPlaying && player.notice == nil, "the film goes on with what was read ahead")
            player.seek(to: 600)
            await NetworkTest.expect("further on it stops, and says why", within: 40) { player.notice?.title == "Google Drive was closed" }
            print("self-test: “\(player.notice?.title ?? "")”, “\(player.notice?.message ?? "")”")
            await picture(players().first?.window, "closed")
            nonisolated(unsafe) var opened = false
            CloudDrive.standIn = { opened = true; Task.detached { try? await Task.sleep(for: .seconds(2)); await service("open") } }
            if let other = entry("Late Arrival (2021) 1080p.mkv") { model.play(other) }
            await NetworkTest.expect("playing another offers to open the service", within: 5) { model.away?.cloud?.name == "Google Drive" }
            print("self-test: the page says “\(model.away?.headline ?? "")” and “\(model.away?.facts ?? "")”")
            await pause(0.5)
            await picture(controller.window?.attachedSheet, "away")
            await picture(controller.window, "library-closed")
            if let away = model.away { model.openCloud(away) }
            check(opened && model.activity == "Waiting for Google Drive…" && model.away == nil, "its button opens it: \(model.activity ?? "nothing")")
            await NetworkTest.expect("open again, the film it stopped goes on", within: 20) { player.notice == nil && player.isPlaying && player.time > 600 }
            await NetworkTest.expect("and the other plays", within: 20) { players().count == 2 }
            await NetworkTest.expect("once it plays, its quality is what the film itself says, not its name", within: 5) { entry("Late Arrival (2021) 1080p.mkv")?.qualityText == "720p" }
            check(model.activity == nil, "nothing is waited for any more")
            await pause(1)
            players().forEach { $0.close() }
            await pause(1)
            await afterPlaying(controller)

            // A library from before 1.6 has such a folder on the Mac's own disk.
            let before = Dictionary(uniqueKeysWithValues: model.entries.filter { $0.kind == .cloud }.map { ($0.id, $0.url.path) })
            let old = String(drive.path(percentEncoded: false).dropFirst()).trimmingCharacters(in: CharacterSet(charactersIn: "/")) + "/"
            do {
                let library = try Library(path: LibraryModel.databaseURL.path)
                _ = try library.addFolder(URL(filePath: CloudDrive.storage).deletingLastPathComponent().appending(path: "Local"))
                try library.store.run("UPDATE folders SET drive_id = (SELECT id FROM drives WHERE mount = '/'), path = ? || path WHERE drive_id IN (SELECT id FROM drives WHERE uuid LIKE 'cloud:%')", old)
                try library.store.run("UPDATE items SET drive_id = (SELECT id FROM drives WHERE mount = '/'), path = ? || path WHERE drive_id IN (SELECT id FROM drives WHERE uuid LIKE 'cloud:%')", old)
            } catch { check(false, "the library is made an old one: \(error)") }
            await withCheckedContinuation { done in model.reload { done.resume() } }
            check(!model.entries.contains { $0.kind == .cloud } && model.entries.count == before.count + 1, "an old library has them on this Mac")
            await withCheckedContinuation { done in model.refresh { done.resume() } }
            let after = Dictionary(uniqueKeysWithValues: model.entries.filter { $0.kind == .cloud }.map { ($0.id, $0.url.path) })
            check(after == before && !before.isEmpty, "its films move to Google Drive, and stay the same films (\(after.count) of \(before.count))")
            // The sidebar has the cloud and this Mac's folder, even when both have the same number in the library.
            if let cloud = model.drives.first(where: \.isCloud), let window = controller.window {
                do {
                    let library = try Library(path: LibraryModel.databaseURL.path)
                    try library.store.run("UPDATE folders SET id = id + 1000 WHERE id = ?", cloud.id)
                    try library.store.run("UPDATE folders SET id = ? WHERE drive_id = (SELECT id FROM drives WHERE mount = '/')", cloud.id)
                } catch { check(false, "the folder gets the cloud's number: \(error)") }
                await withCheckedContinuation { done in model.reload { done.resume() } }
                NSApp.accessibilitySetValue(true as NSNumber, forAttribute: NSAccessibility.Attribute(rawValue: "AXEnhancedUserInterface"))
                await pause(1.5)
                let near = model.drives.first(where: \.isThisMac)?.folders ?? [], rows = MouseTest.sidebar(of: window)
                check(near.contains { $0.id == cloud.id } && Array(rows.suffix(near.count + 1)) == [cloud.name] + near.map(\.name), "the sidebar has each place once: \(rows)")
            }
            check(Set(filmsRead()).isSubset(of: ["Tears of Steel (2012).mp4", "Late Arrival (2021) 1080p.mkv"]), "to the end, only the two films that were played were read: \(filmsRead())")
            if let cloud = model.drives.first(where: \.isCloud) { model.removeDrive(cloud.id) }
            await NetworkTest.expect("removed, they leave the library and nothing else", within: 5) { !model.entries.contains { $0.kind == .cloud } && CloudDrive.inUse().isEmpty }
            check(FileManager.default.fileExists(atPath: film.url.path), "the files are where they were")
            SelfTest.finish()
        }
    }
}
