// Servers of the viewer's own, whatever they speak: SFTP (D95) or FTP (D98). What the rest of Tunnel knows of them is
// here; how each is talked to is in ServerFilms.swift and FTPFilms.swift. Tunnel only ever reads. A password is kept
// in memory alone, or in the keychain for a server in the library (D97).
import Foundation

/// Whose server: "sftp://anna@nas.local:2222".
struct ServerAddress: Hashable, Sendable {
    /// `ftps` is FTP that's protected, and nothing less; `ftp` is one the viewer was warned about.
    enum Kind: String, Sendable, CaseIterable {
        case sftp, ftps, ftp
        var name: String { self == .sftp ? "SFTP" : "FTP" }
        var port: Int { self == .sftp ? 22 : 21 }
    }

    let kind: Kind
    let user: String
    let host: String
    let port: Int?

    init?(_ url: URL) {
        guard let kind = url.scheme.flatMap(Kind.init), let host = url.host(percentEncoded: false), let user = url.user(percentEncoded: false), !user.isEmpty else { return nil }
        // (Nothing that ssh, or a shell in the viewer's own settings for it, could take for something else.)
        let plain = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: ".-_:%"))
        guard !host.hasPrefix("-"), host.unicodeScalars.allSatisfy({ $0.isASCII && plain.contains($0) }),
              !user.hasPrefix("-"), !user.unicodeScalars.contains(where: { $0.value < 32 || $0.value == 127 }) else { return nil }
        self.init(kind, user: user, host: host, port: url.port)
    }

    private init(_ kind: Kind, user: String, host: String, port: Int?) {
        (self.kind, self.user, self.host, self.port) = (kind, user, host, port == kind.port ? nil : port)
    }

    /// The same server, talked to another way.
    func by(_ kind: Kind, port: Int? = nil) -> ServerAddress { ServerAddress(kind, user: user, host: host, port: port ?? self.port) }

    /// How to talk to a server the viewer typed the address of: FTP protected first, and unprotected only once they
    /// have said that's all right. (Protected servers of an older kind are at a door of their own.)
    func choices(unprotected: Bool) -> [ServerAddress] {
        if kind == .sftp { return [self] }
        if unprotected { return [by(.ftp)] }
        return kind == .ftps && port == nil ? [self, by(.ftps, port: Self.early)] : [by(.ftps)]
    }
    /// Where FTP is protected from the first word on. (Self-tests can't open a door that low.)
    static let early = SelfTest.enabled ? ProcessInfo.processInfo.environment["TUNNEL_EARLY_PORT"].flatMap(Int.init) ?? 990 : 990

    static func isOne(_ link: String) -> Bool { Kind.allCases.contains { link.hasPrefix($0.rawValue + "://") } }

    /// A place on it, by its path there: "sftp://anna@nas.local/Films/a%20b.mkv".
    func url(_ path: String) -> URL {
        var parts = URLComponents()
        (parts.scheme, parts.user, parts.port) = (kind.rawValue, user, port)
        parts.encodedHost = webHost
        parts.path = path.hasPrefix("/") ? path : "/" + path
        return parts.url!
    }

    /// As a link writes it.
    var webHost: String { host.contains(":") ? "[\(host.replacing("%", with: "%25"))]" : host.replacing("%", with: "%25") }

    /// The server itself, as the library knows it: "sftp://anna@nas.local:2222".
    var link: String { String(url("/").absoluteString.dropLast()) }

    /// The path on the server; one under the viewer's own folder there is written "/~/Films".
    static func path(_ url: URL) -> String {
        var path = url.path(percentEncoded: false)
        while path.count > 1, path.hasSuffix("/") { path.removeLast() }
        return path == "/~" ? "." : path.hasPrefix("/~/") ? String(path.dropFirst(3)) : path.isEmpty ? "/" : path
    }
}

extension WebProblem {
    /// What the viewer typed, for a server that asked; nil while it hasn't.
    func answer(_ typed: String) -> String? { asks == nil || (asks == "" && typed.isEmpty) ? nil : typed }
}

/// A server, and what's known of it: whoever reads from it shares this.
class FilmServer: @unchecked Sendable {
    let address: ServerAddress
    let lock = NSCondition()
    // Guarded by `lock`:
    fileprivate(set) var password: String?
    /// One it didn't take: never tried again by itself, as a server may lock out one who keeps guessing.
    private var refused: String?
    fileprivate(set) var trusted: String?
    /// It's another server than last time, and the viewer said that's right.
    var isMetAnew = false
    /// How many read from it now, or are looking.
    private(set) var readers = 0

