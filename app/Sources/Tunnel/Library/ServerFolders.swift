// Folders on a server of the viewer's own, in the library (D97). A server is a drive of its own, known by its
// address. Tunnel looks through its folders by asking for their lists, joins films by name and size as it does in
// the cloud, and never reads one that isn't being watched. The viewer's notes and subtitles beside films are small:
// those are copied to this Mac's caches folder, and brought in again only when they change.
import AppKit
import CryptoKit
import Network
import os

/// A server with folders in the library.
struct ServerDrive: Equatable, Sendable {
    let address: ServerAddress

    init(_ address: ServerAddress) { self.address = address }

    /// The one a place is on, or that the library knows by this address.
    init?(_ url: URL) {
        guard let address = ServerAddress(url) else { return nil }
        self.address = address
    }

    static func isServer(_ uuid: String) -> Bool { ServerAddress.isOne(uuid) }

    var server: FilmServer { .at(address) }
    var volume: Volume {
        Volume(uuid: address.link, name: name, format: "\(address.kind.name) server", capacity: 0, url: address.url("/"), network: nil, server: self)
    }

    /// "nas.local"; with the name the viewer goes by there, or how it's reached, when the library has it twice.
    var name: String {
        let twins = Self.lock.withLock { Self.used.filter { $0.host == address.host && $0 != address } }
        if twins.isEmpty { return address.host }
        return "\(address.host) (\(twins.contains { $0.user == address.user } ? address.kind.name : address.user))"
    }

    /// Whether it answered last time. (One nobody has tried yet is taken to be there, and so is one that wants a
    /// password: playing asks for it.)
    var isHere: Bool { server.trouble?.needsViewer ?? true }

    // MARK: The library's own

    private static let lock = NSLock()
    private nonisolated(unsafe) static var used = Set<ServerAddress>()
    /// What's in each folder of the library's, as last seen, and whether the library has read it since.
    private nonisolated(unsafe) static var looks: [URL: (tree: ServerTree, isRead: Bool)] = [:]
    /// What's beside a film that was opened, for one outside those folders.
    private nonisolated(unsafe) static var beside: [URL: [String: ServerTree.Item]] = [:]

    static func use(_ drive: ServerDrive) { _ = lock.withLock { used.insert(drive.address) } }
    static func isUsed(_ address: ServerAddress) -> Bool { lock.withLock { used.contains(address) } }
    /// Those that answer, or that nobody has tried yet.
    static func inUse() -> [ServerDrive] { lock.withLock { Array(used) }.map(ServerDrive.init).filter(\.isHere) }

    /// It left the library: its password and the copies go too.
    static func forget(_ uuid: String) {
        guard let address = URL(string: uuid).flatMap(ServerAddress.init), lock.withLock({ used.remove(address) }) != nil else { return }
        lock.withLock { looks = looks.filter { ServerAddress($0.key) != address } }
        Passwords.forget(address.link)
        FilmServer.at(address).forgetPassword()
        ServerFiles.forget(address)
    }

    // MARK: Looking through folders

