// Films on an FTP server (D98), through macOS's own libcurl. FTP is old: it hands over one file per connection, from
// one place on to the end, and most of it was never protected. Tunnel asks for a protected connection (TLS) first and
// settles for less only after the viewer has read what that means, before a password goes out; which of the two it is
// stands in the server's address, "ftps:" or "ftp:", so it's never quietly let go again. It only ever reads.
import CryptoKit
import CTunnel
import Foundation
import Security

/// One connection to the server, for one thing at a time, from one thread at a time.
private final class FTPLine {
    /// What came of a request: curl's word for it, and the server's last answers.
    struct Outcome {
        var code: CURLcode
        /// The number the server's last answer begins with.
        var reply: Int
        var replies: [String]
        /// Every number it said, however long its welcome was.
        var numbers: Set<Int>
        var isFine: Bool { code == CURLE_OK }
        /// The server let Tunnel in before it went wrong.
        var isIn: Bool { said(230, 232) || !hasBegun }
        /// It speaks SSH, as a server that offers SFTP does.
        var isSSH = false
        func said(_ some: Int...) -> Bool { !numbers.isDisjoint(with: some) }
        /// It was a new connection, not one that was idle.
        var hasBegun = false
        var refused = false
        var words: String { replies.last.map { String($0.dropFirst(4)).trimmingCharacters(in: .whitespacesAndNewlines) } ?? "" }
    }

    /// What a request does while it runs. The closures are called from within `ask`.
    struct Request {
        var url: String
        var order: String?
        var hasBody = true
        var from: Int64 = 0
        var wantsDate = false
        /// Goes into the file's folder first, instead of giving its whole path at once.
        var walks = true
        /// Takes in what comes; false calls it off.
        var take: (UnsafeRawBufferPointer) -> Bool = { _ in true }
        var isCalledOff: () -> Bool = { false }
    }

    let word: String?
    private let curl: UnsafeMutableRawPointer
    private let address: ServerAddress
    private var request = Request(url: "")
    private var replies: [String] = []
    private var numbers = Set<Int>()
    private var isSSH = false
    private var isNew = true
    /// Nothing more can be asked on it.
    var isSpent = false
    var used = Date()

    private static let ready: Void = { curl_global_init(Int(CURL_GLOBAL_DEFAULT)) }()

    init?(_ address: ServerAddress, word: String?) {
        _ = Self.ready
        guard let curl = curl_easy_init() else { return nil }
        (self.address, self.word, self.curl) = (address, word, curl)
    }

    deinit { curl_easy_cleanup(curl) } // (says goodbye to the server)

    /// For pictures: every FTP server is this one ("127.0.0.1:2419"), whatever it's called.
    private static let pretended = SelfTest.enabled ? ProcessInfo.processInfo.environment["TUNNEL_FTP_PLACE"] : nil

    /// Where a path is, as curl reads it: a whole path from the top, or nothing for the viewer's own folder.
    static func url(_ address: ServerAddress, _ path: String?, isFolder: Bool) -> String {
        // (One port is protected from the first word on; elsewhere the protection is asked for once connected.)
        let start = "\(address.kind == .ftps && address.port == ServerAddress.early ? "ftps" : "ftp")://\(pretended ?? "\(address.webHost):\(address.port ?? 21)")/"
        guard let path else { return start }
        var plain = CharacterSet.alphanumerics.intersection(CharacterSet(charactersIn: Unicode.Scalar(0)..<Unicode.Scalar(128)))
        plain.insert(charactersIn: "-._~/")
        let written = path.dropFirst().addingPercentEncoding(withAllowedCharacters: plain) ?? ""
        return start + "%2F" + written + (isFolder && !written.isEmpty ? "/" : "")
    }

