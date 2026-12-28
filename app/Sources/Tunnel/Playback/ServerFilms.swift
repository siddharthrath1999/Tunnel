// Films on a server of the viewer's own, over SFTP (D95). macOS's own ssh makes the connection, protects it and
// knows the viewer's keys; Tunnel speaks SFTP through it (version 3, which every server understands) and only
// ever reads. A server never seen before is asked about first, by its fingerprint. Names and passwords are kept
// in memory alone, and reach ssh through a small helper, never on a command line.
import Foundation

/// Whose server: "sftp://anna@nas.local:2222".
struct SFTPAddress: Hashable, Sendable {
    let user: String
    let host: String
    let port: Int?

    init?(_ url: URL) {
        guard url.scheme == "sftp", let host = url.host(percentEncoded: false), let user = url.user(percentEncoded: false), !user.isEmpty else { return nil }
        // (Nothing that ssh, or a shell in the viewer's own settings for it, could take for something else.)
        let plain = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: ".-_:%"))
        guard !host.hasPrefix("-"), host.unicodeScalars.allSatisfy({ $0.isASCII && plain.contains($0) }),
              !user.hasPrefix("-"), !user.unicodeScalars.contains(where: { $0.value < 32 || $0.value == 127 }) else { return nil }
        (self.user, self.host, port) = (user, host, url.port)
    }

    /// The path on the server; one under the viewer's own folder there is written "/~/Films".
    static func path(_ url: URL) -> String {
        let path = url.path(percentEncoded: false)
        return path == "/~" ? "." : path.hasPrefix("/~/") ? String(path.dropFirst(3)) : path
    }
}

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
    var unknownFingerprint: String?

    init(helper: AskPassDesk) { self.helper = helper }
}

/// A server, and the one connection to it that all who read from it share.
final class SFTPServer: @unchecked Sendable {
    let address: SFTPAddress
    fileprivate let lock = NSCondition()
    // Guarded by `lock`:
    private var line: Line?
    private var password: String?
    private var trusted: String?
    private var readers = 0

    private static let allLock = NSLock()
    private nonisolated(unsafe) static var all: [SFTPAddress: SFTPServer] = [:]
    static func at(_ address: SFTPAddress) -> SFTPServer {
        allLock.withLock {
            if let server = all[address] { return server }
            let server = SFTPServer(address)
            all[address] = server
            return server
        }
    }

    private init(_ address: SFTPAddress) { self.address = address }

    /// The servers the viewer said are theirs, as ssh notes them. (Their own list, in ~/.ssh, is read and never written.)
    static var known: URL { LibraryModel.databaseURL.deletingLastPathComponent().appendingPathComponent("known-servers") }

    /// The password, and the fingerprint the viewer said is theirs, for as long as Tunnel is open.
    func remember(password: String?, trusting fingerprint: String?) {
        lock.withLock {
            if let password { self.password = password }
            if let fingerprint { trusted = fingerprint }
        }
    }

    // MARK: Connecting (with `lock` held)

    /// The connection, made if there's none. Waits for the server: never on the main thread.
    fileprivate func connected(unless givenUp: () -> Bool = { false }) throws(WebProblem) -> Line {
        let line: Line
        if let there = self.line { line = there } else { line = try connect() }
        let deadline = Date().addingTimeInterval(30)
        while !line.isReady, !line.isOver, !givenUp(), lock.wait(until: deadline) {}
        guard line.isReady, !line.isOver else {
            defer { drop(line) }
            throw problem(of: line)
        }
        return line
    }

