// Films at the end of a web link (D90). The engine reads them through here (`tn_set_link_reader`), with
// macOS's own networking: a stretch of the file at a time, each asked for as it's needed, so the film can
// jump anywhere and nothing is left on the disk. Links that need no protection (http) are taken only to
// the viewer's own network. A name and password are kept in memory alone, and shown to that server alone.
import CTunnel
import Foundation

/// Why a link can't be played, in words for the viewer.
struct WebProblem: Error, Equatable {
    let words: String
    /// The server wants a name and password first.
    var needsSignIn = false
    /// A server nobody has met before: the viewer has to say whether this is theirs.
    var fingerprint: String?
    /// It has another fingerprint than the server that was there last time.
    var isAnother = false
    /// It wants something else too, such as a code, and asks for it in these words; empty when they aren't known yet.
    var asks: String?
    /// The way there isn't protected: the viewer has to say whether that's all right, before a password goes out.
    var isUnprotected = false
    /// Trying again by itself can't help: the viewer has to say something first.
    var needsViewer: Bool { needsSignIn || fingerprint != nil || asks != nil }
}

/// Hands the engine the bytes of a film that isn't a file: at the end of a web link, or on a server.
class FilmReader {
    /// Fills it whole, and waits until it can: 0, or an error. From one thread at a time.
    func read(from offset: Int64, into out: UnsafeMutablePointer<UInt8>, _ count: Int) -> Int32 { -EINVAL }
    /// The film jumped; or, for good, nobody reads it any more, and a read that's waiting returns at once.
    func leave(forGood: Bool) {}

    static let register: Void = tn_set_link_reader(
        { link, film, size in
            guard let link else { return -ENOENT }
            let name = String(cString: link)
            if let found = ServerFilm.known(name) {
                film?.pointee = Unmanaged<FilmReader>.passRetained(found.server.reader(of: found)).toOpaque()
                size?.pointee = found.size
            } else if let found = WebFilm.known(name) {
                film?.pointee = Unmanaged<FilmReader>.passRetained(WebReader(found)).toOpaque()
                size?.pointee = found.knownSize
            } else { return -ENOENT }
            return 0
        },
        { film, offset, out, count in
            guard let film, let out else { return -EINVAL }
            return Unmanaged<FilmReader>.fromOpaque(film).takeUnretainedValue().read(from: offset, into: out, Int(count))
        },
        { film, forGood in film.map { Unmanaged<FilmReader>.fromOpaque($0).takeUnretainedValue().leave(forGood: forGood) } },
        { film in film.map { Unmanaged<FilmReader>.fromOpaque($0).release() } })
}

enum WebLink {
    static func isLink(_ path: String) -> Bool { path.hasPrefix("https://") || path.hasPrefix("http://") || ServerAddress.isOne(path) }