    /// `pin`: the key the server has to show, which the viewer said is theirs; without one, a certificate that
    /// macOS trusts. `onlyLook`: goes no further than the certificate, and says nothing to the server.
    func ask(_ request: Request, pin: String? = nil, onlyLook: Bool = false) -> Outcome {
        (self.request, replies, numbers, isSSH) = (request, [], [], false)
        curl_easy_reset(curl) // (keeps the connection)
        func text(_ option: CURLoption, _ value: String) { _ = value.withCString { tn_curl_text(curl, option, $0) } }
        func number(_ option: CURLoption, _ value: Int) { tn_curl_number(curl, option, value) }
        text(CURLOPT_URL, request.url)
        text(CURLOPT_PROTOCOLS_STR, "ftp,ftps")
        text(CURLOPT_PROXY, "")
        number(CURLOPT_NOSIGNAL, 1)
        if !onlyLook, address.user != "anonymous" || word != nil {
            text(CURLOPT_USERNAME, address.user)
            text(CURLOPT_PASSWORD, word ?? "")
        }
        number(CURLOPT_CONNECTTIMEOUT, 15)
        number(CURLOPT_SERVER_RESPONSE_TIMEOUT, 20)
        (number(CURLOPT_TCP_KEEPALIVE, 1), number(CURLOPT_TCP_KEEPIDLE, 30), number(CURLOPT_TCP_KEEPINTVL, 15))
        number(CURLOPT_FTP_FILEMETHOD, Int((request.walks ? CURLFTPMETHOD_SINGLECWD : CURLFTPMETHOD_NOCWD).rawValue))
        if address.kind == .ftps {
            number(CURLOPT_USE_SSL, Int(CURLUSESSL_ALL)) // all of it, or nothing
            number(CURLOPT_FTPSSLAUTH, Int(CURLFTPAUTH_TLS.rawValue))
            if onlyLook || pin != nil {
                number(CURLOPT_SSL_VERIFYPEER, 0)
                number(CURLOPT_SSL_VERIFYHOST, 0)
                number(CURLOPT_CERTINFO, 1)
                // (A key nobody has: curl breaks off once it has seen the server's.)
                text(CURLOPT_PINNEDPUBLICKEY, onlyLook ? "sha256//" + Data(count: 32).base64EncodedString() : pin!)
            }
        }
        if let order = request.order { text(CURLOPT_CUSTOMREQUEST, order) }
        if !request.hasBody { number(CURLOPT_NOBODY, 1) }
        if request.wantsDate { number(CURLOPT_FILETIME, 1) }
        if request.from > 0 { tn_curl_place(curl, curl_off_t(request.from)) }
        number(CURLOPT_BUFFERSIZE, 256 << 10)
        let me = Unmanaged.passUnretained(self).toOpaque()
        tn_curl_body(curl, { bytes, size, count, me in
            guard let bytes, let me else { return 0 }
            let line = Unmanaged<FTPLine>.fromOpaque(me).takeUnretainedValue()
            FilmServer.count(size * count)
            return line.request.take(UnsafeRawBufferPointer(start: bytes, count: size * count)) ? size * count : -1
        }, me)
        tn_curl_replies(curl, { bytes, size, count, me in
            guard let bytes, let me else { return 0 }
            let line = Unmanaged<FTPLine>.fromOpaque(me).takeUnretainedValue()
            let reply = String(decoding: UnsafeRawBufferPointer(start: bytes, count: min(size * count, 600)), as: UTF8.self)
            if line.replies.isEmpty, reply.hasPrefix("SSH-") { line.isSSH = true }
            if let number = Int(reply.prefix(3)), (100..<600).contains(number) { line.numbers.insert(number) }
            line.replies.append(reply)
            if line.replies.count > 60 { line.replies.removeFirst(20) }
            return size * count
        }, me)
        tn_curl_watch(curl, { me, _, _, _, _ in
            guard let me else { return 1 }
            let line = Unmanaged<FTPLine>.fromOpaque(me).takeUnretainedValue()
            return line.isSSH || line.request.isCalledOff() ? 1 : 0
        }, me)
        let started = Date()
        let code = curl_easy_perform(curl)
        var outcome = Outcome(code: code, reply: tn_curl_said_number(curl, CURLINFO_RESPONSE_CODE), replies: replies, numbers: numbers)
        if SelfTest.enabled, code == CURLE_OK { Trace.note(String(format: "ftp: %@ from %lld after %.1f s, first %.1f s, %@", request.order ?? (request.hasBody ? "gets" : "looks"), request.from, Date().timeIntervalSince(started), tn_curl_said_seconds(curl, CURLINFO_STARTTRANSFER_TIME), tn_curl_said_number(curl, CURLINFO_NUM_CONNECTS) > 0 ? "new" : "known")) }
        if code != CURLE_OK, SelfTest.enabled { Trace.note("ftp: \(address.link) said \(code.rawValue) (\(String(cString: curl_easy_strerror(code)))), errno \(tn_curl_said_number(curl, CURLINFO_OS_ERRNO)), \(replies.suffix(2).map { $0.trimmingCharacters(in: .newlines) }), from \(request.from) after \(String(format: "%.1f s, first %.1f s", Date().timeIntervalSince(started), tn_curl_said_seconds(curl, CURLINFO_STARTTRANSFER_TIME)))") }
        outcome.isSSH = isSSH
        outcome.hasBegun = isNew || numbers.contains(220) || (replies.isEmpty && tn_curl_said_number(curl, CURLINFO_NUM_CONNECTS) > 0) // (220: its welcome)
        outcome.refused = tn_curl_said_number(curl, CURLINFO_OS_ERRNO) == Int(ECONNREFUSED)
        (isNew, used) = (false, Date())
        self.request.take = { _ in true }
        self.request.isCalledOff = { false }
        return outcome
    }

    /// The server said it begins where it was asked to; of a request without a body, that it could anywhere.
    var isFromThere: Bool { request.from == 0 || canBeginAnywhere }
    var canBeginAnywhere: Bool { numbers.contains(350) }
    /// How much comes, once the server has said; of a request without a body, how big the file is.
    var size: Int64 { Int64(tn_curl_said_size(curl, CURLINFO_CONTENT_LENGTH_DOWNLOAD_T)) }
    var changed: UInt32 { UInt32(clamping: Int64(tn_curl_said_size(curl, CURLINFO_FILETIME_T))) }
    /// The viewer's own folder on the server.
    var entry: String? { tn_curl_said_text(curl, CURLINFO_FTP_ENTRY_PATH).map { String(cString: $0) } }
    var certificate: Certificate? { tn_curl_certificate(curl).flatMap { Certificate(String(cString: $0)) } }
}

/// What a server shows to say who it is.
struct Certificate {
    /// As other programs show it: "12:AB:…", the whole certificate's SHA-256.
    let print: String
    /// Its key's, as curl compares it.
    let pin: String

    init?(_ text: String) {
        let lines = text.split(whereSeparator: \.isNewline).drop { !$0.hasPrefix("-----BEGIN") }.dropFirst().prefix { !$0.hasPrefix("-----END") }
        guard let whole = Data(base64Encoded: lines.joined()), let key = Self.key(in: whole) else { return nil }
        print = SHA256.hash(data: whole).map { String(format: "%02X", $0) }.joined(separator: ":")
        pin = "sha256//" + Data(SHA256.hash(data: key)).base64EncodedString()
    }

    /// The part of a certificate that holds its key: inside its first part, after an optional version, the number,
    /// how it's signed, who by, how long it's good for and who for.
    private static func key(in whole: Data) -> Data? {
        func part(_ bytes: Data) -> (kind: UInt8, whole: Data, inside: Data, rest: Data)? {
            let all = [UInt8](bytes.prefix(6))
            guard all.count >= 2 else { return nil }
            var length = Int(all[1]), start = 2
            if length >= 0x80 {
                let count = length & 0x7F
                guard (1...4).contains(count), all.count >= 2 + count else { return nil }
                length = all[2..<2 + count].reduce(0) { $0 << 8 | Int($1) }
                start += count
            }
            guard bytes.count >= start + length else { return nil }
            return (all[0], bytes.prefix(start + length), bytes.dropFirst(start).prefix(length), bytes.dropFirst(start + length))
        }
        guard let outer = part(whole), outer.kind == 0x30, let first = part(outer.inside), first.kind == 0x30, var next = part(first.inside) else { return nil }
        if next.kind == 0xA0 { guard let after = part(next.rest) else { return nil }; next = after }
        for _ in 0..<5 { guard let after = part(next.rest) else { return nil }; next = after }
        return next.kind == 0x30 ? Data(next.whole) : nil
    }
}

