// TUNNEL_PROBE=network (a film) and TUNNEL_SELFTEST=library TUNNEL_PROBE=network-library: a film, and
// a library folder, on a pretend network drive that is slow, stops answering, fails and goes away.
// scripts/check-network.sh runs both, and says where that drive is in TUNNEL_NAS:
// "<port>|<where it's mounted>|<the folder it serves>|<its name>".
import AppKit

@MainActor
enum NetworkTest {
    private struct Nas: Sendable {
        let port: Int, mount: String, served: URL, share: String

        init() {
            let parts = (ProcessInfo.processInfo.environment["TUNNEL_NAS"] ?? "").split(separator: "|").map(String.init)
            guard parts.count == 4, let port = Int(parts[0]) else { fatalError("run it with scripts/check-network.sh") }
            (self.port, mount, served, share) = (port, parts[1], URL(filePath: parts[2], directoryHint: .isDirectory), parts[3])
        }

        @discardableResult func shell(_ script: String) -> Int32 {
            let process = Process()
            process.executableURL = URL(filePath: "/bin/bash")
            process.arguments = ["-c", script]
            process.standardOutput = FileHandle.nullDevice
            guard (try? process.run()) != nil else { return -1 }
            process.waitUntilExit()
            return process.terminationStatus
        }
        /// "stall", "go", "fail" or "speed 200" to the pretend drive.
        func tell(_ word: String) async {
            await Task.detached { _ = shell("exec 3<>/dev/tcp/127.0.0.1/\(port + 1); echo '\(word)' >&3; cat <&3") }.value
        }
        func connect() -> Int32 {
            shell("mount_nfs -o vers=3,tcp,nolocks,rdonly,soft,intr,port=\(port),mountport=\(port),acdirmin=1,acdirmax=1 localhost:/\(share) '\(mount)'") == 0 ? 0 : EHOSTUNREACH
        }
        func disconnect() async { await Task.detached { _ = shell("umount -f '\(mount)'") }.value }
    }

