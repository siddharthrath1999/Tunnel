// Network drives (D69): a NAS, or a folder another computer shares. macOS gives most of them no
// ID, so Tunnel knows one by its address. A drive that's asleep, or has gone quiet, answers
// nothing for minutes, and everything that asks it for a file waits; so nothing here asks a
// drive, and films on one are opened away from the main thread.
import AppKit
import CTunnel
import NetFS
import SwiftUI

/// A network drive mounted now, as macOS keeps it in memory.
struct NetworkDrive: Equatable, Sendable {
    /// "/Volumes/Films".
    let path: String
    /// "smb://nas/films": the same whichever name the viewer signs in with, and however the server was found.
    let address: String
    /// What to connect to it with again: with the viewer's name on the server, never a password.
    let link: String?
    let name: String
    /// "SMB".
    let kind: String
    let capacity, free: Int64

    static func all() -> [NetworkDrive] {
        var mounts = Array(repeating: statfs(), count: Int(max(0, getfsstat(nil, 0, MNT_NOWAIT))) + 4)
        let count = getfsstat(&mounts, Int32(mounts.count * MemoryLayout<statfs>.stride), MNT_NOWAIT)
        return mounts.prefix(Int(max(0, count))).compactMap(NetworkDrive.init(mount:))
    }

    /// The network drive a path leads into, going by its words alone.
    static func holding(_ path: String) -> NetworkDrive? {
        let path = plain(path)
        return all().filter { path == $0.path || path.hasPrefix($0.path + "/") }.max { $0.path.count < $1.path.count }
    }

    /// The ones connected from this server, or this folder of it.
    static func within(_ address: URL) -> [NetworkDrive] {
        guard let host = address.host(percentEncoded: false) else { return [] }
        let place = host + (address.port.map { ":\($0)" } ?? ""), shared = address.path()
        let known = address.scheme == "nfs" ? read(place + ":" + (shared.isEmpty ? "/" : shared), kind: "nfs") : read("//" + place + shared, kind: address.scheme == "afp" ? "afpfs" : "smbfs")
        let wanted = known.address.hasSuffix("/") ? String(known.address.dropLast()) : known.address
        return all().filter { $0.address == wanted || $0.address.hasPrefix(wanted + "/") }
    }

    /// (Also mounted elsewhere, it's another connection to it.)
    var isConnected: Bool { Self.all().contains { $0.address == address && $0.path == path } }
    /// (`URL(fileURLWithPath:)` looks at the disk to see whether it's a folder.)
    var url: URL { URL(filePath: path, directoryHint: .isDirectory) }

    private init?(mount: statfs) {
        let kind = text(mount.f_fstypename), from = text(mount.f_mntfromname)
        guard mount.f_flags & UInt32(MNT_LOCAL) == 0, kind != "autofs", !from.isEmpty else { return nil }
        path = Self.plain(text(mount.f_mntonname))
        let known = Self.read(from, kind: kind)
        (address, link) = (known.address, known.link)
        let share = (known.address as NSString).lastPathComponent
        // (The address is in small letters; the drive's own name is the last part of what it was mounted from.)
        let last = (from as NSString).lastPathComponent
        name = share.isEmpty || last.contains(":") ? (path as NSString).lastPathComponent : last.removingPercentEncoding ?? last
        self.kind = ["smbfs": "SMB", "nfs": "NFS", "afpfs": "AFP", "webdav": "WebDAV"][kind] ?? kind
        capacity = Int64(clamping: mount.f_blocks) * Int64(mount.f_bsize)
        free = Int64(clamping: mount.f_bavail) * Int64(mount.f_bsize)
    }

    /// "//anna@NAS._smb._tcp.local/Films" is "smb://nas/films"; "nas:/Films" is "nfs://nas/Films".
    static func read(_ from: String, kind: String) -> (address: String, link: String?) {
        let link: String
        switch kind {
        case "smbfs": link = "smb:" + from
        case "afpfs": link = "afp:" + from
        case "nfs":
            guard let colon = from.range(of: ":/") else { return ("nfs://" + from.lowercased(), nil) }
            link = "nfs://" + from[..<colon.lowerBound] + from[colon.lowerBound...].dropFirst()
        case "webdav": link = from
        default: return (kind + "://" + from.split(separator: "@").last.map(String.init)!, nil)
        }
        guard let start = link.range(of: "://") else { return (link, nil) }
        let rest = link[start.upperBound...], slash = rest.firstIndex(of: "/") ?? rest.endIndex
        var host = rest[..<slash].split(separator: "@").last.map { $0.lowercased() } ?? ""
        for ending in ["._smb._tcp.local", "._afpovertcp._tcp.local", ".local"] where host.hasSuffix(ending) {
            host.removeLast(ending.count)
            break
        }
        var place = String(rest[slash...])
        while place.count > 1, place.hasSuffix("/") { place.removeLast() }
        if kind == "smbfs" || kind == "afpfs" { place = place.lowercased() } // a server takes either for the same
        return (link[..<start.upperBound].lowercased() + host + place, link)
    }