    /// The link in what the viewer pasted, without the name and password it may carry.
    static func read(_ text: String) throws(WebProblem) -> (url: URL, signIn: URLCredential?) {
        var text = text.trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: "<>\"“”'")))
        if !text.contains("://"), text.contains("."), !text.contains(" "), !text.hasPrefix("/") {
            text = (URL(string: "https://" + text)?.host().map(isOwnNetwork) == true ? "http://" : "https://") + text
        }
        guard let url = URL(string: text), var parts = URLComponents(url: url, resolvingAgainstBaseURL: false),
              let scheme = parts.scheme?.lowercased(), case let host = url.host() ?? "", !host.isEmpty || scheme == "file" else {
            throw WebProblem(words: "That doesn’t look like a link. A link to a film looks like https://example.com/film.mkv.")
        }
        switch scheme {
        case "https", "sftp", "ftp", "ftps": break
        case "http": guard isOwnNetwork(host) else { throw unprotected }
        case "smb", "nfs", "afp": throw WebProblem(words: "That’s a shared folder, not a film. Connect to it in Finder (Go > Connect to Server), then add the folder to your library.")
        case "file": throw WebProblem(words: "That’s a file on this Mac. Open it with File > Open.")
        default: throw WebProblem(words: "Tunnel can’t open \(scheme) links yet. Links that begin with https:// work.")
        }
        var signIn: URLCredential?
        if let user = parts.user, !user.isEmpty { signIn = URLCredential(user: user, password: parts.password ?? "", persistence: .forSession) }
        (parts.scheme, parts.user, parts.password, parts.fragment) = (scheme, nil, nil, nil)
        guard let bare = parts.url else { throw WebProblem(words: "That doesn’t look like a link. A link to a film looks like https://example.com/film.mkv.") }
        return (bare, signIn)
    }

    static let notAServer = WebProblem(words: "That doesn’t look like a server’s address. One looks like sftp://nas.local/Films/film.mkv.")

    /// A film on a server, with the name to sign in with in its address: that's part of where it is.
    static func onServer(_ url: URL, user: String) throws(WebProblem) -> URL {
        guard var parts = URLComponents(url: url, resolvingAgainstBaseURL: false) else { throw notAServer }
        (parts.user, parts.query) = (user, nil)
        guard let url = parts.url, ServerAddress(url) != nil, url.path().count > 1 else { throw notAServer }
        return url
    }

    static let unprotected = WebProblem(words: "That link isn’t protected: anybody on the way could see or change what it brings. Try it with https:// at the start. (On your own network http:// is fine.)")

    /// Whether a link may lead on to another: always to a server that's protected, but never off the web into
    /// the viewer's own network.
    static func mayLead(from link: URL, to: URL) -> Bool {
        guard let host = to.host(), !host.isEmpty else { return false }
        let own = isOwnNetwork(host), wasOwn = isOwnNetwork(link.host() ?? "")
        return switch to.scheme?.lowercased() {
        case "https": !own || wasOwn
        case "http": own && wasOwn
        default: false
        }
    }

    /// This Mac, a name without dots, or an address nobody outside the viewer's network can have.
    static func isOwnNetwork(_ host: String) -> Bool {
        let host = host.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "[]"))
        var v6 = in6_addr()
        if host.contains(":") {
            guard inet_pton(AF_INET6, String(host.prefix { $0 != "%" }), &v6) == 1 else { return false }
            let bytes = withUnsafeBytes(of: v6) { Array($0) }
            return bytes[0] & 0xFE == 0xFC || (bytes[0] == 0xFE && bytes[1] & 0xC0 == 0x80) || (bytes.dropLast().allSatisfy { $0 == 0 } && bytes[15] == 1)
        }
        var v4 = in_addr()
        if inet_pton(AF_INET, host, &v4) == 1 {
            let b = withUnsafeBytes(of: v4) { Array($0) }
            return b[0] == 10 || b[0] == 127 || (b[0] == 172 && b[1] & 0xF0 == 16) || (b[0] == 192 && b[1] == 168) || (b[0] == 169 && b[1] == 254)
                || (b[0] == 100 && b[1] & 0xC0 == 64) // (Tailscale and the like)
        }
        return host.hasSuffix(".local") || (!host.isEmpty && !host.contains("."))
    }
}

extension URL {
    /// What the engine opens a film by, and its size is kept under: a file's path, or the whole link.
    var filmPath: String { isFileURL ? path : absoluteString }

    /// The film's file name: for a link, the one its server gives it.
    var filmName: String {
        guard !isFileURL else { return lastPathComponent }
        if let name = WebFilm.known(absoluteString)?.name { return name }
        return ["", "/"].contains(lastPathComponent) ? host() ?? absoluteString : lastPathComponent
    }

    /// For reading the title out of a film's name and the folders it's in.
    var titled: URL { isFileURL || filmName == lastPathComponent ? self : URL(filePath: "/" + filmName, directoryHint: .notDirectory) }
}

/// A stretch of a film, being asked for or here. Everything in it is guarded by its film's `lock`.
private final class Stretch {
    let start: Int64
    let end: Int64
    /// Asked to find out what the link is: `judge` looks at whatever comes back.
    let isMeeting: Bool
    var bytes = Data()
    var response: HTTPURLResponse?
    /// Nothing more comes: it's whole, or the request failed.
    var isOver = false
    var problem: (any Error)?
    /// The film has jumped since.
    var isLeft = false
    var used = Date()
    var task: URLSessionDataTask?

    /// Where the request itself begins: after what's here already.
    let from: Int64

    /// `has`: what came of it before another request broke off.
    init(_ start: Int64, _ end: Int64, has: Data, meeting: Bool) {
        (self.start, self.end, bytes, isMeeting) = (start, end, has, meeting)
        from = start + Int64(has.count)
    }

    var isWhole: Bool { Int64(bytes.count) >= end - start }
    /// Enough came to ask on from there at once, should it break off.
    var isGettingOn: Bool { start + Int64(bytes.count) - from >= 64 << 10 }
}

/// What's known about the film at the end of a link, since it was first opened: its name, its size and how
/// its server wants to be asked.
final class WebFilm: NSObject, URLSessionDataDelegate, @unchecked Sendable {
    let link: URL
    fileprivate let lock = NSCondition()
    // Guarded by `lock`:
    private(set) var size: Int64 = 0
    private var learnedName: String?
    /// Where the link leads. Asked straight away from then on, until that stops working.
    private var leadsTo: URL
    private var signIn: URLCredential?
    private var session: URLSession?
    private var asked: [Int: Stretch] = [:]
    private var readers = 0
    /// What was asked to get to know it, for the first who reads it.
    private var first: Stretch?