final class FTPServer: FilmServer, @unchecked Sendable {
    // Guarded by `lock`:
    /// Connections nobody uses at the moment.
    private var idle: [FTPLine] = []
    /// How many there are, the idle ones too; and how many of them look at folders, never more than four at once.
    private var open = 0, small = 0
    /// How many the server lets in at once: as many as it likes, until it says it's full.
    private var room = Int.max
    /// How many wait for one.
    private var waiting = 0
    /// A film's second connection worked, the one that brings lists and files.
    private var isThrough = false
    /// It finds a file only from within its folder. (Most take the whole path.)
    private var walks = false
    /// The folder of a film that's being opened, which is looked at again a moment later for what's beside it.
    private var lately: (folder: String, names: [Name], time: Date)?
    private var isPreparing = false
    /// It took the password.
    private var isIn = false
    private var given: String?
    /// The viewer's own folder there.
    private var home: String?
    /// It lists its folders the new way (MLSD), which leaves nothing to guess. Nil: not known yet.
    private var listsExactly: Bool?
    /// The certificate it showed, for the viewer to say whether it's theirs.
    private var shown: Certificate?

    override func hasHeard(password: String?, code: String?) {
        if let password, password != given { hangUp(); isIn = false }
        if let trusted, let shown, shown.print == trusted {
            Self.trust(shown.pin, for: place)
            (self.shown, isMetAnew) = (nil, false)
        }
    }

    override func forgetPassword() {
        super.forgetPassword()
        lock.withLock { hangUp(); isIn = false }
    }

    override var tookPassword: Bool { lock.withLock { isIn && given != nil } }

    override func hangUp() {
        guard !idle.isEmpty else { return }
        let gone = idle
        idle.removeAll()
        open -= gone.count
        DispatchQueue.global(qos: .utility).async { withExtendedLifetime(gone) {} } // (saying goodbye takes a moment)
    }

    /// How often a server couldn't be reached, for self-tests.
    static var failures: Int { pinLock.withLock { failed } }
    private nonisolated(unsafe) static var failed = 0

    // MARK: Certificates the viewer said are theirs

    static var known: URL { list("known-certificates") }
    private static let pinLock = NSLock()
    private var place: String { "\(address.host):\(address.port ?? 21)" }

    private static func pins() -> [String: String] { (try? Data(contentsOf: known)).flatMap { try? JSONDecoder().decode([String: String].self, from: $0) } ?? [:] }
    private static func trust(_ pin: String?, for place: String) {
        pinLock.withLock {
            var all = pins()
            all[place] = pin
            try? JSONEncoder().encode(all).write(to: known, options: .atomic)
        }
    }

    // MARK: Connecting

    /// A connection, one that's idle or a new one, as soon as there's room for it.
    private func take(forFilm: Bool = false, unless givenUp: () -> Bool = { false }) throws(WebProblem) -> FTPLine {
        let deadline = Date().addingTimeInterval(forFilm ? 20 : 10)
        while true {
            if let line = try takeNow(forFilm) { return line }
            // (Asked without the lock: whoever answers may hold one of their own.)
            if givenUp() || Date() >= deadline { throw busy() }
        }
    }

    /// The same, or nil after a moment without one.
    private func takeNow(_ forFilm: Bool) throws(WebProblem) -> FTPLine? {
        lock.lock()
        defer { lock.unlock() }
        let word = word()
        guard word != nil || address.user == "anonymous" else {
            let problem = WebProblem(words: "\(address.host) asks for a password.", needsSignIn: true)
            trouble = problem
            throw problem
        }
        if forFilm || small < 4 {
            if let line = idle.last {
                // (One nobody has used for minutes may be gone without a word.)
                if line.word == word, Date().timeIntervalSince(line.used) < 240 {
                    if !forFilm { small += 1 }
                    return idle.removeLast()
                }
                hangUp()
            }
            if open < room {
                guard let line = FTPLine(address, word: word) else { throw WebProblem(words: "Tunnel couldn’t start macOS’s curl.") }
                open += 1
                if !forFilm { small += 1 }
                return line
            }
        }
        waiting += 1
        _ = lock.wait(until: Date().addingTimeInterval(0.25))
        waiting -= 1
        return nil
    }

    private func give(back line: FTPLine, forFilm: Bool = false) {
        lock.withLock {
            if !forFilm { small -= 1 }
            if !line.isSpent, readers > 0, idle.count < 4 { idle.append(line) } else { open -= 1 }
            lock.broadcast()
        }
    }

    /// The server is full: waits until another of Tunnel's connections is gone, and a moment for it to notice.
    /// False when that takes too long.
    private func waitForRoom(until deadline: Date, unless givenUp: () -> Bool) -> Bool {
        let soon = Date().addingTimeInterval(0.3)
        lock.withLock { open -= 1; room = max(1, min(room, open)) }
        defer { lock.withLock { open += 1 } }
        while Date() < deadline, !givenUp() {
            let isTime = lock.withLock { () -> Bool in
                hangUp()
                if open < room, Date() >= soon { return true }
                waiting += 1
                _ = lock.wait(until: Date().addingTimeInterval(0.1))
                waiting -= 1
                return false
            }
            if isTime { return true }
        }
        return false
    }

    /// It lets in only a few at once: everybody gets along with one connection.
    fileprivate var isTight: Bool { lock.withLock { room < 4 } }
    /// So few that somebody waits for one.
    fileprivate var isWanted: Bool { lock.withLock { room < 4 && waiting > 0 } }

    /// For small things: a connection for as long as `work` takes.
    private func with<T>(_ work: (FTPLine) throws(WebProblem) -> T) throws(WebProblem) -> T {
        lock.withLock { readerCame() }
        defer { lock.withLock { readerGone() } }
        let line = try take()
        defer { give(back: line) }
        return try work(line)
    }

