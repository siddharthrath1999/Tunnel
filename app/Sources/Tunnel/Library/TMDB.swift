// Posters and details from TMDB (decisions D30 and D43): only when the viewer has
// switched it on in Settings, only for what their own files don't already say,
// and only a title and a year go out (never a file name, a folder or what anyone
// watched). TMDB's terms: non-commercial use, its logo and notice shown, and
// nothing from it kept longer than six months. TVmaze and AniList fill in when
// TMDB doesn't know a title (OnlineSources.swift); their answers are kept the same way.
import Foundation

enum TMDB {
    static let notice = "This product uses TMDB and the TMDB APIs but is not endorsed, certified, or otherwise approved by TMDB."
    /// TMDB's terms allow keeping what it sends for six months at most.
    static let keepFor: TimeInterval = 182 * 24 * 3600
    /// A title nobody knew is asked about again after a week (and at once after Try Again,
    /// or when a new version of Tunnel reads names better: MediaName.version).
    static let askAgainAfter: TimeInterval = 7 * 24 * 3600

    /// The key the build copied in (scripts/build-app.sh), if this build has one.
    static let token: String? = {
        guard let url = Bundle.main.url(forResource: "tmdb-token", withExtension: nil),
              let text = try? String(contentsOf: url, encoding: .utf8) else { return nil }
        let token = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return token.isEmpty ? nil : token
    }()

    /// For the self-test: stands in for TMDB and its pictures, so nothing goes out (the backups
    /// aren't asked then either). Set once, before the library opens.
    nonisolated(unsafe) static var standIn: (@Sendable (_ path: String, _ query: [String: String]) throws -> [String: Any])?
    nonisolated(unsafe) static var standInPicture: Data?

    enum Kind: String, Sendable { case movie, tv }

    /// What Tunnel keeps about one film or show, from TMDB or a backup.
    struct Details: Codable, Sendable, Equatable {
        var id: Int
        var title: String
        var year: Int?
        var overview: String?
        var genres: [String]
        var certification: String?
        /// TMDB's picture paths ("/abc.jpg"); a backup's full picture addresses.
        var posterPath: String?
        var backdropPath: String?
        /// For a show: episode titles by "season×episode" ("1x2").
        var episodes: [String: String]?
        /// Where it came from: nil for TMDB, else "tvmaze" or "anilist".
        var source: String? = nil
        /// A film with a scene during or after its credits, for Skip Credits' warning. Nil: not asked yet.
        var sceneAfterCredits: Bool? = nil
        // What the film and show pages say (1.4, D75).
        /// How much was asked (`asks`): a title found by an older Tunnel is asked about once more.
        var asked: Int? = nil
        /// TMDB's score out of ten, and how many people gave one.
        var score: Double? = nil
        var votes: Int? = nil
        /// A film's directors, a show's creators; then the cast, the first named first.
        var directors: [Person]? = nil
        var cast: [Person]? = nil
        /// The series a film belongs to, as TMDB names it ("Dune Collection").
        var collection: String? = nil
        /// The title as its posters write it (PNGs with nothing behind them), the most liked first: the first
        /// that's easy to read over a dark picture is kept.
        var logoPaths: [String]? = nil
        /// For a show: what happens in each episode, by "season×episode".
        var stories: [String: String]? = nil
        /// What age ratings warn about in it ("violence"), where TMDB knows (1.5, D84).
        var ratingNotes: [String]? = nil
        /// Whether it's for adults only, for previews (1.5, D85). Nil: nobody says.
        var forAdults: Bool? = nil

        /// A score a few people gave says little.
        var trustedScore: Double? { (votes ?? 0) >= 10 ? score.flatMap { $0 > 0 ? $0 : nil } : nil }
        /// Whose photos are kept: the directors' and the best-known of the cast.
        var photographed: [Person] { ((directors ?? []).prefix(3) + (cast ?? []).prefix(12)).filter { $0.id != nil && $0.photo != nil } }
    }

    /// Raised when Tunnel asks TMDB for more than before.
    static let asks = 3

    /// Where fetched posters and backdrops are kept (the tests keep their own).
    static let pictures: URL = {
        let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        let tests = ProcessInfo.processInfo.environment["TUNNEL_SELFTEST"] != nil
        return caches.appendingPathComponent("app.tunnel.Tunnel/\(tests ? "TMDB (tests)" : "TMDB")", isDirectory: true)
    }()

