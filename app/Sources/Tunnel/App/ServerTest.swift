// TUNNEL_SELFTEST=library TUNNEL_PROBE=servers: films on an SFTP server (D95), through the Open Web Link window, from
// macOS's own SSH server, which scripts/check-servers.sh starts for this Mac alone, with keys made for the occasion.
// TUNNEL_SERVER is its address up to the films' folder. A stand-in for ssh plays a server that wants a password.
import AppKit

@MainActor
enum ServerTest {
    private nonisolated static let given = ProcessInfo.processInfo.environment

    /// Something done to this copy's own ssh, as a connection would suffer it.
    private static func toSSH(_ signal: String) async {
        let tool = Process()
        tool.executableURL = URL(filePath: "/usr/bin/pkill")
        tool.arguments = ["-" + signal, "-P", "\(getpid())", "-x", "ssh"]
        try? tool.run()
        while tool.isRunning { await NetworkTest.pause(0.02) }
    }

    /// Whether a word is on any command line, or in any program's surroundings, that the viewer's other programs could look at.
    private static func isInSight(_ word: String) async -> Bool {
        let tool = Process(), out = Pipe()
        tool.executableURL = URL(filePath: "/bin/ps")
        tool.arguments = ["-axEww", "-o", "command"]
        tool.standardOutput = out
        try? tool.run()
        let all = await Task.detached { (try? out.fileHandleForReading.readToEnd()) ?? Data() }.value
        return String(decoding: all, as: UTF8.self).contains(word)
    }