    /// Asks, and looks after everything that can be wrong with the connection itself. What the server says about
    /// the file or folder is in the outcome. `isPatient`: waits for a server that's full.
    private func ask(_ request: FTPLine.Request, on line: FTPLine, isPatient: Bool = true) throws(WebProblem) -> FTPLine.Outcome {
        let deadline = Date().addingTimeInterval(8)
        var isSecond = false
        while true {
            let pin = address.kind == .ftps ? Self.pinLock.withLock { Self.pins()[place] } : nil
            var outcome = line.ask(request, pin: pin)
            if pin != nil, outcome.code == CURLE_SSL_PINNEDPUBKEYNOTMATCH {
                // (It may have a proper certificate now, which macOS vouches for.)
                outcome = line.ask(request)
                if outcome.code == CURLE_PEER_FAILED_VERIFICATION { throw stranger(on: line, isAnother: true) }
                if outcome.isIn { Self.trust(nil, for: place) }
            }
            if request.isCalledOff() { line.isSpent = true; return outcome }
            // It lets in only so many at once: the others may be done in a moment.
            if isFull(outcome) {
                line.isSpent = true
                guard lock.withLock({ isIn }) else { throw busy() }
                guard waitForRoom(until: isPatient ? deadline : Date(), unless: request.isCalledOff) else { throw busy() }
                line.isSpent = false
                continue
            }
            if let problem = problem(outcome, on: line) {
                // (The server has hung up on one that was idle: a new one will do.)
                if !isSecond, !outcome.hasBegun, !problem.needsViewer, !outcome.said(125, 150) { isSecond = true; continue }
                if SelfTest.enabled, !problem.needsViewer { Self.pinLock.withLock { Self.failed += 1 } }
                line.isSpent = true
                trouble = problem
                throw problem
            }
            lock.withLock { (isIn, given, home, isThrough) = (true, line.word, line.entry ?? home, isThrough || outcome.said(125, 150)) }
            trouble = nil
            return outcome
        }
    }

    private func isFull(_ outcome: FTPLine.Outcome) -> Bool {
        if outcome.reply == 421 { return outcome.hasBegun }
        guard outcome.code == CURLE_LOGIN_DENIED || (outcome.reply == 530 && !outcome.isFine) else { return false }
        return ["too many", "maximum number", "connection limit", "already logged", "limit exceeded"].contains { outcome.words.localizedCaseInsensitiveContains($0) }
    }

    private func busy() -> WebProblem { WebProblem(words: "\(address.host) lets in only so many connections at once, and has no room now. Try again in a while.") }

    /// What's wrong with the connection, if anything is.
    private func problem(_ outcome: FTPLine.Outcome, on line: FTPLine) -> WebProblem? {
        let host = address.host
        if outcome.isSSH { return WebProblem(words: "\(host) offers SFTP there, not FTP. That’s the better of the two: put sftp:// in front of its address.") }
        switch outcome.code {
        // (What it says about the file or folder; and a file that broke off, or that Tunnel had enough of.)
        case CURLE_OK, CURLE_REMOTE_ACCESS_DENIED, CURLE_REMOTE_FILE_NOT_FOUND, CURLE_FTP_COULDNT_RETR_FILE, CURLE_PARTIAL_FILE, CURLE_WRITE_ERROR, CURLE_ABORTED_BY_CALLBACK: return nil
        case CURLE_COULDNT_RESOLVE_HOST: return WebProblem(words: "There’s no server called \(host). Check the address for a slip of the finger.")
        case CURLE_USE_SSL_FAILED:
            return WebProblem(words: "\(host) doesn’t protect its connections. Your name, your password and the films you watch would travel there in the open, where others on the network, or on the way, could read them.", isUnprotected: true)
        case CURLE_PEER_FAILED_VERIFICATION: return stranger(on: line, isAnother: false)
        case CURLE_SSL_CONNECT_ERROR: return WebProblem(words: "\(host) and this Mac couldn’t agree on how to protect the connection. The server’s FTP settings may be out of date.")
        case CURLE_LOGIN_DENIED:
            if line.word == nil { return WebProblem(words: "\(host) asks for a name and password.", needsSignIn: true) }
            lock.withLock { refuse(line.word); isIn = false }
            return WebProblem(words: "\(host) didn’t take that name or password.", needsSignIn: true)
        case CURLE_FTP_COULDNT_USE_REST: return onlyFromTheStart
        case CURLE_WEIRD_SERVER_REPLY where !outcome.isIn:
            return WebProblem(words: "\(host) doesn’t answer as an FTP server does. Check the address, and its port.")
        case _ where outcome.said(227, 229) && !outcome.said(125, 150):
            // (It let Tunnel in, and then the second connection, which brings the lists and films, didn't come about.)
            return WebProblem(words: "\(host) lets you in, but nothing comes through. Its passive ports may be closed: that’s in the server’s FTP settings, or its firewall’s.")
        case CURLE_COULDNT_CONNECT where outcome.refused:
            return WebProblem(words: "\(host) is there, but doesn’t take FTP connections. Check that FTP is switched on there, and its port.")
        default: return WebProblem(words: "\(host) isn’t answering. Check that it’s switched on, and that this Mac is online.")
        }
    }

    private var onlyFromTheStart: WebProblem { WebProblem(words: "\(address.host) hands over films only from their beginning, so Tunnel can’t play them from there. Its FTP settings may have a switch for “resume” or “REST”.") }

    /// Its certificate is one macOS can't vouch for, as on most NAS boxes. The viewer is asked, once.
    private func stranger(on line: FTPLine, isAnother: Bool) -> WebProblem {
        _ = line.ask(.init(url: FTPLine.url(address, nil, isFolder: true), hasBody: false), onlyLook: true)
        line.isSpent = true
        let host = address.host
        guard let found = line.certificate else { return WebProblem(words: "\(host) can’t show that it’s who it says it is (its certificate isn’t valid), so Tunnel didn’t connect.") }
        lock.withLock { shown = found }
        let problem = isAnother
            ? WebProblem(words: "\(host) isn’t the server it was last time: its certificate has changed. It may have been set up anew, or somebody may be pretending to be it, so Tunnel didn’t connect. Trust it only if you know why. Its certificate’s fingerprint is now:\n\(found.print)", fingerprint: found.print, isAnother: true)
            : WebProblem(words: "\(host) made its own certificate, as most NAS boxes do, so macOS can’t vouch for it. If this is your server, its fingerprint is:\n\(found.print)", fingerprint: found.print)
        trouble = problem
        return problem
    }

    override func meet() throws(WebProblem) {
        try with { line throws(WebProblem) in _ = try ask(.init(url: FTPLine.url(address, nil, isFolder: true), hasBody: false), on: line) }
    }

