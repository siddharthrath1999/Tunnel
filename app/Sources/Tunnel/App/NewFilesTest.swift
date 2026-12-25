// TUNNEL_SELFTEST=library TUNNEL_PROBE=new-files: films that come and go in the library's folders are
// noticed by themselves: copied in, copied slowly, brought in with their folder, moved, thrown away and
// put back, deleted; and with the setting off, not until it's on again. Works while the screen is locked.
import AppKit

@MainActor
enum NewFilesTest {
    static func run(_ controller: LibraryWindowController) {
        let model = controller.model, files = FileManager.default
        let testdata = Bundle.main.bundleURL.deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("testdata")
        let film = testdata.appendingPathComponent("library/Films/Saltwater (2019).mkv").resolvingSymlinksInPath()
        let base = files.temporaryDirectory.appendingPathComponent("tunnel-new-files-\(UUID().uuidString)")
        let folder = base.appendingPathComponent("Films"), aside = base.appendingPathComponent("Aside")
        func at(_ name: String) -> URL { folder.appendingPathComponent(name) }
        /// A film of its own: the same picture, but not the same file to the library.
        func write(_ name: String, in place: URL? = nil, now: Bool = true) throws {
            let url = (place ?? folder).appendingPathComponent(name)
            try files.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            var data = try Data(contentsOf: film)
            data.append(Data("\n\(name)".utf8))
            try data.write(to: url)
            if !now { try files.setAttributes([.modificationDate: Date(timeIntervalSinceNow: -86_400)], ofItemAtPath: url.path) }
        }
        func entry(_ name: String) -> LibraryEntry? { model.entries.first { $0.url.lastPathComponent == name } }
        func pause(_ seconds: Double) async { try? await Task.sleep(nanoseconds: UInt64(seconds * 1e9)) }
        /// Waits for something the library should notice, and says how long it took.
        func expect(_ message: String, within limit: Double = 15, _ happened: () -> Bool) async {
            let started = Date()
            while !happened(), Date().timeIntervalSince(started) < limit { await pause(0.1) }
            SelfTest.check(happened(), message + String(format: " (%.1f s)", Date().timeIntervalSince(started)))
        }
        Task { @MainActor in
            do {
                try write("First (2001).mkv", now: false)
                await pause(1)
                await withCheckedContinuation { done in model.addFolders([folder]) { done.resume() } }
                SelfTest.check(model.films.count == 1, "a folder with one film is added")
                await pause(4) // its own look, on opening, is over

                try write("Été/L’Arrivée (2016).mkv")
                await expect("a film copied into a folder with an accented name appears by itself") { entry("L’Arrivée (2016).mkv")?.duration != nil }

                // A slow copy: half of it, then more every second.
                let whole = try Data(contentsOf: film), slow = at("Slow (2020).mkv")
                files.createFile(atPath: slow.path, contents: whole.prefix(whole.count / 2))
                let handle = try FileHandle(forWritingTo: slow)
                try handle.seekToEnd()
                let rest = whole.suffix(from: whole.count / 2), piece = rest.count / 8 + 1
                var early = false
                for start in stride(from: rest.startIndex, to: rest.endIndex, by: piece) {
                    await pause(1)
                    try handle.write(contentsOf: rest[start..<min(start + piece, rest.endIndex)])
                    early = early || entry("Slow (2020).mkv") != nil
                }
                try handle.close()
                SelfTest.check(!early, "a film still being copied stays out")
                await expect("once it's whole, it's in, with its length") { (entry("Slow (2020).mkv")?.duration ?? 0) > 1 }

                try Data("<movie><title>Slowly</title><year>2020</year></movie>".utf8).write(to: at("Slow (2020).nfo"))
                await expect("a details file put beside it is read") { entry("Slow (2020).mkv")?.title == "Slowly" }

                try write("Brought (1999)/Brought (1999).mkv", in: aside, now: false)
                try files.moveItem(at: aside.appendingPathComponent("Brought (1999)"), to: at("Brought (1999)"))
                await expect("a folder brought in brings its film") { entry("Brought (1999).mkv") != nil }

                let first = entry("First (2001).mkv")?.id
                try files.moveItem(at: at("First (2001).mkv"), to: at("Été/First (2001).mkv"))
                await expect("a film moved to another folder stays the same film, in its new place") {
                    entry("First (2001).mkv").map { $0.id == first && !$0.missing && $0.path.contains("/Été/") } ?? false
                }

                let trash = base.appendingPathComponent(".Trash")
                try files.createDirectory(at: trash, withIntermediateDirectories: true)
                try files.moveItem(at: slow, to: trash.appendingPathComponent(slow.lastPathComponent))
                await expect("a film thrown away is marked missing, not followed into the Trash") { entry("Slow (2020).mkv")?.missing == true }
                try files.moveItem(at: trash.appendingPathComponent(slow.lastPathComponent), to: slow)
                await expect("put back, it's back") { entry("Slow (2020).mkv")?.missing == false }
                try files.removeItem(at: at("Brought (1999)"))
                await expect("a folder deleted leaves its film marked missing") { entry("Brought (1999).mkv")?.missing == true }

                Preferences.shared.lookWhenConnected = false
                try write("Quiet (2005).mkv", now: false)
                await pause(6)
                SelfTest.check(entry("Quiet (2005).mkv") == nil, "with the setting off, nothing is noticed")
                Preferences.shared.lookWhenConnected = true
                await expect("switched on again, what came meanwhile is found") { entry("Quiet (2005).mkv") != nil }
                SelfTest.check(model.entries.count == 5, "every film is listed once (\(model.entries.map { $0.url.lastPathComponent }.sorted().joined(separator: ", ")))")
            } catch { SelfTest.check(false, "the test's files are made: \(error)") }
            try? files.removeItem(at: base)
            SelfTest.finish()
        }
    }
}
