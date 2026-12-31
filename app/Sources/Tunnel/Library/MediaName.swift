// What a video's file name, and the folders around it, say it is: a film and its
// year, or a show's episode. Real names are messy (release tags, a group's name in
// brackets, an edition, a show's year, anime numbering, a tidy "Title (Year)" folder
// holding an untidy file), so the library, the player and Up Next all read names here.
import Foundation

struct MediaName: Equatable, Sendable {
    /// A film's title, or an episode's show.
    var title: String
    /// A film's year, or the year in a show's name ("Doctor.Who.2005.S01E01").
    var year: Int?
    var season: Int?
    var episode: Int?
    var episodeTitle: String?
    /// The title with its year, when nothing in the name sets the two apart ("Scam 1992", "Wonder.Woman.1984"):
    /// the year may be the title's own.
    var withYear: String?
    /// Named the way anime releases are ("[Group] Show - 01 [1A2B3C4D]"): worth asking AniList.
    var looksLikeAnime = false

    /// Bumped whenever reading or matching gets better, so titles missed before are asked about again.
    static let version = 4
    /// The ones before it whose names may still have something kept under them, the latest first.
    static let earlier = [3, 2]

    /// What the player's title shows: ("Show Name", "S1 · E2  Low Tide") or ("Film", "2026").
    var titles: (String, String?) {
        guard let episode else { return (title, year.map(String.init)) }
        var detail = EpisodeNumber.code(season ?? 1, episode)
        if let episodeTitle, !episodeTitle.isEmpty { detail += "  \(episodeTitle)" }
        return (title, detail)
    }

    /// `version` 2 reads a name as Tunnel did before 1.7.1, and 3 as before 1.11.2 (a year still to come was a
    /// film's year), to find what the viewer chose for it then.
    static func parse(_ url: URL, version: Int = version) -> MediaName {
        let now = version >= 3, knowsYears = version >= 4
        var file = url.deletingPathExtension()
        if now, ["mkv", "mp4", "avi", "m4v", "mov"].contains(file.pathExtension.lowercased()) { file.deletePathExtension() } // "Film.mkv.mkv"
        let name = file.lastPathComponent.replacingOccurrences(of: "_", with: " ")
        let folder = url.deletingLastPathComponent()
        let anime = name.hasPrefix("[") || matches(hash, name)

        // An episode, by the marks in its name, most specific first.
        if var found = episode(in: name, now, knowsYears) {
            found.looksLikeAnime = found.looksLikeAnime || anime
            if found.title.isEmpty { // "S01E02 - Low Tide.mkv" in "Show/Season 1": the folders name the show
                let show = showFolder(above: folder, now, knowsYears)
                found.title = show.title
                if found.year == nil { (found.year, found.withYear) = (show.year, show.withYear) }
                // "EP.01.mkv" says no season: its folder may.
                if found.season == nil { found.season = seasonNumber(folder.lastPathComponent) ?? show.season }
            }
            found.season = found.season ?? 1
            if !found.title.isEmpty { return found }
        }
        // A numbered file in a "Season 2" folder ("Show (2019)/Season 2/03 - Night Ferry.mkv"), in a "Show Season 2"
        // one, or in a show's own folder among the shows ("TV Shows/Show/03.mkv").
        if let g = groups(numberedFile, name), let number = Int(g[0] ?? "") {
            let show = showFolder(above: folder, now, knowsYears)
            let season = seasonNumber(folder.lastPathComponent) ?? (now && matches(startsWithNumber, name) ? show.season ?? (isAmongShows(folder) ? 1 : nil) : nil)
            if let season, !show.title.isEmpty, !now || !clean(name).lowercased().hasPrefix(show.title.lowercased()) {
                return MediaName(title: show.title, year: show.year, season: season, episode: number,
                                 episodeTitle: (g[1].map(clean)).flatMap { $0.isEmpty ? nil : $0 }, withYear: show.withYear, looksLikeAnime: anime)
            }
        }
        // A film: the last year in its name ("Blade Runner 2049 (2017)" keeps its 2049).
        func clean(_ text: String) -> String { now ? withoutWebWords(Self.clean(text)) : Self.clean(text) }
        var film = MediaName(title: clean(name), looksLikeAnime: anime)
        if let g = groups(yearAtEnd, name), let year = Int(g[1] ?? "") {
            let title = clean(g[0] ?? "")
            if !title.isEmpty {
                let own = titled(title, year, in: name, knowsYears)
                film = MediaName(title: own.title, year: own.year, withYear: own.withYear, looksLikeAnime: anime)
            }
        }
        if film.title.isEmpty { film.title = name }
        // A film in its own "Title (Year)" folder: the folder knows best when the file has no year.
        if film.year == nil, let g = groups(yearAtEnd, folder.lastPathComponent), let year = Int(g[1] ?? "") {
            let folderTitle = clean(g[0] ?? "")
            let bracketed = matches(bracketedYear, folder.lastPathComponent)
            let a = folderTitle.lowercased(), b = film.title.lowercased()
            if !folderTitle.isEmpty, bracketed || a.hasPrefix(b) || b.hasPrefix(a) {
                let own = titled(folderTitle, year, in: folder.lastPathComponent, knowsYears)
                // (A file that says as much as its folder keeps its own name: "blade.runner.2049" in "Blade Runner".)
                if own.year != nil || own.title.count > film.title.count { (film.title, film.year, film.withYear) = own }
            }
        }
        return film
    }

