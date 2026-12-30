// What comes with a film or a show (decision D125): trailers, deleted scenes, how it was made. Known by the folders and
// endings Plex, Jellyfin, Kodi and Infuse know them by, and by plain words in the name of a much smaller file beside its
// film. They get a row on their film's or show's page, and stay out of everything that lists films. One whose film can't
// be told stays a film of its own, as it always was: nothing disappears.
import Foundation

struct Extra: Equatable, Sendable {
    enum Kind: Int, Sendable {
        case trailer, behindTheScenes, featurette, interview, deletedScene, scene, clip, outtakes, short, other

        var name: String {
            switch self {
            case .trailer: "Trailer"
            case .behindTheScenes: "Behind the scenes"
            case .featurette: "Featurette"
            case .interview: "Interview"
            case .deletedScene: "Deleted scene"
            case .scene: "Scene"
            case .clip: "Clip"
            case .outtakes: "Outtakes"
            case .short: "Short film"
            case .other: "Extra"
            }
        }
    }
    /// A film by its title's number (`LibraryEntry.titleID`), a show by its name.
    enum Owner: Hashable, Sendable { case film(Int64), show(String) }

    let kind: Kind
    var owner: Owner
}

extension LibraryEntry {
    /// The same file as something that comes with a film or a show, with a name of its own and nothing of anybody else's.
    func asExtra(_ kind: Extra.Kind, of owner: LibraryEntry) -> LibraryEntry {
        var extra = self
        extra.extra = Extra(kind: kind, owner: owner.episode == nil ? .film(owner.id) : .show(owner.title))
        extra.title = Extras.name(path, kind, of: owner)
        extra.detail = kind.name
        extra.episode = nil
        for field in Self.words { extra[keyPath: field] = nil }
        for field in Self.pictures { extra[keyPath: field] = nil }
        extra.still = nil
        extra.year = nil
        extra.runtime = nil
        extra.tmdbID = nil
        for field in [\.sceneAfterCredits, \.asksForMore, \.isUnsure] as [WritableKeyPath<LibraryEntry, Bool>] { extra[keyPath: field] = false }
        extra.genres = []
        extra.ratingNotes = []
        extra.adultsElsewhere = nil
        extra.guesses = nil
        extra.match = .none
        extra.info = TitleInfo()
        extra.group = nil
        return extra
    }

    /// Its name without its folder and its kind of file.
    var stem: String { ((path as NSString).lastPathComponent as NSString).deletingPathExtension }
    fileprivate var folder: String { "\(driveID)/" + (path as NSString).deletingLastPathComponent }
}