    /// The longest the app stood still: nothing on the main thread may wait for a drive.
    private static var longestStop = 0.0
    private static func watchMainThread() {
        var last = Date()
        let timer = Timer(timeInterval: 0.02, repeats: true) { _ in
            MainActor.assumeIsolated {
                longestStop = max(longestStop, Date().timeIntervalSince(last))
                last = Date()
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        // What it was waiting for, for whoever has to mend it: TUNNEL_STUCK is a folder for macOS's samples.
        guard let folder = ProcessInfo.processInfo.environment["TUNNEL_STUCK"] else { return }
        Thread.detachNewThread {
            for number in 0..<20 {
                while true {
                    let answered = DispatchSemaphore(value: 0)
                    DispatchQueue.main.async { answered.signal() }
                    if answered.wait(timeout: .now() + 0.5) == .timedOut { break }
                    Thread.sleep(forTimeInterval: 0.05)
                }
                let sample = Process()
                sample.executableURL = URL(filePath: "/usr/bin/sample")
                sample.arguments = ["\(getpid())", "1", "-file", "\(folder)/stuck-\(number).txt"]
                (sample.standardOutput, sample.standardError) = (FileHandle.nullDevice, FileHandle.nullDevice)
                try? sample.run()
                sample.waitUntilExit()
            }
        }
    }
    private static func stoodStill() -> Double { defer { longestStop = 0 }; return longestStop }

    static func pause(_ seconds: Double) async { try? await Task.sleep(for: .seconds(seconds)) }
    @discardableResult static func expect(_ message: String, within limit: Double, _ happened: () -> Bool) async -> Double {
        let started = Date()
        while !happened(), Date().timeIntervalSince(started) < limit { await pause(0.05) }
        let took = Date().timeIntervalSince(started)
        SelfTest.check(happened(), message + String(format: " (%.1f s)", took))
        return took
    }

    /// A picture of a window, for whoever wants to look at it: TUNNEL_LOOK is a folder.
    static func picture(of window: NSWindow?, _ name: String) {
        guard let folder = ProcessInfo.processInfo.environment["TUNNEL_LOOK"], let view = window?.contentView,
              let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
        view.cacheDisplay(in: view.bounds, to: bitmap)
        try? bitmap.representation(using: .png, properties: [:])?.write(to: URL(filePath: folder).appending(path: name + ".png"))
    }

    /// The same, as it really is on screen (a sheet, or a sidebar, can't draw itself): with TUNNEL_BEHIND=1.
    static func photograph(_ window: NSWindow?, _ name: String) async {
        guard let look = ProcessInfo.processInfo.environment["TUNNEL_LOOK"], let number = window?.windowNumber else { return }
        await pause(0.5)
        await Task.detached {
            let shot = Process()
            shot.executableURL = URL(filePath: "/usr/sbin/screencapture")
            shot.arguments = ["-x", "-o", "-l", "\(number)", "\(look)/\(name).png"]
            if (try? shot.run()) != nil { shot.waitUntilExit() }
        }.value
    }

    // MARK: Playing

    static func play(_ player: PlayerWindowController) async {
        let nas = Nas(), model = player.model
        /// Plays on by itself, from where it was: the clock moves and nothing is said on screen.
        func isGoingOn(from time: Double) -> Bool { model.isPlaying && !model.loading && model.notice == nil && model.time > time + 1 && model.time < time + 15 }
        NetworkConnection.standIn = { _ in nas.connect() }
        watchMainThread()
        SelfTest.check(model.session.drive?.network != nil, "the film is on a network drive, “\(model.session.drive?.name ?? "")”, \(model.session.drive?.uuid ?? "")")
        if !model.isPlaying { model.togglePlay() }
        await pause(4)
        _ = stoodStill() // (opening its window)

        var start = model.time
        await nas.tell("stall")
        await pause(5)
        SelfTest.check(model.time - start > 4.5 && !model.loading, String(format: "Wi-Fi that pauses for 5 s isn't noticed: the film played %.1f s", model.time - start))
        await nas.tell("go")

        await nas.tell("stall")
        model.seek(to: 250)
        await expect("a jump to where nothing's read yet shows the loading light", within: 4) { model.loading }
        start = model.time
        await expect("after a while it says which drive isn't answering", within: 25) { model.notice?.title.contains("isn’t answering") == true }
        SelfTest.check(model.isPlaying && model.time - start < 0.5, "the film waits there, still playing to the viewer")
        await nas.tell("go")
        await expect("the drive answers: it goes on by itself, from there", within: 12) { isGoingOn(from: 250) }

        await nas.tell("fail")
        model.seek(to: 480)
        await pause(5)
        SelfTest.check(model.loading && !model.ended, "reads that fail aren't the end of the film")
        await nas.tell("go")
        await expect("they work again: it goes on by itself", within: 15) { isGoingOn(from: 480) }

        await nas.disconnect()
        await pause(1.5)
        SelfTest.check(model.notice == nil && model.isPlaying, "the drive goes away: what's read ahead still plays")
        start = 690
        model.seek(to: start)
        await expect("where nothing's left, it says the drive was disconnected, or it's back already", within: 15) {
            model.notice?.title.contains("disconnected") == true || isGoingOn(from: start)
        }
        await expect("Tunnel connects to it again by itself, and carries on", within: 20) { isGoingOn(from: start) }

        await nas.tell("speed 250") // the film takes 340 KB a second
        model.seek(to: 60)
        await expect("on a network too slow for the film it still starts, once enough is there", within: 20) { model.time > 61 && model.isPlaying && !model.loading }
        let shown = model.time
        await pause(8)
        SelfTest.check(model.time > shown + 2 && !model.ended, String(format: "and plays on in turns with waiting: %.1f s in 8 s", model.time - shown))
        await nas.tell("speed 0")
        await expect("fast again, it plays without waiting", within: 10) { !model.loading && !model.session.isWaitingForDrive && model.time > 62 }

        let still = stoodStill()
        SelfTest.check(still < 0.35, String(format: "through all of it the window never stood still: %.2f s at most", still))
        SelfTest.finish()
    }

    // MARK: The library

    static func library(_ controller: LibraryWindowController) {
        let nas = Nas(), model = controller.model
        func entry(_ name: String) -> LibraryEntry? { model.entries.first { $0.url.lastPathComponent == name } }
        func films() -> [NSWindow] { NSApp.windows.filter { $0.isVisible && $0.windowController is PlayerWindowController } }
        Task { @MainActor in
            for (from, kind, address) in [("//anna@NAS._smb._tcp.local/Films", "smbfs", "smb://nas/films"), ("//192.168.1.9/My%20Films", "smbfs", "smb://192.168.1.9/my%20films"),
                                          ("//WORK;anna@nas.local:4450/Films", "smbfs", "smb://nas.local:4450/films"), ("nas.local:/volume1/Films", "nfs", "nfs://nas/volume1/Films"),
                                          ("https://anna@Cloud.example/dav/", "webdav", "https://cloud.example/dav")] {
                let read = NetworkDrive.read(from, kind: kind).address
                SelfTest.check(read == address, "“\(from)” is known as \(read)")
            }
            for (text, address) in [("nas.local", "smb://nas.local"), ("\\\\NAS\\My Films", "smb://NAS/My%20Films"), ("192.168.1.20/Films ", "smb://192.168.1.20/Films"),
                                    ("smb://anna:secret@nas/Films", "smb://anna@nas/Films"), ("nfs://nas/volume1", "nfs://nas/volume1"), ("https://nas/film.mkv", nil), ("sftp://nas", nil), ("my nas", nil), ("", nil)] {
                let read = Result { try ShareAddress.read(text) }
                let said = if case .failure(let problem) = read { (problem as? WebProblem)?.words ?? "" } else { "" }
                SelfTest.check((try? read.get())?.absoluteString == address, "“\(text)” leads to \((try? read.get())?.absoluteString ?? "nothing: " + said)")
            }
            SelfTest.check(ShareAddress.found("Anna’s NAS")?.absoluteString == "smb://Anna%E2%80%99s%20NAS._smb._tcp.local", "one found by name: \(ShareAddress.found("Anna’s NAS")?.absoluteString ?? "nothing")")
            await expect("nothing's added yet", within: 5) { model.drives.isEmpty }
            await pause(1)
            picture(of: controller.window, "welcome")
            watchMainThread()

            // File > Connect to a NAS or Shared Folder…: the page, a server that's off, and the folder.
            final class Asked: @unchecked Sendable { var links: [String] = [] }
            let folder = URL(filePath: nas.mount, directoryHint: .isDirectory), asked = Asked()
            ServerConnector.standIn = ["Living Room NAS", "Studio"]
            NetworkConnection.standIn = { link in asked.links.append(link); return EHOSTUNREACH }
            var offered: URL?
            LibraryModel.chooserStandIn = { start in offered = start; return [folder] }
            (NSApp.delegate as? AppDelegate)?.connectToServer(nil)
            await expect("its page opens, with the servers on the network", within: 5) { model.connector?.found == ["Living Room NAS", "Studio"] && controller.window?.attachedSheet != nil }
            model.connector?.connect(to: "Living Room NAS")
            await expect("one that doesn't answer: it says so", within: 5) { model.connector?.problem?.contains("“Living Room NAS” didn’t answer") == true && model.connector?.asking == nil }
            await photograph(controller.window?.attachedSheet, "nas")
            SelfTest.check(asked.links == ["smb://Living%20Room%20NAS._smb._tcp.local"] && offered == nil, "macOS was asked for \(asked.links)")
            NetworkConnection.standIn = { _ in ECANCELED }
            model.connector?.connect(to: "Studio")
            await expect("Cancel in macOS's own window: the page stays, and says nothing", within: 5) { model.connector?.asking == nil && model.connector?.problem == nil }
            SelfTest.check(model.askingForServer && offered == nil, "(it's still open)")
            NetworkConnection.standIn = { _ in EAUTH }
            model.connector?.connect(to: "Studio")
            await expect("a password it doesn't take: it says so, and doesn't send anyone to Finder", within: 5) { model.connector?.problem == "“Studio” didn’t take the name or password." }
            NetworkConnection.standIn = { _ in EEXIST }
            let elsewhere = await withCheckedContinuation { done in
                NetworkConnection.open(URL(string: "smb://10.0.0.9")!, name: "10.0.0.9") { problem, places in done.resume(returning: (problem, places)) }
            }
            SelfTest.check(elsewhere.0 == nil && elsewhere.1 == ["/Volumes"], "one connected already by another address is looked for among the drives: \(elsewhere)")
            // (This one is connected: scripts/check-network.sh did it.)
            model.connector?.text = "nfs://localhost/\(nas.share)"
            model.connector?.connectToTyped()
            await expect("connected, the page closes and the viewer chooses a folder there: \(nas.mount)", within: 8) { offered?.path == folder.path && !model.askingForServer }
            await expect("which joins the library", within: 20) { model.drives.contains(where: \.isNetwork) && model.activity == nil && !model.entries.isEmpty }
            (ServerConnector.standIn, LibraryModel.chooserStandIn, NetworkConnection.standIn) = (nil, nil, nil)
            await photograph(controller.window, "added")
            let drive = model.drives.first { $0.isNetwork }
            SelfTest.check(drive?.connected == true && drive?.name == "Films" && entry("Tears of Steel (2012).mp4")?.duration != nil,
                           "a whole network drive is added, with its films: “\(drive?.name ?? "none")”, \(model.films.count)")
            await pause(4)

            try? FileManager.default.copyItem(at: nas.served.deletingLastPathComponent().appending(path: "Late Arrival (2021).mkv"), to: nas.served.appending(path: "Late Arrival (2021).mkv"))
            await pause(6) // (macOS keeps a folder's list for a few seconds)
            NotificationCenter.default.post(name: NSApplication.didBecomeActiveNotification, object: NSApp)
            await expect("a film another computer put there is found when Tunnel comes to the front", within: 15) { entry("Late Arrival (2021).mkv")?.duration != nil }

            await nas.tell("stall")
            guard let film = entry("Tears of Steel (2012).mp4") else { return SelfTest.finish() }
            _ = stoodStill()
            model.play(film)
            await expect("a drive that's asleep: a small window says what Tunnel waits for", within: 4) { NSApp.windows.contains { $0.isVisible && $0 is NSPanel && $0.styleMask.contains(.utilityWindow) } }
            await pause(3)
            picture(of: NSApp.windows.first { $0.isVisible && $0 is NSPanel && $0.styleMask.contains(.utilityWindow) }, "waiting")
            if let way = (NSApp.delegate as? AppDelegate)?.windowOnTheWay, let panel = NetworkOpening.saying(film.url)?.window {
                await photograph(way, "opening")
                SelfTest.check(panel.parent === way && abs(panel.frame.midX - way.frame.midX) < 2 && panel.frame.maxY < way.frame.midY - 10,
                               "it lies in the film's window, under the light (\(Int(panel.frame.maxY - way.frame.minY)) of \(Int(way.frame.height)) points up)")
            } else { SelfTest.check(false, "the film's window is there meanwhile") }
            SelfTest.check(films().isEmpty && stoodStill() < 0.35, "and the library still works meanwhile")
            await nas.tell("go")
            await expect("it wakes up: the film plays", within: 15) { !films().isEmpty }
            await pause(1)
            weak let session = (films().first?.windowController as? PlayerWindowController)?.model.session
            SelfTest.check(session != nil, "it's open")
            films().forEach { $0.close() }
            await expect("its window closes: Tunnel lets go of the film", within: 5) { session == nil }

            await nas.disconnect()
            await expect("disconnected, its films stay and say so", within: 5) { entry(film.url.lastPathComponent)?.connected == false }
            model.play(film)
            await expect("playing one offers to connect: \(model.away?.headline ?? "")", within: 5) { model.away?.network != nil }
            print("self-test: the page says “\(model.away?.headline ?? "")” and “\(model.away?.facts ?? "")”")
            NetworkConnection.standIn = { _ in EHOSTUNREACH }
            if let away = model.away { model.connect(away) }
            await expect("when that fails, it says why", within: 5) { model.connectProblem?.contains("didn’t answer") == true && !model.connecting }
            await pause(0.5)
            picture(of: controller.window?.attachedSheet, "connect")
            picture(of: controller.window, "library")
            NetworkConnection.standIn = { _ in nas.connect() }
            if let away = model.away { model.connect(away) }
            await expect("connected, the film plays", within: 15) { !films().isEmpty && model.away == nil }
            await pause(1)
            films().forEach { $0.close() }
            NetworkConnection.standIn = nil
            await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
                NetworkConnection.connect(to: "nfs://127.0.0.1:1/Nowhere", name: "Nowhere", quietly: true) { problem in
                    SelfTest.check(problem != nil, "macOS's own connecting, to a server that isn't there: “\(problem ?? "nothing")”")
                    done.resume()
                }
            }
            let still = stoodStill()
            SelfTest.check(still < 1.2, String(format: "the library never stood still, but to open the films' windows: %.2f s at most", still))
            SelfTest.finish()
        }
    }
}
