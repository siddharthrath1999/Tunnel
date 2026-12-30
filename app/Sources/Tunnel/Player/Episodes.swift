// Skip Intro, Skip Credits and Up Next (decisions D20 and D56): where a film's or an
// episode's recap, intro and credits are, and which episode comes next. Chapter names
// come first, then Tunnel's own audio matching (Listening) for episodes and its look at
// the last pictures (CreditsFinder) for films, then IntroDB's list if the viewer wants it (IntroList).
import Foundation

/// A chapter marker from the file.
struct Chapter: Equatable {
    let start: Double
    let end: Double
    let title: String?
}

/// Where the recap, the intro and the credits are, and what told us.
struct Markers: Equatable {
    enum Source: String { case chapters, listening, chaptersAndListening, looking, list }
    enum Part { case recap, intro, credits }
    var recap: ClosedRange<Double>?
    var intro: ClosedRange<Double>?
    /// Where the credits start.
    var credits: Double?
    /// Scenes between the credits or after them, in a film (or a last episode).
    var scenes: [ClosedRange<Double>] = []
    var source: Source
    /// The parts only IntroDB's list told of: nothing happens by itself on their word.
    var unsure: Set<Part> = []

    /// From chapter names, as releases name them: "Previously on" or "Recap";
    /// "Intro", "Opening", "OP" or "Opening Credits"; "Credits", "End Credits",
    /// "Ending", "ED" or "Outro". Numbered chapters ("Chapter 3") say nothing.
    static func from(chapters: [Chapter], duration: Double) -> Markers? {
        guard duration > 0 else { return nil }
        var markers = Markers(source: .chapters)
        for (i, chapter) in chapters.enumerated() {
            guard let title = chapter.title else { continue }
            let end = chapter.end > chapter.start ? chapter.end : (i + 1 < chapters.count ? chapters[i + 1].start : duration)
            let length = end - chapter.start
            if markers.recap == nil, named(title, recapNames), length >= 5, length <= 300, chapter.start < duration * 0.3 {
                markers.recap = chapter.start...end
            } else if markers.intro == nil, named(title, introNames), length >= 5, length <= 240, chapter.start < duration * 0.5 {
                markers.intro = chapter.start...end
            } else if markers.credits == nil, named(title, creditNames), chapter.start > duration * 0.6 {
                markers.credits = chapter.start
            }
        }
        return markers.recap == nil && markers.intro == nil && markers.credits == nil ? nil : markers
    }

    private static let recapNames = ["recap", "previously", "previously on"]
    private static let introNames = ["intro", "opening", "op", "opening credits", "opening titles", "opening theme",
                                     "title sequence", "main title", "main titles", "theme", "theme song"]
    private static let creditNames = ["credits", "end credits", "ending credits", "closing credits", "ending", "ed",
                                      "outro", "end titles", "end title"]

    /// The title is one of the names, or starts with one followed by something
    /// that isn't a letter: "OP", "OP1", "Opening (Song)", "ED: Song".
    private static func named(_ title: String, _ names: [String]) -> Bool {
        let title = title.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        return names.contains { name in
            guard title.hasPrefix(name) else { return false }
            guard let next = title.dropFirst(name.count).first else { return true }
            return !next.isLetter
        }
    }

    /// What listening found, filling in what the chapters didn't say.
    static func merging(_ markers: Markers?, _ found: IntroFinder.Found?) -> Markers? {
        guard let found, found.intro != nil || found.credits != nil else { return markers }
        var merged = markers ?? Markers(source: .listening)
        var used = false
        if merged.intro == nil, let intro = found.intro { merged.intro = intro; used = true }
        if merged.credits == nil, let credits = found.credits { merged.credits = credits; used = true }
        if used, markers != nil { merged.source = .chaptersAndListening }
        return merged
    }

    /// What looking at the last pictures found: the credits, unless they were known, and scenes after them.
    static func adding(_ found: CreditsFinder.Found, to markers: Markers?) -> Markers? {
        guard markers?.credits != nil || found.credits != nil else { return markers }
        var merged = markers ?? Markers(source: .looking)
        if merged.credits == nil { merged.credits = found.credits }
        merged.scenes = found.scenes
        return merged
    }