    private let stateLock = NSLock()
    private var isInTrouble: WebProblem?
    /// Why the last try to connect to it failed; nil once it answers, and for one nobody has tried yet.
    var trouble: WebProblem? {
        get { stateLock.withLock { isInTrouble } }
        set {
            let isNews = stateLock.withLock { defer { isInTrouble = newValue }; return isInTrouble != newValue }
            if isNews { DispatchQueue.main.async { NotificationCenter.default.post(name: Self.changed, object: nil) } }
        }
    }

    /// A server began to answer, or stopped.
    static let changed = Notification.Name("TunnelServerChanged")

    private static let allLock = NSLock()
    private nonisolated(unsafe) static var all: [ServerAddress: FilmServer] = [:]
    static func at(_ address: ServerAddress) -> FilmServer {
        allLock.withLock {
            if let server = all[address] { return server }
            let server = address.kind == .sftp ? SFTPServer(address) : FTPServer(address)
            all[address] = server
            return server
        }
    }

    /// How many bytes came in from servers, for self-tests.
    static var received: Int64 { allLock.withLock { allReceived } }
    private nonisolated(unsafe) static var allReceived: Int64 = 0
    static func count(_ bytes: Int) { if SelfTest.enabled { allLock.withLock { allReceived += Int64(bytes) } } }

    init(_ address: ServerAddress) { self.address = address }

    /// A list Tunnel keeps of servers the viewer said are theirs.
    static func list(_ name: String) -> URL {
        LibraryModel.databaseURL.deletingLastPathComponent().appendingPathComponent(name + (SelfTest.enabled ? ViewerMemory.testSpace : ""))
    }

    /// The password, and the fingerprint the viewer said is theirs, for as long as Tunnel is open. `anew`: though
    /// the server had another last time. `code`: what it asked for besides, good for this once.
    func remember(password: String?, trusting fingerprint: String?, anew: Bool = false, code: String? = nil) {
        lock.withLock {
            if let password { (self.password, refused) = (password, nil) }
            if let fingerprint { (trusted, isMetAnew) = (fingerprint, anew) }
            hasHeard(password: password, code: code)
        }
    }
    /// With `lock` held.
    func hasHeard(password: String?, code: String?) {}

    /// It left the library.
    func forgetPassword() { lock.withLock { (password, refused) = (nil, nil) } }

    /// The viewer's password, or the one macOS hands over without asking them. With `lock` held.
    func word() -> String? {
        if let password { return password }
        if case .password(let kept) = Passwords.quietly(for: address.link), kept != refused { return kept }
        return nil
    }

    /// It didn't take it. With `lock` held.
    func refuse(_ word: String?) { (password, refused) = (nil, word) }

    /// Whether it wanted the password it was given: one that knows this Mac's key doesn't.
    var tookPassword: Bool { false }

    /// For a viewer who is waiting: macOS may ask them whether Tunnel may read the password it keeps for this
    /// server, as it wants to after each update of Tunnel's. Never on the main thread.
    func asViewer<T>(_ work: () throws(WebProblem) -> T) throws(WebProblem) -> T {
        lock.withLock { viewers += 1 }
        defer { lock.withLock { viewers -= 1 } }
        do { return try work() } catch {
            guard error.needsSignIn, lock.withLock({ password == nil && refused == nil }), Passwords.quietly(for: address.link) == .behindAQuestion,
                  let word = Passwords.asking(for: address.link) else { throw error }
            remember(password: word, trusting: nil)
            return try work()
        }
    }
    /// The first of these that answers, or what's wrong with it.
    static func first<T>(of choices: [ServerAddress], _ work: (FilmServer) throws(WebProblem) -> T) throws(WebProblem) -> (address: ServerAddress, found: T) {
        var problem = WebLink.notAServer
        for (number, address) in choices.enumerated() {
            let server = at(address)
            do { return (address, try server.asViewer { () throws(WebProblem) in try work(server) }) } catch {
                let isAnswer = error.needsViewer || error.isUnprotected
                if number == 0 || isAnswer { problem = error }
                if isAnswer { break }
            }
        }
        throw problem
    }

    /// How many of them are waiting. (By itself, Tunnel asks no server for a code.)
    private(set) var viewers = 0

    func readerCame() { readers += 1 }

    /// With `lock` held.
    func readerGone() {
        readers -= 1
        // (The next film, or a picture for the timeline, may want it again in a moment.)
        DispatchQueue.global().asyncAfter(deadline: .now() + 20) { [self] in
            lock.withLock { if readers == 0 { hangUp() } }
        }
    }

    // MARK: What each kind does its own way. Each waits for the server: never on the main thread.

    /// Nobody reads from it any more. With `lock` held.
    func hangUp() {}
    /// Connects, unless it is already.
    func meet() throws(WebProblem) {}
    /// Looks into a folder; with `deep`, also into every one inside it.
    func look(in path: String, deep: Bool) throws(WebProblem) -> ServerTree { throw WebLink.notAServer }
    /// What it says about one file, or why it says nothing.
    func find(_ path: String) throws(WebProblem) -> ServerTree.Item { throw WebLink.notAServer }
    func reader(of film: ServerFilm) -> FilmReader { FilmReader() }