    /// The whole path of one that may begin in the viewer's own folder.
    private func whole(_ path: String, on line: FTPLine) throws(WebProblem) -> String {
        if path.hasPrefix("/"), !path.split(separator: "/").contains(where: { $0 == "." || $0 == ".." }) { return path }
        if path.contains("..") { throw WebProblem(words: "There’s no folder called \(path) on \(address.host).") }
        if lock.withLock({ home }) == nil { _ = try ask(.init(url: FTPLine.url(address, nil, isFolder: true), hasBody: false), on: line) }
        let home = lock.withLock { self.home } ?? "/"
        let start = home.hasPrefix("/") ? home : "/" + home
        return path == "." ? start : ServerTree.path(path, in: start.count > 1 && start.hasSuffix("/") ? String(start.dropLast()) : start)
    }

    // MARK: Folders

    /// A name in a folder, as the server lists it.
    fileprivate struct Name {
        var name: String
        var item: ServerTree.Item
        var isLink = false
        /// The same for the same folder, however it's reached.
        var mark: String?
    }

    override func look(in path: String, deep: Bool) throws(WebProblem) -> ServerTree {
        lock.withLock { readerCame() }
        defer { lock.withLock { readerGone() } }
        let first = try take()
        var isBack = false
        defer { if !isBack { give(back: first) } }
        let root = try whole(path, on: first)
        let seen = lock.withLock { () -> [Name]? in
            defer { lately = nil }
            return deep || lately?.folder != root || Date().timeIntervalSince(lately!.time) > 5 ? nil : lately!.names
        }
        var top = seen
        if top == nil { top = try list(root, on: first) }
        guard let top else { throw WebProblem(words: "There’s no folder called \(path == "." ? root : path) on \(address.host), or it won’t let you look into it.") }
        let search = Search(root)
        search.found(top, in: root, deep: deep)
        guard deep else {
            for link in search.links { if let item = try led(to: ServerTree.path(link.name, in: link.folder), isFilm: false, on: first) { search.tree.folders[link.folder]?[link.name] = item } }
            return search.tree
        }
        // (Several at once: each folder takes a few questions, and each answer its time.)
        let helpers = isTight || search.waiting.count < 2 ? 0 : 2
        isBack = true
        DispatchQueue.concurrentPerform(iterations: 1 + helpers) { number in
            guard let line = number == 0 ? first : try? take(unless: { search.isDone }) else { return }
            defer { give(back: line) }
            while let folder = search.next() {
                do throws(WebProblem) {
                    let names = try list(folder, on: line, isPatient: number == 0)
                    search.lock.withLock {
                        if let names { search.found(names, in: folder, deep: true) } else { search.tree.shut.insert(folder) }
                    }
                    search.done()
                } catch {
                    // (A helper the server didn't let in leaves its folder to the others.)
                    if number > 0, line.isSpent, isTight { search.lock.withLock { search.waiting.append(folder) } } else { search.lock.withLock { search.problem = search.problem ?? error } }
                    search.done()
                    return
                }
            }
        }
        if let problem = search.problem { throw problem }
        guard search.waiting.isEmpty else { throw silent() }
        try with { line throws(WebProblem) in
            for link in search.links { if let item = try led(to: ServerTree.path(link.name, in: link.folder), isFilm: true, on: line) { search.tree.folders[link.folder]?[link.name] = item } }
        }
        return search.tree
    }


    /// Folders to be looked into, and what was found. Guarded by its `lock` while several look.
    private final class Search: @unchecked Sendable {
        let lock = NSCondition()
        var tree: ServerTree
        var waiting: [String] = []
        var links: [(folder: String, name: String)] = []
        var problem: WebProblem?
        private var busy = 0
        private var seen = Set<String>()
        private var circles: [String] = []

        init(_ root: String) { tree = ServerTree(root: root) }

        func found(_ names: [Name], in folder: String, deep: Bool) {
            if circles.contains(where: { folder == $0 || folder.hasPrefix($0 + "/") }) { return }
            var all: [String: ServerTree.Item] = [:], inside: [String] = [], led: [(folder: String, name: String)] = []
            for one in names {
                if one.name == "." { one.mark.map { _ = seen.insert($0) }; continue }
                let isWanted = FilmServer.wanted.contains((one.name as NSString).pathExtension.lowercased())
                if one.isLink { if isWanted || !deep { led.append((folder, one.name)) }; continue }
                guard one.item.isFolder || isWanted else { continue }
                all[one.name] = one.item
                // (Some servers show a link to a folder as the folder: it may lead round in circles.)
                if deep, one.item.isFolder, FilmServer.isLookedInto(one.name), folder.split(separator: "/").count < 32,
                   one.mark.map({ seen.insert($0).inserted }) ?? true { inside.append(ServerTree.path(one.name, in: folder)) }
            }
            if deep, !all.isEmpty, let start = circle(all, at: folder) { return leaveOut(start) }
            tree.folders[folder] = all
            (waiting, links) = (waiting + inside, links + led)
            if tree.folders.count + waiting.count > 20_000 { problem = FilmServer.tooMany }
        }

        /// A link that leads round in circles, on a server that shows it as a folder and can't say which: the same
        /// way leads to the same things four times over. Gives where the first round ends.
        private func circle(_ all: [String: ServerTree.Item], at folder: String) -> String? {
            var way = "", around = folder
            while around.count > tree.root.count {
                way = "/" + (around as NSString).lastPathComponent + way
                around = (around as NSString).deletingLastPathComponent
                guard tree.folders[around] == all, around.hasSuffix(way + way) else { continue }
                let start = String(around.dropLast(way.count * 2))
                if tree.folders[start.isEmpty ? "/" : start] == all, tree.folders[start + way] == all { return start + way }
            }
            return nil
        }

        /// Everything it brought is there already.
        private func leaveOut(_ start: String) {
            circles.append(start)
            func isInside(_ folder: String) -> Bool { folder == start || folder.hasPrefix(start + "/") }
            tree.folders = tree.folders.filter { !isInside($0.key) }
            tree.folders[start] = [:]
            waiting.removeAll(where: isInside)
            links.removeAll { isInside($0.folder) }
        }

        /// The next folder, or nil once there's none left and none can come.
        func next() -> String? {
            lock.lock()
            defer { lock.unlock() }
            while waiting.isEmpty, busy > 0, problem == nil { lock.wait() }
            guard problem == nil, let folder = waiting.popLast() else { return nil }
            busy += 1
            return folder
        }

