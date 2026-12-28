// TUNNEL_SELFTEST=library TUNNEL_PROBE=web: films at the end of a web link (D90), through the Open Web Link
// window, from a pretend web server that scripts/check-web.sh starts (scripts/pretend-web.py) and that this
// tells to pause, fail, break off, be slow and let links run out. TUNNEL_WEB is its address.
import AppKit

@MainActor
enum WebTest {
    private nonisolated static let server = ProcessInfo.processInfo.environment["TUNNEL_WEB"] ?? ""

    /// A word for the server; how many bytes it has sent, and how often it was asked for something.
    @discardableResult private static func tell(_ word: String) async -> (sent: Int, asked: Int) {
        guard let url = URL(string: server + "/do/" + word), let (data, _) = try? await URLSession.shared.data(from: url) else { return (-1, -1) }
        let said = String(decoding: data, as: UTF8.self).split(separator: " ").compactMap { Int($0) }
        return said.count == 2 ? (said[0], said[1]) : (-1, -1)
    }

    static func run() {
        guard let app = NSApp.delegate as? AppDelegate else { fatalError("run it with scripts/check-web.sh") }
        func check(_ passed: Bool, _ message: String) { SelfTest.check(passed, message) }
        func player() -> PlayerWindowController? { NSApp.windows.filter(\.isVisible).compactMap { $0.windowController as? PlayerWindowController }.first }
        let pause = NetworkTest.pause
        func expect(_ message: String, within limit: Double, _ happened: () -> Bool) async { await NetworkTest.expect(message, within: limit, happened) }

        /// Pastes a link into the window and presses Play; what the window then says, or nil once the film plays.
        func paste(_ link: String, user: String? = nil, password: String = "") async -> String? {
            if app.openLink?.window?.isVisible != true { app.openWebLink(nil) }
            guard let opener = app.openLink?.opener else { return "no window" }
            if let user { (opener.user, opener.password) = (user, password) } else { opener.text = link }
            opener.open()
            for _ in 0..<600 where opener.asking != nil { await pause(0.05) }
            return opener.asking != nil ? "still asking" : opener.problem
        }
        func close() async {
            player()?.close()
            for _ in 0..<40 where player() != nil { await pause(0.05) }
        }

        // TUNNEL_WEB_LINK: a real link to a film, played and jumped in for a few seconds.
        if let link = ProcessInfo.processInfo.environment["TUNNEL_WEB_LINK"] {
            Task { @MainActor in
                var started = Date(), said = await paste(link)
                if app.openLink?.opener.isUnprotected == true { // (a real FTP server that lets anybody in)
                    check(player() == nil, "it's asked about first: \(said ?? "")")
                    started = Date()
                    said = await paste(link)
                }
                check(said == nil, String(format: "it opens in %.1f s: ", Date().timeIntervalSince(started)) + (said ?? "“\(player()?.window?.title ?? "")”"))
                if let model = player()?.model {
                    await expect("it plays", within: 10) { model.time > 0.5 }
                    for part in [0.5, 0.1, 0.8] {
                        let place = model.duration * part
                        model.seek(to: place)
                        await expect("a jump to \(Int(place)) s lands", within: 15) { model.time > place + 0.5 && !model.loading && model.notice == nil }
                    }
                }
                await close()
                if link.hasPrefix("ftp://"), let film = URL(string: link), let url = try? WebLink.onServer(film.deletingLastPathComponent(), user: "anonymous"), let address = ServerAddress(url) {
                    let began = Date(), tree = await Task.detached { try? FilmServer.at(address).look(in: ServerAddress.path(url), deep: true) }.value
                    check((tree?.films.count ?? 0) > 0, String(format: "its folder has %d films in %d folders, listed in %.1f s", tree?.films.count ?? 0, tree?.folders.count ?? 0, Date().timeIntervalSince(began)))
                }
                SelfTest.finish()
            }
            return
        }
        Task { @MainActor in
            // What's a link, and where one may lead.
            let own = ["127.0.0.1", "10.0.0.5", "192.168.1.20", "172.20.1.1", "nas", "nas.local", "[fd00::1]", "[::1]", "fe80::1%en0", "100.100.1.2"]
            let others = ["example.com", "8.8.8.8", "172.32.0.1", "192.169.1.1", "[2001:db8::1]", "100.200.1.2", "local.example.com", "::ffff:8.8.8.8"]
            check(own.allSatisfy(WebLink.isOwnNetwork) && !others.contains(where: WebLink.isOwnNetwork), "it knows the viewer's own network from the internet")
            let leads = [("https://a.com/x", "https://b.com/x", true), ("https://a.com/x", "http://b.com/x", false), ("https://a.com/x", "https://192.168.1.1/x", false),
                         ("https://a.com/x", "http://localhost/x", false), ("http://nas.local/x", "http://nas.local:8080/x", true), ("http://nas.local/x", "http://b.com/x", false),
                         ("http://nas.local/x", "https://b.com/x", true), ("https://a.com/x", "file:///etc/passwd", false), ("https://a.com/x", "ftp://a.com/x", false)]
            let wrong = leads.filter { WebLink.mayLead(from: URL(string: $0.0)!, to: URL(string: $0.1)!) != $0.2 }
            check(wrong.isEmpty, "a link isn't followed off the web into the viewer's network, or to a server that isn't protected\(wrong.map { " (\($0.0) to \($0.1))" }.joined())")
            for (text, words) in [("hello there", "doesn’t look like a link"), ("http://example.com/film.mkv", "isn’t protected"), ("smb://nas/Films", "shared folder"),
                                  ("rtsp://nas/film.mkv", "can’t open rtsp links"), ("file:///Users/x/film.mkv", "on this Mac"), ("https://", "doesn’t look like a link")] {
                let said = await paste(text)
                check(said?.contains(words) == true, "“\(text)”: \(said ?? "nothing")")
            }
            let read = try? WebLink.read("  <example.com/films/a b.mkv>\n"), named = try? WebLink.read("https://anna:pa%24s@example.com/a.mkv#t=9")
            check(read == nil || read?.url.scheme == "https", "a link without https:// gets one")
            check(named?.url.absoluteString == "https://example.com/a.mkv" && named?.signIn?.user == "anna" && named?.signIn?.password == "pa$s", "a name and password come out of the link: \(named?.url.absoluteString ?? "nothing")")
            await picture("empty")

            // Links that aren't films.
            for (place, words) in [("page.html", "web page"), ("page.mkv", "web page"), ("live.m3u8", "stream"), ("whole/Saltwater%20(2019).mkv", "from beginning to end"),
                                   ("gone.mkv", "nothing at that link"), ("hidden.mkv", "won’t hand"), ("empty.mkv", "is empty")] {
                let said = await paste(server + "/" + place)
                check(said?.contains(words) == true && player() == nil, "/\(place): \(said ?? "it plays")")
            }
            await picture("problem")
            await tell("fail")
            var said = await paste(server + "/get?id=1")
            check(said?.contains("503") == true, "a server with an error: \(said ?? "it plays")")
            await tell("go")
            said = await paste("http://127.0.0.1:9/film.mkv")
            check(said?.contains("isn’t answering") == true, "a server that isn't there: \(said ?? "it plays")")
            await tell("stall")
            app.openLink?.opener.text = server + "/get?id=4"
            app.openLink?.opener.open()
            await pause(0.8)
            check(app.openLink?.opener.asking == "127.0.0.1", "while the server thinks, it says who it's connecting to")
            await picture("asking")
            app.openLink?.window?.close()
            await tell("go")
            await pause(1)
            check(player() == nil && !NetworkOpening.isBusy, "closed meanwhile, nothing opens")

            // A name and a password.
            let locked = server + "/locked/Another%20Film%20(2021).mkv"
            said = await paste(locked)
            check(said?.contains("asks for a name and password") == true && app.openLink?.opener.asksForSignIn == true, "a locked film: \(said ?? "it plays")")
            await picture("locked")
            said = await paste(locked, user: "anna", password: "wrong")
            check(said?.contains("didn’t take") == true, "a wrong password: \(said ?? "it plays")")
            said = await paste(locked, user: "anna", password: "lantern")
            check(said == nil && app.openLink?.window?.isVisible == false, "the right one: \(said ?? "it plays, and the window closes")")
            await expect("the locked film plays", within: 5) { player()?.model.isPlaying == true && (player()?.model.time ?? 0) > 0.3 }
            if let model = player()?.model, let french = model.audioTracks.last(where: { $0.id != model.session.audio?.index }) {
                model.selectAudio(french.id)
                await expect("its sound changes to “\(french.name)”", within: 6) { model.session.audio?.index == french.id && model.isPlaying && !model.loading }
            }
            await close()

            // Subtitles inside a film, and its name where only the server knows it.
            said = await paste(server + "/get?id=2")
            check(said == nil && player()?.window?.title == "Foreign Lines (2022).mkv" && player()?.model.title == "Foreign Lines", "the server gives the film's name: “\(player()?.window?.title ?? "nothing")”, titled “\(player()?.model.title ?? "")”")
            if let model = player()?.model {
                if let track = model.subtitleTracks.first { model.selectSubtitle(track.id) }
                await expect("its subtitles can be switched on", within: 6) { model.session.subtitle != nil && !model.loading }
            }
            await close()

            // A long film, by a short link.
            let before = await tell("count")
            let started = Date()
            said = await paste(server + "/short/4")
            check(said == nil, "a short link leads to the film: \(said ?? "it plays")")
            guard let window = player() else { check(false, "it has a window"); return SelfTest.finish() }
            var model = window.model
            @MainActor func isGoingOn(from time: Double) -> Bool { model.isPlaying && !model.loading && model.notice == nil && model.time > time + 1 && model.time < time + 25 }
            /// Closed and opened again, with nothing read yet but from where it was.
            @MainActor func afresh() async {
                await close()
                said = await paste(server + "/short/4")
                guard let again = player()?.model else { return check(false, "it opens again: \(said ?? "without a window")") }
                model = again
                await pause(1.5)
            }
            await expect("it plays", within: 5) { model.time > 0.3 }
            let after = await tell("count")
            check(window.window?.title == "Tears of Steel (2012).mp4" && model.title == "Tears of Steel", "it has the film's name, not the link's: “\(window.window?.title ?? "")”")
            // (64 MB is read ahead, and it asks for up to 8 more at a time.)
            check(after.sent - before.sent < 80_000_000, String(format: "playing after %.1f s and %d MB of the film's 248, asked for %d times", Date().timeIntervalSince(started), (after.sent - before.sent) / 1_000_000, after.asked - before.asked))
            check(!NSDocumentController.shared.recentDocumentURLs.contains { !$0.isFileURL }, "the link isn't kept among the recent films")
            // (Every jump from here on is to where nothing's read yet: 64 MB last three minutes or more.)
            for place in [600.0, 90] {
                model.seek(to: place)
                await expect("a jump to \(Int(place)) s lands", within: 6) { isGoingOn(from: place) }
            }
            model.hoverTimeline(at: 200)
            await expect("the timeline shows its picture there", within: 8) { model.previewImage != nil }
            model.hoverTimeline(at: nil)

            await tell("stall")
            let start = model.time
            await pause(4)
            check(model.time - start > 3.5 && !model.loading, String(format: "a server that pauses for 4 s isn't noticed: the film played %.1f s", model.time - start))
            model.seek(to: 330)
            await expect("a jump to where nothing's read yet shows the loading light", within: 4) { model.loading }
            await tell("go")
            await expect("the server answers: it goes on by itself, from there", within: 12) { isGoingOn(from: 330) }

            await tell("fail")
            model.seek(to: 550)
            await pause(3)
            check(model.loading && !model.ended, "answers that are errors aren't the end of the film")
            await expect("after a while it says which server isn't answering", within: 25) { model.notice?.title == "127.0.0.1 isn’t answering" }
            await tell("go")
            await expect("they work again: it goes on by itself", within: 15) { isGoingOn(from: 550) }

            await afresh()
            await tell("cut")
            model.seek(to: 30)
            await expect("answers that break off: the film goes on from where they did", within: 20) { isGoingOn(from: 30) }
            await tell("go")

            let asked = await tell("expire").asked
            model.seek(to: 340)
            await expect("where the short link led has run out: it's followed again", within: 12) { isGoingOn(from: 340) }
            let askedNow = await tell("count").asked
            check(askedNow > asked, "(the server was asked for it, \(askedNow - asked) times)")

            await afresh()
            await tell("change")
            model.seek(to: 640) // (neither the film's beginning nor where it carries on reads that far ahead)
            await pause(2.5)
            check(model.loading && !model.ended, "another file in the film's place isn't played on into")
            await tell("go")
            await expect("the film is back: it goes on", within: 15) { isGoingOn(from: 640) }

            await tell("speed-250") // the film takes 340 KB a second
            model.seek(to: 600)
            await expect("from a server too slow for the film it still starts, once enough is there", within: 40) { model.time > 601 && model.isPlaying && !model.loading }
            // How fast it comes in is known, and said when it's why the film stops (D102).
            Session.tooSlowAfter = 1
            await expect("it knows how fast the film comes in, and that it isn't enough", within: 12) {
                model.session.connection.map { $0.verdict == .tooSlow && $0.gives > 180_000 && $0.gives < 320_000 } == true && model.pictureWords?.tooSlow == true
            }
            await tell("speed-100")
            await expect("the film runs dry, and it says the internet is slower than it", within: 25) { model.notice?.title == "Your internet is slower than this film" }
            await tell("speed-0")
            await expect("which goes away as the film goes on", within: 8) { model.notice == nil && !model.loading }
            await expect("fast again, it plays without waiting", within: 15) { !model.loading && !model.session.isWaitingForDrive && model.time > 603 }

            model.seek(to: 520)
            await expect("it's at 520 s", within: 8) { isGoingOn(from: 520) }
            model.togglePlay()
            await close()
            await pause(1)
            let quiet = await tell("count")
            await pause(1.5)
            let still = await tell("count")
            check(still.sent == quiet.sent && still.asked == quiet.asked, "closed, nothing more is asked of the server")
            said = await paste(server + "/film/Tears%20of%20Steel%20(2012).mp4")
            await expect("opened again by another link, it carries on where it was", within: 8) { (player()?.model.time ?? 0) > 510 && player()?.model.isPlaying == true }
            await close()
            check(!"\(ViewerMemory.defaults.dictionaryRepresentation())".contains("127.0.0.1"), "no link is kept in what Tunnel remembers")
            SelfTest.finish()
        }

        /// A picture of the link window as it is on screen, for whoever wants to look at it: TUNNEL_LOOK is a folder.
        func picture(_ name: String) async {
            guard let look = ProcessInfo.processInfo.environment["TUNNEL_LOOK"], let window = app.openLink?.window else { return }
            await pause(0.3)
            let shot = Process()
            shot.executableURL = URL(filePath: "/usr/sbin/screencapture")
            shot.arguments = ["-x", "-o", "-l", "\(window.windowNumber)", "\(look)/web-\(name).png"]
            try? shot.run()
            await pause(0.8)
        }
    }
}