    /// The first request of a place, and the most of one that reads on.
    static let least: Int64 = 1 << 20, most: Int64 = 8 << 20
    /// A server that says nothing for this long isn't answering.
    static let silence = 15.0


    private static let knownLock = NSLock()
    private nonisolated(unsafe) static var allKnown: [String: WebFilm] = [:]

    static func known(_ link: String) -> WebFilm? { knownLock.withLock { allKnown[link] } }

    /// The name and password for a link, for as long as Tunnel is open.
    static func signIn(_ credential: URLCredential?, to link: URL) {
        let film = make(link)
        film.lock.withLock { if let credential { film.signIn = credential } }
    }

    private static func make(_ link: URL) -> WebFilm {
        knownLock.withLock {
            if let film = allKnown[link.absoluteString] { return film }
            let film = WebFilm(link)
            allKnown[link.absoluteString] = film
            return film
        }
    }

    private init(_ link: URL) { (self.link, leadsTo) = (link, link) }

    var name: String? { lock.withLock { learnedName } }
    fileprivate var knownSize: Int64 { lock.withLock { size } }
    var host: String { link.host() ?? "The server" }

    // MARK: Getting to know it

    /// Asks for the film's beginning, and finds out whether it's a film that can be played from there.
    /// Waits for the server: never on the main thread.
    static func meet(_ path: String) throws -> WebFilm {
        guard let link = URL(string: path) else { throw WebProblem(words: "That doesn’t look like a link.") }
        let film = make(link)
        film.lock.lock()
        defer { film.lock.unlock() }
        film.leadsTo = link
        let beginning = film.ask(0, Self.least, meeting: true)
        let deadline = Date().addingTimeInterval(25)
        // (A look at the first bytes tells a web page that pretends to be a film.)
        while !beginning.isOver, beginning.response == nil || beginning.bytes.count < 512, film.lock.wait(until: deadline) {}
        do {
            film.size = try film.judge(beginning)
        } catch {
            film.drop(beginning)
            film.restIfUnread()
            throw error
        }
        if let to = beginning.response?.url { film.leadsTo = to }
        film.learnedName = film.name(from: beginning.response)
        if let old = film.first { film.drop(old) }
        film.first = beginning
        return film
    }