    /// What it says about one file.
    final func facts(of path: String) -> ServerTree.Item? { try? find(path) }

    /// A small file, whole: nil when it's gone, has changed since, or the server isn't answering.
    final func read(_ path: String, _ item: ServerTree.Item) -> Data? {
        guard item.size > 0 else { return nil }
        let reader = reader(of: ServerFilm(server: self, path: path, size: item.size, changed: item.changed))
        var all = Data(count: Int(item.size))
        let part = 1 << 20
        for start in stride(from: 0, to: all.count, by: part) {
            NetworkReading.giveWay() // the film playing comes first
            let count = min(part, all.count - start)
            let failed = all.withUnsafeMutableBytes { reader.read(from: Int64(start), into: $0.baseAddress!.assumingMemoryBound(to: UInt8.self) + start, count) }
            if failed != 0 { return nil }
        }
        return all
    }

    // MARK: What's of use there

    static let wanted = Episodes.videoExtensions.union(SubtitleFiles.extensions).union(LocalDetails.pictureTypes).union(["nfo", "sub"])
    /// What NAS boxes keep for themselves in every folder, and what was thrown away.
    private static let passedOver: Set<String> = ["@eaDir", "#recycle", "#snapshot", "lost+found", "$RECYCLE.BIN", "System Volume Information"]
    static func isLookedInto(_ name: String) -> Bool { !passedOver.contains(name) && (!name.hasPrefix(".") || name == ".actors") }
    /// A name that can be one, and isn't hidden.
    static func isShown(_ name: String) -> Bool {
        !name.isEmpty && !name.contains("/") && (!name.hasPrefix(".") || name == ".actors") && !name.unicodeScalars.contains { $0.value < 32 || $0.value == 127 }
    }
    static let tooMany = WebProblem(words: "There are too many folders in there. Choose the one with your films.")

    func silent() -> WebProblem {
        let problem = WebProblem(words: "\(address.host) isn’t answering any more. Try again in a while.")
        trouble = problem
        return problem
    }
}

/// A film on a server: how big it is, and how to open it there.
struct ServerFilm: Sendable {
    let server: FilmServer
    let path: String
    let size: Int64
    let changed: UInt32

    /// Connects, and finds out whether there's a film. Waits for the server: never on the main thread.
    static func meet(_ link: String) throws(WebProblem) -> ServerFilm {
        guard let url = URL(string: link), let address = ServerAddress(url) else { throw WebLink.notAServer }
        let server = FilmServer.at(address), path = ServerAddress.path(url)
        let item = try server.asViewer { () throws(WebProblem) in try server.find(path) }
        if item.isFolder { throw WebProblem(words: "That’s a folder. Tunnel needs the path of the film in it.") }
        guard item.size > 0 else { throw WebProblem(words: "That file is empty.") }
        let film = ServerFilm(server: server, path: path, size: item.size, changed: item.changed)
        knownLock.withLock { allKnown[link] = film }
        return film
    }

    private static let knownLock = NSLock()
    private nonisolated(unsafe) static var allKnown: [String: ServerFilm] = [:]
    static func known(_ link: String) -> ServerFilm? { knownLock.withLock { allKnown[link] } }
}

// MARK: Folders

/// What's in a folder on a server, and in those inside it, as far as Tunnel cares: films, and what goes with them.
struct ServerTree: Sendable, Equatable {
    struct Item: Sendable, Equatable {
        var size: Int64 = 0
        var changed: UInt32 = 0
        var isFolder = false
    }
    /// The folder, by its whole path there.
    let root: String
    /// By a folder's path: what's in it, by name.
    var folders: [String: [String: Item]] = [:]
    /// Folders inside it that the server won't show.
    var shut = Set<String>()

    static func path(_ name: String, in folder: String) -> String { folder == "/" ? "/" + name : folder + "/" + name }

    /// Whether something that once was inside isn't there any more. (A folder that won't be shown says nothing.)
    func isGone(_ path: String) -> Bool {
        guard root == "/" || path.hasPrefix(root + "/"), !shut.contains(where: { path.hasPrefix($0 + "/") }) else { return false }
        let folder = (path as NSString).deletingLastPathComponent
        return folders[folder]?[(path as NSString).lastPathComponent] == nil
    }

    /// The files in it whose names end so, by path.
    func files(ending extensions: Set<String>) -> [(path: String, item: Item)] {
        folders.flatMap { folder, names in
            names.compactMap { name, item in
                item.isFolder || !extensions.contains((name as NSString).pathExtension.lowercased()) ? nil : (Self.path(name, in: folder), item)
            }
        }
    }
}
