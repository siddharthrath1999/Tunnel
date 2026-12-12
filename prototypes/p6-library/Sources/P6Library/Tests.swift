// The scripted check for prototype 6. Drives are disk images made with
// hdiutil; "unplugging" is a forced detach, which is what a pulled cable looks
// like to apps. Everything lives in testdata/p6.
import CTunnel
import Foundation

/// Runs a tool; returns its exit status and everything it printed.
@discardableResult
func shell(_ tool: String, _ args: [String]) -> (status: Int32, output: String) {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: tool)
    process.arguments = args
    let pipe = Pipe()
    process.standardOutput = pipe
    process.standardError = pipe
    do { try process.run() } catch { return (-1, "\(error)") }
    let data = pipe.fileHandleForReading.readDataToEndOfFile()
    process.waitUntilExit()
    return (process.terminationStatus, String(decoding: data, as: UTF8.self))
}

/// A drive made from a disk image, found by its ID wherever it's mounted.
struct TestDrive {
    let image: URL
    var uuid = ""
    var mount: URL? { Volume.all().first { $0.uuid == uuid }?.url }

    @discardableResult
    mutating func attach() -> URL? {
        let result = shell("/usr/bin/hdiutil", ["attach", "-plist", "-nobrowse", "-noverify", image.path])
        guard let plist = try? PropertyListSerialization.propertyList(from: Data(result.output.utf8), format: nil) as? [String: Any],
              let entities = plist["system-entities"] as? [[String: Any]],
              let mountPoint = entities.compactMap({ $0["mount-point"] as? String }).first else { return nil }
        let url = URL(fileURLWithPath: mountPoint)
        try? Data().write(to: url.appendingPathComponent(".metadata_never_index")) // keep Spotlight off
        uuid = Volume(url: url)?.uuid ?? ""
        return url
    }

    @discardableResult
    func detach(force: Bool) -> (status: Int32, output: String) {
        guard let mount else { return (0, "not mounted") }
        return shell("/usr/bin/hdiutil", force ? ["detach", "-force", mount.path] : ["detach", mount.path])
    }

    func rename(to name: String) -> Bool {
        guard let mount else { return false }
        return shell("/usr/sbin/diskutil", ["rename", mount.path, name]).status == 0
    }
}

final class Suite {
    let repo: URL
    let dir: URL
    var passed = 0, failed = 0
    /// The item count after each step: it must never go down.
    var counts: [Int] = []

    init(repo: URL) {
        self.repo = repo
        dir = repo.appendingPathComponent("testdata/p6")
    }

    func check(_ ok: Bool, _ text: String) {
        if ok { passed += 1 } else { failed += 1 }
        print("  \(ok ? "PASS" : "FAIL")  \(text)")
    }

    func say(_ text: String) { print("  ·     \(text)") }

    func makeDrive(_ file: String, name: String, format: String, megabytes: Int, files: [(String, String)]) -> TestDrive? {
        let image = dir.appendingPathComponent(file)
        guard shell("/usr/bin/hdiutil", ["create", "-quiet", "-ov", "-size", "\(megabytes)m", "-fs", format, "-volname", name, image.path]).status == 0 else {
            print("  can't make \(file)"); return nil
        }
        var drive = TestDrive(image: image)
        guard let mount = drive.attach() else { print("  can't attach \(file)"); return nil }
        for (source, destination) in files {
            let target = mount.appendingPathComponent(destination)
            try? FileManager.default.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
            guard var data = FileManager.default.contents(atPath: repo.appendingPathComponent("testdata/\(source)").path) else {
                print("  missing testdata/\(source): run scripts/make-audio-clips.sh and the HDR clip script first"); return nil
            }
            data.append(Data(destination.utf8)) // every copy different, as real files are
            FileManager.default.createFile(atPath: target.path, contents: data)
        }
        return drive
    }

    /// Detaches every disk image from earlier runs.
    func detachLeftovers() {
        let info = shell("/usr/bin/hdiutil", ["info", "-plist"]).output
        guard let plist = try? PropertyListSerialization.propertyList(from: Data(info.utf8), format: nil) as? [String: Any],
              let images = plist["images"] as? [[String: Any]] else { return }
        for image in images where (image["image-path"] as? String)?.hasPrefix(dir.path + "/drive-") == true {
            // The whole disk (/dev/diskN) has the shortest name; detaching it detaches the rest.
            let devices = (image["system-entities"] as? [[String: Any]] ?? []).compactMap { $0["dev-entry"] as? String }
            if let disk = devices.min(by: { $0.count < $1.count }) { shell("/usr/bin/hdiutil", ["detach", "-force", disk]) }
        }
    }
}