    /// Looks through a folder of the library's, or one that's about to join, and everything inside it, and brings in
    /// the viewer's notes. Waits for the server: never on the main thread or the library's queue. Says why it couldn't.
    /// (One of the library's own that the viewer removes meanwhile leaves nothing behind.)
    @discardableResult
    static func look(through folder: URL, joining: Bool) -> WebProblem? {
        guard let drive = ServerDrive(folder) else { return WebLink.notAServer }
        guard joining || isUsed(drive.address) else { return nil }
        let started = Date(), isNew = joining && lock.withLock { used.insert(drive.address).inserted }
        do {
            let tree = try drive.server.look(in: ServerAddress.path(folder), deep: true)
            let notes = tree.files(ending: ["nfo"]).filter { ServerFiles.isNote($0.path, in: tree) && !ServerFiles.has($0.path, $0.item, from: drive.address) }
            let came = OSAllocatedUnfairLock(initialState: 0)
            // (Several at once: each takes a few questions, and each answer its time.)
            DispatchQueue.concurrentPerform(iterations: min(8, notes.count)) { worker in
                for at in stride(from: worker, to: notes.count, by: 8) where ServerFiles.bring(notes[at].path, notes[at].item, from: drive.address) != nil {
                    came.withLock { $0 += 1 }
                }
            }
            let isOld = came.withLock { $0 == 0 }
            let isStillUsed = lock.withLock {
                guard used.contains(drive.address) else { return false }
                looks[folder] = (tree, looks[folder].map { isOld && $0.isRead && $0.tree == tree } ?? false)
                beside = beside.filter { ServerAddress($0.key) != drive.address } // (older than this)
                return true
            }
            guard isStillUsed else { ServerFiles.forget(drive.address); return nil }
            Trace.note(String(format: "library: a server lists %d folders and %d films in %.1f s", tree.folders.count, tree.films.count, Date().timeIntervalSince(started)))
            return nil
        } catch {
            Trace.note("library: a server's folder couldn't be looked through: \(error.words)")
            guard joining || isUsed(drive.address) else { return nil }
            if isNew { // (then it doesn't join)
                _ = lock.withLock { used.remove(drive.address) }
                Passwords.forget(drive.address.link)
            }
            return error
        }
    }

    /// What was seen in a folder, if the library hasn't read it yet.
    static func news(of folder: URL) -> ServerTree? { lock.withLock { looks[folder].flatMap { $0.isRead ? nil : $0.tree } } }
    static func seen(in folder: URL) -> ServerTree? { lock.withLock { looks[folder]?.tree } }
    static func hasRead(_ folder: URL, _ tree: ServerTree) { lock.withLock { if looks[folder]?.tree == tree { looks[folder]?.isRead = true } } }
    /// Kept for next time: it was looked at, but some of it has to wait.
    static func readAgain(_ folder: URL) { lock.withLock { looks[folder]?.isRead = false } }
    /// Whether every look at the server says that something isn't there any more.
    static func isGone(_ path: String, on address: ServerAddress) -> Bool {
        let trees = lock.withLock { looks.filter { ServerAddress($0.key) == address }.map(\.value.tree) }.filter { $0.root == "/" || path.hasPrefix($0.root + "/") }
        return !trees.isEmpty && trees.allSatisfy { $0.isGone(path) }
    }

    /// What's in a folder on a server, by name, as far as it has been seen.
    static func names(in folder: URL) -> [String: ServerTree.Item] {
        guard let address = ServerAddress(folder) else { return [:] }
        let path = ServerAddress.path(folder)
        return lock.withLock {
            beside[address.url(path)] ?? looks.lazy.filter { ServerAddress($0.key) == address }.compactMap { $0.value.tree.folders[path] }.first
        } ?? [:]
    }

    static func remember(_ names: [String: ServerTree.Item], in folder: URL) {
        guard let place = ServerAddress(folder)?.url(ServerAddress.path(folder)) else { return }
        lock.withLock { beside[place] = names }
    }

    /// What's known of one file: its size, and when it changed.
    static func item(at url: URL) -> ServerTree.Item? { names(in: url.deletingLastPathComponent())[url.lastPathComponent] }
}

extension ServerTree {
    var films: [(path: String, item: Item)] { files(ending: Library.mediaExtensions).filter { $0.item.size > 0 } }

    /// Films that look as if they were still being copied there: changed a moment ago, and not the same as at the
    /// look before. (The clocks of the two may differ: then they join at once, and their size is put right later.)
    func unfinished(since before: ServerTree?, now: Date = Date()) -> Set<String> {
        let old = before.map { Dictionary($0.films.map { ($0.path, $0.item) }, uniquingKeysWith: { first, _ in first }) } ?? [:]
        return Set(films.filter { abs(now.timeIntervalSince1970 - Double($0.item.changed)) < 180 && old[$0.path] != $0.item }.map(\.path))
    }
}


// MARK: Copies of small files