    /// A title and the year found after it in `name`. Nothing was made in a year still to come, so one that nothing
    /// sets apart is the title's own ("Blade Runner 2049"); any other that nothing sets apart may be.
    private static func titled(_ title: String, _ year: Int, in name: String, _ knowsYears: Bool) -> (title: String, year: Int?, withYear: String?) {
        guard knowsYears, !name.contains("(\(year)"), !name.contains("[\(year)") else { return (title, year, nil) }
        return year > nextYear ? ("\(title) \(year)", nil, nil) : (title, year, "\(title) \(year)")
    }

    private static let nextYear = Calendar(identifier: .gregorian).component(.year, from: .now) + 1

    // MARK: Episodes

    /// Its season is nil when the name says none, for its folder to say.
    private static func episode(in name: String, _ now: Bool, _ knowsYears: Bool) -> MediaName? {
        func show(_ raw: String?, season: Int?, episode: Int, rest: String?) -> MediaName {
            Self.show(raw, season: season, episode: episode, rest: rest, knowsYears)
        }
        if let g = groups(now ? seasonEpisode : seasonEpisodeBefore, name), let season = Int(g[1] ?? ""), let number = Int(g[2] ?? "") {
            return show(g[0], season: season, episode: number, rest: g[3])
        }
        if let g = groups(crossEpisode, name), let season = Int(g[1] ?? ""), let number = Int(g[2] ?? "") {
            return show(g[0], season: season, episode: number, rest: g[3])
        }
        // "[Group] Show - 01 (1080p)": anime numbering. A year after it means a film ("Film - 2 (2006)").
        if let g = groups(dashEpisode, name), let number = Int(g[1] ?? ""), !isYear(g[1]), !hasYear(g[2]) {
            var found = show(g[0], season: nil, episode: number, rest: nil)
            found.looksLikeAnime = true
            return found
        }
        if let g = groups(plainEpisode, name), let number = Int(g[1] ?? ""), !hasYear(g[2]) {
            return show(g[0], season: nil, episode: number, rest: g[2])
        }
        // "EP.01.1080p", "Episode 3 - Low Tide": the folder names the show.
        if now, let g = groups(onlyEpisode, name), let number = Int(g[0] ?? ""), !isYear(g[0]), !hasYear(g[1]) {
            return show(nil, season: nil, episode: number, rest: g[1])
        }
        return nil
    }