/// Plays a file through the engine the way the player reads it, until a read
/// fails or the file ends. Returns the result code, the last position read,
/// and when the read failed.
func readLikeThePlayer(_ path: String, pausePerPacket: TimeInterval) -> (rc: Int32, position: Double, failedAt: Date) {
    var handle: OpaquePointer?
    guard tn_demuxer_open(path, &handle) == 0, let handle else { return (-1, 0, Date()) }
    defer { tn_demuxer_close(handle) }
    var info = TNStreamInfo()
    tn_demuxer_stream_info(handle, 0, &info)
    var packet = TNPacket()
    var position = 0.0
    while true {
        let rc = tn_demuxer_read(handle, &packet)
        if rc != 0 { return (rc, position, Date()) }
        if packet.stream_index == 0, packet.pts != Int64.min, info.time_base_den > 0 {
            position = Double(packet.pts) * Double(info.time_base_num) / Double(info.time_base_den)
        }
        Thread.sleep(forTimeInterval: pausePerPacket)
    }
}

/// Runs the test player on `path` while `during` acts on the drive; returns its output.
func runPlayer(_ suite: Suite, _ path: String, extra: [String], during: () -> Void) -> String {
    let player = suite.repo.appendingPathComponent("prototypes/p1-player/.build/release/P1Player").path
    let process = Process()
    process.executableURL = URL(fileURLWithPath: player)
    process.arguments = [path, "--measure", "12"] + extra
    let pipe = Pipe()
    process.standardOutput = pipe
    process.standardError = pipe
    var output = Data()
    let reader = Thread { output = pipe.fileHandleForReading.readDataToEndOfFile() }
    do { try process.run() } catch { return "can't start the player: \(error)" }
    reader.start()
    during()
    process.waitUntilExit()
    while !reader.isFinished { Thread.sleep(forTimeInterval: 0.05) }
    return String(decoding: output, as: UTF8.self)
}

func firstMatch(_ pattern: String, in text: String) -> String? {
    guard let range = text.range(of: pattern, options: .regularExpression) else { return nil }
    return String(text[range])
}

