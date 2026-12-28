// Films on a server of the viewer's own, over SFTP (D95). macOS's own ssh makes the connection, protects it and
// knows the viewer's keys; Tunnel speaks SFTP through it (version 3, which every server understands) and only
// ever reads. A server never seen before is asked about first, by its fingerprint. A password, or a code the server
// asks for besides (D98), reaches ssh through a small helper, never on a command line.
import Foundation

/// Something asked of the server, and what came back. Guarded by its server's `lock`.
private final class Ask {
    let since = Date()
    /// What kind of answer, and what's in it.
    var reply: (kind: UInt8, body: Data)? { didSet { came = Date() } }
    private(set) var came = Date.distantFuture
    /// No answer comes any more: the connection is gone.
    var isLost = false
    var isOver: Bool { reply != nil || isLost }
}

/// What a server says about a file.
private struct Facts {
    var size: Int64 = 0
    var kind: UInt32?
    var changed: UInt32 = 0
    var isFolder: Bool { kind == 0o040000 }
    var isLink: Bool { kind == 0o120000 }

    init?(_ body: Data) {
        var words = Words(body)
        self.init(&words)
    }

    init?(_ words: inout Words) {
        guard let has = words.number() else { return nil }
        if has & 1 != 0 { guard let high = words.number(), let low = words.number() else { return nil }; size = Int64(truncatingIfNeeded: UInt64(high) << 32 | UInt64(low)) }
        if has & 2 != 0 { guard words.number() != nil, words.number() != nil else { return nil } }
        if has & 4 != 0 { guard let mode = words.number() else { return nil }; kind = mode & 0o170000 }
        if has & 8 != 0 { guard words.number() != nil, let time = words.number() else { return nil }; changed = time }
        if has & 0x8000_0000 != 0 { // (what only this server understands)
            guard let count = words.number() else { return nil }
            for _ in 0..<count { guard words.string() != nil, words.string() != nil else { return nil } }
        }
    }
}

/// A running ssh. Everything in it is guarded by its server's `lock`, but for what it's sent.
private final class Line {
    let process = Process()
    let toServer = Pipe(), fromServer = Pipe(), said = Pipe()
    /// One request after another; one that has to wait for ssh keeps nobody else waiting.
    let sending = DispatchQueue(label: "app.tunnel.sftp.send")
    let helper: AskPassDesk
    var isReady = false
    var isOver = false
    var asked: [UInt32: Ask] = [:]
    var next: UInt32 = 1
    /// ssh's own words on why it stopped, and when it has said them all.
    var words = ""
    let allSaid = DispatchSemaphore(value: 0)
    /// What the server wanted to know that nobody had told Tunnel.
    var wantsSignIn = false
    var wantsNewPassword = false
    var unknownFingerprint: String?
    /// What it was given: the password, and a code.
    var given: String?
    var gavePassword = false
    var gaveCode = false
    /// It asks for something besides the password, in these words; ssh waits until the viewer has answered.
    var question: String?
    var answer: String?

    init(helper: AskPassDesk) { self.helper = helper }
}

/// A server, and the one connection to it that all who read from it share.
final class SFTPServer: FilmServer, @unchecked Sendable {
    // Guarded by `lock`:
    private var line: Line?
    /// What ssh noted of the server that was there last time.
    private var old: (list: String, line: Int)?
    /// What the viewer typed when it asked for a code, until it's used.
    private var code: (text: String, typed: Date)?
    /// It asked for one last time.
    private var wantsCode: Bool

    /// The servers the viewer said are theirs, as ssh notes them. (Their own list, in ~/.ssh, is read and never written.)
    static var known: URL { list("known-servers") }

    /// Those that ask for a code each time: Tunnel doesn't knock there by itself, for each knock may send one.
    private static let codes = "serversWithCodes"

    override init(_ address: ServerAddress) {
        wantsCode = UserDefaults.standard.stringArray(forKey: Self.codes)?.contains(address.link) == true
        super.init(address)
        if wantsCode { trouble = codeFirst }
    }

    private var codeFirst: WebProblem { WebProblem(words: "\(address.host) asks for a code each time Tunnel connects.", asks: "") }

    private func note(wantsCode now: Bool) {
        guard now != wantsCode else { return }
        wantsCode = now
        let others = (UserDefaults.standard.stringArray(forKey: Self.codes) ?? []).filter { $0 != address.link }
        UserDefaults.standard.set(now ? others + [address.link] : others, forKey: Self.codes)
    }