    private func connect() throws(WebProblem) -> Line {
        guard let desk = AskPassDesk(), let me = Bundle.main.executablePath else { throw WebProblem(words: "Tunnel couldn’t start macOS’s ssh.") }
        let line = Line(helper: desk)
        desk.answer = { [weak self, weak line] question in
            guard let self, let line else { return nil }
            return lock.withLock { self.answer(question, on: line) }
        }
        let testing = SelfTest.enabled ? ProcessInfo.processInfo.environment : [:]

        line.process.executableURL = URL(filePath: testing["TUNNEL_SSH"] ?? "/usr/bin/ssh")
        line.process.arguments = (testing["TUNNEL_SSH_CONFIG"].map { ["-F", $0] } ?? []) + (address.port.map { ["-p", "\($0)"] } ?? []) + [
            "-l", address.user, "-oStrictHostKeyChecking=ask", "-oUserKnownHostsFile=\"\(Self.known.path)\" ~/.ssh/known_hosts", "-oUpdateHostKeys=no",
            "-oNumberOfPasswordPrompts=1", "-oConnectTimeout=15", "-oServerAliveInterval=5", "-oServerAliveCountMax=3",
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
        // (A server may ask for a password in words of its own; anything else, such as a code, Tunnel can't answer yet.)
        guard question.localizedCaseInsensitiveContains("password") || question.localizedCaseInsensitiveContains("passphrase") else { return nil }
        if password == nil { line.wantsSignIn = true }
        return password
    }

    private func problem(of line: Line) -> WebProblem {
        let host = address.host, words = line.words
        if let print = line.unknownFingerprint {
            return WebProblem(words: "Tunnel hasn’t met \(host) before. If this is your server, its fingerprint is:\n\(print)", fingerprint: print)
        }
        func said(_ parts: String...) -> Bool { parts.contains(where: words.contains) }
        if said("IDENTIFICATION HAS CHANGED") {
            return WebProblem(words: "\(host) isn’t the server it was last time: its fingerprint has changed. It may have been set up anew, or somebody may be pretending to be it, so Tunnel didn’t connect.")
        }
        if line.wantsSignIn { return WebProblem(words: "\(host) asks for a password.", needsSignIn: true) }
        if said("Permission denied", "Too many authentication failures") {
            return WebProblem(words: password == nil ? "\(host) wants a password or a key it knows." : "\(host) didn’t take that name or password.", needsSignIn: true)
        }
        if said("Could not resolve hostname") { return WebProblem(words: "There’s no server called \(host). Check the address for a slip of the finger.") }
        if said("Connection refused") { return WebProblem(words: "\(host) is there, but doesn’t take SFTP connections. Check that SFTP or SSH is switched on there, and its port.") }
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

    fileprivate func readerCame() { readers += 1 }

    fileprivate func readerGone() {
        readers -= 1
        // (The next film, or a picture for the timeline, may want it again in a moment.)
        DispatchQueue.global().asyncAfter(deadline: .now() + 20) { [self] in
            lock.withLock { if readers == 0, let line, line.asked.isEmpty { drop(line) } }
        }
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
}

/// A film on a server: how big it is, and how to open it there.
struct SFTPFilm: Sendable {
    let server: SFTPServer
    let path: String
    let size: Int64
    fileprivate let changed: UInt32

    /// Connects, and finds out whether there's a film. Waits for the server: never on the main thread.
    static func meet(_ link: String) throws(WebProblem) -> SFTPFilm {
        guard let url = URL(string: link), let address = SFTPAddress(url) else { throw WebLink.notAServer }
        let server = SFTPServer.at(address), path = SFTPAddress.path(url)
        server.lock.lock()
        defer { server.lock.unlock() }
        let line = try server.connected()
        let reply = try server.answer(to: 17, path.sftp, on: line) // STAT
        guard reply.kind == 105, let facts = Facts(reply.body) else {
            throw switch reply.kind == 101 ? reply.body.prefix(4).last : nil {
            case 2: WebProblem(words: "There’s no such file on \(address.host). Check the path; one that begins with /~/ starts in your own folder there.")
            case 3: WebProblem(words: "\(address.host) won’t let you read that file.")
            default: WebProblem(words: "\(address.host) couldn’t say anything about that file.")
            }
        }
        if facts.isFolder { throw WebProblem(words: "That’s a folder. Tunnel needs the path of the film in it.") }
        guard facts.size > 0 else { throw WebProblem(words: "That file is empty.") }
        let film = SFTPFilm(server: server, path: path, size: facts.size, changed: facts.changed)
        knownLock.withLock { allKnown[link] = film }
        return film
    }

    private static let knownLock = NSLock()
    private nonisolated(unsafe) static var allKnown: [String: SFTPFilm] = [:]
    static func known(_ link: String) -> SFTPFilm? { knownLock.withLock { allKnown[link] } }

    /// What a server says about a file.
    fileprivate struct Facts: Equatable {
        var size: Int64 = 0
        var isFolder = false
        var changed: UInt32 = 0

        init?(_ body: Data) {
            var rest = body[...]
            func number() -> UInt32? {
                guard rest.count >= 4 else { return nil }
                defer { rest = rest.dropFirst(4) }
                return UInt32(rest.prefix(4))
            }
            guard let has = number() else { return nil }
            if has & 1 != 0 { guard let high = number(), let low = number() else { return nil }; size = Int64(truncatingIfNeeded: UInt64(high) << 32 | UInt64(low)) }
            if has & 2 != 0 { guard number() != nil, number() != nil else { return nil } }
            if has & 4 != 0 { guard let mode = number() else { return nil }; isFolder = mode & 0o170000 == 0o040000 }
            if has & 8 != 0 { guard number() != nil, let time = number() else { return nil }; changed = time }
        }
    }
}

/// Reads a film on a server for one who plays it or looks at it.
final class SFTPReader: FilmReader {
    /// What every server hands over in one go.
    private static let part: Int64 = 32 << 10
    private final class Part {
        var bytes = Data()
        var ask: Ask?
    }

    let film: SFTPFilm
    private var server: SFTPServer { film.server }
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

    init(_ film: SFTPFilm) {
        self.film = film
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
            if let line { server.drop(line) }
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
        guard facts.kind == 105, let now = SFTPFilm.Facts(facts.body), now.size == film.size, now.changed == film.changed else {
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

// MARK: ssh's questions

/// ssh asks for a password by starting a program that says it. That's Tunnel itself, for an instant: it hands the
/// question to the Tunnel that's connecting, and prints what comes back. Run from main.swift.
enum AskPass {
    static let variable = "TUNNEL_ASKPASS"

    static func runIfAsked() {
        guard let path = ProcessInfo.processInfo.environment[variable] else { return }
        let question = CommandLine.arguments.dropFirst().first ?? ""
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
        var name = Array((NSTemporaryDirectory() + "tunnel.XXXXXX").utf8CString)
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