    static func run() {
        guard let app = NSApp.delegate as? AppDelegate, let server = given["TUNNEL_SERVER"], let print = given["TUNNEL_PRINT"], let folder = given["TUNNEL_FILMS"],
              let password = given["TUNNEL_PASS_FILE"].flatMap({ try? String(contentsOfFile: $0, encoding: .utf8) }) else { fatalError("run it with scripts/check-servers.sh") }
        func check(_ passed: Bool, _ message: String) { SelfTest.check(passed, message) }
        func player() -> PlayerWindowController? { NSApp.windows.filter(\.isVisible).compactMap { $0.windowController as? PlayerWindowController }.first }
        let pause = NetworkTest.pause
        func expect(_ message: String, within limit: Double, _ happened: () -> Bool) async { await NetworkTest.expect(message, within: limit, happened) }
        var opener: LinkOpener? { app.openLink?.opener }

        /// Pastes an address into the window and presses Play; what the window then says, or nil once the film plays.
        func paste(_ link: String? = nil, user: String? = nil, password: String = "") async -> String? {
            if app.openLink?.window?.isVisible != true { app.openWebLink(nil) }
            guard let opener else { return "no window" }
            if let link { opener.text = link }
            if let user { (opener.user, opener.password) = (user, password) }
            opener.open()
            for _ in 0..<800 where opener.asking != nil { await pause(0.05) }
            return opener.asking != nil ? "still asking" : opener.problem
        }
        func close() async {
            player()?.close()
            for _ in 0..<40 where player() != nil { await pause(0.05) }
        }

        Task { @MainActor in
            try? FileManager.default.removeItem(at: SFTPServer.known) // (another run's, in the folder for temporary files)
            // Addresses.
            func reads(_ text: String) -> ServerAddress? { (try? WebLink.read(text)).flatMap { try? WebLink.onServer($0.url, user: "anna") }.flatMap(ServerAddress.init) }
            check(reads("sftp://nas.local/a.mkv")?.host == "nas.local" && reads("sftp://nas:2222/a.mkv")?.port == 2222, "it reads a server's address")
            check(["sftp://-oProxyCommand=x/a.mkv", "sftp://a;b/a.mkv", "sftp://a%20b/a.mkv", "sftp://$(x)/a.mkv", "sftp://nas"].allSatisfy { reads($0) == nil }, "nothing in an address can be taken for an order to ssh")
            check(URL(string: "sftp://a@b/~/Films/x.mkv").map(ServerAddress.path) == "Films/x.mkv" && URL(string: "sftp://a@b/Films/a%20b.mkv").map(ServerAddress.path) == "/Films/a b.mkv", "it reads a film's path")

            let film = "Tears%20of%20Steel%20(2012).mp4", link = "sftp://\(server)/\(film)"
            let bare = link.replacing(#/\/\/[^@\/]*@/#, with: "//")
            var said = await paste(bare)
            check(said?.contains("asks for a name") == true && opener?.asksForSignIn == true, "without a name, it asks for one: \(said ?? "it played")")
            opener?.text = ""

            // A server nobody has met.
            let started = Date()
            said = await paste(link)
            check(said?.contains(print) == true && opener?.fingerprint == print, "a server it hasn't met is asked about, by its fingerprint")
            check(player() == nil, "nothing plays from it until then")
            await NetworkTest.photograph(app.openLink?.window, "server-unknown")
            said = await paste()
            check(said == nil && player() != nil, String(format: "trusted, it plays, %.1f s after it was pasted: ", Date().timeIntervalSince(started)) + (said ?? "“\(player()?.window?.title ?? "")”"))
            if let model = player()?.model {
                await expect("the picture moves", within: 10) { model.time > 0.5 }
                for part in [0.5, 0.1, 0.8] {
                    let place = model.duration * part, began = Date()
                    model.seek(to: place)
                    await expect("a jump to \(Int(place)) s lands", within: 8) { model.time > place + 0.2 && !model.loading }
                    Swift.print(String(format: "    after %.1f s", Date().timeIntervalSince(began)))
                }
                // Its connection breaks off, and falls silent.
                let place = model.duration * 0.3
                model.seek(to: place)
                await toSSH("KILL")
                await expect("the connection breaks off as it jumps, and it plays on by itself", within: 15) { model.time > place + 1 && !model.loading }
            }
            await close()
            // (Opened anew, for it has read nearly all of the film by now.)
            said = await paste(link)
            await toSSH("STOP")
            if let model = player()?.model {
                let far = model.duration * 0.9
                model.seek(to: far)
                await pause(4)
                check(model.time < far + 1 && model.loading, "a server that falls silent keeps it waiting")
                await toSSH("CONT")
                await expect("and it plays on when the server is back", within: 15) { model.time > far + 1 && !model.loading }
            } else { check(false, "it opens again: \(said ?? "")") }
            await close()
            said = await paste(link)
            check(said == nil && player() != nil, "the next time it plays at once: \(said ?? "yes")")
            await close()

            // What it reads is what's there, wherever it looks.
            let same = await Task.detached { () -> (Bool, String) in
                do {
                    let found = try ServerFilm.meet(link), reader = found.server.reader(of: found), file = try FileHandle(forReadingFrom: URL(filePath: folder + "/" + film.removingPercentEncoding!))
                    var there = [UInt8](repeating: 0, count: 300_000), places: [Int64] = [0, 1, 32_767, 32_768, found.size - 300_000]
                    for _ in 0..<40 { places.append(Int64.random(in: 0...(found.size - 300_000))) }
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
            check(same.0, "45 pieces of the film are the same as on the disk (\(same.1))")

            // What can go wrong, in words.
            for (address, words, what) in [("sftp://\(server)/Nothing.mkv", "no such file", "a file that isn't there"), ("sftp://\(server)", "That’s a folder", "a folder"),
                                           (link.replacing(":2299", with: ":2297"), "doesn’t take SFTP", "a computer that isn't a server"),
                                           (link.replacing("127.0.0.1:2299", with: "nobody.invalid"), "There’s no server called", "a name that nobody has")] {
                let said = await paste(address)
                check(said?.contains(words) == true && player() == nil && opener?.fingerprint == nil, "\(what): \(said ?? "it played")")
            }

            // Another server than last time: it says so, and connects only once the viewer has said that's right.
            let other = link.replacing("127.0.0.1:2299", with: "changed"), fresh = given["TUNNEL_OTHER_PRINT"]
            said = await paste(other)
            check(said?.contains("fingerprint has changed") == true && player() == nil && opener?.isAnother == true && opener?.fingerprint == fresh, "a server that isn't the one it was: \(said ?? "it played")")
            await NetworkTest.photograph(app.openLink?.window, "server-changed")
            said = await paste()
            check(said == nil && player() != nil, "trusted by the viewer, it plays: \(said ?? "yes")")
            await close()
            let known = (try? String(contentsOf: SFTPServer.known, encoding: .utf8))?.split(separator: "\n").count
            check(known == 1, "and only its new fingerprint is known (\(known ?? 0))")

            // A password.
            let locked = link.replacing("127.0.0.1:2299", with: "password.test")
            said = await paste(locked)
            check(said?.contains("asks for a password") == true && opener?.asksForSignIn == true, "a server that wants a password: \(said ?? "it played")")
            check(opener?.user.isEmpty == false, "with the name from its address filled in")
            await NetworkTest.photograph(app.openLink?.window, "server-password")
            said = await paste(user: "anna", password: "not-it")
            check(said?.contains("didn’t take that name or password") == true && opener?.asksForSignIn == true, "a wrong one: \(said ?? "it played")")
            said = await paste(user: "anna", password: password)
            check(said == nil && player() != nil, "the right one plays: \(said ?? "yes")")
            let seen = await isInSight(password)
            check(!seen, "the password is on no command line and in no program's surroundings")
            check(app.openLink?.opener.password.isEmpty == true, "and the window forgets it")
            await close()

            // A code besides, which only the viewer has.
            let guarded = link.replacing("127.0.0.1:2299", with: "code.test"), fresh_ = given["TUNNEL_PASS_FILE"]! + ".code"
            try? "271828".write(toFile: fresh_, atomically: true, encoding: .utf8)
            said = await paste(guarded, user: "anna", password: password)
            check(said?.contains("asks for a password") == true, "a server that wants a code too asks for the password first: \(said ?? "it played")")
            said = await paste(user: "anna", password: password)
            check(said?.contains("“Verification code:”") == true && opener?.asks == "Verification code:" && opener?.canOpen == false, "then for the code, in its own words: \(said ?? "it played")")
            await NetworkTest.photograph(app.openLink?.window, "server-code")
            opener?.code = "271828"
            said = await paste()
            check(said == nil && player() != nil, "with it, the film plays: \(said ?? "yes")")
            check(app.openLink?.opener.code.isEmpty == true, "and the window forgets it")
            await close()
            let left = ((try? FileManager.default.contentsOfDirectory(atPath: NSTemporaryDirectory())) ?? []).filter { $0.hasPrefix("tunnel.\(getpid()).") }
            await pause(21)
            let after = ((try? FileManager.default.contentsOfDirectory(atPath: NSTemporaryDirectory())) ?? []).filter { left.contains($0) }
            check(left.count > 1 && after.count == 1, "a while after the film, it hangs up and tidies away its folders, but for the one that would want another code (\(left.count) before, \(after.count) now)")
            said = await paste(guarded.replacing(#/\/\/.*?@/#, with: "//anna@", maxReplacements: 1))
            check(said == nil && player() != nil, "from which the next film plays without one: \(said ?? "yes")")
            await close()
            SelfTest.finish()
        }
    }
}