    /// What IntroDB's list says of the parts nobody else knew, and of scenes after the credits unless Tunnel looked itself.
    static func filling(_ markers: Markers?, from list: IntroList.Times?, looked: Bool) -> Markers? {
        guard let list else { return markers }
        var all = markers ?? Markers(source: .list)
        if all.intro == nil, let intro = list.intro, all.recap.map({ $0.upperBound < intro.lowerBound + 2 }) ?? true {
            all.intro = intro
            all.unsure.insert(.intro)
        }
        if all.recap == nil, let recap = list.recap, all.intro.map({ recap.upperBound < $0.lowerBound + 2 || recap.lowerBound > $0.upperBound - 2 }) ?? true {
            all.recap = recap
            all.unsure.insert(.recap)
        }
        if all.credits == nil, let credits = list.credits {
            all.credits = credits.lowerBound
            all.unsure.insert(.credits)
        }
        if !looked, all.scenes.isEmpty, let credits = all.credits { all.scenes = list.scenes.filter { $0.lowerBound > credits + 5 } }
        return all.recap == nil && all.intro == nil && all.credits == nil ? nil : all
    }

    private init(source: Source) { self.source = source }
}

/// A show's episode, as its file name says ("Show.Name.S01E02.Title.mkv").
struct EpisodeNumber: Equatable {
    let show: String
    let season: Int
    let episode: Int

    /// "S1 · E2", or "Special 2" for a season 0, as TMDB and others number them.
    static func code(_ season: Int, _ episode: Int) -> String { season == 0 ? "Special \(episode)" : "S\(season) · E\(episode)" }
    var code: String { Self.code(season, episode) }
    /// Where it stands among a show's episodes: specials come after every season.
    var place: (Int, Int) { (season == 0 ? .max : season, episode) }

    static func parse(_ url: URL) -> EpisodeNumber? {
        let name = MediaName.parse(url.titled)
        guard let episode = name.episode else { return nil }
        return EpisodeNumber(show: name.title.lowercased(), season: name.season ?? 1, episode: episode)
    }
}

enum Episodes {
    /// Kinds of file Tunnel can't open yet, whatever is in them: what to say when one won't open.
    static func cantPlayYet(_ url: URL) -> String? {
        let kind = url.pathExtension.lowercased()
        guard ["ogv", "ogm", "rm", "rmvb", "iso", "ifo"].contains(kind),
              FileManager.default.isReadableFile(atPath: url.path) else { return nil }
        return "Tunnel doesn't play .\(kind) files yet. MKV, MP4, MOV, AVI, WMV, MPG and TS files are the ones to try."
    }

    /// The kinds of file the library and Up Next look for. (.vob files open too, but a DVD keeps
    /// one film in several, with its menus: they'd make a mess of the library.)
    static let videoExtensions: Set<String> = [
        "mkv", "mp4", "m4v", "mov", "avi", "divx", "webm", "ts", "m2ts", "mts", "wmv", "asf", "mpg", "mpeg", "flv", "f4v",
    ]

    /// The episode after this one in the same folder: the next number in its
    /// season, or the first of a later season. Nil for a film or the last episode.
    static func next(after url: URL) -> URL? {
        let folder = url.deletingLastPathComponent()
        // (On a server: as the folder was a moment ago, when this one opened.)
        guard let this = EpisodeNumber.parse(url),
              let names = url.isFileURL ? try? FileManager.default.contentsOfDirectory(atPath: folder.path) : Array(ServerDrive.names(in: folder).keys) else { return nil }
        return names.compactMap { name -> (URL, EpisodeNumber)? in
            let candidate = folder.appendingPathComponent(name)
            guard videoExtensions.contains(candidate.pathExtension.lowercased()), !name.hasPrefix("."),
                  let number = EpisodeNumber.parse(candidate), number.show == this.show,
                  (number.season, number.episode) > (this.season, this.episode) else { return nil }
            return (candidate, number)
        }
        // (Where it's there twice, the one named most like this one: the same picture, from the same people.)
        .min { ($0.1.season, $0.1.episode, -likeness($0.0, url), $0.0.path) < ($1.1.season, $1.1.episode, -likeness($1.0, url), $1.0.path) }?
        .0
    }

    /// How many letters two files' names begin and end with together.
    static func likeness(_ a: URL, _ b: URL) -> Int {
        let a = Array(a.filmName.lowercased()), b = Array(b.filmName.lowercased())
        let start = zip(a, b).prefix { $0 == $1 }.count
        return start + min(zip(a.reversed(), b.reversed()).prefix { $0 == $1 }.count, min(a.count, b.count) - start)
    }
}