    /// The show's part of a name, with any season ("Show S2", "Show 2nd Season") or year ("Show 2005") taken out of it.
    private static func show(_ raw: String?, season: Int?, episode: Int, rest: String?, _ knowsYears: Bool) -> MediaName {
        var title = clean(raw ?? "")
        var season = season
        var year: Int?, withYear: String?
        if let g = groups(seasonInName, title), let n = Int(g[1] ?? g[2] ?? "") {
            title = g[0] ?? title
            season = season ?? n
        }
        if let g = groups(yearInShow, title), let n = Int(g[1] ?? "") {
            (title, year, withYear) = titled(g[0] ?? title, n, in: title, knowsYears)
        }
        // ("S01E04 Hindi 1080p": the language it's in is no title.)
        let episodeTitle = rest.map(clean).flatMap { $0.isEmpty || matches(onlyLanguages, $0) ? nil : $0 }
        return MediaName(title: title, year: year, season: season, episode: episode, episodeTitle: episodeTitle, withYear: withYear)
    }

    /// The show a "Season 1" folder (or an episode's own folder) belongs to, from the folder names. Its folder
    /// may hold one season of it, or several ("Show Season 2", "Show S01-S03 Complete"), which is no part of its name.
    private static func showFolder(above folder: URL, _ now: Bool, _ knowsYears: Bool) -> (title: String, year: Int?, withYear: String?, season: Int?) {
        let named = seasonNumber(folder.lastPathComponent) != nil ? folder.deletingLastPathComponent() : folder
        let raw = named.lastPathComponent.replacingOccurrences(of: "_", with: " ")
        var (title, year, withYear, season) = (clean(raw), Int?.none, String?.none, Int?.none)
        if let g = groups(yearAtEnd, raw), let n = Int(g[1] ?? "") {
            let before = clean(g[0] ?? "")
            if !before.isEmpty { (title, year, withYear) = titled(before, n, in: raw, knowsYears) }
        }
        if now, let g = groups(seasonsInFolder, title), let name = g[0].map(clean), !name.isEmpty {
            (title, withYear) = (name, nil)
            season = g[2] == nil ? Int(g[1] ?? "") : nil
            if season ?? 1 > 1 { year = nil } // (a later season's own year finds another show)
        }
        return (title, year, withYear, season)
    }

    /// Whether a show's folder is in one for shows ("TV Shows/Show").
    private static func isAmongShows(_ folder: URL) -> Bool {
        matches(showsFolder, folder.deletingLastPathComponent().lastPathComponent)
    }

    static func isSeason(_ folder: String) -> Bool { seasonNumber(folder) != nil }

    private static func seasonNumber(_ folder: String) -> Int? {
        groups(seasonFolder, folder).flatMap { Int($0[0] ?? $0[1] ?? "") }
    }

    // MARK: Cleaning

    /// Dots become spaces; a group's name in brackets, a website, release tags (1080p, x265,
    /// WEB-DL...), trailing brackets and editions ("Extended", "Director's Cut") come off.
    static func clean(_ text: String) -> String {
        var words = text.replacingOccurrences(of: "_", with: " ").replacingOccurrences(of: ".", with: " ")
        words = replace(leadingJunk, in: words)
        var cut = false
        if let match = releaseTags.firstMatch(in: words, range: NSRange(words.startIndex..., in: words)),
           let range = Range(match.range, in: words) {
            words = String(words[..<range.lowerBound])
            cut = true
        }
        words = replace(trailingBrackets, in: words)
        if cut { words = replace(trailingTags, in: words) }
        let edition = replace(editions, in: words)
        if edition.split(separator: " ").contains(where: { !["the", "a", "an"].contains($0.lowercased()) }) { words = edition }
        return words.split(separator: " ").joined(separator: " ").trimmingCharacters(in: CharacterSet(charactersIn: " -–"))
    }