/// The viewer's notes and subtitles from beside films on servers, copied to this Mac.
enum ServerFiles {
    /// For servers in the library: macOS may tidy it away when the disk is full, and then they're brought in again.
    static let kept = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("app.tunnel.Tunnel/\(SelfTest.enabled ? "Servers (tests\(ViewerMemory.testSpace))" : "Servers")", isDirectory: true)
    /// For a film opened by its address alone: gone when Tunnel closes, as the address is.
    static let passing = URL(filePath: NSTemporaryDirectory(), directoryHint: .isDirectory)
        .appendingPathComponent("tunnel-beside-films-\(ProcessInfo.processInfo.processIdentifier)", isDirectory: true)

    static func name(of text: String) -> String { SHA256.hash(data: Data(text.utf8)).prefix(16).map { String(format: "%02x", $0) }.joined() }

    static func forget(_ address: ServerAddress) { try? FileManager.default.removeItem(at: kept.appendingPathComponent(name(of: address.link))) }

    /// Where the copies of a folder's files are, each under its own name.
    static func copies(of folder: URL) -> URL? {
        guard let address = ServerAddress(folder) else { return nil }
        return (ServerDrive.isUsed(address) ? kept : passing).appendingPathComponent(name(of: address.link)).appendingPathComponent(name(of: ServerAddress.path(folder)), isDirectory: true)
    }

    static func copy(of path: String, from address: ServerAddress) -> URL? {
        let url = address.url(path)
        return copies(of: url.deletingLastPathComponent())?.appendingPathComponent(url.lastPathComponent, isDirectory: false)
    }

    static func has(_ path: String, _ item: ServerTree.Item, from address: ServerAddress) -> Bool { copy(of: path, from: address).map { isCurrent($0, item) } ?? false }

    /// Whether a copy is of the file as it is now: it carries the file's own date.
    private static func isCurrent(_ copy: URL, _ item: ServerTree.Item) -> Bool {
        (try? FileManager.default.attributesOfItem(atPath: copy.path)[.size] as? Int64) == item.size && carries(copy, item)
    }

    /// Whether something made from a file on a server was made from it as it is now.
    static func carries(_ copy: URL, _ item: ServerTree.Item) -> Bool {
        (try? FileManager.default.attributesOfItem(atPath: copy.path)[.modificationDate] as? Date).map { UInt32(clamping: Int64($0.timeIntervalSince1970)) } == item.changed
    }

