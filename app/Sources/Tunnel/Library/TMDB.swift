// Posters and details from TMDB (decision D30): only when the viewer has
// switched it on in Settings, only for what their own files don't already say,
// and only a title and a year go out (never a file name, a folder or what anyone
// watched). TMDB's terms: non-commercial use, its logo and notice shown, and
// nothing from it kept longer than six months.
import Foundation

enum TMDB {
    static let notice = "This product uses TMDB and the TMDB APIs but is not endorsed, certified, or otherwise approved by TMDB."
    /// TMDB's terms allow keeping what it sends for six months at most.
    static let keepFor: TimeInterval = 182 * 24 * 3600
    /// A title TMDB didn't know is asked about again after a month.
    static let askAgainAfter: TimeInterval = 30 * 24 * 3600

    /// The key the build copied in (scripts/build-app.sh), if this build has one.
    static let token: String? = {
        guard let url = Bundle.main.url(forResource: "tmdb-token", withExtension: nil),
              let text = try? String(contentsOf: url, encoding: .utf8) else { return nil }
        let token = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return token.isEmpty ? nil : token
    }()

    enum Kind: String, Sendable { case movie, tv }

    /// What Tunnel keeps from TMDB about one film or show.
    struct Details: Codable, Sendable, Equatable {
        var id: Int
        var title: String
        var year: Int?
        var overview: String?
        var genres: [String]
        var certification: String?
        var posterPath: String?
        var backdropPath: String?
        /// For a show: episode titles by "season×episode" ("1x2").
        var episodes: [String: String]?
    }

    /// Where TMDB's posters and backdrops are kept (the tests keep their own).
    static let pictures: URL = {
        let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        let tests = ProcessInfo.processInfo.environment["TUNNEL_SELFTEST"] != nil
        return caches.appendingPathComponent("app.tunnel.Tunnel/\(tests ? "TMDB (tests)" : "TMDB")", isDirectory: true)
    }()

    static func picture(_ id: Int, _ kind: String) -> URL { pictures.appendingPathComponent("\(id)-\(kind).jpg") }

    /// What a library entry is looked up as: a film by its title and year, a show by its name.
    static func lookup(for entry: LibraryEntry) -> (kind: Kind, title: String, year: Int?) {
        entry.episode == nil ? (.movie, entry.title, entry.year) : (.tv, entry.title, nil)
    }

    /// The key a lookup is kept under: the same film in two places is asked about once.
    static func key(_ kind: Kind, title: String, year: Int?) -> String {
        "\(kind.rawValue)|\(normalized(title))|\(year ?? 0)"
    }

    /// The viewer's language for TMDB ("en-US").
    static var language: String {
        let preferred = Locale.preferredLanguages.first ?? "en-US"
        return preferred.contains("-") ? preferred : preferred + "-US"
    }

    private static var region: String { Locale.current.region?.identifier ?? "US" }

    /// Looks a film or show up by its title and year. Nil when nothing clearly
    /// matches: a wrong poster is worse than none.
    static func find(_ kind: Kind, title: String, year: Int?, seasons: [Int] = []) async throws -> Details? {
        var query = [URLQueryItem(name: "query", value: title), URLQueryItem(name: "include_adult", value: "false"),
                     URLQueryItem(name: "language", value: language)]
        if let year { query.append(URLQueryItem(name: kind == .movie ? "year" : "first_air_date_year", value: String(year))) }
        let search = try await get("search/\(kind.rawValue)", query)
        var results = (search["results"] as? [[String: Any]]) ?? []
        if results.isEmpty, year != nil { // the year can be off for a show; try once without it
            query.removeAll { $0.name == "first_air_date_year" || $0.name == "year" }
            results = ((try await get("search/\(kind.rawValue)", query))["results"] as? [[String: Any]]) ?? []
        }
        guard let match = bestMatch(results, kind: kind, title: title, year: year), let id = match["id"] as? Int else { return nil }
        let extra = kind == .movie ? "release_dates" : "content_ratings"
        let info = try await get("\(kind.rawValue)/\(id)", [URLQueryItem(name: "language", value: language),
                                                             URLQueryItem(name: "append_to_response", value: extra)])
        var details = Details(id: id,
                              title: (info[kind == .movie ? "title" : "name"] as? String) ?? title,
                              year: yearOf(info[kind == .movie ? "release_date" : "first_air_date"]),
                              overview: (info["overview"] as? String).flatMap { $0.isEmpty ? nil : $0 },
                              genres: ((info["genres"] as? [[String: Any]]) ?? []).compactMap { $0["name"] as? String },
                              certification: certification(info, kind: kind),
                              posterPath: info["poster_path"] as? String,
                              backdropPath: info["backdrop_path"] as? String)
        if kind == .tv, !seasons.isEmpty {
            var episodes: [String: String] = [:]
            for season in seasons.prefix(20) {
                guard let page = try? await get("tv/\(id)/season/\(season)", [URLQueryItem(name: "language", value: language)]) else { continue }
                for episode in (page["episodes"] as? [[String: Any]]) ?? [] {
                    if let number = episode["episode_number"] as? Int, let name = episode["name"] as? String, !name.isEmpty {
                        episodes["\(season)x\(number)"] = name
                    }
                }
            }
            details.episodes = episodes.isEmpty ? nil : episodes
        }
        return details
    }

