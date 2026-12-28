// TUNNEL_SELFTEST=library TUNNEL_PROBE=server-library: folders on an SFTP server in the library (D97), from macOS's own
// SSH server, which scripts/check-servers.sh starts for this Mac alone: added through the page for it, read without
// reading a film, played with the subtitles beside it, followed as files come, go and move, away and back again; and
// a server whose password is in a keychain made for the check. TUNNEL_SHELF is the folder it shares.
import AppKit

@MainActor
enum ServerLibraryTest {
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
    /// The connections break off, as when a server is switched off.
    private static func hangUp() async { await shell("pkill -KILL -P \(getpid()) -x ssh; pkill -KILL -P \(getpid()) -x sftp-server; sleep 0.3") }

    static func run(_ controller: LibraryWindowController) {
        guard let shelf = given["TUNNEL_SHELF"], let user = given["TUNNEL_USER"], let print = given["TUNNEL_PRINT"], let spare = given["TUNNEL_SPARE"],
              let wordFile = given["TUNNEL_PASS_FILE"], let chain = given["TUNNEL_KEYCHAIN"], let word = try? String(contentsOfFile: wordFile, encoding: .utf8), let down = given["TUNNEL_DOWN"] else { fatalError("run it with scripts/check-servers.sh") }
        let model = controller.model, pause = NetworkTest.pause
        func check(_ passed: Bool, _ message: String) { SelfTest.check(passed, message) }
        func expect(_ message: String, within limit: Double, _ happened: () -> Bool) async { await NetworkTest.expect(message, within: limit, happened) }
        func entry(_ name: String, on drive: String = "nas.local") -> LibraryEntry? { model.entries.first { $0.url.lastPathComponent == name && $0.drive == drive } }
        func drive(_ name: String = "nas.local") -> DriveSummary? { model.drives.first { $0.name == name } }
        func player() -> PlayerWindowController? { NSApp.windows.filter(\.isVisible).compactMap { $0.windowController as? PlayerWindowController }.first }
        func close() async {
            player()?.close()
            for _ in 0..<40 where player() != nil { await pause(0.05) }
        }
        /// "Connect" on the page, and what it then says.
        func connect() async -> String? {
            model.visiting?.connect()
            for _ in 0..<600 where model.visiting?.isAsking == true { await pause(0.05) }
            return model.visiting?.problem
        }
        /// Tunnel comes to the front.
        func comeBack() async {
            await pause(3.2)
            NotificationCenter.default.post(name: NSApplication.didBecomeActiveNotification, object: NSApp)
        }
        func sheet() -> NSWindow? { controller.window?.attachedSheet }

        Task { @MainActor in
            for left in [SFTPServer.known, ServerFiles.kept] { try? FileManager.default.removeItem(at: left) } // (another run's)
            // Addresses, as people type them.
            func reads(_ text: String, _ user: String = "anna") -> String { do { return try ServerVisit.read(text, user: user).url.absoluteString } catch { return error.words } }
            check(reads("nas.local") == "sftp://anna@nas.local/~" && reads("nas.local/My Films") == "sftp://anna@nas.local/My%20Films" && reads("SSH://bob@nas:2222/Films", "") == "sftp://bob@nas:2222/Films",
                  "it reads a server's address however it's typed: \(reads("nas.local/My Films"))")
            check(reads("nas.local", "").contains("who you are") && reads("ftp://nas", "anna") == "ftp://anna@nas/~" && reads("smb://nas/x").contains("shared folder") && reads("-oProxyCommand=x").contains("doesn’t look like"),
                  "and says what's wrong with others")

            // Adding: from the NAS page, or by itself.
            ServerConnector.standIn = []
            model.askingForServer = true
            await expect("the page for a NAS opens", within: 5) { model.connector != nil && sheet() != nil }
            model.connector?.text = "sftp://nas.local\(shelf)"
            model.connector?.connectToTyped()
            await expect("a server's address typed there leads to the server's page", within: 5) { model.visiting?.text == "sftp://nas.local\(shelf)" && sheet() != nil }
            var said = await connect()
            check(said?.contains("who you are") == true, "without a name, it asks for one: \(said ?? "nothing")")
            await NetworkTest.photograph(sheet(), "server-page")
            model.visiting?.user = user
            said = await connect()
            check(said?.contains(print) == true && model.visiting?.fingerprint == print && model.visiting?.place == nil, "a server it hasn't met is asked about, by its fingerprint")
            await NetworkTest.photograph(sheet(), "server-trust")
            said = await connect()
            check(said == nil && model.visiting?.place?.folders == ["Films", "Locked", "Shows"], "trusted, it shows the folders there, and no housekeeping: \(model.visiting?.place?.folders ?? []) \(said ?? "")")
            await NetworkTest.photograph(sheet(), "server-folders")
            model.visiting?.goInto("Films")
            await expect("a folder opens, and says how many films are in it", within: 5) { model.visiting?.place?.films == 3 && model.visiting?.place?.path == shelf + "/Films" }
            model.visiting?.goUp()
            await expect("and back up", within: 5) { model.visiting?.place?.path == shelf }
            let before = FilmServer.received
            model.visiting?.choose()
            await expect("the folder is added, with its films and episodes", within: 15) { model.visiting == nil && model.entries.count == 6 && model.activity == nil }
            print_(model)
            check(drive()?.kind == .server && drive()?.connected == true && drive()?.free == nil && drive()?.folders.first?.path == String(shelf.dropFirst()), "it's a drive of its own: “\(drive()?.name ?? "none")”")
            check(model.entries.allSatisfy { $0.duration == nil && $0.facts == nil && $0.source?.words == "On the server “nas.local”" }, "its films are known by name and size, and say “\(model.entries.first?.source?.words ?? "nothing")”")
            check(model.shows.count == 1 && model.shows.first?.episodes.count == 2, "its episodes make a show")
            let orchard = entry("The Quiet Orchard (2026).mkv")
            check(orchard?.plot?.contains("orchard") == true && orchard?.certification == "12A", "the viewer's own notes beside a film are read")
            let art = await model.pictures.art("\(orchard?.id ?? 0)", from: orchard?.poster, longestSide: 400)
            check(orchard?.poster?.scheme == "sftp" && art != nil, "and their poster is shown")
            model.choose(.films)
            await pause(2.5)
            await NetworkTest.photograph(controller.window, "server-library")
            if let orchard { model.lookAtFacts(orchard) }
            let read = FilmServer.received - before
            check(read < 400_000, "for all that, \(read / 1000) KB were read")
            let again = FilmServer.received
            _ = await CardPictures().art("\(orchard?.id ?? 0)", from: orchard?.poster, longestSide: 400)
            check(FilmServer.received == again, "the next time, the poster is here")

            // Playing.
            guard let sea = entry("Saltwater (2019).mkv") else { check(false, "Saltwater is there"); return SelfTest.finish() }
            model.setWatched([sea], true)
            model.play(sea)
            await expect("a film from it plays", within: 15) { (player()?.model.time ?? 0) > 0.4 }
            if let playing = player()?.model {
                let text = playing.subtitleFiles.first { $0.url.pathExtension == "srt" }
                check(text?.origin == .beside, "with the subtitles beside it: “\(text?.name ?? "none")”")
                await expect("a disc's subtitles beside it join them", within: 10) { Set(playing.subtitleFiles.map(\.url.pathExtension)).isSuperset(of: ["sup", "idx", "srt"]) && playing.subtitleTracks.count >= playing.subtitleFiles.count }
                if let text { playing.selectSubtitle(text.id) }
                await expect("and they show", within: 5) { playing.selectedSubtitle == text?.id && !playing.session.subtitleCueTimes().isEmpty }
                if let disc = playing.subtitleFiles.first(where: { $0.url.pathExtension == "sup" }) {
                    playing.selectSubtitle(disc.id)
                    await expect("a disc's too", within: 5) { playing.selectedSubtitle == disc.id && playing.notice == nil }
                }
            }
            await expect("the library knows its length and what's in it now", within: 5) { entry("Saltwater (2019).mkv").map { ($0.duration ?? 0) > 1 && $0.facts != nil } == true }
            await close()
            // How fast films come in from it, for their pages (D102).
            check(entry("Saltwater (2019).mkv").map { $0.quality != nil && model.speed(for: $0) == nil } == true, "its page says how good the file is, and nothing about a speed nobody measured")
            model.noteSpeed(40_000, at: sea.url)
            model.noteSpeed(2_000_000_000, at: sea.url)
            await expect("how fast it came in is kept for its server, but not what a copy on this Mac gives", within: 5) { entry("Late Arrival (2021).mkv") == nil && model.drives.contains { $0.kind == .server && $0.speed == 40_000 } }
            check(entry("Saltwater (2019).mkv").flatMap { model.speed(for: $0) }.map { $0.gives == 40_000 } == true, "and its page says whether that's enough")
            if let first = entry("Lighthouse S01E01.mp4") { model.play(first) }
            await expect("an episode plays", within: 15) { (player()?.model.time ?? 0) > 0.3 }
            check(player()?.model.nextEpisode?.lastPathComponent == "Lighthouse S01E02.mkv", "it knows the next one: \(player()?.model.nextEpisode?.lastPathComponent ?? "none")")
            player()?.model.playNext(from: "the check")
            await expect("which follows in the same window", within: 15) { player()?.model.url.lastPathComponent == "Lighthouse S01E02.mkv" && (player()?.model.time ?? 0) > 0.3 }
            check(player().flatMap { model.entry(at: $0.model.url) }?.id == entry("Lighthouse S01E02.mkv")?.id, "and the library knows which it is")
            await close()

            // Files come, go and move there; one folder can't be looked into for a while.
            await shell("""
            cd '\(shelf)' && cp -p '\(spare)/Late Arrival (2021).mkv' Films/ && rm 'Films/Long Way Home (2024).mp4' && mkdir Films/Sea && mv 'Films/Saltwater (2019).mkv' Films/Sea/ && chmod 000 Locked
            head -c 1000000 '\(spare)/Late Arrival (2021).mkv' > 'Films/Slow Boat (2022).mkv'
            """)
            await comeBack()
            await expect("a new film is found by itself", within: 10) { entry("Late Arrival (2021).mkv") != nil }
            check(entry("Saltwater (2019).mkv").map { $0.id == sea.id && $0.path.hasSuffix("Sea/Saltwater (2019).mkv") && model.isWatched($0) } == true, "one that moved keeps its history")
            check(entry("Long Way Home (2024).mp4")?.missing == true, "one that's gone says so")
            check(entry("Behind (2001).mkv")?.missing == false, "one in a folder that can't be looked into stays")
            check(entry("Slow Boat (2022).mkv") == nil, "one that's still being copied there waits")
            await shell("cat '\(spare)/Late Arrival (2021).mkv' - < /dev/null > '\(shelf)/Films/Slow Boat (2022).mkv'; printf x >> '\(shelf)/Films/Slow Boat (2022).mkv'; chmod 755 '\(shelf)/Locked'")
            await expect("and joins once it's whole", within: 20) { (entry("Slow Boat (2022).mkv")?.size ?? 0) > 1_000_001 }

            // The server is switched off, and on again.
            await shell("touch '\(down)'")
            await hangUp()
            if let nas = drive() { model.lookAgain(nas) }
            await expect("switched off, its films stay and say so", within: 10) { drive()?.connected == false && model.entries.allSatisfy { !$0.connected } && model.message != nil }
            check(model.message?.detail.contains("SFTP connections") == true && drive()?.notHere == "“nas.local” isn’t answering", "in words: \(model.message?.title ?? ""): \(model.message?.detail ?? "")")
            model.message = nil
            await pause(0.6)
            if let film = entry("Late Arrival (2021).mkv") { model.play(film) }
            await expect("playing one says why it can't", within: 5) { model.away?.server != nil }
            await NetworkTest.photograph(sheet(), "server-away")
            if let away = model.away { model.connect(away) }
            await expect("trying again in vain says so", within: 10) { model.connectProblem != nil && !model.connecting }
            await shell("rm '\(down)'")
            if let away = model.away { model.connect(away) }
            await expect("switched on, it's there again and the film plays", within: 15) { drive()?.connected == true && model.away == nil && (player()?.model.time ?? 0) > 0.3 }
            await close()

            // One that wants a password, which the keychain keeps.
            let locked = "sftp://anna@password.test"
            model.addFromServer()
            await expect("the page opens again, empty", within: 5) { model.visiting?.text == "" && sheet() != nil }
            model.visiting?.text = "password.test\(shelf)/Films"
            model.visiting?.user = "anna"
            said = await connect()
            check(said?.contains("asks for a password") == true, "a server that wants a password: \(said ?? "nothing")")
            model.visiting?.password = "not-it"
            said = await connect()
            check(said?.contains("didn’t take that name or password") == true && Passwords.quietly(for: locked) == .none, "a wrong one isn't kept: \(said ?? "nothing")")
            model.visiting?.password = word
            said = await connect()
            check(said == nil && model.visiting?.place != nil, "the right one opens it: \(said ?? "yes")")
            model.visiting?.choose()
            await expect("its films join too", within: 15) { model.visiting == nil && model.entries.filter { $0.drive == "password.test" }.count == 4 }
            check(Passwords.quietly(for: locked) == .password(word), "the keychain has its password")
            let there = ServerAddress(URL(string: locked + "/")!)!
            FilmServer.at(there).forgetPassword()
            await hangUp()
            if let film = entry("Late Arrival (2021).mkv", on: "password.test") { model.play(film) }
            await expect("opened anew, Tunnel takes it from there and the film plays", within: 15) { (player()?.model.time ?? 0) > 0.3 }
            await close()
            // Its password is changed on the server.
            try? (word + "-new").write(toFile: wordFile, atomically: true, encoding: .utf8)
            await hangUp()
            if let film = entry("Late Arrival (2021).mkv", on: "password.test") { model.play(film) }
            await expect("changed on the server, Tunnel asks for the new one", within: 15) { model.visiting != nil && drive("password.test")?.wants?.needsSignIn == true }
            await expect("on a page that says why", within: 5) { sheet() != nil && model.visiting?.problem?.contains("didn’t take") == true }
            await NetworkTest.photograph(sheet(), "server-sign-in")
            await NetworkTest.photograph(controller.window, "server-sidebar")
            model.visiting?.password = word + "-new"
            said = await connect()
            check(said == nil, "it lets Tunnel in again: \(said ?? "yes")")
            await expect("and the film plays", within: 15) { model.visiting == nil && (player()?.model.time ?? 0) > 0.3 && drive("password.test")?.wants == nil }
            check(Passwords.quietly(for: locked) == .password(word + "-new"), "the keychain has the new one")
            await close()

            // An update of Tunnel's: macOS lets nobody read the password without asking the viewer. (A locked keychain does the same.)
            await shell("security lock-keychain '\(chain)'")
            FilmServer.at(there).forgetPassword()
            await hangUp()
            check(Passwords.quietly(for: locked) == .behindAQuestion, "a password macOS won't hand over without a question")
            if let other = drive("password.test") { model.lookAgain(other) }
            await expect("isn't given to the server, and Tunnel asks", within: 10) { model.visiting?.problem?.contains("asks for a password") == true && model.visiting?.isAsking == false }
            await shell("security unlock-keychain -p test '\(chain)'")
            said = await connect()
            await expect("once macOS hands it over, nothing need be typed: \(said ?? "yes")", within: 10) { model.visiting == nil && drive("password.test")?.wants == nil }

            // One that wants a code besides, a new one each time.
            let codes = wordFile + ".code", knocks = wordFile + ".knocks", guarded = "sftp://anna@code.test"
            func knocked() -> Int { ((try? String(contentsOfFile: knocks, encoding: .utf8)) ?? "").count }
            try? "271828".write(toFile: codes, atomically: true, encoding: .utf8)
            model.addFromServer()
            await expect("the page opens for one that wants a code", within: 5) { model.visiting?.text == "" && sheet() != nil }
            model.visiting?.text = "code.test\(shelf)/Shows"
            model.visiting?.user = "anna"
            model.visiting?.password = word + "-new"
            said = await connect()
            check(said?.contains("“Verification code:”") == true && model.visiting?.asks == "Verification code:" && model.visiting?.canConnect == false, "it asks for it, in the server's words: \(said ?? "nothing")")
            await NetworkTest.photograph(sheet(), "server-code-page")
            model.visiting?.code = "000000"
            said = await connect()
            check(said?.contains("didn’t take that password or code") == true && model.visiting?.code == "" && model.visiting?.password == word + "-new" && knocked() == 1, "a wrong one, at the same knock: \(said ?? "nothing")")
            model.visiting?.code = "271828"
            said = await connect()
            check(said == nil && model.visiting?.place != nil && knocked() == 2, "a right one opens it: \(said ?? "yes")")
            model.visiting?.choose()
            await expect("its films join", within: 15) { model.visiting == nil && model.entries.count { $0.drive == "code.test" } == 2 }
            check(Passwords.quietly(for: guarded) == .password(word + "-new"), "the keychain has the password, not the code")
            await hangUp()
            try? "314159".write(toFile: codes, atomically: true, encoding: .utf8)
            await comeBack()
            await expect("its connection gone, it's marked as wanting one", within: 10) { drive("code.test")?.wants?.asks != nil }
            await pause(2)
            check(knocked() == 2 && model.visiting == nil, "and Tunnel doesn't knock there by itself")
            if let one = ServerAddress(URL(string: guarded + "/")!) { check(SFTPServer(one).trouble?.asks == "", "nor when it opens the next time") }
            if let film = entry("Lighthouse S01E01.mp4", on: "code.test") { model.play(film) }
            await expect("playing a film knocks once, and asks for the new code", within: 15) { model.visiting?.asks == "Verification code:" && model.visiting?.isAsking == false && sheet() != nil }
            check(knocked() == 3, "(\(knocked() - 2) knock)")
            model.visiting?.code = "314159"
            said = await connect()
            await expect("with it, the film plays: \(said ?? "yes")", within: 15) { model.visiting == nil && (player()?.model.time ?? 0) > 0.3 && drive("code.test")?.wants == nil && knocked() == 3 }
            await close()
            if let gone = drive("code.test") { model.removeDrive(gone.id) }
            await expect("removed, it's forgotten that it wants one", within: 5) { drive("code.test") == nil && UserDefaults.standard.stringArray(forKey: "serversWithCodes")?.isEmpty != false }

            // A great many folders.
            let began = Date()
            let great = await Task.detached { try? FilmServer.at(ServerAddress(URL(string: "sftp://\(user)@nas.local/")!)!).look(in: spare + "/many", deep: true) }.value
            let took = Date().timeIntervalSince(began)
            check(great?.films.count == 2000 && great?.folders.count == 421 && took < 5, String(format: "%d films in %d folders are listed in %.1f s", great?.films.count ?? 0, great?.folders.count ?? 0, took))

            // Removed.
            let copies = ServerFiles.kept.appendingPathComponent(ServerFiles.name(of: locked))
            check(FileManager.default.fileExists(atPath: copies.path), "copies of its notes are on this Mac")
            var late = 0
            if let gone = drive("password.test") { // (while two looks at it are on their way)
                gone.folders.forEach { model.lookAgain($0) { late += 1 } }
                model.lookAgain(gone) { late += 1 }
                model.removeDrive(gone.id)
            }
            await expect("removed, its films leave the library", within: 5) { drive("password.test") == nil && model.entries.allSatisfy { $0.drive == "nas.local" } }
            await expect("the looks at it that were on their way find nothing to do", within: 10) { late == 2 }
            check(model.visiting == nil && drive("password.test") == nil, "and bring nothing back")
            check(Passwords.quietly(for: locked) == .none && !FileManager.default.fileExists(atPath: copies.path), "and its password and the copies are gone from this Mac")
            check(FileManager.default.fileExists(atPath: shelf + "/Films/Late Arrival (2021).mkv"), "the files are where they were")
            SelfTest.finish()
        }
    }

    private static func print_(_ model: LibraryModel) { print("    \(model.entries.map { "\($0.title)\($0.episode.map { " \($0)" } ?? "")" }.sorted().joined(separator: ", "))") }
}