    static func picture(_ details: Details, _ kind: String) -> URL {
        pictures.appendingPathComponent(pictureName(details, kind))
    }

    static func pictureName(_ details: Details, _ kind: String) -> String {
        "\(details.source.map { "\($0)-" } ?? "")\(details.id)-\(kind).\(kind == "logo" ? "png" : "jpg")"
    }

    /// The pictures kept for a title; people's photos are shared between titles.
    static let kinds = ["poster", "backdrop", "logo"]

    static func photoName(_ person: Int) -> String { "person-\(person).jpg" }

    /// What a library entry is looked up as: a film by its title and year, a show by its
    /// name and the year its file names give it ("Doctor.Who.2005.S01E01"), if any. Always as the
    /// viewer's own files have them, never as an answer changed them.
    struct Lookup: Equatable, Sendable {
        let kind: Kind
        let title: String
        let year: Int?
        /// What it's kept under: the same film in two places is asked about once.
        var key: String { "\(kind.rawValue)|\(normalized(title))|\(year ?? 0)" }
    }

    /// Which film or show an entry is: found by its title, or the viewer's own choice ("Fix the
    /// Match…"), which stays for good: one of TMDB's titles, or none at all.
    enum Match: Equatable, Sendable { case automatic, chosen(Int), none }

    /// One of TMDB's answers to a search, for the viewer to pick from.
    struct Candidate: Identifiable, Equatable, Sendable {
        let id: Int
        let title: String
        let year: Int?
        let overview: String
        let posterPath: String?
    }

    /// What TMDB finds for the viewer's own words, best first. A year at the end ("Crash 1996")
    /// counts as one, but may be part of the title too ("Wonder Woman 1984").
    static func search(_ kind: Kind, _ text: String) async throws -> [Candidate] {
        let words = text.split(whereSeparator: \.isWhitespace).map(String.init)
        guard !words.isEmpty else { return [] }
        var tries: [(title: String, year: Int?)] = [(words.joined(separator: " "), nil)]
        let last = words.last!.trimmingCharacters(in: CharacterSet(charactersIn: "()"))
        if words.count > 1, last.count == 4, let year = Int(last), (1880...2100).contains(year) {
            tries.insert((words.dropLast().joined(separator: " "), year), at: 0)
        }
        var found: [Candidate] = []
        for attempt in tries {
            var query = [URLQueryItem(name: "query", value: attempt.title), URLQueryItem(name: "include_adult", value: "false"),
                         URLQueryItem(name: "language", value: language)]
            if let year = attempt.year { query.append(URLQueryItem(name: kind == .movie ? "year" : "first_air_date_year", value: String(year))) }
            for result in (try await get("search/\(kind.rawValue)", query))["results"] as? [[String: Any]] ?? [] {
                guard let id = result["id"] as? Int, !found.contains(where: { $0.id == id }),
                      let title = result[kind == .movie ? "title" : "name"] as? String else { continue }
                found.append(Candidate(id: id, title: title, year: yearOf(result[kind == .movie ? "release_date" : "first_air_date"]),
                                       overview: result["overview"] as? String ?? "", posterPath: result["poster_path"] as? String))
            }
        }
        return found
    }

    /// The viewer's language for TMDB: "en-US" for any English (TMDB's fullest), else "fr-FR" and so on.
    static var language: String {
        let preferred = Locale.preferredLanguages.first ?? "en-US"
        if preferred.hasPrefix("en") { return "en-US" }
        return preferred.contains("-") ? preferred : preferred + "-US"
    }

    private static var region: String { Locale.current.region?.identifier ?? "US" }