    /// A poster or backdrop, at a width TMDB offers ("w500", "w1280").
    static func image(_ path: String, width: String) async throws -> Data {
        guard let url = URL(string: "https://image.tmdb.org/t/p/\(width)\(path)") else { throw URLError(.badURL) }
        let (data, response) = try await URLSession.shared.data(from: url)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        return data
    }

    // MARK: Matching

    /// Titles compared without case, accents, punctuation or a leading "The".
    static func normalized(_ title: String) -> String {
        var text = title.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
        text = text.replacingOccurrences(of: "&", with: " and ")
        text = String(text.unicodeScalars.map { CharacterSet.alphanumerics.contains($0) ? Character($0) : " " })
        var words = text.split(separator: " ").map(String.init)
        if let first = words.first, ["the", "a", "an"].contains(first), words.count > 1 { words.removeFirst() }
        return words.joined(separator: " ")
    }

    /// The one result whose title is the same as ours, and whose year agrees
    /// (within a year) when we know it; the most voted-on if several do.
    static func bestMatch(_ results: [[String: Any]], kind: Kind, title: String, year: Int?) -> [String: Any]? {
        let wanted = normalized(title)
        let titleKeys = kind == .movie ? ["title", "original_title"] : ["name", "original_name"]
        let dateKey = kind == .movie ? "release_date" : "first_air_date"
        let same = results.filter { result in
            titleKeys.contains { (result[$0] as? String).map(normalized) == wanted }
        }
        let agreeing = same.filter { result in
            guard let year else { return true }
            guard let theirs = yearOf(result[dateKey]) else { return false }
            return abs(theirs - year) <= 1
        }
        return agreeing.max { (($0["vote_count"] as? Int) ?? 0) < (($1["vote_count"] as? Int) ?? 0) }
    }

    private static func yearOf(_ value: Any?) -> Int? {
        (value as? String).flatMap { $0.count >= 4 ? Int($0.prefix(4)) : nil }
    }

    private static func certification(_ info: [String: Any], kind: Kind) -> String? {
        if kind == .movie {
            let countries = ((info["release_dates"] as? [String: Any])?["results"] as? [[String: Any]]) ?? []
            let here = countries.first { $0["iso_3166_1"] as? String == region } ?? countries.first { $0["iso_3166_1"] as? String == "US" }
            let dates = (here?["release_dates"] as? [[String: Any]]) ?? []
            return dates.compactMap { $0["certification"] as? String }.first { !$0.isEmpty }
        }
        let ratings = ((info["content_ratings"] as? [String: Any])?["results"] as? [[String: Any]]) ?? []
        let here = ratings.first { $0["iso_3166_1"] as? String == region } ?? ratings.first { $0["iso_3166_1"] as? String == "US" }
        return (here?["rating"] as? String).flatMap { $0.isEmpty ? nil : $0 }
    }

    // MARK: Asking

    private static func get(_ path: String, _ query: [URLQueryItem], attempt: Int = 0) async throws -> [String: Any] {
        guard let token else { throw URLError(.userAuthenticationRequired) }
        var components = URLComponents(string: "https://api.themoviedb.org/3/\(path)")!
        components.queryItems = query
        var request = URLRequest(url: components.url!, timeoutInterval: 15)
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        if status == 429, attempt < 2 { // too many at once: wait, then try again (twice at most)
            try await Task.sleep(for: .seconds(2))
            return try await get(path, query, attempt: attempt + 1)
        }
        guard status == 200, let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw URLError(.badServerResponse)
        }
        return json
    }
}