    /// A film's title without what a website or a streaming service added to it ("Film full movie in
    /// English HD - YouTube", "Film Netflix"), unless nothing would be left.
    private static func withoutWebWords(_ title: String) -> String {
        let bare = replace(serviceAtEnd, in: replace(webWords, in: title)).trimmingCharacters(in: CharacterSet(charactersIn: " -–|"))
        return bare.isEmpty ? title : bare
    }

    // MARK: Patterns (made once: the library reads every file's name with them)

    private static func regex(_ pattern: String) -> NSRegularExpression { try! NSRegularExpression(pattern: pattern) }
    // "Show.Name.S01E02.Title", "Show S1 E2", "Show - S01E02E03 - Title", "Show-S6:E1", "Show S01 - E02"
    private static let seasonEpisode = regex(#"(?i)^(.*?)[ .\-\[(]*(?<![a-z0-9])s(\d{1,2})[ .\-:]{0,3}e(\d{1,4})(?:-?e\d{1,4})*(?![0-9])(.*)$"#)
    private static let seasonEpisodeBefore = regex(#"(?i)^(.*?)[ .\-\[(]*(?<![a-z0-9])s(\d{1,2})[ .\-]?e(\d{1,4})(?:-?e\d{1,4})*(?![0-9])(.*)$"#)
    // "Show.Name.1x02.Title"
    private static let crossEpisode = regex(#"(?i)^(.*?)[ .\-\[(]+(\d{1,2})x(\d{2,3})(?![0-9])(.*)$"#)
    // "[Group] Show - 01 (1080p) [1A2B3C4D]", "Show - 12v2"
    private static let dashEpisode = regex(#"^(.*?\S)\s+-\s+(\d{1,4})(?:v\d)?(?=$|[\s\[(.])(.*)$"#)
    // "Show Episode 5", "Show Ep.05", "Show E05"
    private static let plainEpisode = regex(#"(?i)^(.*?\S)[ .\-]+(?:episode|ep|e)[ .]?(\d{1,4})(?![0-9])(.*)$"#)
    // "EP.01", "Episode 3 - Low Tide", "E03"
    private static let onlyEpisode = regex(#"(?i)^(?:episode|epi?|e)[ .\-#]{0,3}(\d{1,4})(?:v\d)?(?![0-9a-z])(.*)$"#)
    // "03 - Night Ferry", "E03", "Episode 3"
    private static let numberedFile = regex(#"(?i)^(?:e|ep|episode)?[ .]?(\d{1,3})(?![0-9])[ .\-]*(.*)$"#)
    // "Season 2", "Series 02", "S02", "Staffel 2"
    private static let seasonFolder = regex(#"(?i)^(?:(?:season|series|staffel|saison|temporada|stagione)[ ._\-]*(\d{1,3})|s(\d{1,2}))$"#)
    // "Show S2", "Show Season 2", "Show 2nd Season"
    private static let seasonInName = regex(#"(?i)^(.*?\S)[ \-]+(?:(?:s|season ?)(\d{1,2})|(\d{1,2})(?:st|nd|rd|th) season)$"#)
    private static let startsWithNumber = regex(#"^\d{1,3}(?=$|[ .\-\[(])"#)
    // A folder of one season or several: "Show Season 2", "Show S01", "Show S01-S03", "Show Complete Seasons 1-4"
    private static let seasonsInFolder = regex(#"(?i)^(.*?\S)[ \-(]+(?:the )?(?:complete )?(?:seasons? ?|series ?|s)(\d{1,2})(?!\d)(?:( ?(?:-|–|to|&|and) ?s?\d{1,2}))?(?: complete)?\)?$"#)
    // What people call the folder their shows are in.
    private static let showsFolder = regex(#"(?i)^(?:my |all )?(?:tv|tv[ ._\-]?shows?|shows?|(?:tv|web)[ ._\-]?series|series|anime|[ck][ ._\-]?dramas?)$"#)
    // What a website adds to a film's name.
    private static let webWords = regex(#"(?i)[ \-|–]+(?:(?:official |hindi |english )?full[ \-](?:hd |length )?(?:movie|film)\b.*|you ?tube)$"#)
    private static let serviceAtEnd = regex(#"(?i)(?:[ \-|–]+(?:netflix|hulu|hotstar|zee5|sonyliv|jiocinema|crunchyroll|itunes|(?:amazon )?prime video|hbo max|disney ?plus))+$"#)
    private static let onlyLanguages = regex(#"(?i)^(?:(?:hindi|english|tamil|telugu|malayalam|kannada|bengali|marathi|punjabi|korean|japanese|chinese|spanish|french|german|italian|russian|dual audio|multi audio|dubbed|subbed|esubs?|and|&|-|\+)\s*)+$"#)
    // "Doctor Who 2005", "Doctor Who (2005)"
    private static let yearInShow = regex(#"^(.*?\S)[ \-]+\(?((?:19|20)\d{2})\)?$"#)
    private static let yearAtEnd = regex(#"^(.*\S)[ ._\-\[(]+((?:19|20)\d{2})(?:[ ._\-\])]|$)"#)
    private static let bracketedYear = regex(#"[(\[](?:19|20)\d{2}[)\]]"#)
    private static let anyYear = regex(#"(?<![0-9])(?:19|20)\d{2}(?![0-9])"#)
    private static let hash = regex(#"\[[0-9A-Fa-f]{8}\]"#)
    private static let leadingJunk = regex(#"(?i)^\s*(?:(?:\[[^\]]*\]\s*)+|www\s+[a-z0-9\-]+\s+[a-z]{2,4}\s*-?\s*|[a-z0-9\-]+\s+(?:com|org|net|to|mx|me|cc)\s+-\s+)"#)
    private static let releaseTags = regex(#"(?i)[ \[(\-]*\b(?:4320p|2160p|1080[pi]|720p|576p|480p|x26[45]|h ?26[45]|hevc|avc|xvid|divx|aac(?:[0-9 ]+)?|e?ac3|ddp?[0-9]*|dts(?:-?hd)?|truehd|flac|opus|blu[ \-]?ray|bdrip|brrip|bdremux|remux|web[ \-]?dl|webrip|web[ \-]rip|hdtv|hdrip|dvdrip|dvdscr|hdr10(?:plus|\+)?|dovi|10bit|8bit|yts|yify|rarbg)\b.*$"#)
    private static let trailingBrackets = regex(#"(?:\s*[\[({][^\])}]*[\])}])+\s*$"#)
    private static let trailingTags = regex(#"(?i)(?:[ \-]+(?:hdr|dv|uhd|sdr|web|atmos|proper|repack|4k|imax|internal|limited|multi|dual|dubbed|subbed))+\s*$"#)
    private static let editions = regex(#"(?i)(?:[ \-]+(?:extended(?: (?:edition|cut))?|unrated|uncut|uncensored|(?:4k )?remastered|restored|director'?s cut|directors cut|theatrical(?: cut)?|special edition|(?:\d+(?:st|nd|rd|th) )?anniversary edition|collector'?s edition|criterion(?: collection)?|imax(?: edition)?|final cut|open matte|hybrid|fan edit))+\s*$"#)

    private static func groups(_ regex: NSRegularExpression, _ text: String) -> [String?]? {
        guard let m = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) else { return nil }
        return (1..<m.numberOfRanges).map { Range(m.range(at: $0), in: text).map { String(text[$0]) } }
    }

    private static func matches(_ regex: NSRegularExpression, _ text: String) -> Bool {
        regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) != nil
    }

    private static func replace(_ regex: NSRegularExpression, in text: String) -> String {
        regex.stringByReplacingMatches(in: text, range: NSRange(text.startIndex..., in: text), withTemplate: "")
    }

    private static func isYear(_ digits: String?) -> Bool {
        guard let digits, digits.count == 4, let n = Int(digits) else { return false }
        return (1900...2099).contains(n)
    }

    private static func hasYear(_ text: String?) -> Bool { text.map { matches(anyYear, $0) } ?? false }
}
