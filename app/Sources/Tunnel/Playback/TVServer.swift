// Where a TV fetches its stream from (AirPlay, D129): a web server as small as can be. It listens only
// while a film plays on a TV, hands out that film's pieces and nothing else, and every address in it
// begins with a long made-up word that only the TV is told, so nobody else in the house can guess it.
// It only answers reads, and never says what's on this Mac.
import Foundation
import Network

final class TVServer: @unchecked Sendable {
    /// `here` listens on this Mac alone, for the tests.
    enum Reach { case here, home }

    private let stream: TVStream, reach: Reach
    private let word = (0..<2).map { _ in UUID().uuidString.replacingOccurrences(of: "-", with: "") }.joined()
    private let listener: NWListener
    private let queue = DispatchQueue(label: "app.tunnel.tv.server", qos: .userInitiated)
    private var connections: [ObjectIdentifier: Connection] = [:] // on `queue`
    private var stopped = false
    /// When something was last asked for by another device than this Mac (for "the TV can't reach the Mac").
    private let lock = NSLock()
    private var others = 0
    var askedByOthers: Int { lock.withLock { others } }

    /// One of the TV's connections: its requests are answered one after the other.
    private final class Connection {
        let line: NWConnection
        var unread = Data(), requests: [String] = [], answering: Int?, isBusy = false
        /// It has asked for something by the right word, so it's the TV.
        var isKnown = false
        init(_ line: NWConnection) { self.line = line }
    }