    /// Looks a film or show up by its title and year. Nil when nothing clearly
    /// matches: a wrong poster is worse than none.
    static func find(_ kind: Kind, title: String, year: Int?, seasons: [Int] = []) async throws -> Details? {
        // The viewer's language first, then English (for titles TMDB hasn't translated), then without
        // the year in the search (a film keeps its year check; a show's year can be a season's), then
        // without a trailing country ("The Office US").
        var tries: [(title: String, year: Int?, language: String)] = [(title, year, language)]
        if language != "en-US" { tries.append((title, year, "en-US")) }
        if year != nil { tries.append((title, nil, "en-US")) }
        if let bare = withoutCountry(title) { tries.append((bare, year, "en-US")) }
        var found: Int?
        for attempt in tries {
            var query = [URLQueryItem(name: "query", value: attempt.title), URLQueryItem(name: "include_adult", value: "false"),
                         URLQueryItem(name: "language", value: attempt.language)]
            if let year = attempt.year { query.append(URLQueryItem(name: kind == .movie ? "year" : "first_air_date_year", value: String(year))) }
            let results = ((try await get("search/\(kind.rawValue)", query))["results"] as? [[String: Any]]) ?? []
            let mustAgree = attempt.year ?? (kind == .movie ? year : nil)
            if let match = bestMatch(results, kind: kind, title: attempt.title, year: mustAgree), let id = match["id"] as? Int {
                found = id
                break
            }
        }
        guard let id = found else { return nil }
        return try await details(kind, id: id, title: title, seasons: seasons)
    }

    /// Everything Tunnel keeps about one of TMDB's titles.
    static func details(_ kind: Kind, id: Int, title: String, seasons: [Int]) async throws -> Details {
        let extra = kind == .movie ? "release_dates,keywords,credits,images" : "content_ratings,aggregate_credits,images"
        let own = String(language.prefix(2))
        var info = try await get("\(kind.rawValue)/\(id)", [URLQueryItem(name: "language", value: language),
                                                             URLQueryItem(name: "append_to_response", value: extra),
                                                             URLQueryItem(name: "include_image_language", value: own == "en" ? "en" : "\(own),en")])
        if ((info["overview"] as? String) ?? "").isEmpty, language != "en-US", // no story in the viewer's language: TMDB's English one
           let english = try? await get("\(kind.rawValue)/\(id)", [URLQueryItem(name: "language", value: "en-US")]) {
            info["overview"] = english["overview"]
        }
        var details = Details(id: id,
                              title: (info[kind == .movie ? "title" : "name"] as? String) ?? title,
                              year: yearOf(info[kind == .movie ? "release_date" : "first_air_date"]),
                              overview: (info["overview"] as? String).flatMap { $0.isEmpty ? nil : $0 },
                              genres: ((info["genres"] as? [[String: Any]]) ?? []).compactMap { $0["name"] as? String },
                              certification: certification(info, kind: kind),
                              posterPath: info["poster_path"] as? String,
                              backdropPath: info["backdrop_path"] as? String)
        details.ratingNotes = ratingNotes(info, kind: kind)
        details.forAdults = forAdults(info, kind: kind)
        if kind == .movie { details.sceneAfterCredits = sceneAfterCredits(info) }
        details.asked = asks
        (details.score, details.votes) = (info["vote_average"] as? Double, info["vote_count"] as? Int)
        (details.directors, details.cast) = people(info, kind: kind)
        details.collection = (info["belongs_to_collection"] as? [String: Any])?["name"] as? String
        details.logoPaths = logos(info, kind: kind, own: own)
        if kind == .tv, !seasons.isEmpty {
            var episodes: [String: String] = [:], stories: [String: String] = [:]
            for season in seasons.prefix(20) {
                guard let page = try? await get("tv/\(id)/season/\(season)", [URLQueryItem(name: "language", value: language)]) else { continue }
                for episode in (page["episodes"] as? [[String: Any]]) ?? [] {
                    guard let number = episode["episode_number"] as? Int else { continue }
                    if let name = episode["name"] as? String, !name.isEmpty { episodes["\(season)x\(number)"] = name }
                    if let story = episode["overview"] as? String, !story.isEmpty { stories["\(season)x\(number)"] = story }
                }
            }
            details.episodes = episodes.isEmpty ? nil : episodes
            details.stories = stories.isEmpty ? nil : stories
        }
        return details
    }