    override func forgetPassword() {
        super.forgetPassword()
        lock.withLock { note(wantsCode: false) }
    }

    override func hasHeard(password: String?, code: String?) {
        if let code { self.code = (code.trimmingCharacters(in: .whitespaces), Date()) }
        // (Another password than the one it was just given: from the beginning.)
        if let line, line.question != nil, let password, password != line.given { drop(line) }
    }

    override var tookPassword: Bool { lock.withLock { line?.gavePassword == true && line?.isReady == true } }

    /// Connects, unless it is already. Waits for the server: never on the main thread.
    override func meet() throws(WebProblem) {
        lock.lock()
        defer { lock.unlock() }
        _ = try connected()
        readerCame()
        readerGone()
    }

    // MARK: Connecting (with `lock` held)

    /// The connection, made if there's none. Waits for the server: never on the main thread.
    fileprivate func connected(unless givenUp: () -> Bool = { false }) throws(WebProblem) -> Line {
        let line: Line
        if let there = self.line { line = there } else {
            if wantsCode, viewers == 0 { trouble = trouble ?? codeFirst; throw codeFirst }
            line = try connect()
        }
        if line.question != nil, let code { (line.question, line.answer, self.code) = (nil, code.text, nil); lock.broadcast() }
        let deadline = Date().addingTimeInterval(30)
        while !line.isReady, !line.isOver, line.question == nil, !givenUp(), lock.wait(until: deadline) {}
        if let question = line.question, !line.isOver { // (ssh waits, and so does the server, for a minute or two)
            let problem = WebProblem(words: "\(address.host) asks for one more thing: “\(question)”", asks: question)
            trouble = problem
            throw problem
        }
        guard line.isReady, !line.isOver else {
            defer { drop(line) }
            let problem = problem(of: line)
            if !givenUp() { trouble = problem }
            throw problem
        }
        note(wantsCode: line.gaveCode)
        trouble = nil
        return line
    }

    private func connect() throws(WebProblem) -> Line {
        guard let desk = AskPassDesk(), let me = Bundle.main.executablePath else { throw WebProblem(words: "Tunnel couldn’t start macOS’s ssh.") }
        let line = Line(helper: desk), meetsAnew = isMetAnew
        if meetsAnew { forgetOld() }
        desk.answer = { [weak self, weak line] question in
            guard let self, let line else { return nil }
            return lock.withLock { self.answer(question, on: line) }
        }
        let testing = SelfTest.enabled ? ProcessInfo.processInfo.environment : [:]

        line.process.executableURL = URL(filePath: testing["TUNNEL_SSH"] ?? "/usr/bin/ssh")
        line.process.arguments = (testing["TUNNEL_SSH_CONFIG"].map { ["-F", $0] } ?? []) + (address.port.map { ["-p", "\($0)"] } ?? []) + [
            "-l", address.user, "-oStrictHostKeyChecking=ask", "-oUserKnownHostsFile=\"\(Self.known.path)\"" + (meetsAnew ? "" : " ~/.ssh/known_hosts"), "-oUpdateHostKeys=no",
            "-oNumberOfPasswordPrompts=1", "-oConnectTimeout=15", "-oServerAliveInterval=5", "-oServerAliveCountMax=\(wantsCode ? 24 : 3)",
            "-oClearAllForwardings=yes", "-oForwardAgent=no", "-oForwardX11=no", "-oPermitLocalCommand=no", "-oRequestTTY=no",
            "-oControlMaster=no", "-oControlPath=none", "-s", "--", address.host, "sftp"]
        var environment = ProcessInfo.processInfo.environment
        environment["SSH_ASKPASS"] = me
        environment["SSH_ASKPASS_REQUIRE"] = "force"
        environment[AskPass.variable] = desk.path
        environment["LC_ALL"] = "C"
        line.process.environment = environment
        (line.process.standardInput, line.process.standardOutput, line.process.standardError) = (line.toServer, line.fromServer, line.said)
        _ = fcntl(line.toServer.fileHandleForWriting.fileDescriptor, F_SETNOSIGPIPE, 1) // (ssh may be gone)
        do { try line.process.run() } catch { throw WebProblem(words: "Tunnel couldn’t start macOS’s ssh.") }
        self.line = line
        Thread.detachNewThread { [self] in listen(to: line) }
        Thread.detachNewThread { [self] in hear(line) }
        send(Data([1]) + UInt32(3).bytes, on: line)
        return line
    }

