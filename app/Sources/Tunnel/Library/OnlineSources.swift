// Backups for posters and details (D43): TVmaze for shows and AniList for anime, asked
// only when TMDB doesn't know a title, only once the viewer has switched lookups on,
// and only with a title and a year. Neither needs a key. TVmaze's data is under
// CC BY-SA 4.0 and credited beside the switch and in About; AniList is free for
// apps that make under $150 a month. Each is asked at a gentle pace, one title at a time.
import Foundation

enum Online {
    /// `.notFound` comes with what the title may be, for the viewer to say.
    enum Answer: Sendable { case found(TMDB.Details), notFound([TMDB.Candidate]), unsure }

    /// TMDB first; then TVmaze for a show and AniList for anime. `.unsure` when a backup couldn't
    /// be reached: the title is asked about again next time instead of being marked unknown.
    /// Throws only when TMDB can't be reached (the whole run stops and tries again later).
    static func find(_ kind: TMDB.Kind, title: String, year: Int?, withYear: String? = nil, seasons: [Int], anime: Bool) async throws -> Answer {
        var others: [TMDB.Candidate] = []
        if let details = try await TMDB.find(kind, title: title, year: year, withYear: withYear, seasons: seasons, others: &others) { return .found(details) }
        if TMDB.standIn != nil { return .notFound(try await TMDB.guesses(kind, title: title, year: year, among: others)) }
        var backups: [@Sendable () async throws -> TMDB.Details?] = []
        // (With its year as part of the title first, when it may be.)
        for (title, year) in (withYear.map { [($0, nil)] } ?? []) + [(title, year)] {
            if kind == .tv {
                if anime { backups.append { try await AniList.find(kind, title: title, year: year) } }
                backups.append { try await TVmaze.find(title: title, year: year, seasons: seasons) }
                if !anime { backups.append { try await AniList.find(kind, title: title, year: year) } }
            } else if anime {
                backups.append { try await AniList.find(kind, title: title, year: year) }
            }
        }
        var unsure = false
        for backup in backups {
            do {
                if var details = try await backup() {
                    (details.matcher, details.seasons) = (MediaName.version, seasons.sorted())
                    return .found(details)
                }
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                unsure = true
            }
        }
        return unsure ? .unsure : .notFound(try await TMDB.guesses(kind, title: title, year: year, among: others))
    }

    /// A picture's bytes, from TMDB's, TVmaze's or AniList's own picture servers, and no bigger
    /// than a poster needs to be. An address anywhere else (a backup's answer names the picture's
    /// address) is refused before anything is asked, and so is a reply that went elsewhere.
    static func data(from url: URL) async throws -> Data {
        guard isPictureServer(url) else { throw URLError(.badURL) }
        let (data, response) = try await URLSession.shared.data(from: url)
        guard (response as? HTTPURLResponse)?.statusCode == 200, response.url.map(isPictureServer) ?? false,
              data.count <= maximumPicture else { throw URLError(.badServerResponse) }
        return data
    }

    /// TMDB's, TVmaze's and AniList's picture servers, over HTTPS.
    static func isPictureServer(_ url: URL) -> Bool {
        guard url.scheme == "https", let host = url.host()?.lowercased() else { return false }
        return host == "image.tmdb.org" || host.hasSuffix(".tvmaze.com") || host.hasSuffix(".anilist.co")
    }

    /// Far more than any poster or backdrop: 25 MB.
    static let maximumPicture = 25_000_000