    static func mark(_ copy: URL, as item: ServerTree.Item) {
        try? FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSince1970: Double(item.changed))], ofItemAtPath: copy.path)
    }

    /// Copies a small file here, unless its copy is still right: nil when it's too big or can't be had.
    @discardableResult
    static func bring(_ path: String, _ item: ServerTree.Item, from address: ServerAddress, atMost: Int64 = 2 << 20) -> URL? {
        guard item.size > 0, item.size <= atMost, let copy = copy(of: path, from: address) else { return nil }
        if isCurrent(copy, item) { return copy }
        guard let data = FilmServer.at(address).read(path, item) else { return nil }
        do {
            try FileManager.default.createDirectory(at: copy.deletingLastPathComponent(), withIntermediateDirectories: true)
            try data.write(to: copy, options: .atomic)
            mark(copy, as: item)
            return copy
        } catch { return nil }
    }

    /// An NFO file about a film, an episode or a show. (Many others go by that ending.)
    static func isNote(_ path: String, in tree: ServerTree) -> Bool {
        let name = (path as NSString).lastPathComponent, stem = (name as NSString).deletingPathExtension
        if ["movie", "tvshow"].contains(stem.lowercased()) { return true }
        return tree.folders[(path as NSString).deletingLastPathComponent]?.keys.contains {
            ($0 as NSString).deletingPathExtension == stem && Library.mediaExtensions.contains(($0 as NSString).pathExtension.lowercased())
        } == true
    }

    /// The viewer's posters and other pictures come in a few at a time, whole and only into memory: the library
    /// keeps a smaller copy of its own.
    private static let pictures: OperationQueue = {
        let queue = OperationQueue()
        queue.maxConcurrentOperationCount = 4
        queue.qualityOfService = .userInitiated
        return queue
    }()

    static func picture(_ url: URL) async -> Data? {
        await withCheckedContinuation { continuation in
            pictures.addOperation {
                guard let drive = ServerDrive(url), drive.server.trouble == nil else { return continuation.resume(returning: nil) }
                let path = ServerAddress.path(url)
                guard let item = ServerDrive.item(at: url) ?? drive.server.facts(of: path), item.size <= 20 << 20 else { return continuation.resume(returning: nil) }
                continuation.resume(returning: drive.server.read(path, item))
            }
        }
    }

    // MARK: Subtitles beside a film

    /// Subtitles came in after the film had opened: the film's address is the notification's object.
    static let cameLate = Notification.Name("TunnelSubtitlesCameLate")

    /// Brings in the subtitle files named like the film, on a thread of its own. Text is small and comes first:
    /// `wait` waits for that. A disc's pictures can be big, and are in the list once they're here.
    final class Beside: @unchecked Sendable {
        private let ready = DispatchSemaphore(value: 0)

        init(_ film: URL) {
            guard let address = ServerAddress(film) else { ready.signal(); return }
            Thread.detachNewThread { [ready] in
                let folder = film.deletingLastPathComponent(), base = film.deletingPathExtension().lastPathComponent.lowercased() + "."
                guard let tree = try? FilmServer.at(address).look(in: ServerAddress.path(folder), deep: false) else { ready.signal(); return }
                let names = tree.folders[tree.root] ?? [:]
                ServerDrive.remember(names, in: folder)
                func kind(_ name: String) -> String { (name as NSString).pathExtension.lowercased() }
                let mine = names.filter { !$1.isFolder && $0.lowercased().hasPrefix(base) && SubtitleFiles.extensions.union(["sub"]).contains(kind($0)) }
                // (A DVD's come in two files: the list of them, .idx, is of use only once its pictures, .sub, are here.)
                let small = mine.filter { ["srt", "ass", "ssa", "vtt"].contains(kind($0.key)) }.map { ($0.key, $0.value) }
                let big = mine.filter { !["srt", "ass", "ssa", "vtt"].contains(kind($0.key)) }.map { ($0.key, $0.value) }
                    .sorted { (kind($0.0) == "idx" ? 1 : 0, $0.1.size) < (kind($1.0) == "idx" ? 1 : 0, $1.1.size) }
                // (What isn't there any more is no longer beside the film.)
                if let copies = ServerFiles.copies(of: folder) {
                    for copy in (try? FileManager.default.contentsOfDirectory(atPath: copies.path)) ?? [] where copy.lowercased().hasPrefix(base) && names[copy] == nil {
                        try? FileManager.default.removeItem(at: copies.appendingPathComponent(copy))
                    }
                }
                let path = ServerAddress.path(folder)
                DispatchQueue.concurrentPerform(iterations: small.count) { at in ServerFiles.bring(ServerTree.path(small[at].0, in: path), small[at].1, from: address, atMost: 20 << 20) }
                let isAllHere = big.allSatisfy { ServerFiles.has(ServerTree.path($0.0, in: path), $0.1, from: address) }
                ready.signal()
                if isAllHere { return }
                for (name, item) in big { ServerFiles.bring(ServerTree.path(name, in: path), item, from: address, atMost: 200 << 20) }
                DispatchQueue.main.async { NotificationCenter.default.post(name: ServerFiles.cameLate, object: film) }
            }
        }

        /// Not for long: a film without its subtitles is better than none.
        func wait() { _ = ready.wait(timeout: .now() + 6) }
    }
}

// MARK: Looking again by itself

/// Looks through the library's folders on servers when Tunnel opens and comes to the front, every ten minutes, and
/// when this Mac is online again; never while a film plays from far away.
@MainActor
final class ServerWatch {
    private let box: LibraryBox
    private let found: @MainActor () -> Void
    private var folders: [(id: Int64, url: URL)] = []
    private var looking = false
    private var lastLook = Date.distantPast
    private var again: (work: DispatchWorkItem, time: Date)?
    private var observers: [NSObjectProtocol] = []
    private var clock: Timer?
    private let online = NWPathMonitor()
    private var wasOnline = true
    private static let rest = SelfTest.enabled ? 3.0 : 60
    /// How often it has looked, for self-tests.
    private(set) static var looks = 0