        func done() { lock.withLock { busy -= 1; lock.broadcast() } }
        var isDone: Bool { lock.withLock { problem != nil || (waiting.isEmpty && busy == 0) } }
    }

    /// What's in a folder; nil when the server won't show it.
    private func list(_ folder: String, on line: FTPLine, isPatient: Bool = true) throws(WebProblem) -> [Name]? {
        let exactly = lock.withLock { listsExactly }
        for isExact in exactly.map({ [$0] }) ?? [true, false] {
            var all = Data()
            let outcome = try ask(.init(url: FTPLine.url(address, folder, isFolder: true), order: isExact ? "MLSD" : nil, take: { all.append(contentsOf: $0); return all.count < 64 << 20 }), on: line, isPatient: isPatient)
            if outcome.isFine {
                lock.withLock { listsExactly = isExact }
                return isExact ? FTPList.exact(all) : FTPList.plain(all)
            }
            // (A server that doesn't know the order says so; one that does, but not this folder, says something else.)
            guard isExact, exactly == nil, [500, 501, 502, 504].contains(outcome.reply) else { return nil }
        }
        return nil
    }

    /// What a link leads to. A folder counts only where it's shown and not gone into.
    private func led(to path: String, isFilm: Bool, on line: FTPLine) throws(WebProblem) -> ServerTree.Item? {
        if let item = try file(path, on: line) { return item }
        guard !isFilm, try ask(.init(url: FTPLine.url(address, path, isFolder: true), hasBody: false), on: line).isFine else { return nil }
        return .init(isFolder: true)
    }

    /// How big a file is and when it changed; nil when it's none, or the server can't say.
    private func file(_ path: String, on line: FTPLine) throws(WebProblem) -> ServerTree.Item? {
        for walks in lock.withLock({ walks }) ? [true] : [false, true] {
            let outcome = try ask(.init(url: FTPLine.url(address, path, isFolder: false), hasBody: false, wantsDate: true, walks: walks), on: line)
            guard outcome.isFine, line.size >= 0 else { continue }
            if walks { lock.withLock { self.walks = true } }
            return .init(size: line.size, changed: line.changed)
        }
        return nil
    }

    override func find(_ path: String) throws(WebProblem) -> ServerTree.Item {
        try with { line throws(WebProblem) in
            let path = try whole(path, on: line)
            if path != "/", let item = try file(path, on: line) {
                // (curl asks each time whether the server can begin in the middle, as every jump needs.)
                guard line.canBeginAnywhere else { throw onlyFromTheStart }
                // (Films come over a second connection, which a firewall may stop. A list shows whether it does.)
                let folder = (path as NSString).deletingLastPathComponent
                if !lock.withLock({ isThrough }) {
                    prepare() // (the film itself begins on another meanwhile)
                    if let names = try list(folder, on: line) { lock.withLock { lately = (folder, names, Date()) } }
                }
                return item
            }
            if path == "/" { return .init(isFolder: true) }
            // It may be a folder, or a server that only says so in its lists.
            let name = (path as NSString).lastPathComponent
            if let there = try list((path as NSString).deletingLastPathComponent, on: line)?.first(where: { $0.name == name }), !there.isLink { return there.item }
            throw WebProblem(words: "There’s no such file on \(address.host), or it won’t let you read it. Check the path; one that begins with /~/ starts in your own folder there.")
        }
    }

    // MARK: Reading

    override func reader(of film: ServerFilm) -> FilmReader { FTPReader(film, on: self) }

    /// Everything from a place in the file to its end, until `take` has enough. On a thread of its own.
    fileprivate func bring(_ path: String, from start: Int64, whole size: Int64, take: @escaping (UnsafeRawBufferPointer) -> Bool, isCalledOff: @escaping () -> Bool) -> (problem: WebProblem?, isAnother: Bool) {
        do {
            let line = try self.take(forFilm: true, unless: isCalledOff)
            defer { give(back: line, forFilm: true) }
            let path = try whole(path, on: line)
            var isAnother = false, isFirst = true
            let outcome = try ask(.init(url: FTPLine.url(address, path, isFolder: false), from: start, walks: lock.withLock { walks }, take: { bytes in
                if isFirst { // (the size the server gives with each file)
                    isFirst = false
                    guard line.isFromThere else { return false }
                    if size - start > 16 << 20 { self.prepare() }
                    if line.size > 0, line.size != size - start, line.size != size { isAnother = true; return false }
                }
                return take(bytes)
            }, isCalledOff: isCalledOff), on: line)
            if !outcome.isFine { line.isSpent = outcome.code != CURLE_REMOTE_FILE_NOT_FOUND }
            return (outcome.isFine ? nil : WebProblem(words: "\(address.host) couldn’t hand over that file."), isAnother)
        } catch { return (error, false) }
    }

    /// A film is on its way: a connection for where the viewer may jump to next, as saying hello takes a server
    /// that's far away a second or two.
    private func prepare() {
        guard lock.withLock({ () -> Bool in
            guard idle.isEmpty, room == .max, !isPreparing else { return false }
            isPreparing = true
            return true
        }) else { return }
        DispatchQueue.global(qos: .utility).async { [self] in
            try? meet()
            lock.withLock { isPreparing = false }
        }
    }
}

/// How servers write their lists.
enum FTPList {
    /// "type=file;size=1024;modify=20261228120000; Film.mkv" (RFC 3659).
    fileprivate static func exact(_ data: Data) -> [FTPServer.Name] {
        data.split(separator: UInt8(ascii: "\n")).compactMap { row in
            guard let line = String(validating: row.last == 13 ? row.dropLast() : row, as: UTF8.self), let space = line.firstIndex(of: " ") else { return nil }
            var name = String(line[line.index(after: space)...]), found = FTPServer.Name(name: name, item: .init())
            for fact in line[..<space].split(separator: ";") {
                guard let equals = fact.firstIndex(of: "=") else { continue }
                let value = String(fact[fact.index(after: equals)...])
                switch fact[..<equals].lowercased() {
                case "type":
                    let kind = value.lowercased()
                    if kind == "pdir" { return nil }
                    if kind == "cdir" { name = "." }
                    found.item.isFolder = kind == "dir" || kind == "cdir"
                    found.isLink = kind.hasPrefix("os.unix=s") // ("slink", "symlink")
                case "size": found.item.size = Int64(value) ?? 0
                case "modify": found.item.changed = time(value)
                case "unique": found.mark = value
                default: break
                }
            }
            found.name = name
            return name == "." || FilmServer.isShown(name) ? found : nil
        }
    }