    /// The film's size, or what's wrong with what came back.
    private func judge(_ beginning: Stretch) throws(WebProblem) -> Int64 {
        guard let response = beginning.response else { throw words(for: beginning.problem) }
        let type = (response.mimeType ?? "").lowercased()
        let start = String(decoding: beginning.bytes.prefix(512), as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        switch response.statusCode {
        case 200, 206: break
        case 401, 407:
            throw WebProblem(words: signIn == nil ? "\(host) asks for a name and password." : "\(host) didn’t take that name or password.", needsSignIn: true)
        case 403: throw WebProblem(words: "\(host) won’t hand this film over. The link may have run out, or be meant for somebody signed in.")
        case 404, 410: throw WebProblem(words: "There’s nothing at that link any more.")
        case 416: throw WebProblem(words: "The file at that link is empty.")
        case 300..<400: throw WebLink.unprotected // (one that wasn't followed, below)
        default: throw WebProblem(words: "\(host) answered with an error (\(response.statusCode)). Try again in a while.")
        }
        if type.contains("mpegurl") || type == "application/dash+xml" || start.hasPrefix("#extm3u") || (start.hasPrefix("<?xml") && start.contains("<mpd")) {
            throw WebProblem(words: "That’s a stream, which Tunnel can’t play. It needs a link to the film’s file.")
        }
        if type == "text/html" || type == "application/xhtml+xml" || start.hasPrefix("<!doctype html") || start.hasPrefix("<html") {
            throw WebProblem(words: "That link opens a web page, not a film. Tunnel needs the link to the film’s file, as a page’s Download button has it.")
        }
        guard response.statusCode == 206, let part = Self.part(response), part.start == 0 else {
            throw WebProblem(words: "\(host) hands its files over only from beginning to end, so Tunnel couldn’t jump in the film. Download it, then open the file.")
        }
        guard part.of > 0 else { throw WebProblem(words: "The file at that link is empty.") }
        return part.of
    }

    private func words(for problem: (any Error)?) -> WebProblem {
        switch (problem as? URLError)?.code {
        case .cannotFindHost, .dnsLookupFailed: WebProblem(words: "There’s no server called \(host). Check the link for a slip of the finger.")
        case .notConnectedToInternet, .dataNotAllowed: WebProblem(words: "This Mac isn’t online.")
        case .appTransportSecurityRequiresSecureConnection: WebLink.unprotected
        case .secureConnectionFailed, .serverCertificateUntrusted, .serverCertificateHasBadDate, .serverCertificateHasUnknownRoot, .serverCertificateNotYetValid:
            WebProblem(words: "\(host) can’t show that it’s who it says it is (its certificate isn’t valid), so Tunnel won’t read from it.")
        case .httpTooManyRedirects: WebProblem(words: "That link goes round in circles.")
        default: WebProblem(words: "\(host) isn’t answering. Check the link, and that this Mac is online.")
        }
    }

    /// "bytes 0-1048575/734003200"
    fileprivate static func part(_ response: HTTPURLResponse) -> (start: Int64, of: Int64)? {
        guard let range = response.value(forHTTPHeaderField: "Content-Range"), let slash = range.lastIndex(of: "/"), let dash = range.firstIndex(of: "-"),
              let space = range.firstIndex(of: " "), space < dash, dash < slash, let start = Int64(range[range.index(after: space)..<dash]),
              let of = Int64(range[range.index(after: slash)...]) else { return nil }
        return (start, of)
    }

    private func name(from response: HTTPURLResponse?) -> String? {
        if let given = response?.value(forHTTPHeaderField: "Content-Disposition"), given.lowercased().contains("filename"),
           let name = response?.suggestedFilename, !name.isEmpty { return name.removingPercentEncoding ?? name } // ("Sprite%20Fright.mp4", some say)
        // A short link's own name says nothing: the file's, where it leads, may.
        if Episodes.videoExtensions.contains(link.pathExtension.lowercased()) { return nil }
        return response?.url.flatMap { Episodes.videoExtensions.contains($0.pathExtension.lowercased()) ? $0.lastPathComponent : nil }
    }

    // MARK: Asking (with `lock` held)

    fileprivate func ask(_ start: Int64, _ end: Int64, has: Data = Data(), meeting: Bool = false) -> Stretch {
        let stretch = Stretch(start, end, has: has, meeting: meeting)
        var request = URLRequest(url: leadsTo)
        request.setValue("bytes=\(stretch.from)-\(end - 1)", forHTTPHeaderField: "Range")
        request.setValue("identity", forHTTPHeaderField: "Accept-Encoding")
        let task = openSession().dataTask(with: request)
        stretch.task = task
        asked[task.taskIdentifier] = stretch
        task.resume()
        return stretch
    }

    fileprivate func drop(_ stretch: Stretch) {
        stretch.isOver = true
        if let task = stretch.task { asked[task.taskIdentifier] = nil; task.cancel() }
    }

    /// What it led to no longer works: the link itself is followed again.
    fileprivate func startFromTheLink() { leadsTo = link }

    private func openSession() -> URLSession {
        if let session { return session }
        let how = URLSessionConfiguration.ephemeral // nothing on the disk: no cache, no cookies kept
        how.urlCache = nil
        how.requestCachePolicy = .reloadIgnoringLocalCacheData
        how.timeoutIntervalForRequest = Self.silence
        how.waitsForConnectivity = false
        let new = URLSession(configuration: how, delegate: self, delegateQueue: nil)
        session = new
        return new
    }

    fileprivate func take() -> Stretch? {
        readers += 1
        defer { first = nil }
        return first
    }

    fileprivate func readerGone() {
        lock.withLock {
            readers -= 1
            restIfUnread()
        }
    }

    private func restIfUnread() {
        guard readers == 0, first == nil else { return }
        session?.invalidateAndCancel()
        session = nil
        asked.removeAll()
    }

    // MARK: What macOS says about the requests

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive response: URLResponse, completionHandler: @escaping (URLSession.ResponseDisposition) -> Void) {
        let goesOn = lock.withLock { () -> Bool in
            guard let stretch = asked[dataTask.taskIdentifier], let response = response as? HTTPURLResponse else { return false }
            defer { lock.broadcast() }
            stretch.response = response
            if stretch.isMeeting { return true }
            // The very stretch that was asked for, of the very same file.
            if response.statusCode == 206, let part = Self.part(response), part.start == stretch.from, part.of == size { return true }
            stretch.isOver = true
            return false
        }
        completionHandler(goesOn ? .allow : .cancel)
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        lock.withLock {
            guard let stretch = asked[dataTask.taskIdentifier], !stretch.isOver else { return }
            if stretch.bytes.isEmpty { stretch.bytes.reserveCapacity(Int(stretch.end - stretch.start)) }
            stretch.bytes.append(data.prefix(max(0, Int(stretch.end - stretch.start) - stretch.bytes.count)))
            if stretch.isWhole { stretch.isOver = true }
            lock.broadcast()
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: (any Error)?) {
        lock.withLock {
            guard let stretch = asked.removeValue(forKey: task.taskIdentifier) else { return }
            (stretch.isOver, stretch.problem, stretch.task) = (true, error, nil)
            lock.broadcast()
        }
    }

    /// A link that leads somewhere else is followed, where it may (`WebLink.mayLead`).
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest,
                    completionHandler: @escaping (URLRequest?) -> Void) {
        guard let to = request.url, WebLink.mayLead(from: link, to: to) else { return completionHandler(nil) }
        var request = request
        request.setValue(task.originalRequest?.value(forHTTPHeaderField: "Range"), forHTTPHeaderField: "Range")
        completionHandler(request)
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didReceive challenge: URLAuthenticationChallenge,
                    completionHandler: @escaping (URLSession.AuthChallengeDisposition, URLCredential?) -> Void) {
        let space = challenge.protectionSpace
        let asksForName = [NSURLAuthenticationMethodDefault, NSURLAuthenticationMethodHTTPBasic, NSURLAuthenticationMethodHTTPDigest].contains(space.authenticationMethod)
        let isTheSame = space.host == link.host() && (space.protocol == "https" || space.port == link.port ?? 80)
        guard asksForName, !space.isProxy(), isTheSame, challenge.previousFailureCount == 0, let signIn = lock.withLock({ signIn }) else {
            return completionHandler(.performDefaultHandling, nil)
        }
        completionHandler(.useCredential, signIn)
    }
}