    /// What ssh wants to know: whether it's the right server, or a password.
    private func answer(_ question: String, on line: Line) -> String? {
        if question.contains("authenticity of host") {
            let print = question.firstMatch(of: #/SHA256:[A-Za-z0-9+/=]+/#).map { String($0.output) }
            // (Given the fingerprint, ssh itself compares it with the server's.)
            if let print, print == trusted { return print }
            line.unknownFingerprint = print
            return nil
        }
        // (Without the viewer's name and the server's, which may have any words in them: "(anna@code.example) Password: ".)
        let plain = question.replacing(#/^\([^)\s]*\)\s*/#, with: "").replacing("\(address.user)@\(address.host)", with: "")
        func asks(_ words: String...) -> Bool { words.contains { plain.localizedCaseInsensitiveContains($0) } }
        if asks("new password", "new passphrase") { // (the old one has run out)
            line.wantsNewPassword = true
            return nil
        }
        // A password, as most servers call it; a second one is something else, and so is a "one-time password".
        let isForKey = asks("passphrase"), isPassword = asks("password") && !asks("one-time", "one time", "otp", "oath", "code", "token") && !line.gavePassword
        guard isForKey || isPassword else { return code(for: question, on: line) }
        let word = word()
        (line.wantsSignIn, line.given) = (word == nil, word)
        if isPassword { line.gavePassword = word != nil }
        return word
    }

    /// What it wants besides: a code from an app on the viewer's phone, most often. ssh waits until they've typed it.
    private func code(for question: String, on line: Line) -> String? {
        defer { line.gaveCode = true }
        if let code, Date().timeIntervalSince(code.typed) < 60 {
            self.code = nil
            return code.text
        }
        var words = question.replacing(#/^\([^)\s]*\)\s*/#, with: "").trimmingCharacters(in: .whitespacesAndNewlines)
        words = String(words.unicodeScalars.filter { $0 == "\n" || !CharacterSet.controlCharacters.contains($0) }.map(Character.init).prefix(400))
        (line.question, line.answer) = (words.isEmpty ? "Code" : words, nil)
        lock.broadcast()
        let deadline = Date().addingTimeInterval(180)
        while line.question != nil, !line.isOver, lock.wait(until: deadline) {}
        line.question = nil
        return line.answer
    }

    /// Takes the server's old fingerprint out of Tunnel's own list. (The viewer's own, in ~/.ssh, stays as it is:
    /// the new one in Tunnel's list is enough.)
    private func forgetOld() {
        isMetAnew = false
        guard let old, old.list == Self.known.path, let text = try? String(contentsOf: Self.known, encoding: .utf8) else { return }
        var lines = text.split(separator: "\n", omittingEmptySubsequences: false)
        guard lines.indices.contains(old.line - 1) else { return }
        lines.remove(at: old.line - 1)
        try? lines.joined(separator: "\n").write(to: Self.known, atomically: true, encoding: .utf8)
        self.old = nil
    }

    private func problem(of line: Line) -> WebProblem {
        let host = address.host, words = line.words
        if let print = line.unknownFingerprint {
            return WebProblem(words: "Tunnel hasn’t met \(host) before. If this is your server, its fingerprint is:\n\(print)", fingerprint: print)
        }
        func said(_ parts: String...) -> Bool { parts.contains(where: words.contains) }
        if said("IDENTIFICATION HAS CHANGED") {
            old = words.firstMatch(of: #/Offending \S+ key in (.+):(\d+)/#).flatMap { found in Int(found.2).map { (String(found.1), $0) } }
            let print = words.firstMatch(of: #/SHA256:[A-Za-z0-9+/=]+/#).map { String($0.output) }
            return WebProblem(words: "\(host) isn’t the server it was last time: its fingerprint has changed. It may have been set up anew, or somebody may be pretending to be it, so Tunnel didn’t connect."
                              + (print.map { " Trust it only if you know why. Its fingerprint is now:\n\($0)" } ?? ""), fingerprint: print, isAnother: true)
        }
        if line.wantsNewPassword { return WebProblem(words: "Your password on \(host) has run out, and it wants a new one. Choose it there first, then come back.") }
        if line.wantsSignIn { return WebProblem(words: "\(host) asks for a password.", needsSignIn: true) }
        if said("Permission denied", "Too many authentication failures") {
            if line.gaveCode { // (which of the two was wrong, it doesn't say)
                return WebProblem(words: "\(host) didn’t take that \(line.gavePassword ? "password or code" : "code"). Codes run out quickly: try it with a new one.", needsSignIn: line.gavePassword, asks: "Code")
            }
            if line.gavePassword { refuse(line.given) }
            return WebProblem(words: line.gavePassword ? "\(host) didn’t take that name or password." : "\(host) wants a password or a key it knows.", needsSignIn: true)
        }
        if said("Could not resolve hostname") { return WebProblem(words: "There’s no server called \(host). Check the address for a slip of the finger.") }
        if said("Connection refused") { return WebProblem(words: "\(host) is there, but doesn’t take SFTP connections. Check that SFTP or SSH is switched on there, and its port. If it offers FTP instead, put ftp:// in front of its address.") }
        if said("subsystem request failed") { return WebProblem(words: "\(host) lets you in, but doesn’t offer SFTP. It has to be switched on there.") }
        return WebProblem(words: "\(host) isn’t answering. Check that it’s switched on, and that this Mac is online.")
    }

    fileprivate func drop(_ line: Line) {
        line.isOver = true
        line.asked.values.forEach { $0.isLost = true }
        line.asked.removeAll()
        if self.line === line { self.line = nil }
        if line.process.isRunning { line.process.terminate() }
        line.helper.close()
        lock.broadcast()
    }

    override func hangUp() {
        // (One that wanted a code would want another.)
        if let line, line.asked.isEmpty, !line.gaveCode, line.question == nil { drop(line) }
    }

    // MARK: Asking

    private func send(_ message: Data, on line: Line) {
        let handle = line.toServer.fileHandleForWriting
        line.sending.async { try? handle.write(contentsOf: UInt32(message.count).bytes + message) } // (gone: `listen` notices)
    }

    /// With `lock` held.
    fileprivate func ask(_ kind: UInt8, _ body: Data, on line: Line) -> Ask {
        let ask = Ask(), number = line.next
        guard !line.isOver else { ask.isLost = true; return ask }
        line.next &+= 1
        line.asked[number] = ask
        send(Data([kind]) + number.bytes + body, on: line)
        return ask
    }

    /// Asks and waits, with `lock` held.
    fileprivate func answer(to kind: UInt8, _ body: Data, on line: Line, unless givenUp: () -> Bool = { false }) throws(WebProblem) -> (kind: UInt8, body: Data) {
        let ask = ask(kind, body, on: line)
        let deadline = Date().addingTimeInterval(20)
        while !ask.isOver, !givenUp(), lock.wait(until: deadline) {}
        guard let reply = ask.reply else { throw WebProblem(words: "\(address.host) isn’t answering any more. Try again in a while.") }
        return reply
    }

    // MARK: Listening (threads of their own)

    private func listen(to line: Line) {
        let from = line.fromServer.fileHandleForReading
        func take(_ count: Int) -> Data? {
            var all = Data()
            while all.count < count {
                guard let some = try? from.read(upToCount: count - all.count), !some.isEmpty else { return nil }
                all.append(some)
            }
            return all
        }
        while let length = take(4).map({ Int(UInt32($0[...])) }), (1...(1 << 20)).contains(length), let message = take(length) {
            Self.count(length)
            lock.withLock {
                if message[0] == 2 { line.isReady = true } // the server's version
                else if message.count >= 5 { line.asked.removeValue(forKey: UInt32(message[1..<5]))?.reply = (message[0], message.dropFirst(5)) }
                lock.broadcast()
            }
        }
        // (Its last words may come a moment later than its end.)
        _ = line.allSaid.wait(timeout: .now() + 1)
        lock.withLock { drop(line) }
    }

    private func hear(_ line: Line) {
        while let some = try? line.said.fileHandleForReading.read(upToCount: 4096), !some.isEmpty {
            lock.withLock { line.words = String((line.words + String(decoding: some, as: UTF8.self)).suffix(8000)) }
        }
        line.allSaid.signal()
    }

    // MARK: Folders

    /// A folder being read. Guarded by the server's `lock`.
    private final class Reading {
        let path: String
        var ask: Ask
        var handle: Data?
        var found: [String: ServerTree.Item] = [:]
        var isOver = false
        init(_ path: String, _ ask: Ask) { (self.path, self.ask) = (path, ask) }
    }

    /// Looks into a folder; with `deep`, also into every one inside it. Many are asked about at once, as each
    /// answer from far away takes its time. Waits for the server: never on the main thread.
    override func look(in path: String, deep: Bool) throws(WebProblem) -> ServerTree {
        lock.lock()
        defer { lock.unlock() }
        let line = try connected()
        readerCame()
        defer { readerGone() }
        let root: String
        if path.hasPrefix("/"), !path.split(separator: "/").contains(where: { $0 == "." || $0 == ".." }) { root = path } else {
            let named = try answer(to: 16, path.sftp, on: line) // REALPATH
            var words = Words(named.body)
            guard named.kind == 104, words.number() != nil, let real = words.string(), real.hasPrefix("/") else { throw cantLook(into: path, named) }
            root = real
        }
        var tree = ServerTree(root: root), waiting = [root], open: [Reading] = [], links: [(folder: String, name: String)] = []
        while !waiting.isEmpty || !open.isEmpty {
            guard tree.folders.count < 20_000 else { throw Self.tooMany }
            while open.count < 32, let next = waiting.popLast() { open.append(Reading(next, ask(11, next.sftp, on: line))) } // OPENDIR
            try wait(for: open.map(\.ask), onlyOne: true)
            for reading in open where reading.ask.isOver {
                guard let reply = reading.ask.reply else { throw silent() }
                if reading.handle == nil, reply.kind == 102 {
                    reading.handle = Data(reply.body.dropFirst(4))
                    reading.ask = ask(12, reading.handle!.sftp, on: line) // READDIR
                } else if let handle = reading.handle, reply.kind == 104 {
                    for (name, facts) in Self.names(reply.body) {
                        let isWanted = Self.wanted.contains((name as NSString).pathExtension.lowercased())
                        if facts.isLink { if isWanted || !deep { links.append((reading.path, name)) } }
                        else if facts.isFolder || isWanted { reading.found[name] = .init(size: facts.size, changed: facts.changed, isFolder: facts.isFolder) }
                    }
                    reading.ask = ask(12, handle.sftp, on: line)
                } else {
                    // (A list that ends as it should says so.)
                    let isWhole = reading.handle != nil && reply.kind == 101 && Self.code(reply.body) == 1
                    if let handle = reading.handle { _ = ask(4, handle.sftp, on: line) }
                    if isWhole {
                        tree.folders[reading.path] = reading.found
                        if deep { waiting += reading.found.filter { $1.isFolder && Self.isLookedInto($0) }.map { ServerTree.path($0.key, in: reading.path) } }
                    } else if reading.path == root { throw cantLook(into: path, reply) } else { tree.shut.insert(reading.path) }
                    reading.isOver = true
                }
            }
            open.removeAll(where: \.isOver)
        }
        // A link counts as what it leads to; a folder behind one isn't gone into, as it may lead round in circles.
        for start in stride(from: 0, to: links.count, by: 64) {
            let some = links[start..<min(start + 64, links.count)].map { ($0, ask(17, ServerTree.path($0.name, in: $0.folder).sftp, on: line)) } // STAT
            try wait(for: some.map(\.1), onlyOne: false)
            for (link, ask) in some {
                guard let reply = ask.reply, reply.kind == 105, let facts = Facts(reply.body), !facts.isFolder || !deep else { continue }
                tree.folders[link.folder]?[link.name] = .init(size: facts.size, changed: facts.changed, isFolder: facts.isFolder)
            }
        }
        return tree
    }

    /// The names in a server's answer, without the hidden ones.
    private static func names(_ body: Data) -> [(String, Facts)] {
        var words = Words(body), found: [(String, Facts)] = []
        guard let count = words.number() else { return [] }
        for _ in 0..<count {
            guard let bytes = words.data(), let long = words.data(), var facts = Facts(&words) else { break }
            guard let name = String(validating: bytes, as: UTF8.self), isShown(name) else { continue }
            // (A server that doesn't say what a name is writes it as "ls" would.)
            if facts.kind == nil { facts.kind = switch long.first { case UInt8(ascii: "d"): 0o040000; case UInt8(ascii: "l"): 0o120000; default: nil } }
            found.append((name, facts))
        }
        return found
    }

    private static func code(_ body: Data) -> UInt32 { UInt32(body.prefix(4)) }

    /// Waits for one answer, or for them all, with `lock` held; a server that says nothing for long isn't answering.
    private func wait(for asks: [Ask], onlyOne: Bool) throws(WebProblem) {
        var left = asks.count { !$0.isOver }, since = Date()
        while onlyOne ? left == asks.count : left > 0 {
            guard lock.wait(until: since.addingTimeInterval(20)) || Date().timeIntervalSince(since) < 20 else { throw silent() }
            let now = asks.count { !$0.isOver }
            if now < left { (left, since) = (now, Date()) }
        }
    }

    private func cantLook(into path: String, _ reply: (kind: UInt8, body: Data)) -> WebProblem {
        switch reply.kind == 101 ? Self.code(reply.body) : nil {
        case 2: WebProblem(words: "There’s no folder called \(path) on \(address.host).")
        case 3: WebProblem(words: "\(address.host) won’t let you look into that folder.")
        default: WebProblem(words: "\(address.host) couldn’t show that folder.")
        }
    }

    override func find(_ path: String) throws(WebProblem) -> ServerTree.Item {
        lock.lock()
        defer { lock.unlock() }
        readerCame()
        defer { readerGone() }
        let reply = try answer(to: 17, path.sftp, on: connected()) // STAT
        guard reply.kind == 105, let facts = Facts(reply.body) else {
            throw switch reply.kind == 101 ? Self.code(reply.body) : nil {
            case 2: WebProblem(words: "There’s no such file on \(address.host). Check the path; one that begins with /~/ starts in your own folder there.")
            case 3: WebProblem(words: "\(address.host) won’t let you read that file.")
            default: WebProblem(words: "\(address.host) couldn’t say anything about that file.")
            }
        }
        return .init(size: facts.size, changed: facts.changed, isFolder: facts.isFolder)
    }

    override func reader(of film: ServerFilm) -> FilmReader { SFTPReader(film, on: self) }
}

/// Reads a film on a server for one who plays it or looks at it.
private final class SFTPReader: FilmReader {
    /// What every server hands over in one go.
    private static let part: Int64 = 32 << 10
    private final class Part {
        var bytes = Data()
        var ask: Ask?
    }

    private let film: ServerFilm
    private let server: SFTPServer
    // Guarded by the server's lock:
    private var line: Line?
    private var handle = Data()
    private var parts: [Int64: Part] = [:]
    private var isOver = false
    /// The file isn't the one it was: nothing more is read from it.
    private var isAnother = false
    private var failures = 0
    private var notBefore = Date.distantPast
    /// How many parts are asked for ahead: as many as come in within half a second or so, so that a jump
    /// needn't wait long for what's still on its way.
    private var reach = 8
    private var quickest = Double.infinity

    init(_ film: ServerFilm, on server: SFTPServer) {
        (self.film, self.server) = (film, server)
        super.init()
        server.lock.withLock { server.readerCame() }
    }

    deinit {
        server.lock.withLock {
            if let line, !line.isOver { _ = server.ask(4, handle.sftp, on: line) } // CLOSE
            server.readerGone()
        }
    }

    override func read(from offset: Int64, into out: UnsafeMutablePointer<UInt8>, _ count: Int) -> Int32 {
        server.lock.lock()
        defer { server.lock.unlock() }
        let end = offset + Int64(count)
        guard offset >= 0, count > 0, end <= film.size else { return -EINVAL }
        while !isOver, Date() < notBefore { _ = server.lock.wait(until: notBefore) }
        guard !isOver else { return -ECANCELED }
        guard !isAnother else { return -EIO }
        let first = offset / Self.part, last = (end - 1) / Self.part
        do {
            let line = try opened()
            parts = parts.filter { $0.key >= first - 32 && $0.key <= last + 512 }
            while !isOver {
                try ask(from: first, to: last, on: line)
                if (first...last).allSatisfy({ parts[$0].map { $0.ask == nil } == true }) {
                    for number in first...last {
                        guard let bytes = parts[number]?.bytes else { return -EIO }
                        let start = number * Self.part, from = max(offset, start), to = min(end, start + Int64(bytes.count))
                        bytes.copyBytes(to: out + Int(from - offset), from: bytes.startIndex + Int(from - start)..<bytes.startIndex + Int(to - start))
                    }
                    failures = 0
                    return 0
                }
                // (Silent for this long, it isn't answering; ssh itself notices a connection that's gone.)
                if let oldest = parts.values.compactMap({ $0.ask?.since }).min(), Date().timeIntervalSince(oldest) > WebFilm.silence { throw WebProblem(words: "") }
                _ = server.lock.wait(until: Date().addingTimeInterval(1))
            }
            return -ECANCELED
        } catch {
            if isOver { return -ECANCELED }
            if let line, !line.gaveCode { server.drop(line) } // (a new one would want a new code)
            line = nil
            parts = parts.filter { $0.value.ask == nil }
            (reach, quickest) = (8, .infinity)
            failures += 1
            notBefore = Date().addingTimeInterval(min(0.25 * pow(2, Double(failures)), 5))
            return -EIO
        }
    }

    /// The connection with the film open on it, once more if it broke off.
    private func opened() throws(WebProblem) -> Line {
        if let line, !line.isOver { return line }
        line = nil
        parts = parts.filter { $0.value.ask == nil }
        let new = try server.connected(unless: { isOver })
        let reply = try server.answer(to: 3, film.path.sftp + UInt32(1).bytes + UInt32(0).bytes, on: new, unless: { isOver }) // OPEN, to read
        guard reply.kind == 102 else { throw WebProblem(words: "") }
        handle = Data(reply.body.dropFirst(4))
        line = new
        let facts = try server.answer(to: 8, handle.sftp, on: new, unless: { isOver }) // FSTAT
        guard facts.kind == 105, let now = Facts(facts.body), now.size == film.size, now.changed == film.changed else {
            isAnother = true
            throw WebProblem(words: "")
        }
        return new
    }

    /// Takes in what came, and asks for what's missing and for what comes after it.
    private func ask(from first: Int64, to last: Int64, on line: Line) throws(WebProblem) {
        for (number, part) in parts {
            guard let ask = part.ask, ask.isOver else { continue }
            guard let reply = ask.reply, reply.kind == 103, reply.body.count > 4 else { throw WebProblem(words: "") } // DATA
            let took = ask.came.timeIntervalSince(ask.since)
            quickest = min(quickest, took)
            if took < quickest + 0.3 { reach = min(reach + 1, 256) } else if took > quickest + 0.6 { reach = max(8, reach - 1) }
            part.bytes.append(reply.body.dropFirst(4))
            // (Fewer than asked for: the rest is asked for again.)
            let missing = length(of: number) - Int64(part.bytes.count)
            part.ask = missing > 0 ? bytes(from: number * Self.part + Int64(part.bytes.count), missing, on: line) : nil
        }
        var coming = parts.values.count { $0.ask != nil }
        let end = (film.size - 1) / Self.part
        for number in first...min(end, last + Int64(reach)) where parts[number] == nil {
            guard number <= last || coming < reach else { break }
            let part = Part()
            part.ask = bytes(from: number * Self.part, length(of: number), on: line)
            parts[number] = part
            coming += 1
        }
    }

    private func length(of number: Int64) -> Int64 { min(Self.part, film.size - number * Self.part) }

    private func bytes(from place: Int64, _ count: Int64, on line: Line) -> Ask {
        server.ask(5, handle.sftp + UInt64(place).bytes + UInt32(count).bytes, on: line) // READ
    }

    override func leave(forGood: Bool) {
        server.lock.withLock {
            parts = parts.filter { $0.value.ask == nil }
            guard forGood else { return }
            isOver = true
            server.lock.broadcast()
        }
    }
}

// MARK: How SFTP writes things

private extension FixedWidthInteger {
    var bytes: Data { withUnsafeBytes(of: bigEndian) { Data($0) } }
}

private extension UInt32 {
    init(_ bytes: Data) { self = bytes.reduce(0) { $0 << 8 | UInt32($1) } }
}

private extension Data {
    var sftp: Data { UInt32(count).bytes + self }
}

private extension String {
    var sftp: Data { Data(utf8).sftp }
}

/// Reads what a server wrote, one thing after another.
private struct Words {
    private var rest: Data
    init(_ body: Data) { rest = body }

    mutating func number() -> UInt32? {
        guard rest.count >= 4 else { return nil }
        defer { rest = rest.dropFirst(4) }
        return UInt32(Data(rest.prefix(4)))
    }

    mutating func data() -> Data? {
        guard let count = number().map(Int.init), rest.count >= count else { return nil }
        defer { rest = rest.dropFirst(count) }
        return rest.prefix(count)
    }

    mutating func string() -> String? { data().flatMap { String(validating: $0, as: UTF8.self) } }
}

// MARK: ssh's questions

/// ssh asks for a password by starting a program that says it. That's Tunnel itself, for an instant: it hands the
/// question to the Tunnel that's connecting, and prints what comes back. Run from main.swift.
enum AskPass {
    static let variable = "TUNNEL_ASKPASS"

    static func runIfAsked() {
        guard let path = ProcessInfo.processInfo.environment[variable] else { return }
        let question = CommandLine.arguments.dropFirst().first ?? ""
        if ProcessInfo.processInfo.environment["SSH_ASKPASS_PROMPT"] == "none" { exit(0) } // (ssh only says something)
        guard let desk = connectTo(path) else { exit(1) }
        let handle = FileHandle(fileDescriptor: desk, closeOnDealloc: true)
        try? handle.write(contentsOf: Data(question.utf8))
        shutdown(desk, SHUT_WR)
        guard let answer = try? handle.readToEnd(), answer.first == 1 else { exit(1) }
        try? FileHandle.standardOutput.write(contentsOf: answer.dropFirst() + Data("\n".utf8))
        exit(0)
    }

    fileprivate static func address<T>(_ path: String, _ use: (UnsafePointer<sockaddr>, socklen_t) -> T) -> T? {
        var address = sockaddr_un()
        address.sun_family = sa_family_t(AF_UNIX)
        guard path.utf8.count < MemoryLayout.size(ofValue: address.sun_path) else { return nil }
        withUnsafeMutableBytes(of: &address.sun_path) { $0.copyBytes(from: path.utf8) }
        return withUnsafePointer(to: &address) { $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { use($0, socklen_t(MemoryLayout<sockaddr_un>.size)) } }
    }

    fileprivate static func connectTo(_ path: String) -> Int32? {
        let desk = socket(AF_UNIX, SOCK_STREAM, 0)
        guard desk >= 0, address(path, { connect(desk, $0, $1) }) == 0 else { return nil }
        return desk
    }
}

/// Where the helper brings ssh's questions: a socket in a folder only the viewer can open.
private final class AskPassDesk: @unchecked Sendable {
    let path: String
    /// Set before ssh starts.
    var answer: (String) -> String? = { _ in nil }
    private let folder: URL
    private let lock = NSLock()
    private var isClosed = false

    init?() {
        var name = Array((NSTemporaryDirectory() + "tunnel.\(getpid()).XXXXXX").utf8CString)
        guard mkdtemp(&name) != nil else { return nil } // (a folder for the viewer alone)
        folder = URL(filePath: String(decoding: name.dropLast().map(UInt8.init(bitPattern:)), as: UTF8.self))
        path = folder.appendingPathComponent("ask").path
        let desk = socket(AF_UNIX, SOCK_STREAM, 0)
        guard desk >= 0, AskPass.address(path, { bind(desk, $0, $1) }) == 0, Darwin.listen(desk, 4) == 0 else {
            Darwin.close(desk)
            unlink(path)
            rmdir(folder.path)
            return nil
        }
        Thread.detachNewThread { [self] in
            defer {
                Darwin.close(desk)
                unlink(path)
                rmdir(folder.path)
            }
            while true {
                let one = accept(desk, nil, nil)
                guard one >= 0 else { return }
                let handle = FileHandle(fileDescriptor: one, closeOnDealloc: true)
                if lock.withLock({ isClosed }) { return }
                var user = uid_t(), group = gid_t()
                guard getpeereid(one, &user, &group) == 0, user == getuid() else { continue }
                _ = fcntl(one, F_SETNOSIGPIPE, 1)
                let question = String(decoding: (try? handle.readToEnd()) ?? Data(), as: UTF8.self)
                try? handle.write(contentsOf: answer(question).map { Data([1]) + Data($0.utf8) } ?? Data([0]))
            }
        }
    }

    func close() {
        guard lock.withLock({ defer { isClosed = true }; return !isClosed }) else { return }
        AskPass.connectTo(path).map { _ = Darwin.close($0) } // (wakes the one who waits there, who tidies up)
    }
}