    /// "20261228120000", by the world's clock.
    private static func time(_ text: String) -> UInt32 {
        let digits = text.prefix { $0.isNumber }.compactMap(\.wholeNumberValue)
        guard digits.count >= 14 else { return 0 }
        func number(_ at: Range<Int>) -> Int { digits[at].reduce(0) { $0 * 10 + $1 } }
        return time(number(0..<4), number(4..<6), number(6..<8), number(8..<10), number(10..<12), number(12..<14))
    }

    private static let calendar = { var calendar = Calendar(identifier: .gregorian); calendar.timeZone = .gmt; return calendar }()
    private static func time(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 0, _ minute: Int = 0, _ second: Int = 0) -> UInt32 {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute, second: second)).map { UInt32(clamping: Int64($0.timeIntervalSince1970)) } ?? 0
    }

    /// As "ls -l" writes it, or as Windows does. (Older servers have nothing better.)
    fileprivate static func plain(_ data: Data, now: Date = Date()) -> [FTPServer.Name] {
        data.split(separator: UInt8(ascii: "\n")).compactMap { row in
            String(validating: row.last == 13 ? row.dropLast() : row, as: UTF8.self).flatMap { unix($0, now) ?? windows($0) }
        }
    }

    private static let months = ["jan": 1, "feb": 2, "mar": 3, "apr": 4, "may": 5, "jun": 6, "jul": 7, "aug": 8, "sep": 9, "oct": 10, "nov": 11, "dec": 12]

    /// "-rw-r--r--    1 1000  100   734003200 Dec 28 12:30 Film.mkv"; with a year instead of the time when it's older.
    private static func unix(_ line: String, _ now: Date) -> FTPServer.Name? {
        guard let kind = line.first, "-dl".contains(kind),
              let found = line.firstMatch(of: #/^[-dl]\S{9,}\s+(?:\d+\s+)?(?:.*?\s)?(\d+)\s+(?:([A-Za-z]{3})\s+(\d{1,2})|(\d{1,2})\s+([A-Za-z]{3})|(\d{4})-(\d\d)-(\d\d))\s+(?:(\d{1,2}):(\d\d)|(\d{4}))\s(.+)$/#) else { return nil }
        let out = found.output
        var name = String(out.12), changed: UInt32 = 0
        let hour = out.9.flatMap { Int($0) } ?? 0, minute = out.10.flatMap { Int($0) } ?? 0
        if let year = out.6.flatMap({ Int($0) }), let month = out.7.flatMap({ Int($0) }), let day = out.8.flatMap({ Int($0) }) { changed = time(year, month, day, hour, minute) }
        else if let month = (out.2 ?? out.5).flatMap({ months[$0.lowercased()] }), let day = (out.3 ?? out.4).flatMap({ Int($0) }) {
            if let year = out.11.flatMap({ Int($0) }) { changed = time(year, month, day) } else {
                let year = calendar.component(.year, from: now)
                changed = time(year, month, day, hour, minute)
                if Double(changed) > now.timeIntervalSince1970 + 86_400 { changed = time(year - 1, month, day, hour, minute) }
            }
        }
        if kind == "l", let arrow = name.range(of: " -> ") { name = String(name[..<arrow.lowerBound]) }
        guard FilmServer.isShown(name) else { return nil }
        return .init(name: name, item: .init(size: kind == "-" ? Int64(out.1) ?? 0 : 0, changed: changed, isFolder: kind == "d"), isLink: kind == "l")
    }

    /// "12-28-26  12:30PM       <DIR>          Films"
    private static func windows(_ line: String) -> FTPServer.Name? {
        guard let found = line.firstMatch(of: #/^(\d\d)-(\d\d)-(\d{2,4})\s+(\d\d):(\d\d)\s*([AP]M)?\s+(?:<(\w+)>|(\d+))\s+(.+)$/#) else { return nil }
        let out = found.output, name = String(out.9)
        guard FilmServer.isShown(name), var year = Int(out.3), let month = Int(out.1), let day = Int(out.2), var hour = Int(out.4), let minute = Int(out.5) else { return nil }
        if year < 100 { year += year < 70 ? 2000 : 1900 }
        if let half = out.6 { hour = hour % 12 + (half == "PM" ? 12 : 0) }
        return .init(name: name, item: .init(size: out.8.flatMap { Int64($0) } ?? 0, changed: time(year, month, day, hour, minute), isFolder: out.7 == "DIR"), isLink: out.7.map { $0 != "DIR" } ?? false)
    }

    /// For self-tests: "name size folder?" of each row.
    static func read(_ text: String, exactly: Bool, now: Date = Date()) -> [String] {
        (exactly ? exact(Data(text.utf8)) : plain(Data(text.utf8), now: now)).map { "\($0.name)|\($0.item.isFolder ? "folder" : $0.isLink ? "link" : "\($0.item.size)")|\($0.item.changed)" }
    }
}

/// Reads a film on an FTP server for one who plays it or looks at it. FTP hands a file over from one place on, so
/// each place has a stream of its own; two are kept, as some films have their picture and sound far apart, and most
/// have a table at the end that's read first.
private final class FTPReader: FilmReader {
    /// What comes from one place on. Everything in it is guarded by the reader's `lock`.
    private final class Stream {
        /// How much of it is kept: what's still to be read, and a little that was.
        let room: Int64
        static let behind: Int64 = 1 << 20
        let start: Int64
        /// What's here: from `low` up to `high`.
        var low: Int64, high: Int64
        let bytes: UnsafeMutablePointer<UInt8>
        var isOver = false
        var isLeft = false
        var problem: WebProblem?
        var isAnother = false
        var used = Date(), came = Date()
        /// How fast it comes, in bytes a second.
        var pace = 0.0
        private var since = Date()

        init(_ start: Int64, of size: Int64) {
            (self.start, low, high) = (start, start, start)
            room = min(8 << 20, max(64 << 10, size - start))
            bytes = .allocate(capacity: Int(room))
        }
        deinit { bytes.deallocate() }

        func put(_ some: UnsafeRawBufferPointer, at from: Int, _ count: Int) {
            let at = Int(high % room), first = min(count, Int(room) - at)
            memcpy(bytes + at, some.baseAddress! + from, first)
            if first < count { memcpy(bytes, some.baseAddress! + from + first, count - first) }
        }

        func get(_ out: UnsafeMutablePointer<UInt8>, from place: Int64, _ count: Int) {
            let at = Int(place % room), first = min(count, Int(room) - at)
            memcpy(out, bytes + at, first)
            if first < count { memcpy(out + first, bytes, count - first) }
        }

        func has(_ place: Int64) -> Bool { place >= low && place < high }
        /// Whether waiting for it is quicker than asking anew: a little further on comes by itself.
        func reaches(_ place: Int64) -> Bool { has(place) || (!isOver && place >= low && place <= high + max(1 << 20, Int64(pace * 0.4))) }

        func timed(_ count: Int) {
            came = Date()
            let took = came.timeIntervalSince(since)
            since = came
            if took < 1 { pace = pace * 0.98 + 0.02 * Double(count) / max(took, 0.0001) }
        }
    }

    private let film: ServerFilm
    private let server: FTPServer
    private let lock = NSCondition()
    // Guarded by `lock`:
    private var streams: [Stream] = []
    /// The one being read now: the other waits, so as not to be in its way.
    private var now: Stream?
    private var isOver = false
    /// The file isn't the one it was: nothing more is read from it.
    private var isAnother = false
    private var failures = 0
    private var notBefore = Date.distantPast

    init(_ film: ServerFilm, on server: FTPServer) {
        (self.film, self.server) = (film, server)
        super.init()
        server.lock.withLock { server.readerCame() }
    }

    deinit {
        lock.withLock { streams.forEach(drop) }
        server.lock.withLock { server.readerGone() }
    }

    override func read(from offset: Int64, into out: UnsafeMutablePointer<UInt8>, _ count: Int) -> Int32 {
        lock.lock()
        defer { lock.unlock() }
        let end = offset + Int64(count)
        guard offset >= 0, count > 0, end <= film.size else { return -EINVAL }
        while !isOver, Date() < notBefore { _ = lock.wait(until: notBefore) }
        var place = offset, waiting = Date()
        var last: Stream?
        while !isOver, !isAnother {
            // (One that has ended is looked at once more: how it ended says what to do.)
            let stream = last.flatMap { $0.isOver && !$0.isLeft && !$0.has(place) ? $0 : nil } ?? stream(for: place)
            last = stream
            stream.used = Date()
            if streams.count > 1, server.isTight { streams.filter { $0 !== stream }.forEach(drop) }
            let low = max(stream.low, place - Stream.behind)
            if low > stream.low { stream.low = low; lock.broadcast() } // (room for more)
            if stream.has(place) {
                let some = Int(min(end, stream.high) - place)
                stream.get(out + Int(place - offset), from: place, some)
                place += Int64(some)
                (waiting, failures) = (Date(), 0)
                if place == end { return 0 }
                continue
            }
            if stream.isOver {
                streams.removeAll { $0 === stream }
                if stream.isAnother { isAnother = true; break }
                // (It broke off after it had brought something: at once again from there.)
                if stream.high > stream.start { last = nil; continue }
                return failed()
            }
            // (Connecting and signing in takes longer than going on.)
            if Date().timeIntervalSince(max(stream.came, waiting)) > (stream.high == stream.start ? 25 : WebFilm.silence) {
                drop(stream)
                return failed()
            }
            _ = lock.wait(until: Date().addingTimeInterval(stream.high == stream.start ? 0.25 : 1))
        }
        return isOver ? -ECANCELED : -EIO
    }

    private func failed() -> Int32 {
        failures += 1
        notBefore = Date().addingTimeInterval(min(0.25 * pow(2, Double(failures)), 5))
        return -EIO
    }

    /// The stream that has a place or comes by it soon, or a new one. With `lock` held.
    private func stream(for place: Int64) -> Stream {
        if let there = streams.first(where: { $0.has(place) }) ?? streams.first(where: { $0.reaches(place) }) {
            if now !== there { now = there; lock.broadcast() }
            return there
        }
        streams.removeAll(where: \.isOver)
        let most = server.isTight ? 1 : 2
        while streams.count >= most, let oldest = streams.min(by: { $0.used < $1.used }) { drop(oldest) }
        let new = Stream(place, of: film.size)
        streams.append(new)
        now = new
        lock.broadcast()
        Thread.detachNewThread { [lock, film, server, weak self] in
            let came = server.bring(film.path, from: new.start, whole: film.size, take: { some in
                lock.lock()
                defer { lock.unlock() }
                new.timed(some.count)
                var from = 0
                while from < some.count {
                    if new.isLeft { return false }
                    let isWaiting = self.map { $0.now !== new } ?? true
                    // (Bytes that were jumped over on the way.)
                    if new.high < new.low {
                        let past = Int(min(new.low - new.high, Int64(some.count - from)))
                        (new.high, from) = (new.high + Int64(past), from + past)
                        continue
                    }
                    let count = Int(min(new.low + new.room - new.high, Int64(some.count - from)))
                    guard count > 0, !isWaiting || new.room >= film.size - new.start else {
                        if server.isWanted { return false } // (somebody else's turn; this one comes back when it's needed)
                        _ = lock.wait(until: Date().addingTimeInterval(0.25))
                        new.came = Date()
                        continue
                    }
                    new.put(some, at: from, count)
                    (new.high, from) = (new.high + Int64(count), from + count)
                    lock.broadcast()
                }
                return true
            }, isCalledOff: { lock.withLock { new.isLeft } })
            lock.withLock {
                (new.isOver, new.problem, new.isAnother) = (true, came.problem, came.isAnother)
                lock.broadcast()
            }
        }
        return new
    }

    /// Nobody wants it any more. (One that's all here says goodbye by itself.)
    private func drop(_ stream: Stream) {
        if stream.high < film.size { stream.isLeft = true }
        streams.removeAll { $0 === stream }
        lock.broadcast()
    }

    override func leave(forGood: Bool) {
        guard forGood else { return }
        lock.withLock {
            isOver = true
            Array(streams).forEach(drop)
        }
    }
}