    /// `found` runs after the library read something again.
    init(box: LibraryBox, found: @escaping @MainActor () -> Void) {
        (self.box, self.found) = (box, found)
        observers.append(NotificationCenter.default.addObserver(forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.look(after: Self.rest) }
        })
        observers.append(NotificationCenter.default.addObserver(forName: Preferences.changed, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.look(after: 600) }
        })
        clock = Timer.scheduledTimer(withTimeInterval: 600, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.look(after: 300) } }
        online.pathUpdateHandler = { [weak self] path in
            let isOnline = path.status == .satisfied
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard let self else { return }
                    if isOnline, !self.wasOnline { self.soon(3) }
                    self.wasOnline = isOnline
                }
            }
        }
        online.start(queue: .global(qos: .utility))
    }

    /// The library's folders on servers, those that don't answer too (called whenever it's been read).
    func follow(_ drives: [DriveSummary]) {
        folders = drives.flatMap(\.folders).compactMap { folder in folder.address.map { (folder.id, $0) } }
        // (Once after Tunnel opens: a folder that's just been added has been looked through.)
        if !hasBegun, !folders.isEmpty {
            hasBegun = true
            if folders.contains(where: { ServerDrive.seen(in: $0.url) == nil }) { soon(2) }
        }
    }
    private var hasBegun = false

    /// A server lets Tunnel in again.
    func lookSoon() { soon(1) }

    /// One began to answer, or stopped: a folder that couldn't be seen until now is looked through.
    func serversChanged() {
        if folders.contains(where: { ServerDrive.seen(in: $0.url) == nil && ServerDrive($0.url)?.server.trouble == nil }) { soon(1) }
    }

    private func soon(_ seconds: Double) {
        let time = Date().addingTimeInterval(seconds)
        if let again, again.time <= time { return } // (one that comes sooner takes the place of a later one)
        again?.work.cancel()
        let work = DispatchWorkItem { [weak self] in MainActor.assumeIsolated { self?.again = nil; self?.look(after: 0) } }
        again = (work, time)
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: work)
    }

    private func look(after seconds: Double) {
        guard Preferences.shared.lookWhenConnected, !folders.isEmpty, !looking, Date().timeIntervalSince(lastLook) > seconds else { return }
        if NetworkReading.isPlaying { return soon(60) } // (what changed waits till it's closed)
        looking = true
        lastLook = Date()
        Self.looks += 1
        let folders = folders
        DispatchQueue.global(qos: .utility).async { [weak self] in
            // (One that wants the viewer to say something isn't asked again until they have.)
            let looked = folders.filter { ServerDrive($0.url)?.server.trouble?.needsViewer != true }.compactMap { folder -> (id: Int64, url: URL, unfinished: Set<String>)? in
                let before = ServerDrive.seen(in: folder.url)
                guard ServerDrive.look(through: folder.url, joining: false) == nil, let tree = ServerDrive.news(of: folder.url) else { return nil }
                return (folder.id, folder.url, tree.unfinished(since: before))
            }
            DispatchQueue.main.async { MainActor.assumeIsolated { self?.read(looked) } }
        }
    }

    private func read(_ looked: [(id: Int64, url: URL, unfinished: Set<String>)]) {
        guard !looked.isEmpty else { looking = false; return }
        box.run({ library in
            try looked.map { folder in try library.scan(folder: folder.id, except: Set(folder.unfinished.map { String($0.dropFirst()) })).description }
        }) { [weak self] reports in
            guard let self else { return }
            looking = false
            reports?.forEach { Trace.note("library, by itself: \($0)") }
            found()
            let waiting = looked.filter { !$0.unfinished.isEmpty }
            waiting.forEach { ServerDrive.readAgain($0.url) }
            if !waiting.isEmpty { soon(SelfTest.enabled ? 3 : 20) }
        }
    }
}