    init(_ stream: TVStream, _ reach: Reach) throws {
        (self.stream, self.reach) = (stream, reach)
        let how = NWParameters.tcp
        how.allowLocalEndpointReuse = true
        if reach == .here { how.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: .any) }
        listener = try NWListener(using: how)
    }

    /// The stream's address, once it listens; nil when it can't, or when this Mac is on no network.
    func start() async -> URL? {
        listener.newConnectionHandler = { [weak self] line in self?.meet(line) }
        let ready: Bool = await withCheckedContinuation { done in
            nonisolated(unsafe) var told = false // (the listener tells it all on one queue)
            listener.stateUpdateHandler = { state in
                switch state {
                case .ready where !told: told = true; done.resume(returning: true)
                case .failed where !told, .cancelled where !told, .waiting where !told: told = true; done.resume(returning: false)
                default: break
                }
            }
            listener.start(queue: queue)
        }
        guard ready, let port = listener.port, let host = reach == .here ? "127.0.0.1" : Self.address() else { return nil }
        return URL(string: "http://\(host):\(port.rawValue)/\(word)/\(TVStream.start)")
    }

    func stop() {
        listener.cancel()
        queue.async { [self] in
            stopped = true
            for connection in connections.values { end(connection) }
        }
    }

    /// This Mac's address in the house: the first of its networks (Wi-Fi or a cable).
    static func address() -> String? {
        var list: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&list) == 0 else { return nil }
        defer { freeifaddrs(list) }
        var found: [(name: String, address: String)] = []
        for one in sequence(first: list, next: { $0?.pointee.ifa_next }) {
            guard let one = one?.pointee, let address = one.ifa_addr, address.pointee.sa_family == sa_family_t(AF_INET),
                  one.ifa_flags & UInt32(IFF_UP | IFF_LOOPBACK) == UInt32(IFF_UP) else { continue }
            var text = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            getnameinfo(address, socklen_t(address.pointee.sa_len), &text, socklen_t(text.count), nil, 0, NI_NUMERICHOST)
            found.append((String(cString: one.ifa_name), String(cString: text)))
        }
        // (Not one macOS made up for want of a network.)
        return found.filter { $0.name.hasPrefix("en") && !$0.address.hasPrefix("169.254.") }.min { $0.name.localizedStandardCompare($1.name) == .orderedAscending }?.address
    }

    // MARK: Connections (on `queue`)

    private func meet(_ line: NWConnection) {
        // (Somebody else in the house can't take the TV's place: who doesn't know the word is let go of, soon, or at
        // once when it's crowded.)
        if connections.count >= 48 { for stranger in connections.values where !stranger.isKnown { end(stranger) } }
        guard !stopped, connections.count < 64 else { return line.cancel() }
        let connection = Connection(line)
        connections[ObjectIdentifier(connection)] = connection
        if case .hostPort(let host, _) = line.endpoint, "\(host)" != "127.0.0.1", "\(host)" != Self.address() { lock.withLock { others += 1 } }
        line.stateUpdateHandler = { [weak self, weak connection] state in
            guard let self, let connection else { return }
            switch state { case .failed, .cancelled: end(connection); default: break }
        }
        line.start(queue: queue)
        listen(connection)
        queue.asyncAfter(deadline: .now() + 10) { [weak self, weak connection] in
            if let connection, !connection.isKnown { self?.end(connection) }
        }
    }

    private func end(_ connection: Connection) {
        guard connections.removeValue(forKey: ObjectIdentifier(connection)) != nil else { return }
        if let id = connection.answering { stream.forget(id) }
        connection.line.cancel()
    }

    private func listen(_ connection: Connection) {
        connection.line.receive(minimumIncompleteLength: 1, maximumLength: 65_536) { [weak self] data, _, ended, error in
            guard let self else { return }
            guard error == nil, let data else { return end(connection) }
            connection.unread += data
            while let end = connection.unread.range(of: Data("\r\n\r\n".utf8)) {
                connection.requests.append(String(decoding: connection.unread[connection.unread.startIndex..<end.lowerBound], as: UTF8.self))
                connection.unread = Data(connection.unread[end.upperBound...])
            }
            guard connection.unread.count < 32_768, connection.requests.count < 32 else { return end(connection) }
            answerNext(connection)
            if ended { if !connection.isBusy { end(connection) } } else { listen(connection) }
        }
    }

    private func answerNext(_ connection: Connection) {
        guard !connection.isBusy, !connection.requests.isEmpty else { return }
        connection.isBusy = true
        let lines = connection.requests.removeFirst().components(separatedBy: "\r\n"), first = lines[0].split(separator: " ")
        let isHead = first.first == "HEAD"
        func send(_ status: String, _ headers: [String], _ body: Data = Data()) {
            let head = (["HTTP/1.1 \(status)", "Content-Length: \(body.count)", "Accept-Ranges: bytes", "Cache-Control: no-store"] + headers).joined(separator: "\r\n") + "\r\n\r\n"
            connection.line.send(content: Data(head.utf8), completion: .idempotent)
            connection.line.send(content: isHead ? Data() : body, completion: .contentProcessed { [weak self] error in
                guard let self else { return }
                connection.isBusy = false
                if error != nil { end(connection) } else { answerNext(connection) }
            })
        }
        let parts = first.count > 1 ? first[1].split(separator: "/", omittingEmptySubsequences: false).map(String.init) : []
        guard isHead || first.first == "GET" else { return send("405 Method Not Allowed", []) }
        guard parts.count == 3, parts[0].isEmpty, parts[1] == word else { return send("404 Not Found", []) }
        connection.isKnown = true
        let range = lines.first { $0.lowercased().hasPrefix("range: bytes=") }?.split(separator: "=").last?.split(separator: "-", omittingEmptySubsequences: false).map { Int($0) }
        connection.answering = stream.fetch(parts[2]) { [weak self, weak connection] answer in
            self?.queue.async { [weak self, weak connection] in
                guard let self, let connection, connections[ObjectIdentifier(connection)] != nil else { return }
                connection.answering = nil
                guard let answer else { return send("404 Not Found", []) }
                let data = answer.data, kind = "Content-Type: \(answer.kind)"
                guard let range, range.count == 2, let from = range[0] else { return send("200 OK", [kind], data) }
                let to = min(range[1] ?? data.count - 1, data.count - 1)
                guard from >= 0, from <= to else { return send("416 Range Not Satisfiable", ["Content-Range: bytes */\(data.count)"]) }
                send("206 Partial Content", [kind, "Content-Range: bytes \(from)-\(to)/\(data.count)"], data.subdata(in: from..<to + 1))
            }
        }
    }
}