    /// A story without its HTML tags, entities or "(Source: …)" note.
    static func plainText(_ html: String) -> String {
        var text = html.replacingOccurrences(of: "<br>", with: "\n").replacingOccurrences(of: "<br />", with: "\n")
        text = text.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
        for (entity, character) in ["&amp;": "&", "&quot;": "\"", "&#39;": "'", "&apos;": "'", "&lt;": "<", "&gt;": ">", "&nbsp;": " ", "&mdash;": "—", "&ndash;": "–"] {
            text = text.replacingOccurrences(of: entity, with: character)
        }
        text = text.replacingOccurrences(of: #"\s*[(\[]Source:[^)\]]*[)\]]\s*$"#, with: "", options: .regularExpression)
        return text.replacingOccurrences(of: #"\n{3,}"#, with: "\n\n", options: .regularExpression).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// The likeliest of a backup's candidates, by the same rules as TMDB's (TitleMatch).
    static func closest<T>(_ candidates: [T], to title: String, year: Int?, names: (T) -> [String], started: (T) -> Int?) -> T? {
        var best: (worth: Double, item: T)?
        for item in candidates {
            guard let worth = TitleMatch.worth(title, names(item), year: year, theirYear: started(item), votes: nil), worth > best?.worth ?? 0 else { continue }
            best = (worth, item)
        }
        return best?.item
    }
}

/// Keeps a source from being asked more often than once every `gap`.
actor Pace {
    private var next = ContinuousClock.now
    private let gap: Duration
    init(_ gap: Duration) { self.gap = gap }

    func wait() async throws {
        let now = ContinuousClock.now
        let at = max(now, next)
        next = at + gap
        if at > now { try await Task.sleep(until: at, clock: .continuous) }
    }
}

/// TVmaze (tvmaze.com): shows and their episodes. About 20 requests every 10 seconds are allowed.
enum TVmaze {
    static let credit = "Show details from [TVmaze](https://www.tvmaze.com), under [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/)."
    private static let pace = Pace(.milliseconds(600))

    static func find(title: String, year: Int?, seasons: [Int]) async throws -> TMDB.Details? {
        var components = URLComponents(string: "https://api.tvmaze.com/search/shows")!
        components.queryItems = [URLQueryItem(name: "q", value: title)]
        let shows = ((try await get(components.url!)) as? [[String: Any]] ?? []).compactMap { $0["show"] as? [String: Any] }
        guard let show = Online.closest(Array(shows.prefix(10)), to: title, year: year,
                                        names: { [$0["name"] as? String].compactMap { $0 } },
                                        started: { ($0["premiered"] as? String).flatMap { Int($0.prefix(4)) } }),
              let id = show["id"] as? Int else { return nil }
        let image = show["image"] as? [String: Any]
        var details = TMDB.Details(id: id, title: show["name"] as? String ?? title,
                                   year: (show["premiered"] as? String).flatMap { Int($0.prefix(4)) },
                                   overview: (show["summary"] as? String).map(Online.plainText).flatMap { $0.isEmpty ? nil : $0 },
                                   genres: show["genres"] as? [String] ?? [], certification: nil,
                                   posterPath: (image?["original"] as? String) ?? (image?["medium"] as? String),
                                   backdropPath: nil, source: "tvmaze")
        details.imdb = ((show["externals"] as? [String: Any])?["imdb"] as? String).flatMap { IntroList.isNumber($0) ? $0 : nil }
        if !seasons.isEmpty, let list = try? await get(URL(string: "https://api.tvmaze.com/shows/\(id)/episodes")!) as? [[String: Any]] {
            var names: [String: String] = [:]
            for episode in list {
                if let season = episode["season"] as? Int, seasons.contains(season), let number = episode["number"] as? Int,
                   let name = episode["name"] as? String, !name.isEmpty {
                    names["\(season)x\(number)"] = name
                }
            }
            details.episodes = names.isEmpty ? nil : names
        }
        return details
    }

    private static func get(_ url: URL, attempt: Int = 0) async throws -> Any {
        try await pace.wait()
        var request = URLRequest(url: url, timeoutInterval: 15)
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        if status == 429, attempt < 2 { // asked too often: wait, then try again (twice at most)
            try await Task.sleep(for: .seconds(5))
            return try await get(url, attempt: attempt + 1)
        }
        if status == 404 { return [Any]() }
        guard status == 200 else { throw URLError(.badServerResponse) }
        return try JSONSerialization.jsonObject(with: data)
    }
}

/// AniList (anilist.co): anime, films included. Up to 90 requests a minute (sometimes 30).
enum AniList {
    static let credit = "Anime details from [AniList](https://anilist.co)."
    private static let pace = Pace(.milliseconds(2100))
    private static let query = """
        query ($search: String) { Page(perPage: 8) { media(search: $search, type: ANIME, isAdult: false) {
          id format title { romaji english native } synonyms startDate { year } description(asHtml: false)
          genres coverImage { extraLarge large } } } }
        """

    static func find(_ kind: TMDB.Kind, title: String, year: Int?) async throws -> TMDB.Details? {
        let body = try JSONSerialization.data(withJSONObject: ["query": query, "variables": ["search": title]])
        let page = ((try await post(body))["data"] as? [String: Any])?["Page"] as? [String: Any]
        let media = ((page?["media"] as? [[String: Any]]) ?? []).filter { item in
            let film = item["format"] as? String == "MOVIE"
            return kind == .movie ? film : !film
        }
        func names(_ item: [String: Any]) -> [String] {
            let title = item["title"] as? [String: Any] ?? [:]
            return [title["english"], title["romaji"], title["native"]].compactMap { $0 as? String } + (item["synonyms"] as? [String] ?? [])
        }
        guard let item = Online.closest(media, to: title, year: year, names: names,
                                        started: { ($0["startDate"] as? [String: Any])?["year"] as? Int }),
              let id = item["id"] as? Int else { return nil }
        let titles = item["title"] as? [String: Any] ?? [:]
        let cover = item["coverImage"] as? [String: Any]
        return TMDB.Details(id: id, title: (titles["english"] as? String) ?? (titles["romaji"] as? String) ?? title,
                            year: (item["startDate"] as? [String: Any])?["year"] as? Int,
                            overview: (item["description"] as? String).map(Online.plainText).flatMap { $0.isEmpty ? nil : $0 },
                            genres: item["genres"] as? [String] ?? [], certification: nil,
                            posterPath: (cover?["extraLarge"] as? String) ?? (cover?["large"] as? String),
                            backdropPath: nil, source: "anilist")
    }

    private static func post(_ body: Data, attempt: Int = 0) async throws -> [String: Any] {
        try await pace.wait()
        var request = URLRequest(url: URL(string: "https://graphql.anilist.co")!, timeoutInterval: 15)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.httpBody = body
        let (data, response) = try await URLSession.shared.data(for: request)
        let http = response as? HTTPURLResponse
        if http?.statusCode == 429, attempt < 1 { // asked too often: wait as long as AniList says (a minute at most)
            let wait = Double(http?.value(forHTTPHeaderField: "Retry-After") ?? "") ?? 60
            try await Task.sleep(for: .seconds(min(max(wait, 1), 65)))
            return try await post(body, attempt: attempt + 1)
        }
        guard http?.statusCode == 200, let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw URLError(.badServerResponse)
        }
        return json
    }
}
