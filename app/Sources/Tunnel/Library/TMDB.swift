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
    /// Each its own, for What's New's pictures.
    nonisolated(unsafe) static var standInPictures: (@Sendable (_ path: String) -> Data?)?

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
        /// That series, with all its films (1.11, D126).
        var series: Series? = nil
        /// The title as its posters write it (PNGs with nothing behind them), the most liked first: the first
        /// that's easy to read over a dark picture is kept.
        var logoPaths: [String]? = nil
        /// For a show: what happens in each episode, by "season×episode".
        var stories: [String: String]? = nil
        /// For a show: the path of each episode's picture, by "season×episode" (1.9, D113).
        var stills: [String: String]? = nil
        /// What age ratings warn about in it ("violence"), where TMDB knows (1.5, D84).
        var ratingNotes: [String]? = nil
        /// Whether it's for adults only, for previews (1.5, D85). Nil: nobody says.
        var forAdults: Bool? = nil

        /// How long a film is, in minutes: until its own file has said so (1.8, D102).
        var runtime: Int? = nil
        /// IMDb's number for it ("tt0903747"), which IntroDB's list goes by (1.10, D122).
        var imdb: String? = nil

        /// Which rules found it (`MediaName.version`): an uncertain match by older ones is looked for once more.
        var matcher: Int? = nil
        /// For a show: the seasons whose episodes were asked for, so that a new one is asked for too.
        var seasons: [Int]? = nil

        /// Whether a season's episodes were asked for (before 1.7.1: whether any came).
        func knows(season: Int) -> Bool { seasons?.contains(season) ?? episodes?.keys.contains { $0.hasPrefix("\(season)x") } ?? false }

        /// A score a few people gave says little.
        var trustedScore: Double? { (votes ?? 0) >= 10 ? score.flatMap { $0 > 0 ? $0 : nil } : nil }
        /// Whose photos are kept: the directors' and the best-known of the cast.
        var photographed: [Person] { ((directors ?? []).prefix(3) + (cast ?? []).prefix(12)).filter { $0.id != nil && $0.photo != nil } }
    }

    /// A series of films ("Alien Collection"), and every film in it.
    struct Series: Codable, Sendable, Equatable {
        struct Film: Codable, Sendable, Equatable {
            var id: Int
            var title: String
            /// The day it came out, or will ("1979-05-25"); nil when nobody knows yet.
            var released: String?
        }
        var id: Int
        var name: String
        var story: String?
        var films: [Film]
    }

    /// Raised when Tunnel asks TMDB for more than before.
    static func asks(_ kind: Kind) -> Int { 5 }
    /// Whether an older Tunnel asked for less than this one would. (A film that's in no series has all there is since 1.10.)
    static func knowsLess(_ details: Details, _ kind: Kind) -> Bool {
        (details.asked ?? 0) < (kind == .movie && details.collection == nil ? 4 : asks(kind))
    }

    /// Where fetched posters and backdrops are kept (the tests keep their own).
    static let pictures: URL = {
        let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        let tests = ProcessInfo.processInfo.environment["TUNNEL_SELFTEST"] != nil
        return caches.appendingPathComponent("app.tunnel.Tunnel/\(tests ? "TMDB (tests)\(ViewerMemory.testSpace)" : "TMDB")", isDirectory: true)
    }()

    static func picture(_ details: Details, _ kind: String) -> URL {
        pictures.appendingPathComponent(pictureName(details, kind))
    }

    static func pictureName(_ details: Details, _ kind: String) -> String {
        "\(details.source.map { "\($0)-" } ?? "")\(details.id)-\(kind).\(kind == "logo" ? "png" : "jpg")"
    }

    /// The pictures kept for a title; people's photos are shared between titles.
    static let kinds = ["poster", "backdrop", "logo"]
    static func stillName(_ details: Details, _ episode: String) -> String { pictureName(details, "still-" + episode) }

    static func removePictures(of details: Details) {
        for name in kinds.map({ pictureName(details, $0) }) + (details.stills ?? [:]).keys.map({ stillName(details, $0) }) {
            try? FileManager.default.removeItem(at: pictures.appendingPathComponent(name))
        }
    }

    static func photoName(_ person: Int) -> String { "person-\(person).jpg" }

    /// What a library entry is looked up as: a film by its title and year, a show by its
    /// name and the year its file names give it ("Doctor.Who.2005.S01E01"), if any. Always as the
    /// viewer's own files have them, never as an answer changed them.
    struct Lookup: Equatable, Sendable {
        let kind: Kind
        let title: String
        let year: Int?
        /// The title with its year, when the year may be the title's own (`MediaName.withYear`).
        var withYear: String?
        /// What it's kept under: the same film in two places is asked about once.
        var key: String { "\(kind.rawValue)|\(normalized(title))|\(year ?? 0)" }
    }

    /// Which film or show an entry is: found by its title, or the viewer's own choice ("Fix the
    /// Match…"), which stays for good: one of TMDB's titles, or none at all.
    enum Match: Equatable, Sendable { case automatic, chosen(Int), none }

    /// One of TMDB's answers to a search, for the viewer to pick from.
    struct Candidate: Identifiable, Equatable, Sendable, Codable {
        let id: Int
        let title: String
        let year: Int?
        let overview: String
        let posterPath: String?
        /// Its title in its own language.
        let original: String?
        /// How many people scored it.
        let votes: Int

        init?(_ result: [String: Any], _ kind: Kind) {
            guard let id = result["id"] as? Int, let title = result[kind == .movie ? "title" : "name"] as? String else { return nil }
            (self.id, self.title) = (id, title)
            year = yearOf(result[kind == .movie ? "release_date" : "first_air_date"])
            overview = result["overview"] as? String ?? ""
            posterPath = result["poster_path"] as? String
            original = result[kind == .movie ? "original_title" : "original_name"] as? String
            votes = result["vote_count"] as? Int ?? 0
        }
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
                guard let candidate = Candidate(result, kind), !found.contains(where: { $0.id == candidate.id }) else { continue }
                found.append(candidate)
            }
        }
        return found
    }

    /// What a title nobody clearly knows may be, the likeliest first, for the viewer to say yes to ("Needs a Look",
    /// D102). `seen` is what TMDB answered and Tunnel turned down. TMDB finds nothing for a title written another way
    /// ("Harry Potter 7"), so the best-known ones of its year are looked through too: that sends only the year.
    static func guesses(_ kind: Kind, title: String, year: Int?, among seen: [Candidate]) async throws -> [Candidate] {
        var all = seen
        func likely() -> [Candidate] {
            var ids = Set<Int>()
            let ranked = all.filter { ids.insert($0.id).inserted }.compactMap { candidate in
                TitleMatch.guess(title, [candidate.title, candidate.original].compactMap { $0 }, year: year, theirYear: candidate.year, votes: candidate.votes).map { ($0, candidate) }
            }
            return ranked.sorted { ($0.0, $1.1.id) > ($1.0, $0.1.id) }.prefix(3).map(\.1)
        }
        func ask(_ path: String, _ query: [URLQueryItem]) async throws {
            let query = query + [URLQueryItem(name: "include_adult", value: "false"), URLQueryItem(name: "language", value: language)]
            do { all += ((try await get(path, query))["results"] as? [[String: Any]] ?? []).compactMap { Candidate($0, kind) } }
            catch let error as URLError where error.code == .badServerResponse {} // (the guesses there are will do)
        }
        // A long name may only begin with the title.
        let words = title.split(separator: " ")
        for count in [3, 2] where words.count > count && likely().isEmpty {
            try await ask("search/\(kind.rawValue)", [URLQueryItem(name: "query", value: words.prefix(count).joined(separator: " "))])
        }
        if let year {
            for page in 1...2 {
                if let best = likely().first, best.year == year, best.votes >= 100 { break }
                try await ask("discover/\(kind.rawValue)", [URLQueryItem(name: kind == .movie ? "primary_release_year" : "first_air_date_year", value: String(year)),
                                                            URLQueryItem(name: "sort_by", value: "vote_count.desc"), URLQueryItem(name: "page", value: String(page))])
            }
        }
        return likely()
    }

    /// The viewer's language for TMDB: "en-US" for any English (TMDB's fullest), else "fr-FR" and so on.
    static var language: String {
        let preferred = Locale.preferredLanguages.first ?? "en-US"
        if preferred.hasPrefix("en") { return "en-US" }
        return preferred.contains("-") ? preferred : preferred + "-US"
    }

    private static var region: String { Locale.current.region?.identifier ?? "US" }

    /// Looks a film or show up by its title and year. Nil when nothing clearly
    /// matches: a wrong poster is worse than none. What it turned down goes to `others`.
    /// `withYear` is the title with its year, when the year may be the title's own ("Scam 1992").
    static func find(_ kind: Kind, title: String, year: Int?, withYear: String? = nil, seasons: [Int] = [], others: inout [Candidate]) async throws -> Details? {
        var best: (worth: Double, id: Int, year: Int?)?
        let dateKey = kind == .movie ? "release_date" : "first_air_date"
        /// The best known of what came: it may go by the file's title elsewhere.
        var strangers: [[String: Any]] = []
        /// Asks for `text`, and keeps the answer most like the whole title. An answer to a part of it must be
        /// that title, or that title misspelt.
        func ask(_ text: String, year asked: Int?, _ language: String) async throws {
            var query = [URLQueryItem(name: "query", value: text), URLQueryItem(name: "include_adult", value: "false"),
                         URLQueryItem(name: "language", value: language)]
            if let asked { query.append(URLQueryItem(name: kind == .movie ? "year" : "first_air_date_year", value: String(asked))) }
            let results = ((try await get("search/\(kind.rawValue)", query))["results"] as? [[String: Any]]) ?? []
            others += results.compactMap { Candidate($0, kind) }
            if text == title { strangers += results.sorted { $0["vote_count"] as? Int ?? 0 > $1["vote_count"] as? Int ?? 0 }.prefix(2) }
            // (A film keeps its year check; a show's year can be a season's.)
            if let match = bestMatch(results, kind: kind, title: title, year: asked ?? (kind == .movie ? year : nil)), let id = match.result["id"] as? Int,
               match.worth > best?.worth ?? 0, text == title || [.same, .misspelt].contains(match.likeness) { best = (match.worth, id, yearOf(match.result[dateKey])) }
        }
        // The viewer's language first, then English (for titles TMDB hasn't translated), then without the year
        // in the search: until nothing better can come.
        try await ask(title, year: year, language)
        if best?.worth ?? 0 < TitleMatch.certain, language != "en-US" { try await ask(title, year: year, "en-US") }
        if best?.worth ?? 0 < TitleMatch.certain, year != nil { try await ask(title, year: nil, "en-US") }
        // A year that nothing sets apart is asked about as part of the title, unless that very title from that very
        // year was found. A title that has the year in it is the one meant: "Scam 1992" isn't another show called "Scam".
        if let withYear, best?.worth ?? 0 < TitleMatch.certain || best?.year != year {
            for language in language == "en-US" ? ["en-US"] : [language, "en-US"] {
                let results = ((try await get("search/\(kind.rawValue)", [URLQueryItem(name: "query", value: withYear), URLQueryItem(name: "include_adult", value: "false"),
                                                                          URLQueryItem(name: "language", value: language)]))["results"] as? [[String: Any]]) ?? []
                others += results.compactMap { Candidate($0, kind) }
                guard let match = bestMatch(results, kind: kind, title: withYear, year: nil), let id = match.result["id"] as? Int else { continue }
                best = (match.worth, id, yearOf(match.result[dateKey]))
                break
            }
        }
        // Then without a trailing country ("The Office US") or a place in somebody's list ("01 - Iron Man").
        for bare in [withoutCountry(title), TitleMatch.withoutListNumber(title)].compactMap({ $0 }) where best == nil {
            if let details = try await find(kind, title: bare, year: year, seasons: seasons, others: &others) { return details }
        }
        // TMDB looks through every name a title goes by, but doesn't say which it found ("Shingeki no Kyojin" is
        // "Attack on Titan", "Fast and Furious 8" is "The Fate of the Furious"): for one people know, it's asked.
        var seen = Set<Int>()
        for stranger in strangers where best == nil {
            guard let id = stranger["id"] as? Int, seen.insert(id).inserted, seen.count <= 2, let votes = stranger["vote_count"] as? Int, votes >= 50 else { continue }
            let known = try await get("\(kind.rawValue)/\(id)/alternative_titles", [])
            let names = ((known["titles"] ?? known["results"]) as? [[String: Any]] ?? []).compactMap { $0["title"] as? String }
                .filter { TitleMatch.words($0) == TitleMatch.words(title) }
            if let worth = TitleMatch.worth(title, names, year: kind == .movie ? year : nil, theirYear: yearOf(stranger[dateKey]), votes: votes) {
                best = (worth, id, yearOf(stranger[dateKey]))
            }
        }
        for part in TitleMatch.parts(of: title) where best == nil { try await ask(part, year: nil, "en-US") }
        guard let best else { return nil }
        var found = try await details(kind, id: best.id, title: title, seasons: seasons)
        found.matcher = MediaName.version
        return found
    }

    /// Everything Tunnel keeps about one of TMDB's titles.
    static func details(_ kind: Kind, id: Int, title: String, seasons: [Int]) async throws -> Details {
        let extra = kind == .movie ? "release_dates,keywords,credits,images" : "content_ratings,aggregate_credits,images,external_ids"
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
        if kind == .movie {
            details.sceneAfterCredits = sceneAfterCredits(info)
            details.runtime = (info["runtime"] as? Int).flatMap { $0 > 0 ? $0 : nil }
        }
        details.asked = asks(kind)
        details.imdb = ((info["imdb_id"] ?? (info["external_ids"] as? [String: Any])?["imdb_id"]) as? String).flatMap { IntroList.isNumber($0) ? $0 : nil }
        (details.score, details.votes) = (info["vote_average"] as? Double, info["vote_count"] as? Int)
        (details.directors, details.cast) = people(info, kind: kind)
        if let its = info["belongs_to_collection"] as? [String: Any] {
            details.collection = its["name"] as? String
            if let id = its["id"] as? Int { details.series = try await series(id) }
        }
        details.logoPaths = logos(info, kind: kind, own: own)
        if kind == .tv, !seasons.isEmpty {
            var episodes: [String: String] = [:], stories: [String: String] = [:], stills: [String: String] = [:]
            for season in seasons.prefix(20) {
                let page: [String: Any]
                do { page = try await get("tv/\(id)/season/\(season)", [URLQueryItem(name: "language", value: language)]) }
                catch let error as URLError where error.code == .badServerResponse { continue } // (TMDB doesn't know this season)
                for episode in (page["episodes"] as? [[String: Any]]) ?? [] {
                    guard let number = episode["episode_number"] as? Int else { continue }
                    if let name = episode["name"] as? String, !name.isEmpty { episodes["\(season)x\(number)"] = name }
                    if let story = episode["overview"] as? String, !story.isEmpty { stories["\(season)x\(number)"] = story }
                    if let still = episode["still_path"] as? String, !still.isEmpty { stills["\(season)x\(number)"] = still }
                }
            }
            details.episodes = episodes.isEmpty ? nil : episodes
            details.stories = stories.isEmpty ? nil : stories
            details.stills = stills.isEmpty ? nil : stills
            details.seasons = seasons.sorted()
        }
        return details
    }

    /// A series and its films: asked for once, however many of them are here. Nil when TMDB doesn't know it after all.
    static func series(_ id: Int) async throws -> Series? {
        if let known = await SeriesAsked.shared.answers[id] { return known }
        let page: [String: Any]
        do { page = try await get("collection/\(id)", [URLQueryItem(name: "language", value: language)]) }
        catch let error as URLError where error.code == .badServerResponse { page = [:] }
        guard let name = page["name"] as? String, !name.isEmpty else { await SeriesAsked.shared.keep(id, nil); return nil }
        let films = (page["parts"] as? [[String: Any]] ?? []).compactMap { film -> Series.Film? in
            guard let id = film["id"] as? Int, let title = film["title"] as? String, !title.isEmpty else { return nil }
            return Series.Film(id: id, title: title, released: (film["release_date"] as? String).flatMap { $0.isEmpty ? nil : $0 })
        }
        let found = Series(id: id, name: name, story: (page["overview"] as? String).flatMap { $0.isEmpty ? nil : $0 }, films: films)
        await SeriesAsked.shared.keep(id, found)
        return found
    }
    private actor SeriesAsked {
        static let shared = SeriesAsked()
        /// (Nil: TMDB doesn't know it.)
        private(set) var answers: [Int: Series?] = [:]
        func keep(_ id: Int, _ series: Series?) { answers[id] = .some(series) }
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

    /// Every picture of a title (Artwork.swift).
    static func images(_ kind: Kind, id: Int) async throws -> [String: Any] { try await get("\(kind.rawValue)/\(id)/images", []) }

    /// A poster or backdrop, at a width TMDB offers ("w500", "w1280").
    static func image(_ path: String, width: String) async throws -> Data {
        if standIn != nil {
            guard let picture = standInPictures?(path) ?? standInPicture else { throw URLError(.badServerResponse) }
            return picture
        }
        guard let url = URL(string: "https://image.tmdb.org/t/p/\(width)\(path)") else { throw URLError(.badURL) }
        return try await Online.data(from: url)
    }

    // MARK: Matching

    /// Titles without case, accents, punctuation or a leading "The": what's found and chosen is kept under
    /// them, so this mustn't change. (TitleMatch compares titles, more forgivingly.)
    static func normalized(_ title: String) -> String {
        var text = title.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
        text = text.replacingOccurrences(of: "&", with: " and ")
        text = String(text.unicodeScalars.map { CharacterSet.alphanumerics.contains($0) ? Character($0) : " " })
        var words = text.split(separator: " ").map(String.init)
        if let first = words.first, ["the", "a", "an"].contains(first), words.count > 1 { words.removeFirst() }
        return words.joined(separator: " ")
    }

    /// The result that's most likely ours (TitleMatch), if any is likely at all.
    static func bestMatch(_ results: [[String: Any]], kind: Kind, title: String, year: Int?) -> (result: [String: Any], worth: Double, likeness: TitleMatch.Likeness)? {
        let wanted = TitleMatch.words(title)
        let titleKeys = kind == .movie ? ["title", "original_title"] : ["name", "original_name"]
        let dateKey = kind == .movie ? "release_date" : "first_air_date"
        var best: (result: [String: Any], worth: Double, likeness: TitleMatch.Likeness)?
        for result in results {
            let names = titleKeys.compactMap { result[$0] as? String }
            guard let worth = TitleMatch.worth(title, names, year: year, theirYear: yearOf(result[dateKey]), votes: result["vote_count"] as? Int ?? 0),
                  worth > best?.worth ?? 0 else { continue }
            best = (result, worth, names.map { TitleMatch.likeness(wanted, TitleMatch.words($0)) }.max() ?? .none)
        }
        return best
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