    /// Who made it: a film's directors or a show's creators, and the first twenty of the cast.
    static func people(_ info: [String: Any], kind: Kind) -> (directors: [Person], cast: [Person]) {
        let credits = info[kind == .movie ? "credits" : "aggregate_credits"] as? [String: Any] ?? [:]
        func person(_ item: [String: Any], role: String?) -> Person? {
            guard let id = item["id"] as? Int, let name = item["name"] as? String, !name.isEmpty else { return nil }
            return Person(id: id, name: name, role: role.flatMap { $0.isEmpty ? nil : $0 }, photo: item["profile_path"] as? String)
        }
        let makers = kind == .movie ? (credits["crew"] as? [[String: Any]] ?? []).filter { $0["job"] as? String == "Director" } : info["created_by"] as? [[String: Any]] ?? []
        let cast = (credits["cast"] as? [[String: Any]] ?? []).sorted { ($0["order"] as? Int ?? .max) < ($1["order"] as? Int ?? .max) }
        return (makers.compactMap { person($0, role: nil) }, cast.prefix(20).compactMap { item in
            // (A show's cast say how often they played each part: the most often counts.)
            let roles = (item["roles"] as? [[String: Any]] ?? []).max { ($0["episode_count"] as? Int ?? 0) < ($1["episode_count"] as? Int ?? 0) }
            return person(item, role: (item["character"] ?? roles?["character"]) as? String)
        })
    }

    /// The title's own artwork: in the viewer's language, or in English for a title that's written the
    /// same in it (artwork in another language would hide which film it is).
    static func logos(_ info: [String: Any], kind: Kind, own: String) -> [String]? {
        let logos = ((info["images"] as? [String: Any])?["logos"] as? [[String: Any]] ?? []).filter { logo in
            (logo["file_path"] as? String)?.lowercased().hasSuffix(".png") == true && (logo["aspect_ratio"] as? Double ?? 0) >= 0.6
        }
        func those(in language: String) -> [String]? {
            let paths = logos.filter { $0["iso_639_1"] as? String == language }.prefix(4).compactMap { $0["file_path"] as? String }
            return paths.isEmpty ? nil : paths
        }
        if let mine = those(in: own) { return mine }
        let names = kind == .movie ? ("title", "original_title") : ("name", "original_name")
        let sameInEnglish = info["original_language"] as? String == "en" && info[names.0] as? String == info[names.1] as? String
        return sameInEnglish ? those(in: "en") : nil
    }

    /// Whether a film's TMDB keywords say it has a scene during or after its credits.
    static func sceneAfterCredits(_ info: [String: Any]) -> Bool {
        let keywords = ((info["keywords"] as? [String: Any])?["keywords"] as? [[String: Any]]) ?? []
        return keywords.contains { ["aftercreditsstinger", "duringcreditsstinger"].contains(($0["name"] as? String)?.lowercased()) }
    }