/// Reads a film at the end of a link for one who plays it or looks at it.
private final class WebReader: FilmReader {
    private let film: WebFilm
    // Guarded by the film's lock:
    private var stretches: [Stretch]
    private var failures = 0
    private var notBefore = Date.distantPast
    private var isOver = false

    init(_ film: WebFilm) {
        self.film = film
        stretches = film.lock.withLock { film.take().map { [$0] } ?? [] }
        super.init()
    }

    deinit { film.readerGone() }

    /// Waits for the bytes. A stretch that breaks off is asked for from there on; one that fails is an error,
    /// and asked again, the server is too, after a rest.
    override func read(from offset: Int64, into out: UnsafeMutablePointer<UInt8>, _ count: Int) -> Int32 {
        film.lock.lock()
        defer { film.lock.unlock() }
        let end = offset + Int64(count)
        guard offset >= 0, count > 0, end <= film.size else { return -EINVAL }
        while !isOver {
            if let stretch = stretches.first(where: { $0.start <= offset && end <= $0.end }) {
                stretch.used = Date()
                let from = Int(offset - stretch.start)
                if stretch.bytes.count >= from + count {
                    stretch.bytes.copyBytes(to: out, from: from..<from + count)
                    failures = 0
                    return 0
                }
                if stretch.isOver {
                    stretches.removeAll { $0 === stretch }
                    film.startFromTheLink()
                    if stretch.isGettingOn {
                        ask(from: offset, atLeast: end, has: Data(stretch.bytes.dropFirst(from)))
                        continue
                    }
                    failures += 1
                    notBefore = Date().addingTimeInterval(min(0.25 * pow(2, Double(failures)), 5))
                    return -EIO
                }
                film.lock.wait()
            } else if Date() < notBefore {
                _ = film.lock.wait(until: notBefore)
            } else {
                ask(from: offset, atLeast: end)
            }
        }
        return -ECANCELED
    }

    private func ask(from offset: Int64, atLeast end: Int64, has: Data = Data()) {
        // Reading on from a stretch that's done, the next is twice as long.
        let before = stretches.first { $0.end == offset }
        let length = before.map { min(max(($0.end - $0.start) * 2, WebFilm.least), WebFilm.most) } ?? WebFilm.least
        var gone = stretches.filter { $0 === before || $0.isLeft }
        let kept = stretches.filter { stretch in !gone.contains { $0 === stretch } }.sorted { $0.used > $1.used }
        gone += kept.dropFirst(3)
        gone.forEach(film.drop)
        stretches = Array(kept.prefix(3)) + [film.ask(offset, min(max(offset + length, end), film.size), has: has)]
    }

    override func leave(forGood: Bool) {
        film.lock.withLock {
            stretches.forEach { $0.isLeft = true }
            guard forGood else { return }
            isOver = true
            stretches.forEach(film.drop)
            stretches.removeAll()
            film.lock.broadcast()
        }
    }
}