func runTests(repo: URL) -> Int32 {
    let suite = Suite(repo: repo)
    try? FileManager.default.createDirectory(at: suite.dir, withIntermediateDirectories: true)
    suite.detachLeftovers()
    // The throwaway test library goes in the Mac's temporary folder: Google Drive
    // backs up this disk and kept changing the file underneath SQLite (the
    // real library lives in Application Support, which it doesn't back up).
    let databasePath = FileManager.default.temporaryDirectory.appendingPathComponent("tunnel-p6-test-library.sqlite").path
    for suffix in ["", "-wal", "-shm"] { try? FileManager.default.removeItem(atPath: databasePath + suffix) }
    guard let library = try? Library(path: databasePath) else { print("can't make the test library"); return 1 }
    var eventsShown = 0
    func showEvents() {
        for event in library.events.dropFirst(eventsShown) { suite.say(event) }
        eventsShown = library.events.count
    }
    func folderID(_ drive: TestDrive) -> Int64 {
        (try? library.store.rows("SELECT f.id FROM folders f JOIN drives d ON d.id = f.drive_id WHERE d.uuid = ?", drive.uuid).first?[0] as? Int64) ?? -1
    }
    func words(_ id: Int64?) -> String {
        guard let id else { return "(no such item)" }
        switch try? library.locate(id) {
        case .ready(let url): return "ready at \(url.path)"
        case .driveAway(let text), .missing(let text): return text
        case nil: return "(error)"
        }
    }
    func count() -> Int { (try? library.itemCount()) ?? -1 }

    // 1. Three drives, three formats.
    print("\n1. Three drives in three formats are added to the library")
    guard var a = suite.makeDrive("drive-a.dmg", name: "Tunnel A", format: "APFS", megabytes: 200, files: [
            ("p4-opus-71-voice.mkv", "Movies/Film One (2024)/Film One.mkv"),
            ("p4-flac-71-voice.mkv", "Movies/Film Two (2025)/Film Two.mkv"),
            ("p4-aac-71-voice.mkv", "TV/Show/Season 01/Show S01E01.mkv"),
            ("p4-ac3-51-voice.mkv", "TV/Show/Season 01/Show S01E02.mkv"),
            ("p4-eac3-51-voice.mkv", "TV/Show/Season 01/Show S01E03.mkv")]),
          var b = suite.makeDrive("drive-b.dmg", name: "Tunnel B", format: "ExFAT", megabytes: 160, files: [
            ("p2-hdr10-1080p24.mkv", "Movies/Big Film (2026)/Big Film.mkv"),
            ("p4-opus-71-tones.mkv", "TV/Anime/Season 01/Anime S01E01.mkv"),
            ("p4-flac-71-tones.mkv", "TV/Anime/Season 01/Anime S01E02.mkv"),
            ("p4-dts-51-voice.mkv", "TV/Anime/Season 01/Anime S01E03.mkv")]),
          let c = suite.makeDrive("drive-c.dmg", name: "TUNNELC", format: "MS-DOS FAT32", megabytes: 120, files: [
            ("p4-truehd-51-voice.mkv", "Films/Old Film.mkv"),
            ("p4-dts-51-tones.mkv", "Films/Short.mkv"),
            ("p4-aac-71-tones.mkv", "Home/Holiday.mkv")])
    else { return 1 }
    for drive in [a, b, c] {
        guard let mount = drive.mount else { continue }
        do { suite.say(try library.addFolder(mount).description) } catch { suite.check(false, "scan of \(mount.path): \(error)") }
    }
    showEvents()
    suite.check(count() == 12, "12 files found on the three drives (found \(count()))")
    let formats = (try? library.store.rows("SELECT format FROM drives ORDER BY id").compactMap { $0[0] as? String }) ?? []
    suite.check(formats.count == 3, "each drive known by its ID: \(formats.joined(separator: ", "))")
    let unreadable = (try? library.store.rows("SELECT COUNT(*) FROM items WHERE duration IS NULL")[0][0] as? Int64) ?? -1
    suite.check(unreadable == 0, "the engine read every file's length and streams")
    let filmTwo = try? library.item(named: "Film Two.mkv"), animeTwo = try? library.item(named: "Anime S01E02.mkv")
    let filmOne = try? library.item(named: "Film One.mkv"), holiday = try? library.item(named: "Holiday.mkv")
    let bigFilm = try? library.item(named: "Big Film.mkv")
    if let filmTwo { try? library.setResume(filmTwo, seconds: 2) }
    if let animeTwo { try? library.setResume(animeTwo, seconds: 3) }
    suite.say("watch history: 'Film Two' stopped at 2 s, 'Anime S01E02' at 3 s")
    suite.counts.append(count())

    // 2. Unplugged mid-scan.
    print("\n2. 'Tunnel A' is unplugged in the middle of a scan")
    var report: ScanReport?
    let scanning = Thread { report = try? library.scan(folder: folderID(a), pausePerFile: 0.3) }
    scanning.start()
    Thread.sleep(forTimeInterval: 0.5)
    a.detach(force: true)
    while !scanning.isFinished { Thread.sleep(forTimeInterval: 0.05) }
    showEvents()
    if case .interrupted(let why)? = report?.outcome {
        suite.check(why.contains("disconnected"), "the scan stopped and said why: \(why)")
    } else {
        suite.check(false, "the scan should have stopped: \(report?.description ?? "no report")")
    }
    suite.check(count() == 12, "nothing removed: still 12 items")
    let missingOnA = (try? library.store.rows("SELECT COUNT(*) FROM items i JOIN drives d ON d.id = i.drive_id WHERE d.uuid = ? AND missing_since IS NOT NULL", a.uuid)[0][0] as? Int64) ?? -1
    suite.check(missingOnA == 0, "nothing on 'Tunnel A' marked missing")
    let away = words(filmOne)
    suite.check(away.contains("Connect 'Tunnel A'"), "asked to play 'Film One': \(away)")
    suite.counts.append(count())

    // 3. A full refresh while the drive is away.
    print("\n3. The whole library is refreshed while 'Tunnel A' is away")
    let reports = (try? library.refresh()) ?? []
    reports.forEach { suite.say($0.description) }
    showEvents()
    suite.check(reports.contains { if case .notConnected = $0.outcome { return true }; return false }, "'Tunnel A' left alone, not emptied")
    suite.check(count() == 12, "still 12 items")
    suite.counts.append(count())

    // 4. Changes made while the library wasn't looking.
    print("\n4. While the library isn't looking: 'Tunnel A' is renamed and a film moved on it,")
    print("   an episode is renamed and moved on the exFAT drive, a file is deleted from the FAT32 drive")
    a.attach()
    suite.check(a.rename(to: "Films 2026"), "'Tunnel A' renamed to 'Films 2026' (by diskutil)")
    if let mount = a.mount {
        try? FileManager.default.createDirectory(at: mount.appendingPathComponent("Movies/Watched"), withIntermediateDirectories: true)
        try? FileManager.default.moveItem(at: mount.appendingPathComponent("Movies/Film Two (2025)/Film Two.mkv"),
                                          to: mount.appendingPathComponent("Movies/Watched/Film Two.mkv"))
    }
    if let mount = b.mount {
        try? FileManager.default.createDirectory(at: mount.appendingPathComponent("TV/Anime/Specials"), withIntermediateDirectories: true)
        try? FileManager.default.moveItem(at: mount.appendingPathComponent("TV/Anime/Season 01/Anime S01E02.mkv"),
                                          to: mount.appendingPathComponent("TV/Anime/Specials/Anime - 1x02.mkv"))
    }
    if let mount = c.mount { try? FileManager.default.removeItem(at: mount.appendingPathComponent("Home/Holiday.mkv")) }
    (try? library.refresh())?.forEach { suite.say($0.description) }
    showEvents()
    suite.check((try? library.driveName(uuid: a.uuid)) == "Films 2026", "the library knows 'Tunnel A' is now 'Films 2026' (same drive ID)")
    if let filmTwo {
        let path = (try? library.path(of: filmTwo)) ?? "?"
        suite.check(path == "Movies/Watched/Film Two.mkv" && (try? library.resume(filmTwo)) == 2,
                    "'Film Two' found at its new place on APFS, history kept: \(path), resume 2 s")
    }
    if let animeTwo {
        let path = (try? library.path(of: animeTwo)) ?? "?"
        suite.check(path == "TV/Anime/Specials/Anime - 1x02.mkv" && (try? library.resume(animeTwo)) == 3,
                    "the renamed episode found by its content on exFAT, history kept: \(path), resume 3 s")
    }
    if let holiday {
        let missing = (try? library.isMissing(holiday)) == true
        suite.check(missing, "the deleted file is kept, marked missing: \(words(holiday))")
    }
    suite.check(count() == 12, "still 12 items: no duplicates, nothing deleted")
    suite.counts.append(count())

    // 5. Two drives with the same name.
    print("\n5. A second, smaller drive also called 'Films 2026' joins; both are unplugged")
    guard let d = suite.makeDrive("drive-d.dmg", name: "Films 2026", format: "APFS", megabytes: 100, files: [
        ("p4-opus-71-tones.mkv", "Movies/Other Film.mkv"),
        ("p4-aac-71-tones.mkv", "Movies/Another Film.mkv")]) else { return 1 }
    if let mount = d.mount { _ = try? library.addFolder(mount) }
    showEvents()
    a.detach(force: false)
    d.detach(force: false)
    let otherFilm = try? library.item(named: "Other Film.mkv")
    let wordsA = words(filmOne), wordsD = words(otherFilm)
    suite.check(wordsA.contains("'Films 2026'") && wordsA.contains("APFS") && wordsA.contains("last connected") && wordsA.contains("formerly 'Tunnel A'"),
                "for 'Film One': \(wordsA)")
    suite.check(wordsD.contains("'Films 2026'") && wordsD != wordsA, "for 'Other Film': \(wordsD)")
    suite.counts.append(count())

    // 6. Renamed while the library is running.
    print("\n6. The exFAT drive is renamed while the library is running")
    let queue = DispatchQueue(label: "library")
    var seen: [String] = []
    let watcher = DriveWatcher(queue: queue) { mount in
        seen.append(mount?.path ?? "(gone)")
        if let mount, let volume = Volume(url: mount) { _ = try? library.remember(volume) }
    }
    Thread.sleep(forTimeInterval: 0.5) // the app watches from launch; give the watcher a moment to start
    let renamed = b.rename(to: "Tunnel B2")
    var noticed = false
    for _ in 0..<100 where !noticed {
        Thread.sleep(forTimeInterval: 0.1)
        noticed = queue.sync { (try? library.driveName(uuid: b.uuid)) == "Tunnel B2" }
    }
    watcher?.stop()
    queue.sync {}
    showEvents()
    suite.check(noticed, noticed ? "noticed at once: \(library.events.last ?? "")"
                                 : "not noticed (rename \(renamed ? "worked" : "failed"); drive events seen: \(queue.sync { seen }))")

    // 7. Unplugged mid-film, as the engine sees it.
    print("\n7. The exFAT drive is unplugged while a film is being read from it")
    if case .ready(let url)? = bigFilm.flatMap({ try? library.locate($0) }) {
        var result: (rc: Int32, position: Double, failedAt: Date)?
        let reading = Thread { result = readLikeThePlayer(url.path, pausePerPacket: 0.01) }
        reading.start()
        Thread.sleep(forTimeInterval: 1.0)
        let yanked = Date()
        b.detach(force: true)
        let deadline = Date().addingTimeInterval(5)
        while !reading.isFinished, Date() < deadline { Thread.sleep(forTimeInterval: 0.02) }
        if let result, reading.isFinished {
            let delay = result.failedAt.timeIntervalSince(yanked)
            suite.check(result.rc < 0, "the engine reported a read error, not the end of the film: \(engineErrorText(result.rc))")
            suite.check(delay < 1.5, String(format: "within %.2f s of the unplug, no hang", max(0, delay)))
            if let bigFilm { try? library.setResume(bigFilm, seconds: result.position) }
            suite.say(String(format: "resume point saved at %.1f s", result.position))
            let text = words(bigFilm)
            suite.check(text.contains("Connect 'Tunnel B2'"), "the library then says: \(text)")
        } else {
            suite.check(false, "the read hung after the unplug")
        }
    } else {
        suite.check(false, "'Big Film' should have been ready to play")
    }

    // 8. The real player.
    print("\n8. The test player plays 'Big Film' from the exFAT drive")
    b.attach()
    if let path = b.mount?.appendingPathComponent("Movies/Big Film (2026)/Big Film.mkv").path {
        var bb = b
        let yank = runPlayer(suite, path, extra: ["--ignore-ejects"]) {
            Thread.sleep(forTimeInterval: 4); bb.detach(force: true)
            Thread.sleep(forTimeInterval: 3); bb.attach()
        }
        let lost = firstMatch("was disconnected at [0-9:.]+", in: yank), back = firstMatch("carrying on from [0-9:.]+", in: yank)
        suite.check(lost != nil && back != nil && lost?.split(separator: " ").last == back?.split(separator: " ").last,
                    "pulled out and plugged back in: \(firstMatch("drive '[^']+' was disconnected[^\n]*", in: yank) ?? "no message"); then \(back ?? "no resume")")
        var ejectStatus: Int32 = -1
        let eject = runPlayer(suite, path, extra: []) {
            Thread.sleep(forTimeInterval: 4); ejectStatus = bb.detach(force: false).status
            Thread.sleep(forTimeInterval: 3); bb.attach()
        }
        suite.check(ejectStatus == 0 && eject.contains("was ejected at") && eject.contains("carrying on from"),
                    "ejected normally mid-film: the eject worked, \(firstMatch("drive '[^']+' was ejected[^\n]*", in: eject) ?? "no message")")
        var refused = (status: Int32(0), output: "")
        _ = runPlayer(suite, path, extra: ["--ignore-ejects"]) {
            Thread.sleep(forTimeInterval: 4); refused = bb.detach(force: false)
            bb.detach(force: true)
        }
        let reason = refused.output.split(separator: "\n").last.map(String.init) ?? ""
        suite.check(refused.status != 0, "without letting go of the file, macOS refuses the eject: \(reason)")
        b = bb
    }

    // 9. The promise.
    print("\n9. The promise")
    suite.check(zip(suite.counts, suite.counts.dropFirst()).allSatisfy { $0 <= $1 }, "the item count never went down: \(suite.counts.map(String.init).joined(separator: " → "))")
    let messages = library.events
    suite.check(!messages.isEmpty, "\(messages.count) things noticed and said in plain words")
    if library.store.reopenCount > 0 {
        suite.say("the database was reopened \(library.store.reopenCount) time(s) after a backup tool changed its file underneath")
    }
    for drive in [a, b, c] { drive.detach(force: true) }
    d.detach(force: true)
    print("\n\(suite.passed) passed, \(suite.failed) failed")
    return suite.failed == 0 ? 0 : 1
}
