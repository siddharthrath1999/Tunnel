// A web server as small as can be, for one folder: the TV fetches the stream from it. Every address begins with a long
// made-up word, so that nothing else in the house can guess it. `.local` listens on this Mac alone.
import Foundation
import Network

final class Server: @unchecked Sendable {
    enum Reach { case local, home }
    let word = UUID().uuidString
    private let listener: NWListener, folder: URL, reach: Reach, queue = DispatchQueue(label: "server")
    private(set) var asked = 0

    init(_ folder: URL, _ reach: Reach) throws {
        (self.folder, self.reach) = (folder, reach)
        let how = NWParameters.tcp
        if reach == .local { how.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: .any) }
        listener = try NWListener(using: how)
    }

    /// The address of a file in it, once it listens.
    func start() async -> URL? {
        listener.newConnectionHandler = { [weak self] connection in
            guard let self else { return }
            connection.start(queue: queue)
            read(connection, Data())
        }
        let ready: Bool = await withCheckedContinuation { done in
            nonisolated(unsafe) var told = false // (the listener tells it all on one queue)
            listener.stateUpdateHandler = { state in
                switch state {
                case .ready where !told: told = true; done.resume(returning: true)
                case .failed where !told, .cancelled where !told: told = true; done.resume(returning: false)
                default: break
                }
            }
            listener.start(queue: queue)
        }
        guard ready, let port = listener.port, let host = reach == .local ? "127.0.0.1" : Self.address() else { return nil }
        return URL(string: "http://\(host):\(port.rawValue)/\(word)/master.m3u8")
    }

    func stop() { listener.cancel() }

    /// This Mac's address in the house.
    static func address() -> String? {
        var list: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&list) == 0 else { return nil }
        defer { freeifaddrs(list) }
        var found: [(String, String)] = []
        for one in sequence(first: list, next: { $0?.pointee.ifa_next }) {
            guard let one = one?.pointee, let address = one.ifa_addr, address.pointee.sa_family == sa_family_t(AF_INET), one.ifa_flags & UInt32(IFF_UP | IFF_LOOPBACK) == UInt32(IFF_UP) else { continue }
            var text = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            getnameinfo(address, socklen_t(address.pointee.sa_len), &text, socklen_t(text.count), nil, 0, NI_NUMERICHOST)
            found.append((String(cString: one.ifa_name), String(cString: text)))
        }
        return found.filter { $0.0.hasPrefix("en") }.sorted { $0.0 < $1.0 }.first?.1
    }

    private func read(_ connection: NWConnection, _ before: Data) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 65_536) { [weak self] data, _, ended, error in
            guard let self, let data, error == nil else { return connection.cancel() }
            var all = before + data
            while let end = all.range(of: Data("\r\n\r\n".utf8)) {
                answer(connection, String(decoding: all[all.startIndex..<end.lowerBound], as: UTF8.self))
                all = Data(all[end.upperBound...])
            }
            if ended || all.count > 65_536 { connection.cancel() } else { read(connection, all) }
        }
    }

    private func answer(_ connection: NWConnection, _ request: String) {
        asked += 1
        let lines = request.components(separatedBy: "\r\n"), first = lines[0].split(separator: " ")
        func send(_ status: String, _ headers: [String], _ body: Data = Data()) {
            let head = (["HTTP/1.1 \(status)", "Content-Length: \(body.count)", "Accept-Ranges: bytes"] + headers).joined(separator: "\r\n") + "\r\n\r\n"
            connection.send(content: Data(head.utf8) + (first.first == "HEAD" ? Data() : body), completion: .contentProcessed { if $0 != nil { connection.cancel() } })
        }
        let parts = first.count > 1 ? first[1].split(separator: "/").map(String.init) : []
        guard parts.count == 2, parts[0] == word, parts[1].allSatisfy({ $0.isLetter || $0.isNumber || $0 == "." }), !parts[1].hasPrefix("."),
              let data = try? Data(contentsOf: folder.appendingPathComponent(parts[1]), options: .mappedIfSafe) else { return send("404 Not Found", []) }
        let kind = ["m3u8": "application/vnd.apple.mpegurl", "vtt": "text/vtt"][(parts[1] as NSString).pathExtension] ?? "video/mp4"
        if let range = lines.first(where: { $0.lowercased().hasPrefix("range: bytes=") })?.split(separator: "=").last?.split(separator: "-", omittingEmptySubsequences: false).map({ Int($0) }),
           range.count == 2, let from = range[0], from < data.count {
            let to = min(range[1] ?? data.count - 1, data.count - 1)
            guard to >= from else { return send("416 Range Not Satisfiable", []) }
            return send("206 Partial Content", ["Content-Type: \(kind)", "Content-Range: bytes \(from)-\(to)/\(data.count)"], data.subdata(in: from..<to + 1))
        }
        send("200 OK", ["Content-Type: \(kind)", "Cache-Control: no-store"], data)
    }
}
