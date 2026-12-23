// Skip Intro and Up Next (decision D20): where a film's or an episode's recap,
// intro and credits are, and which episode comes next. Chapter names come
// first, then Tunnel's own audio matching (IntroFinder); community databases
// are the layer still to come.
import Foundation

/// A chapter marker from the file.
struct Chapter: Equatable {
    let start: Double
    let end: Double
    let title: String?
}

/// Where the recap, the intro and the credits are, and what told us.
struct Markers: Equatable {
    enum Source: String { case chapters, listening, chaptersAndListening }
    var recap: ClosedRange<Double>?
    var intro: ClosedRange<Double>?
    /// Where the credits start.
    var credits: Double?
    var source: Source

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

    private init(source: Source) { self.source = source }
}

/// A show's episode, as its file name says ("Show.Name.S01E02.Title.mkv").
struct EpisodeNumber: Equatable {
    let show: String
    let season: Int
    let episode: Int

    static func parse(_ url: URL) -> EpisodeNumber? {
        let name = MediaName.parse(url)
        guard let episode = name.episode else { return nil }
        return EpisodeNumber(show: name.title.lowercased(), season: name.season ?? 1, episode: episode)
    }
}

enum Episodes {
    /// Kinds of file Tunnel can't open yet, whatever is in them: what to say when one won't open.
    static func cantPlayYet(_ url: URL) -> String? {
        let kind = url.pathExtension.lowercased()
        guard ["wmv", "asf", "mpg", "mpeg", "vob", "flv", "f4v", "ogv", "ogm", "rm", "rmvb", "divx"].contains(kind),
              FileManager.default.isReadableFile(atPath: url.path) else { return nil }
        return "Tunnel doesn't play .\(kind) files yet. MKV, MP4, MOV, AVI and TS files are the ones to try."
    }

    static let videoExtensions: Set<String> = ["mkv", "mp4", "m4v", "mov", "avi", "webm", "ts", "m2ts", "mts", "wmv", "mpg", "mpeg"]

    /// The episode after this one in the same folder: the next number in its
    /// season, or the first of a later season. Nil for a film or the last episode.
    static func next(after url: URL) -> URL? {
        guard let this = EpisodeNumber.parse(url),
              let names = try? FileManager.default.contentsOfDirectory(atPath: url.deletingLastPathComponent().path) else { return nil }
        let folder = url.deletingLastPathComponent()
        return names.compactMap { name -> (URL, EpisodeNumber)? in
            let candidate = folder.appendingPathComponent(name)
            guard videoExtensions.contains(candidate.pathExtension.lowercased()), !name.hasPrefix("."),
                  let number = EpisodeNumber.parse(candidate), number.show == this.show,
                  (number.season, number.episode) > (this.season, this.episode) else { return nil }
            return (candidate, number)
        }
        .min { ($0.1.season, $0.1.episode) < ($1.1.season, $1.1.episode) }?
        .0
    }
}