    /// A poster or backdrop, at a width TMDB offers ("w500", "w1280").
    static func image(_ path: String, width: String) async throws -> Data {
        if standIn != nil {
            guard let standInPicture else { throw URLError(.badServerResponse) }
            return standInPicture
        }
        guard let url = URL(string: "https://image.tmdb.org/t/p/\(width)\(path)") else { throw URLError(.badURL) }
        return try await Online.data(from: url)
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

    /// How alike two normalized titles are, from 0 to 1: 1 when the same; 0.9 when one is the
    /// other with words added at the end (a subtitle left out: "frieren" and "frieren beyond
    /// journey s end"); otherwise the share of words they have in common.
    static func similarity(_ a: String, _ b: String) -> Double {
        if a == b { return 1 }
        let wa = a.split(separator: " "), wb = b.split(separator: " ")
        guard !wa.isEmpty, !wb.isEmpty else { return 0 }
        if wb.starts(with: wa) || wa.starts(with: wb) { return 0.9 }
        let common = Set(wa).intersection(Set(wb)).count
        return 2 * Double(common) / Double(wa.count + wb.count)
    }

    /// The result whose title is closest to ours: with a year we know, it must agree within a year
    /// and be close (0.8); without one, it must be the same title or ours with words added (0.9).
    /// The most voted-on wins a tie.
    static func bestMatch(_ results: [[String: Any]], kind: Kind, title: String, year: Int?) -> [String: Any]? {
        let wanted = normalized(title)
        guard !wanted.isEmpty else { return nil }
        let titleKeys = kind == .movie ? ["title", "original_title"] : ["name", "original_name"]
        let dateKey = kind == .movie ? "release_date" : "first_air_date"
        var best: (score: Double, votes: Int, result: [String: Any])?
        for result in results.prefix(12) {
            let score = titleKeys.compactMap { (result[$0] as? String).map { similarity(wanted, normalized($0)) } }.max() ?? 0
            if let year {
                guard score >= 0.8, let theirs = yearOf(result[dateKey]), abs(theirs - year) <= 1 else { continue }
            } else {
                guard score >= 0.9 else { continue }
            }
            let votes = (result["vote_count"] as? Int) ?? 0
            if let current = best, score < current.score || (score == current.score && votes <= current.votes) { continue }
            best = (score, votes, result)
        }
        return best?.result
    }

    /// "The Office US" → "The Office", for one more try.
    private static func withoutCountry(_ title: String) -> String? {
        let words = title.split(separator: " ")
        guard words.count > 1, let last = words.last?.trimmingCharacters(in: CharacterSet(charactersIn: "()")).lowercased(),
              ["us", "uk", "au", "nz", "ca"].contains(last) else { return nil }
        return words.dropLast().joined(separator: " ")
    }

    private static func yearOf(_ value: Any?) -> Int? {
        (value as? String).flatMap { $0.count >= 4 ? Int($0.prefix(4)) : nil }
    }

    /// The age rating in the viewer's country, else the American one (countries are often listed without theirs).
    static func certification(_ info: [String: Any], kind: Kind, region: String = region) -> String? {
        let ratings = ratings(info, kind: kind)
        return ratings[region] ?? ratings["US"]
    }

    /// Whether it's for adults only (AgeRating): as its rating says, or without one, as any other country does.
    static func forAdults(_ info: [String: Any], kind: Kind, region: String = region) -> Bool? {
        let ratings = ratings(info, kind: kind)
        if let known = ratings[region] ?? ratings["US"] { return AgeRating.isForAdults(known) }
        return ratings.isEmpty ? nil : ratings.values.contains { AgeRating.isForAdults($0) == true }
    }

    /// The age ratings TMDB knows, by country.
    private static func ratings(_ info: [String: Any], kind: Kind) -> [String: String] {
        let countries = ((info[kind == .movie ? "release_dates" : "content_ratings"] as? [String: Any])?["results"] as? [[String: Any]]) ?? []
        var byCountry: [String: String] = [:]
        for country in countries {
            let said = kind == .movie ? ((country["release_dates"] as? [[String: Any]]) ?? []).compactMap { $0["certification"] as? String }
                : [country["rating"] as? String].compactMap { $0 }
            if let code = country["iso_3166_1"] as? String, let rating = said.first(where: { !$0.isEmpty }) { byCountry[code] = rating }
        }
        return byCountry
    }

    /// What the film or show is rated for, in the words of the viewer's country's board, else of one that
    /// says it plainly: TMDB knows it for a dozen countries only, and it's the same film everywhere.
    static func ratingNotes(_ info: [String: Any], kind: Kind, region: String = region) -> [String]? {
        let countries = ((info[kind == .movie ? "release_dates" : "content_ratings"] as? [String: Any])?["results"] as? [[String: Any]]) ?? []
        var byCountry: [String: [String]] = [:]
        for country in countries {
            let ratings = (country["release_dates"] as? [[String: Any]]) ?? [country]
            guard let code = country["iso_3166_1"] as? String,
                  let words = ratings.lazy.compactMap({ $0["descriptors"] as? [String] }).first(where: { !$0.isEmpty }) else { continue }
            var said = Set(["negative examples", "sensitive themes", ""]) // (these say nothing)
            byCountry[code] = words.flatMap { $0.components(separatedBy: "/") }
                .map { $0.trimmingCharacters(in: .whitespaces) }.filter { said.insert($0.lowercased()).inserted }
        }
        return ([region, "US", "NL", "DE", "CA", "NZ", "ZA", "BR", "FI", "GR", "TR"].lazy.compactMap { byCountry[$0] }.first { !$0.isEmpty })
    }

    // MARK: Asking

    private static func get(_ path: String, _ query: [URLQueryItem], attempt: Int = 0) async throws -> [String: Any] {
        if let standIn { return try standIn(path, Dictionary(query.map { ($0.name, $0.value ?? "") }, uniquingKeysWith: { first, _ in first })) }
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