    /// "/tmp" for "/private/tmp", as the rest of Tunnel writes it.
    static func plain(_ path: String) -> String {
        for folder in ["/tmp", "/var", "/etc"] where path == "/private" + folder || path.hasPrefix("/private" + folder + "/") {
            return String(path.dropFirst("/private".count))
        }
        return path
    }
}

/// The words in one of C's fixed arrays of characters.
private func text<T>(_ characters: T) -> String {
    withUnsafeBytes(of: characters) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
}

/// Whether the film playing needs the network drive to itself just now: what listens to other
/// films, or looks through folders on one, waits.
enum NetworkReading {
    private static let lock = NSLock()
    private nonisolated(unsafe) static var behind = Set<ObjectIdentifier>()
    private nonisolated(unsafe) static var open = Set<ObjectIdentifier>()

    /// A film on a network drive is open; `behind`: not much of it is read ahead.
    static func film(_ session: AnyObject, open isOpen: Bool, behind isBehind: Bool) {
        let id = ObjectIdentifier(session)
        lock.withLock {
            if isOpen { open.insert(id) } else { open.remove(id) }
            if isOpen, isBehind { behind.insert(id) } else { behind.remove(id) }
        }
    }

    static var isPlaying: Bool { lock.withLock { !open.isEmpty } }
    static var isBehind: Bool { lock.withLock { !behind.isEmpty } }

    /// Called between two reads of a file on a network drive: returns once the film has enough.
    static func giveWay(until stop: () -> Bool = { false }) {
        while lock.withLock({ !behind.isEmpty }), !stop() { Thread.sleep(forTimeInterval: 0.2) }
    }
}

/// How big the films opened from network drives are, by path. The viewer's place in a film goes by
/// its size too, and looking that up again and again would ask the drive each time.
enum FilmSizes {
    private static let lock = NSLock()
    private nonisolated(unsafe) static var known: [String: Int] = [:]

    static func remember(_ size: Int, of path: String) { lock.withLock { known[path] = size } }
    static func of(_ path: String) -> Int? { lock.withLock { known[path] } }
}

/// A film's file, opened and its headers read.
final class OpenedFilm: @unchecked Sendable {
    private var handle: OpaquePointer?
    /// For tests: a drive that takes this long to wake.
    nonisolated(unsafe) static var sleepyDrive: Double?
    /// What's in it: news to the library when the film was only in the cloud. (Nil for one on a drive of this Mac's.)
    let contents: Library.Contents?

    /// Reads on a network drive are far apart, so a good start is read at once.
    static let firstAhead: Int64 = 48 << 20

    /// How long opening a film may take: a network drive that was asleep needs ten seconds or so; a cloud
    /// service may have to bring down a good part of it first, or all of it. (The viewer can press Cancel.)
    static func patience(for path: String) -> Double { CloudFile.isAway(path) ? 12 * 3600 : 25 }

    /// A film on this Mac or a drive plugged into it: opened like any file, which still takes a while when the drive
    /// was asleep (D138).
    init(here path: String) throws {
        contents = nil
        if let wait = Self.sleepyDrive { Thread.sleep(forTimeInterval: wait) }
        // (A pipe named like a film would never answer.)
        guard Library.isFile(URL(filePath: path, directoryHint: .notDirectory)) else {
            throw PlayerError.open(access(path, F_OK) == 0 ? -0x4144_4E49 : -ENOENT) // AVERROR_INVALIDDATA
        }
        let rc = tn_demuxer_open(path, &handle)
        guard rc == 0, handle != nil else { throw PlayerError.open(rc) }
    }

