// TUNNEL_SELFTEST=library TUNNEL_PROBE=server-ftp: films and folders on FTP servers (D98), from pretend ones that
// scripts/check-servers.sh starts for this Mac alone (scripts/pretend-ftp.py): one that protects its connections with
// a certificate of its own, one that doesn't and only knows the old lists, and a small one that lets anybody in, one at
// a time. They write down every order they get, so it shows that no password went out in the open unasked.
import AppKit

@MainActor
enum FTPTest {
    private nonisolated static let given = ProcessInfo.processInfo.environment

    private nonisolated static func shell(_ script: String) async {
        await Task.detached {
            let tool = Process()
            tool.executableURL = URL(filePath: "/bin/bash")
            tool.arguments = ["-c", script]
            tool.standardOutput = FileHandle.nullDevice
            if (try? tool.run()) != nil { tool.waitUntilExit() }
        }.value
    }

    static func run(_ controller: LibraryWindowController) {
        guard let app = NSApp.delegate as? AppDelegate, let shelf = given["TUNNEL_HARBOUR"], let films = given["TUNNEL_FILMS"], let spare = given["TUNNEL_SPARE"], let logs = given["TUNNEL_FTP"],
              let print = given["TUNNEL_FTP_PRINT"], let word = given["TUNNEL_PASS_FILE"].flatMap({ try? String(contentsOfFile: $0, encoding: .utf8) }) else { fatalError("run it with scripts/check-servers.sh") }
        let model = controller.model, pause = NetworkTest.pause
        func check(_ passed: Bool, _ message: String) { SelfTest.check(passed, message) }
        func expect(_ message: String, within limit: Double, _ happened: () -> Bool) async { await NetworkTest.expect(message, within: limit, happened) }
        func player() -> PlayerWindowController? { NSApp.windows.filter(\.isVisible).compactMap { $0.windowController as? PlayerWindowController }.first }
        func close() async {
            player()?.close()
            for _ in 0..<40 where player() != nil { await pause(0.05) }
        }
        /// What a server was asked, row by row.
        func log(_ name: String) -> [String] { ((try? String(contentsOfFile: "\(logs)/\(name)", encoding: .utf8)) ?? "").split(separator: "\n").map(String.init) }
        func entry(_ name: String, on drive: String) -> LibraryEntry? { model.entries.first { $0.url.lastPathComponent == name && $0.drive == drive } }
        func drive(_ name: String) -> DriveSummary? { model.drives.first { $0.name == name } }
        func sheet() -> NSWindow? { controller.window?.attachedSheet }
        var opener: LinkOpener? { app.openLink?.opener }
        func paste(_ link: String? = nil, user: String? = nil, password: String = "") async -> String? {
            if app.openLink?.window?.isVisible != true { app.openWebLink(nil) }
            guard let opener else { return "no window" }
            if let link { opener.text = link }
            if let user { (opener.user, opener.password) = (user, password) }
            opener.open()
            for _ in 0..<800 where opener.asking != nil { await pause(0.05) }
            return opener.asking != nil ? "still asking" : opener.problem
        }
        /// The same, saying yes to an open connection and giving the name and password as they're asked for.
        func go(_ link: String) async -> String? {
            var said = await paste(link)
            if opener?.isUnprotected == true { said = await paste() }
            if opener?.asksForSignIn == true { said = await paste(user: "anna", password: word) }
            return said
        }
        func connect() async -> String? {
            model.visiting?.connect()
            for _ in 0..<800 where model.visiting?.isAsking == true { await pause(0.05) }
            return model.visiting?.problem
        }

        Task { @MainActor in
            for left in [FTPServer.known, ServerFiles.kept] { try? FileManager.default.removeItem(at: left) } // (another run's)

            // How servers write their lists.
            let now = Date(timeIntervalSince1970: 1_798_459_200) // 28 December 2026, 12:00
            let old = FTPList.read("""
            total 12\r
            -rw-r--r--    1 1000     100       734003200 Dec 27 12:30 My Film (2019).mkv\r
            drwxrwxr-x+   3 anna     Domain Users   4096 Jan  5  2025 Shows\r
            lrwxrwxrwx    1 0        0               9 Dec 28 09:00 Latest.mkv -> Films/b.mkv\r
            -rw-r--r--    1 anna  staff  12 Dec 30 08:00 Last year.srt\r
            -rw-r--r--    1 anna  staff  12 Dec 27 12:30 .hidden\r
            """, exactly: false, now: now)
            check(old == ["My Film (2019).mkv|734003200|1798374600", "Shows|folder|1736035200", "Latest.mkv|link|1798448400", "Last year.srt|12|1767081600"], "it reads an old server's list: \(old)")
            let windows = FTPList.read("12-27-26  12:30PM       <DIR>          Films\r\n01-05-2025  09:05AM            734003200 My Film.mkv\r\n", exactly: false)
            check(windows == ["Films|folder|1798374600", "My Film.mkv|734003200|1736067900"], "and a Windows one's: \(windows)")
            let exact = FTPList.read("type=cdir;unique=1; .\r\ntype=pdir; ..\r\nType=file;Size=5;Modify=20261227123000.123;UNIX.mode=0644; a; b=c.mkv\r\ntype=dir;modify=20250105000000; Shows\r\ntype=OS.unix=symlink; x.mkv\r\n", exactly: true)
            check(exact == [".|folder|0", "a; b=c.mkv|5|1798374600", "Shows|folder|1736035200", "x.mkv|link|0"], "and a newer one's: \(exact)")
            func reads(_ text: String, _ user: String = "") -> String { do { return try ServerVisit.read(text, user: user).url.absoluteString } catch { return error.words } }
            check(reads("ftp://nas.local") == "ftp://anonymous@nas.local/~" && reads("FTPES://nas:2121/Films", "anna@home") == "ftps://anna%40home@nas:2121/Films", "it reads their addresses: \(reads("FTPES://nas:2121/Films", "anna@home"))")

            // A film by its address, on a server that doesn't protect its connections.
            let film = "Tears%20of%20Steel%20(2012).mp4"
            var said = await paste("ftp://localhost:2412\(films)/\(film)")
            check(said?.contains("in the open") == true && opener?.isUnprotected == true && player() == nil, "a server that doesn't protect its connections: \(said ?? "it played")")
            check(!log("plain").isEmpty && log("plain").allSatisfy { $0.hasPrefix("OPEN AUTH") }, "until the viewer agrees, it's told nothing: \(Set(log("plain")).sorted())")
            await NetworkTest.photograph(app.openLink?.window, "ftp-open")
            said = await paste()
            check(said?.contains("asks for a name and password") == true && opener?.asksForSignIn == true && opener?.user == "", "then it asks for a name: \(said ?? "it played")")
            said = await paste(user: "anna", password: "not-it")
            check(said?.contains("didn’t take that name or password") == true, "a wrong password: \(said ?? "it played")")
            var began = Date()
            said = await paste(user: "anna", password: word)
            check(said == nil && player() != nil, String(format: "the right one plays, after %.1f s: ", Date().timeIntervalSince(began)) + (said ?? "yes"))
            await expect("the picture moves", within: 10) { (player()?.model.time ?? 0) > 0.5 }
            await close()

            // One that does, with a certificate it made itself.
            let safe = "ftp://127.0.0.1:2411\(films)/\(film)"
            opener?.user = ""
            said = await paste(safe.replacing("ftp://", with: "ftp://anna:\(word)@"))
            check(said?.contains(print) == true && opener?.fingerprint == print && player() == nil, "one that protects them, with a certificate of its own, is asked about: \(said ?? "it played")")
            check(log("safe").allSatisfy { $0.hasPrefix("OPEN AUTH") || $0.hasPrefix("(gone") }, "and told nothing until then: \(Set(log("safe")).sorted())")
            await NetworkTest.photograph(app.openLink?.window, "ftp-certificate")
            said = await paste()
            check(said == nil && player() != nil, "trusted, it plays: \(said ?? "yes")")
            if let model = player()?.model {
                await expect("the picture moves", within: 10) { model.time > 0.5 }
                for part in [0.5, 0.1, 0.8] {
                    let place = model.duration * part
                    began = Date()
                    model.seek(to: place)
                    await expect("a jump to \(Int(place)) s lands", within: 8) { model.time > place + 0.2 && !model.loading }
                    Swift.print(String(format: "    after %.1f s", Date().timeIntervalSince(began)))
                }
                let place = model.duration * 0.3
                await shell("touch '\(logs)/safe.down'")
                await pause(0.3)
                model.seek(to: place)
                await pause(2)
                check(model.time < place + 1 && model.loading, "switched off as it jumps, it waits")
                await shell("rm '\(logs)/safe.down'")
                await expect("and plays on once the server is back", within: 15) { model.time > place + 1 && !model.loading }
            }
            await close()

            // What it reads is what's there, wherever it looks, and two places in turn.
            let link = "ftps://anna@127.0.0.1:2411\(films)/\(film)"
            let same = await Task.detached { () -> (Bool, String) in
                do {
                    let found = try ServerFilm.meet(link), reader = found.server.reader(of: found), file = try FileHandle(forReadingFrom: URL(filePath: films + "/" + film.removingPercentEncoding!))
                    var there = [UInt8](repeating: 0, count: 300_000), places: [Int64] = [0, 1, 40_000, found.size - 300_000, 340_000]
                    for _ in 0..<30 { places.append(Int64.random(in: 0...(found.size - 300_000))) }
                    for turn in 0..<40 { places.append(turn % 2 == 0 ? Int64(turn) * 150_000 : found.size / 2 + Int64(turn) * 150_000) }
                    for place in places {
                        let count = 300_000 - Int(place % 7) * 1000
                        try file.seek(toOffset: UInt64(place))
                        guard reader.read(from: place, into: &there, count) == 0, let here = try file.read(upToCount: count), here.elementsEqual(there.prefix(count)) else { return (false, "not at \(place)") }
                    }
                    guard reader.read(from: found.size - 10, into: &there, 11) < 0 else { return (false, "it reads past the end") }
                    let began = Date(), whole = min(found.size, 60 << 20) / 262_144
                    for part in 0..<whole { guard reader.read(from: part * 262_144, into: &there, 262_144) == 0 else { return (false, "it broke off") } }
                    return (true, String(format: "%.0f MB/s", Double(whole) * 0.262144 / Date().timeIntervalSince(began)))
                } catch { return (false, "\(error)") }
            }.value
            check(same.0, "75 pieces of the film are the same as on the disk (\(same.1))")
            check(log("safe").count { $0.contains(" RETR ") } < 60, "two places far apart, read in turn, share two connections (\(log("safe").count { $0.contains(" RETR ") }) in all)")

            // What can go wrong, in words.
            if let pins = try? Data(contentsOf: FTPServer.known), let text = String(data: pins, encoding: .utf8) {
                try? text.replacing(":2411", with: ":2416").replacing("}", with: "," + text.dropFirst()).write(to: FTPServer.known, atomically: true, encoding: .utf8)
            }
            for (address, words, what) in [(safe.replacing(film, with: "Nothing.mkv"), "no such file", "a file that isn't there"), (safe.replacing("/" + film, with: ""), "That’s a folder", "a folder"),
                                           (safe.replacing(":2411", with: ":2297"), "doesn’t take FTP", "a computer that isn't a server"), (safe.replacing(":2411", with: ":2299"), "offers SFTP there", "a server of another kind"),
                                           (safe.replacing(":2411", with: ":2415"), "passive ports", "one whose films don't come through"), (safe.replacing(":2411", with: ":2417"), "only from their beginning", "one that can't begin in the middle"),
                                           (safe.replacing(":2411", with: ":2416"), "certificate has changed", "one that isn't the one it was")] {
                began = Date()
                let said = await go(address)
                check(Date().timeIntervalSince(began) < 8, String(format: "it takes %.1f s to find out about", Date().timeIntervalSince(began)))
                check(said?.contains(words) == true && player() == nil, "\(what): \(said ?? "it played")")
                await close()
            }
            check(opener?.isAnother == true, "which nobody accepts by pressing Return")
            said = await paste(safe.replacing("ftp:", with: "ftps:").replacing(":2411", with: ":2414"))
            check(said?.contains("made its own certificate") == true, "one that's protected from the first word on: \(said ?? "it played")")
            said = await paste()
            if opener?.asksForSignIn == true { said = await paste(user: "anna", password: word) }
            check(said == nil && player() != nil, "plays too: \(said ?? "yes")")
            await close()
            app.openLink?.window?.close()

            // Folders in the library, from the one that isn't protected and has only the old lists.
            model.askingForServer = true
            await expect("the page for a NAS opens", within: 5) { model.connector != nil && sheet() != nil }
            model.connector?.text = "ftp://localhost:2412\(shelf)"
            model.connector?.connectToTyped()
            await expect("an FTP address typed there leads to the server's page", within: 5) { model.visiting?.text == "ftp://localhost:2412\(shelf)" && sheet() != nil }
            model.visiting?.user = "anna"
            model.visiting?.password = word
            said = await connect()
            check(said?.contains("in the open") == true && model.visiting?.isUnprotected == true && model.visiting?.place == nil, "it warns there too: \(said ?? "nothing")")
            await NetworkTest.photograph(sheet(), "ftp-page")
            said = await connect()
            check(said == nil && model.visiting?.place?.folders == ["Films", "Locked", "Shows"], "agreed, it shows the folders: \(model.visiting?.place?.folders ?? []) \(said ?? "")")
            let before = FilmServer.received
            model.visiting?.choose()
            await expect("the folder is added, with its films and episodes", within: 15) { model.visiting == nil && model.entries.count == 6 && model.activity == nil }
            check(drive("localhost")?.kind == .server && drive("localhost")?.folders.first?.address?.scheme == "ftp" && drive("localhost")?.isUnprotected == true, "as a drive of its own that says it isn't protected")
            check(model.entries.allSatisfy { $0.duration == nil && $0.facts == nil }, "its films are known by name and size")
            let orchard = entry("The Quiet Orchard (2026).mkv", on: "localhost")
            check(orchard?.plot?.contains("orchard") == true && orchard?.certification == "12A", "the viewer's own notes beside a film are read")
            let art = await model.pictures.art("\(orchard?.id ?? 0)", from: orchard?.poster, longestSide: 400)
            check(orchard?.poster?.scheme == "ftp" && art != nil, "and their poster is shown")
            check(FilmServer.received - before < 400_000, "for all that, \((FilmServer.received - before) / 1000) KB were read")
            check(Passwords.quietly(for: "ftp://anna@localhost:2412") == .password(word), "the keychain has its password")

            // Playing.
            if let sea = entry("Saltwater (2019).mkv", on: "localhost") { model.setWatched([sea], true); model.play(sea) }
            await expect("a film from it plays", within: 15) { (player()?.model.time ?? 0) > 0.4 }
            await expect("with the subtitles beside it, a disc's too", within: 10) { Set(player()?.model.subtitleFiles.map(\.url.pathExtension) ?? []).isSuperset(of: ["sup", "idx", "srt"]) }
            await close()
            if let first = entry("Lighthouse S01E01.mp4", on: "localhost") { model.play(first) }
            await expect("an episode plays, and knows the next one", within: 15) { (player()?.model.time ?? 0) > 0.3 && player()?.model.nextEpisode?.lastPathComponent == "Lighthouse S01E02.mkv" }
            await close()

            // One it kept a connection to, which hung up meanwhile.
            if let plain = ServerAddress(URL(string: "ftp://anna@localhost:2412/")!).map(FilmServer.at) {
                plain.lock.withLock { plain.readerCame() }
                let first = await Task.detached { plain.facts(of: films) != nil }.value
                await pause(2.6)
                let second = await Task.detached { plain.facts(of: films) != nil }.value
                check(first && second && plain.trouble == nil, "a server that hung up in the meantime is asked again, on a new connection")
                plain.lock.withLock { plain.readerGone() }
            }

            // Files come, go and move there; then it's switched off for a while.
            await shell("cd '\(shelf)' && cp -p '\(spare)/Late Arrival (2021).mkv' Films/ && rm 'Films/Long Way Home (2024).mp4' && mkdir Films/Sea && mv 'Films/Saltwater (2019).mkv' Films/Sea/ && chmod 000 Locked")
            await pause(3.2)
            NotificationCenter.default.post(name: NSApplication.didBecomeActiveNotification, object: NSApp)
            await expect("a new film is found by itself", within: 10) { entry("Late Arrival (2021).mkv", on: "localhost") != nil }
            check(entry("Saltwater (2019).mkv", on: "localhost").map { $0.path.hasSuffix("Sea/Saltwater (2019).mkv") && model.isWatched($0) } == true, "one that moved keeps its history")
            check(entry("Long Way Home (2024).mp4", on: "localhost")?.missing == true, "one that's gone says so")
            check(entry("Behind (2001).mkv", on: "localhost")?.missing == false, "one in a folder that can't be looked into stays")
            await shell("chmod 755 '\(shelf)/Locked'; touch '\(logs)/plain.down'")
            await pause(0.4)
            if let nas = drive("localhost") { model.lookAgain(nas) }
            await expect("switched off, it says so", within: 10) { drive("localhost")?.connected == false && model.message?.detail.contains("FTP connections") == true }
            model.message = nil
            await pause(0.6)
            if let film = entry("Late Arrival (2021).mkv", on: "localhost") { model.play(film) }
            await expect("and so does playing one", within: 5) { model.away?.server != nil }
            await shell("rm '\(logs)/plain.down'")
            await pause(0.3)
            if let away = model.away { model.connect(away) }
            await expect("switched on, the film plays", within: 15) { model.away == nil && (player()?.model.time ?? 0) > 0.3 }
            await close()

            // The protected one joins as such, though "ftp" was typed.
            model.addFromServer()
            await expect("the page opens again", within: 5) { model.visiting?.text == "" && sheet() != nil }
            model.visiting?.text = "ftp://127.0.0.1:2411\(shelf)/Shows"
            model.visiting?.user = "anna"
            model.visiting?.password = word
            said = await connect()
            check(said == nil && model.visiting?.place != nil, "the protected one, known already, opens at once: \(said ?? "yes")")
            model.visiting?.choose()
            await expect("its films join", within: 15) { model.visiting == nil && model.entries.count { $0.drive == "127.0.0.1" } == 2 }
            check(drive("127.0.0.1")?.folders.first?.address?.scheme == "ftps" && drive("127.0.0.1")?.isUnprotected == false, "and stay protected")

            // One that lets anybody in, but only one at a time, and writes its lists as Windows does.
            model.addFromServer()
            await expect("and again", within: 5) { model.visiting?.text == "" && sheet() != nil }
            model.visiting?.text = "ftp://localhost:2413\(shelf)"
            _ = await connect()
            said = await connect()
            check(said == nil && model.visiting?.place?.folders == ["Films", "Locked", "Shows"], "one that lets anybody in, one at a time: \(said ?? "yes")")
            model.visiting?.choose()
            await expect("its films join as well", within: 20) { model.visiting == nil && model.entries.contains { $0.url.port == 2413 && $0.url.lastPathComponent == "Late Arrival (2021).mkv" } }
            check(drive("localhost (anonymous)") != nil, "under a name of its own: \(model.drives.map(\.name))")
            check(model.entries.count { $0.url.port == 2413 } == 6, "a link that leads round in circles brings nothing twice (\(model.entries.count { $0.url.port == 2413 }))")
            began = Date()
            if let film = entry("Late Arrival (2021).mkv", on: "localhost (anonymous)") { model.play(film) }
            await expect("and play", within: 20) { (player()?.model.time ?? 0) > 0.3 }
            if let model = player()?.model {
                model.seek(to: model.duration * 0.6)
                await expect("and jump", within: 20) { model.time > model.duration * 0.6 + 0.2 && !model.loading }
            }
            await close()

            // A great many folders.
            for (name, address) in [("new", "ftps://anna@127.0.0.1:2411"), ("old", "ftp://anna@localhost:2412")] {
                began = Date()
                let great = await Task.detached { try? FilmServer.at(ServerAddress(URL(string: address + "/")!)!).look(in: spare + "/many", deep: true) }.value
                check(great?.films.count == 2000 && great?.folders.count == 421, String(format: "%d films in %d folders are listed the %@ way in %.1f s", great?.films.count ?? 0, great?.folders.count ?? 0, name, Date().timeIntervalSince(began)))
            }

            // What the servers were asked, all along.
            let reading: Set = ["AUTH", "USER", "PASS", "PBSZ", "PROT", "PWD", "TYPE", "CWD", "EPSV", "PASV", "MLSD", "LIST", "SIZE", "MDTM", "REST", "RETR", "QUIT"]
            let asked = Set(["safe", "plain", "anybody", "early"].flatMap(log).filter { !$0.hasPrefix("(") }.compactMap { $0.split(separator: " ").dropFirst().first.map(String.init) })
            check(asked.isSubset(of: reading), "Tunnel only ever asked for reading: \(asked.sorted().joined(separator: " "))")
            check(log("safe").contains { $0.hasPrefix("safe PASS") } && !log("safe").contains { $0.hasPrefix("OPEN") && !$0.hasPrefix("OPEN AUTH") }, "and the protected one heard nothing in the open but that")

            // Removed.
            if let gone = drive("localhost") { model.removeDrive(gone.id) }
            await expect("removed, its films leave the library", within: 5) { !model.entries.contains { $0.url.port == 2412 } }
            // (What came in while the pretend servers were closed, full or refused was asked for again after a while, not at once.)
            let knocks = ["safe", "plain", "anybody", "early", "shut", "new"].map { name in log(name).count { $0.contains(" AUTH ") || $0.contains(" USER ") } }
            check(knocks.allSatisfy { $0 < 120 }, "no server was asked over and over: \(knocks) times")
            check(FTPServer.failures < 60, "and none that didn't answer (\(FTPServer.failures))")
            check(Passwords.quietly(for: "ftp://anna@localhost:2412") == .none && FileManager.default.fileExists(atPath: shelf + "/Films/Late Arrival (2021).mkv"), "its password is gone from this Mac, and the files are where they were")
            SelfTest.finish()
        }
    }
}