enum Extras {
    private static let folders: [String: Extra.Kind] = [
        "behind the scenes": .behindTheScenes, "making of": .behindTheScenes, "the making of": .behindTheScenes, "deleted scenes": .deletedScene, "deleted": .deletedScene,
        "featurettes": .featurette, "featurette": .featurette, "interviews": .interview, "interview": .interview, "scenes": .scene, "clips": .clip, "shorts": .short,
        "trailers": .trailer, "trailer": .trailer, "teasers": .trailer, "gag reel": .outtakes, "outtakes": .outtakes, "bloopers": .outtakes,
        "extras": .other, "extra": .other, "bonus": .other, "bonus features": .other, "bonus material": .other, "bonus disc": .other, "special features": .other, "other": .other, "others": .other,
    ]
    /// People keep films of their own in folders with these names too: only in a film's or a show's own folder do they say something.
    private static let vague: Set<String> = ["scenes", "clips", "shorts", "other", "others", "extra", "deleted"]
    private static let endings: [(ending: String, kind: Extra.Kind)] = [
        ("behindthescenes", .behindTheScenes), ("deletedscene", .deletedScene), ("deleted", .deletedScene), ("featurette", .featurette), ("interview", .interview),
        ("scene", .scene), ("short", .short), ("trailer", .trailer), ("teaser", .trailer), ("clip", .clip), ("other", .other), ("extra", .other),
    ]
    private static let words: [(words: String, kind: Extra.Kind)] = [
        ("behind the scenes", .behindTheScenes), ("(?:the )?making of", .behindTheScenes), ("deleted scenes?", .deletedScene), ("featurettes?", .featurette),
        ("(?:gag reel|bloopers?|outtakes?)", .outtakes), ("(?:(?:official|theatrical|teaser|final|main) )*(?:trailer|teaser)(?: \\d)?", .trailer), ("bonus(?: (?:features?|material|disc))?", .other),
        ("interviews?", .interview),
    ]
    private static let ending = try! NSRegularExpression(pattern: "(?i)-(" + endings.map(\.ending).joined(separator: "|") + #")\d{0,2}$"#)
    private static let word = try! NSRegularExpression(pattern: "(?i)(?<![a-z0-9])(?:" + words.map(\.words).joined(separator: "|") + ")(?![a-z0-9])")
    /// "S01E02", "1x02": numbered by hand, so it's an episode wherever it lies.
    private static let numbered = try! NSRegularExpression(pattern: #"(?i)(?<![a-z0-9])(?:s\d{1,2}[ ._\-]{0,3}e\d{1,4}|\d{1,2}x\d{2,3})(?![0-9])"#)

    private static func found(_ regex: NSRegularExpression, _ text: String) -> String? {
        regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)).flatMap { Range($0.range, in: text) }.map { String(text[$0]) }
    }
    private static func plain(_ text: String) -> String {
        text.lowercased().replacingOccurrences(of: #"[ ._\-]+"#, with: " ", options: .regularExpression).trimmingCharacters(in: .whitespaces)
    }

    /// The library's files with those that belong to another one marked as such.
    static func apart(_ entries: [LibraryEntry]) -> [LibraryEntry] {
        enum Mark { case folder(Extra.Kind, at: String, isVague: Bool), ending(Extra.Kind), word(Extra.Kind) }
        var marks: [Int: Mark] = [:]
        for (index, entry) in entries.enumerated() {
            let stem = entry.stem
            if let end = found(ending, stem)?.dropFirst().lowercased(), let kind = endings.first(where: { end.hasPrefix($0.ending) })?.kind { marks[index] = .ending(kind); continue }
            guard found(numbered, stem) == nil else { continue }
            var folder = "\(entry.driveID)"
            for (depth, part) in entry.path.split(separator: "/").dropLast().enumerated() {
                let name = plain(String(part))
                if depth > 0, let kind = folders[name] { marks[index] = .folder(kind, at: folder, isVague: vague.contains(name)); break }
                folder += "/" + part
            }
            if marks[index] == nil, let said = found(word, plain(stem)), let kind = words.first(where: { said.range(of: "^" + $0.words + "$", options: .regularExpression) != nil })?.kind { marks[index] = .word(kind) }
        }
        guard !marks.isEmpty else { return entries }

        // What they can belong to: the films and episodes in a folder, and in the folders right inside it.
        var within: [String: [Int]] = [:], beneath: [String: [Int]] = [:]
        for (index, entry) in entries.enumerated() {
            if case .folder = marks[index] { continue }
            if case .ending = marks[index] { continue }
            within[entry.folder, default: []].append(index)
            beneath[(entry.folder as NSString).deletingLastPathComponent, default: []].append(index)
        }
        func owner(of index: Int) -> Int? {
            guard let mark = marks[index] else { return nil }
            let entry = entries[index], folder: String, isVague: Bool
            var near: [Int], below: [Int]
            switch mark {
            case .folder(_, let place, let vague): (folder, isVague, near, below) = (place, vague, within[place] ?? [], beneath[place] ?? [])
            case .ending: (folder, isVague, near, below) = (entry.folder, false, within[entry.folder] ?? [], beneath[entry.folder] ?? [])
            case .word:
                // (A film may be called "The Interview": what's said there counts only beside something much bigger.)
                let much = (within[entry.folder] ?? []).filter { other in
                    guard other != index else { return false }
                    if let its = entries[other].duration, let own = entry.duration, its > 0, own > 0 { return own * 2 < its }
                    return entry.size * 3 < entries[other].size
                }
                (folder, isVague, near, below) = (entry.folder, true, much, [])
            }
            near.sort { entries[$0].size > entries[$1].size }
            below.sort { entries[$0].size > entries[$1].size }
            // By its name: "Film (2020)-trailer", "Film (2020) Trailer", "Film Trailer".
            let stem = entry.stem.lowercased()
            if case .folder = mark {} else if let named = near.filter({ stem.hasPrefix(entries[$0].stem.lowercased()) }).max(by: { entries[$0].stem.count < entries[$1].stem.count }) { return named }
            let all = near + below, own = ownTitle(entry)
            if !own.title.isEmpty, let named = all.first(where: { other in
                let other = entries[other]
                return [other.lookup.title, other.title].contains { TMDB.normalized($0) == own.title } && (own.year == nil || other.year == nil || own.year == other.year)
            }) { return named }
            // By its place: in a film's or a show's own folder.
            guard let one = all.first, Set(all.map { titleKey(entries[$0]) }).count == 1 else { return nil }
            let main = entries[one], name = (folder as NSString).lastPathComponent
            if isNamed(name, after: main) || main.episode != nil && !near.isEmpty && MediaName.isSeason(name) { return one }
            return isVague || near.isEmpty ? nil : one
        }
        let owners = marks.keys.reduce(into: [Int: Int]()) { $0[$1] = owner(of: $1) }
        return entries.enumerated().map { index, entry in
            guard let mark = marks[index], var its = owners[index] else { return entry }
            for _ in 0..<4 { its = owners[its] ?? its } // (an extra beside an extra: both are the film's)
            guard its != index, owners[its] == nil else { return entry }
            let kind = switch mark { case .folder(let kind, _, _): kind; case .ending(let kind), .word(let kind): kind }
            return entry.asExtra(kind, of: entries[its])
        }
    }

    private static func titleKey(_ entry: LibraryEntry) -> String { entry.episode == nil ? "film|" + TMDB.normalized(entry.lookup.title) : "show|" + entry.title }

    /// "Film (2020)", "Film.2020.1080p.BluRay-GRP" and "Show Season 1" are a title's own folder; "Movies" isn't.
    private static func isNamed(_ folder: String, after main: LibraryEntry) -> Bool {
        let name = MediaName.parse(URL(filePath: "/x/" + folder + ".mkv", directoryHint: .notDirectory)).title
        return !name.isEmpty && [main.lookup.title, main.title].contains { TMDB.normalized($0) == TMDB.normalized(name) }
    }

    /// The title in its name once the words for an extra are out of it: "film" for "Film (2020) Official Trailer".
    private static func ownTitle(_ entry: LibraryEntry) -> (title: String, year: Int?) {
        let bare = without(ending, plain: false, entry.stem)
        let name = MediaName.parse(URL(filePath: "/x/" + bare + ".mkv", directoryHint: .notDirectory))
        return (TMDB.normalized(without(word, plain: true, name.title)), name.year)
    }

    /// The same for a file in its folder: nil for one that says it's an extra ("The Dinner-deleted").
    static func ownTitle(of file: URL) -> (title: String, year: Int?)? {
        guard found(ending, file.deletingPathExtension().lastPathComponent) == nil else { return nil }
        let name = MediaName.parse(file), bare = TMDB.normalized(without(word, plain: true, name.title))
        return (bare.isEmpty ? TMDB.normalized(name.title) : bare, name.year)
    }

    private static func without(_ regex: NSRegularExpression, plain isPlain: Bool, _ text: String) -> String {
        let text = isPlain ? text.replacingOccurrences(of: #"[ ._\-]+"#, with: " ", options: .regularExpression) : text
        return regex.stringByReplacingMatches(in: text, range: NSRange(text.startIndex..., in: text), withTemplate: "").trimmingCharacters(in: .whitespaces)
    }

    /// What to call it: its file's name without the film's and without the ending. "Trailer", where nothing is left.
    static func name(_ path: String, _ kind: Extra.Kind, of owner: LibraryEntry) -> String {
        let stem = ((path as NSString).lastPathComponent as NSString).deletingPathExtension
        var name = without(ending, plain: false, stem)
        if name.lowercased().hasPrefix(owner.stem.lowercased()) { name = String(name.dropFirst(owner.stem.count)) }
        name = MediaName.clean(name)
        for title in [owner.lookup.title, owner.title] where name.lowercased().hasPrefix(title.lowercased()) && !title.isEmpty {
            let rest = name.dropFirst(title.count)
            if rest.first.map({ !$0.isLetter && !$0.isNumber }) ?? true { name = String(rest) }
        }
        // (What's left of a year, of a number to keep them in order, of dashes.)
        name = name.replacingOccurrences(of: #"^[ \-–_(\[]*(?:(?:19|20)\d\d[ )\]]*)?[ \-–_:.]*(?:\d{1,2}[ .\-–_]+(?=[^\d\s]))?"#, with: "", options: .regularExpression)
            .trimmingCharacters(in: CharacterSet(charactersIn: " -–_()[]"))
        guard name.contains(where: \.isLetter) else { return kind.name + (name.isEmpty ? "" : " " + name) }
        return name == name.lowercased() ? name.prefix(1).uppercased() + name.dropFirst() : name
    }
}