    init(path: String) throws {
        if WebLink.isLink(path) {
            _ = FilmReader.register
            let host: String, size: Int64
            var beside: ServerFiles.Beside?, server: FilmServer?
            do {
                if ServerAddress.isOne(path) {
                    let film = try ServerFilm.meet(path)
                    (host, size, server) = (film.server.address.host, film.size, film.server)
                    beside = URL(string: path).map(ServerFiles.Beside.init) // (while the film's beginning comes in)
                } else {
                    let film = try WebFilm.meet(path)
                    (host, size) = (film.host, film.size)
                }
            } catch let problem as WebProblem { throw PlayerError.web(problem) }
            let rc = tn_demuxer_open_ahead(path, Self.firstAhead, 25, &handle)
            guard rc == 0, handle != nil else {
                throw rc == -ETIMEDOUT ? PlayerError.web(server?.trouble ?? WebProblem(words: "\(host) isn’t answering any more. Try again in a while.")) : PlayerError.open(rc)
            }
            contents = Library.contents(of: handle!)
            FilmSizes.remember(Int(size), of: path)
            beside?.wait()
            return
        }
        // (A pipe named like a film would never answer.)
        guard Library.isFile(URL(filePath: path, directoryHint: .notDirectory)) else {
            throw PlayerError.open(access(path, F_OK) == 0 ? -0x4144_4E49 : -ENOENT) // AVERROR_INVALIDDATA
        }
        let away = CloudFile.isAway(path)
        let rc = tn_demuxer_open_ahead(path, Self.firstAhead, Self.patience(for: path), &handle)
        guard rc == 0, handle != nil else {
            if rc == -ETIMEDOUT, away { throw PlayerError.cloudNotAnswering(CloudFile.cloud(of: path)?.name ?? "The cloud") }
            if rc == -ETIMEDOUT { throw PlayerError.notAnswering(NetworkDrive.holding(path)?.name ?? "The drive") }
            throw PlayerError.open(rc)
        }
        contents = Library.contents(of: handle!)
        var there = TNBuffered()
        if tn_demuxer_buffered(handle, &there) == 0 { FilmSizes.remember(Int(there.file_size), of: path) }
        // The player reads the subtitles beside it, and looks for the next episode: macOS keeps
        // what has been read, so it needn't wait for the drive then.
        let folder = (path as NSString).deletingLastPathComponent
        let base = ((path as NSString).lastPathComponent as NSString).deletingPathExtension.lowercased()
        for name in (try? FileManager.default.contentsOfDirectory(atPath: folder)) ?? []
        where name.lowercased().hasPrefix(base + ".") && SubtitleFiles.extensions.contains((name as NSString).pathExtension.lowercased()) {
            _ = FileManager.default.contents(atPath: (folder as NSString).appendingPathComponent(name))
        }
    }

    deinit { if let handle { tn_demuxer_close(handle) } }

    /// The film, for the one who plays it (and closes it).
    func take() -> OpaquePointer? {
        defer { handle = nil }
        return handle
    }
}

/// Opens films on network drives, and those a cloud folder has to bring in, while the app carries on.
@MainActor
enum NetworkOpening {
    private static var waiting: [URL: NSPanel] = [:]
    private static var coming: [URL: FilmComingIn] = [:]
    private static var under: Set<URL> = []

    static var isBusy: Bool { !under.isEmpty }
    nonisolated static func isNeeded(_ url: URL) -> Bool { !url.isFileURL || NetworkDrive.holding(url.path) != nil || CloudFile.isAway(url.path) }

    /// Called off by the viewer: nothing more comes of it.
    static func giveUp(_ url: URL) {
        under.remove(url)
        close(url)
    }

    private static func close(_ url: URL) {
        waiting.removeValue(forKey: url)?.close()
        coming.removeValue(forKey: url)?.stop()
    }

    /// What the small window says now, for self-tests, and how much of the film it says is here.
    static func saying(_ url: URL) -> (text: String, part: Double?, window: NSWindow)? {
        guard let panel = waiting[url], let words = (panel.contentView as? NSHostingView<OpeningView>)?.rootView.words else { return nil }
        return (words.text, words.part, panel)
    }

