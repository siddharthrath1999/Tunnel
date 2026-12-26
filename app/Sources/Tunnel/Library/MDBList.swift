// Scores from other sites (decision D75): IMDb's, Rotten Tomatoes', Metacritic's and Letterboxd's, through
// MDBList, for viewers who give Tunnel a key of their own (a free account, 1,000 questions a day). Up to
// 200 titles go in one question, by TMDB's numbers alone, so a library takes a handful a week. MDBList asks
// that nothing is kept longer than seven days. The key stays in a file on this Mac that only this user can
// read (the Keychain would ask for the Mac's password after every update of an app that isn't notarized).
import Foundation

enum MDBList {
    static let keepFor: TimeInterval = 7 * 24 * 3600
    static let batch = 200
    static let preferences = URL(string: "https://mdblist.com/preferences/")!

    enum Problem: Error, Equatable {
        /// The key isn't one of theirs.
        case wrongKey
        /// Today's questions are used up: ask again after so many seconds.
        case busy(TimeInterval)
        case unreachable
    }

    /// For the self-test: stands in for MDBList.
    nonisolated(unsafe) static var standIn: (@Sendable (_ path: String, _ body: [String: Any]?, _ key: String) throws -> Any)?

    // MARK: The key

    private static let file: URL = {
        if ProcessInfo.processInfo.environment["TUNNEL_SELFTEST"] != nil {
            return FileManager.default.temporaryDirectory.appendingPathComponent("tunnel-mdblist-tests-\(ProcessInfo.processInfo.processIdentifier)")
        }
        return FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("app.tunnel.Tunnel/mdblist-key")
    }()

    static func savedKey() -> String? {
        (try? String(contentsOf: file, encoding: .utf8))?.trimmingCharacters(in: .whitespacesAndNewlines).nonEmpty
    }

    static func save(_ key: String?) {
        guard let key else { return (try? FileManager.default.removeItem(at: file)) ?? () }
        try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? FileManager.default.removeItem(at: file)
        FileManager.default.createFile(atPath: file.path, contents: Data(key.utf8), attributes: [.posixPermissions: 0o600])
    }

    // MARK: Asking

    /// Whether MDBList knows this key.
    static func check(_ key: String) async throws { _ = try await ask("user", nil, key: key) }

    /// The scores of up to 200 films or shows, by TMDB's numbers. A title MDBList doesn't know has none.
    static func scores(_ kind: TMDB.Kind, _ ids: [Int], key: String) async throws -> [Int: [Score]] {
        let answer = try await ask("tmdb/\(kind == .movie ? "movie" : "show")", ["ids": ids], key: key)
        var found = Dictionary(ids.map { ($0, [Score]()) }, uniquingKeysWith: { first, _ in first })
        for item in answer as? [[String: Any]] ?? [] {
            guard let id = tmdbID(item), found[id] != nil else { continue }
            found[id] = read(item["ratings"] as? [[String: Any]] ?? [])
        }
        return found
    }

    private static func tmdbID(_ item: [String: Any]) -> Int? {
        let ids = item["ids"] as? [String: Any]
        return [ids?["tmdb"], ids?["tmdbid"], item["tmdb_id"], item["tmdbid"], item["tmdb"]].lazy.compactMap { $0 as? Int ?? ($0 as? String).flatMap(Int.init) }.first
    }

    /// Each site's score out of a hundred, in the order Tunnel shows them. The one to show first is IMDb's.
    static func read(_ ratings: [[String: Any]]) -> [Score] {
        let known = Dictionary(ratings.compactMap { item -> (Score.Site, Double)? in
            guard let name = (item["source"] as? String)?.lowercased(), let site = names[name] else { return nil }
            // MDBList gives each score out of a hundred beside the site's own figure.
            let own = (item["value"] as? NSNumber)?.doubleValue
            let scale: Double = switch site { case .imdb, .tmdb: 10; case .letterboxd: 20; default: 1 }
            guard let hundredths = ((item["score"] as? NSNumber)?.doubleValue).flatMap({ $0 > 0 ? $0 : nil }) ?? own.map({ $0 * scale }), hundredths > 0, hundredths <= 100 else { return nil }
            return (site, hundredths)
        }, uniquingKeysWith: { first, _ in first })
        return Score.Site.allCases.compactMap { site in known[site].map { Score(site: site, hundredths: $0) } }
    }

    private static let names: [String: Score.Site] = ["imdb": .imdb, "tomatoes": .tomatoes, "popcorn": .popcorn, "tomatoesaudience": .popcorn,
                                                      "metacritic": .metacritic, "letterboxd": .letterboxd, "tmdb": .tmdb]

    /// (A session that writes nothing to disk: the key is part of each address.)
    private static let session = URLSession(configuration: .ephemeral)

    private static func ask(_ path: String, _ body: [String: Any]?, key: String) async throws -> Any {
        if let standIn { return try standIn(path, body, key) }
        var components = URLComponents(string: "https://api.mdblist.com/\(path)")!
        if body != nil { components.path += "/" }
        components.queryItems = [URLQueryItem(name: "apikey", value: key)]
        var request = URLRequest(url: components.url!, timeoutInterval: 20)
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if let body {
            request.httpMethod = "POST"
            request.httpBody = try JSONSerialization.data(withJSONObject: body)
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        guard let (data, response) = try? await session.data(for: request), let http = response as? HTTPURLResponse else { throw Problem.unreachable }
        switch http.statusCode {
        case 200: break
        case 401, 403: throw Problem.wrongKey
        case 429: throw Problem.busy(http.value(forHTTPHeaderField: "Retry-After").flatMap(TimeInterval.init) ?? 3600)
        default: throw Problem.unreachable
        }
        guard let json = try? JSONSerialization.jsonObject(with: data) else { throw Problem.unreachable }
        return json
    }
}

private extension String {
    var nonEmpty: String? { isEmpty ? nil : self }
}