    /// Calls back once: with the film, or why it can't be opened. After a second a small window
    /// says what Tunnel is waiting for; closed, nothing more happens. It lies over the film's own window (`over`), when
    /// that's there already (D138), and goes where it goes.
    static func open(_ url: URL, quietly: Bool = false, over film: NSWindow? = nil, then done: @escaping @MainActor (Result<OpenedFilm, any Error>) -> Void, calledOff: (@MainActor () -> Void)? = nil) {
        guard under.insert(url).inserted else { return } // asked again while it's opening
        let path = url.filmPath, isWeb = !url.isFileURL, cloud = isWeb ? nil : CloudFile.cloud(of: path)
        let name = isWeb ? url.host() ?? "the server" : cloud?.name ?? NetworkDrive.holding(path)?.name ?? "The drive"
        let service = cloud.flatMap { CloudService.named($0.service) }, size = cloud == nil ? 0 : Int64((try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
        let words = OpeningWords(isWeb ? "Connecting to \(name)…" : cloud == nil ? "Waiting for “\(name)” to answer…" : "Getting the film from \(name)…", size: size)
        let finish: @MainActor (Result<OpenedFilm, any Error>?) -> Void = { result in
            guard under.remove(url) != nil else { return } // too late, or called off
            close(url)
            if let result { done(result) } else { calledOff?() }
        }
        if let trouble = CloudFile.trouble(bringing: size, with: service) { return DispatchQueue.main.async { finish(.failure(trouble)) } }
        if cloud != nil, service?.brings != .pieces {
            coming[url] = FilmComingIn(url) { part in
                let first = words.part == nil
                (words.text, words.part) = ("\(name) is bringing the film to this Mac.", part)
                if first { waiting[url].map(fit) }
            }
        }
        Thread.detachNewThread {
            let result = Result<OpenedFilm, any Error> { try OpenedFilm(path: path) }
            DispatchQueue.main.async { finish(result) }
        }
        if isWeb {
            // (`WebFilm` and the engine give up by themselves, and know why.)
        } else if cloud == nil {
            DispatchQueue.main.asyncAfter(deadline: .now() + 25) { finish(.failure(PlayerError.notAnswering(name))) }
        } else {
            DispatchQueue.main.asyncAfter(deadline: .now() + 15) {
                guard words.part == nil else { return } // (it says how far it is)
                words.text = "\(name) is still bringing the film to this Mac.\nIt plays as soon as \(service?.brings == .wholeFilms ? "all" : "enough") of it is here."
                waiting[url].map(fit)
            }
        }
        guard !quietly else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
            guard under.contains(url) else { return }
            waiting[url] = panel(words, over: film) { finish(nil) }
        }
    }

    private static func panel(_ words: OpeningWords, over film: NSWindow?, cancel: @escaping @MainActor () -> Void) -> NSPanel {
        let panel = NSPanel(contentRect: .zero, styleMask: [.titled, .fullSizeContentView, .utilityWindow], backing: .buffered, defer: false)
        panel.titleVisibility = .hidden
        panel.titlebarAppearsTransparent = true
        panel.isReleasedWhenClosed = false
        let content = NSHostingView(rootView: OpeningView(words: words, cancel: cancel))
        content.safeAreaRegions = [] // (no room kept for a title bar that doesn't show)
        panel.contentView = content
        if let film, film.isVisible {
            film.addChildWindow(panel, ordered: .above)
            if SelfTest.inCorner { (panel.alphaValue, panel.ignoresMouseEvents) = (film.alphaValue, true) }
        }
        fit(panel)
        panel.orderFront(nil)
        return panel
    }

    /// As big as its words: low in the film's window, under the light in its middle, or in the middle of the screen.
    private static func fit(_ panel: NSPanel) {
        guard let content = panel.contentView else { return }
        content.layoutSubtreeIfNeeded()
        panel.setContentSize(content.fittingSize)
        guard let film = panel.parent?.frame else { return panel.center() }
        panel.setFrameOrigin(NSPoint(x: (film.midX - panel.frame.width / 2).rounded(), y: (film.minY + film.height * 0.22 - panel.frame.height / 2).rounded()))
    }
}

/// What the small window says while a film is being opened.
@MainActor @Observable
private final class OpeningWords {
    var text: String
    /// How much of a film that has to come in whole is here, and how big it is.
    var part: Double?
    let size: Int64
    init(_ text: String, size: Int64) { (self.text, self.size) = (text, size) }
}

private struct OpeningView: View {
    let words: OpeningWords
    let cancel: @MainActor () -> Void

    var body: some View {
        HStack(spacing: 14) {
            if let part = words.part {
                VStack(alignment: .leading, spacing: 8) {
                    Text(words.text).font(.system(size: 14))
                    ProgressView(value: part).tint(Color.lamp).frame(width: 300).animation(.linear(duration: 0.5), value: part)
                    Text("\(Int(part * 100))% of \(sizeText(words.size)). It plays once all of it is here.").font(.system(size: 13)).monospacedDigit().foregroundStyle(.secondary)
                }
                .padding(.trailing, 8)
            } else {
                ProgressView().controlSize(.small)
                Text(words.text).font(.system(size: 14))
            }
            Button("Cancel", action: cancel).keyboardShortcut(.cancelAction)
        }
        .padding(.horizontal, 22).padding(.vertical, 20).fixedSize()
    }
}

/// Connecting to a network drive again, the way Finder does: macOS asks for the name and password
/// if it needs them, in its own window, and Tunnel never sees them.
enum NetworkConnection {
    /// For self-tests, instead of macOS: mounts the drive and says how that went.
    nonisolated(unsafe) static var standIn: (@Sendable (String) -> Int32)?

    /// Calls back with nil once it's connected (or the viewer pressed Cancel), or why it isn't.
    /// `quietly`: without a window, with what the viewer's keychain has.
    static func connect(to link: String, name: String, quietly: Bool = false, then done: @escaping @Sendable @MainActor (String?) -> Void) {
        let report: @Sendable (Int32) -> Void = { status in
            Trace.note("connecting to a network drive: \(status)")
            DispatchQueue.main.async { MainActor.assumeIsolated { done(words(for: status, name: name)) } }
        }
        if let standIn {
            DispatchQueue.global().async { report(standIn(link)) }
            return
        }
        guard let url = URL(string: link) else { return report(EINVAL) }
        let how = NSMutableDictionary(dictionary: [kNAUIOptionKey: quietly ? kNAUIOptionNoUI : kNAUIOptionAllowUI])
        var request: AsyncRequestID?
        let status = NetFSMountURLAsync(url as CFURL, nil, nil, nil, how, nil, &request, .global()) { status, _, _ in report(status) }
        if status != 0 { report(status) }
    }

    /// Connects to a server the viewer named ("smb://nas.local"), or a folder it shares ("smb://nas/Films"), with
    /// macOS's own windows for the password and the choice of folder. Calls back with why it didn't, or where the
    /// shared folders are on this Mac. (Neither: the viewer pressed Cancel.)
    static func open(_ address: URL, name: String, then done: @escaping @Sendable @MainActor (_ problem: String?, _ places: [String]) -> Void) {
        let report: @Sendable (Int32, [String]) -> Void = { status, places in
            Trace.note("connecting to a server: \(status), \(places.count) places")
            // (One that was connected already may not be named; perhaps by another address: then it's among all the drives.)
            var there = places
            if there.isEmpty, status == 0 || status == EEXIST { there = NetworkDrive.within(address).map(\.path) }
            if there.isEmpty, status == 0 || status == EEXIST { there = ["/Volumes"] }
            let nobody = status == ENOENT && address.path().count < 2 // (no folder was asked for: it's the server that isn't there)
            let problem = there.isEmpty ? words(for: nobody ? EHOSTUNREACH : status, name: name, asked: true) : nil
            DispatchQueue.main.async { [there] in MainActor.assumeIsolated { done(problem, there) } }
        }
        if let standIn {
            DispatchQueue.global().async { report(standIn(address.absoluteString), []) }
            return
        }
        let how = NSMutableDictionary(dictionary: [kNAUIOptionKey: kNAUIOptionAllowUI])
        var request: AsyncRequestID?
        let status = NetFSMountURLAsync(address as CFURL, nil, nil, nil, how, nil, &request, .global()) { status, _, places in
            report(status, places as? [String] ?? [])
        }
        if status != 0 { report(status, []) }
    }

    /// (`asked`: macOS asked the viewer for the name and password just now.)
    private static func words(for status: Int32, name: String, asked: Bool = false) -> String? {
        switch status {
        case 0, EEXIST, ECANCELED, -128: nil // connected, connected already, or Cancel
        case EAUTH, EACCES, EPERM: "“\(name)” didn’t take the name or password." + (asked ? "" : " Connect to it in Finder once, and let macOS remember them.")
        case ENOENT, ENODEV: "The server is there, but it doesn’t share “\(name)” any more."
        case -5998, -6003: "“\(name)” is there, but it shares no folders with that name and password." // (ENETFSNOSHARESAVAIL)
        case -5999, -6004: "“\(name)” wants a name and password of its own."
        default: "“\(name)” didn’t answer. Check that it’s switched on, and that this Mac is on the same network."
        }
    }
}
