// Several files of one film, or of one episode, as one title (decision D125): a 4K copy on a drive and a 1080p one in the
// cloud, the cinema's cut and the extended one. Which files belong together, what tells them apart in words, and which one
// Play starts: the one the viewer is in the middle of, else the one they chose, else the best picture among those that
// can play now.
import Foundation

extension LibraryEntry {
    /// The title it's a file of: its own number, or the lowest among its versions'. Pages and pictures go by it.
    var titleID: Int64 { group ?? id }
    /// What its artwork is kept under: a film's by its title, an episode's under its show.
    var artKey: String { episode == nil ? "\(titleID)" : "show-\(title)" }
    /// It can play now.
    var canPlay: Bool { connected && !missing }

    /// What its file's name says after the year.
    fileprivate var afterYear: String {
        let stem = stem, year = stem.range(of: #"(?:19|20)\d\d(?!.*(?:19|20)\d\d)"#, options: .regularExpression)
        return (year.map { String(stem[$0.upperBound...]) } ?? stem).lowercased().replacingOccurrences(of: #"[ ._\-(\[)\]]+"#, with: " ", options: .regularExpression)
    }

    /// Two pictures side by side or one above the other, for 3D: only the right screen makes one of them.
    var isFor3D: Bool { afterYear.range(of: #"(?<![a-z0-9])(?:3d|(?:h|half |f|full )?sbs|(?:h|half |f|full )(?:ou|tab))(?![a-z0-9])"#, options: .regularExpression) != nil }

    /// "CD1", "Disc 2", "Part 2": a film in several files, none of them a version of another.
    fileprivate var part: String? {
        guard let found = afterYear.range(of: #"(?<![a-z0-9])(?:cd|dis[ck]|part|pt) ?(?:\d{1,2}|one|two|three|i{1,3}|iv)(?![a-z0-9])"#, options: .regularExpression) else { return nil }
        let part = afterYear[found].filter { $0 != " " }
        return TMDB.normalized(lookup.title).filter { $0 != " " }.hasSuffix(part) ? nil : part // (a title of its own: "Part Two")
    }

    /// What it lacks, from another file of the same title: the artwork may lie beside one of them only.
    fileprivate mutating func borrow(from other: LibraryEntry) {
        // (By key paths: written out, the release compiler never got done with it.)
        func lend<Value>(_ fields: [WritableKeyPath<LibraryEntry, Value?>]) { for field in fields where self[keyPath: field] == nil { self[keyPath: field] = other[keyPath: field] } }
        func lend<Value>(_ fields: [WritableKeyPath<LibraryEntry, [Value]>]) { for field in fields where self[keyPath: field].isEmpty { self[keyPath: field] = other[keyPath: field] } }
        lend(Self.words + [\.info.series])
        lend([\.info.wholeSeries])
        lend(Self.pictures + [\.info.logo])
        // (The viewer's own picture beside another file goes before TMDB's for this one.)
        for field in Self.pictures where self[keyPath: field].map(Artwork.isKept) == true && other[keyPath: field].map(Artwork.isKept) == false { self[keyPath: field] = other[keyPath: field] }
        lend([\.year])
        lend([\.runtime])
        lend([\.adultsElsewhere])
        lend([\.genres, \.ratingNotes])
        lend([\.info.directors, \.info.cast])
        lend([\.info.scores])
        if other.sceneAfterCredits { sceneAfterCredits = true }
    }
    static let words: [WritableKeyPath<LibraryEntry, String?>] = [\.plot, \.certification, \.imdb, \.showPlot]
    static let pictures: [WritableKeyPath<LibraryEntry, URL?>] = [\.poster, \.backdrop, \.showPoster, \.showBackdrop]
}

enum Versions {
    // MARK: Which belong together

    static func grouped(_ entries: [LibraryEntry]) -> [LibraryEntry] {
        var entries = entries
        var groups: [String: [Int]] = [:]
        for (index, entry) in entries.enumerated() where entry.extra == nil {
            if let episode = entry.episode {
                groups["show|\(entry.title)|\(episode.season)|\(episode.episode)", default: []].append(index)
            } else {
                // (Without a year two films may only share a name.)
                groups[entry.lookup.year == nil ? "file|\(entry.id)" : entry.lookup.key, default: []].append(index)
            }
        }
        // Names that differ, and TMDB knows both as one film: "Dune Part Two" and "Dune 2".
        var byNumber: [Int: String] = [:]
        for key in groups.keys.sorted() {
            guard let files = groups[key], let first = files.first, entries[first].episode == nil, let number = entries[first].tmdbID, !entries[first].isUnsure else { continue }
            guard let other = byNumber[number], let its = groups[other] else { byNumber[number] = key; continue }
            guard alike(entries[first].duration, entries[its[0]].duration, within: 0.4) else { continue }
            groups[other] = its + files
            groups[key] = nil
        }

        for files in groups.values where files.count > 1 {
            for some in entries[files[0]].episode == nil ? films(files, &entries) : episodes(files, entries) where some.count > 1 {
                let number = some.map { entries[$0].id }.min()!
                // (What can be read now lends first.)
                let lenders = some.map { entries[$0] }.sorted { ($0.canPlay ? 0 : 1, $0.id) < ($1.canPlay ? 0 : 1, $1.id) }
                for index in some {
                    entries[index].group = number
                    for other in lenders where other.id != entries[index].id { entries[index].borrow(from: other) }
                }
            }
        }
        // An extra belongs to the whole title, not to the file it was found beside.
        let titles = Dictionary(uniqueKeysWithValues: entries.map { ($0.id, $0.titleID) })
        for index in entries.indices { if case .film(let id)? = entries[index].extra?.owner { entries[index].extra!.owner = .film(titles[id] ?? id) } }
        return entries
    }

    /// Files with one title and year, by part; a much shorter one is something that came with the film.
    private static func films(_ files: [Int], _ entries: inout [LibraryEntry]) -> [[Int]] {
        var groups: [[Int]] = []
        for (_, some) in Dictionary(grouping: files, by: { entries[$0].part ?? "" }) {
            guard some.count > 1 else { groups.append(some); continue }
            let longest = some.max { (entries[$0].duration ?? 0, entries[$0].size) < (entries[$1].duration ?? 0, entries[$1].size) }!, main = entries[longest]
            var left: [Int] = []
            for index in some {
                let entry = entries[index]
                let isTiny = if let its = entry.duration, let whole = main.duration, its > 0 { its < whole / 4 && its < 30 * 60 } else { entry.size < 80_000_000 && entry.size * 20 < main.size }
                if isTiny, index != longest { entries[index] = entry.asExtra(.other, of: main) } else { left.append(index) }
            }
            groups.append(left)
        }
        return groups
    }

    /// Files with one episode's number: another episode under the same number (two specials, a double one) isn't a version of it.
    private static func episodes(_ files: [Int], _ entries: [LibraryEntry]) -> [[Int]] {
        var groups: [(name: String, files: [Int])] = []
        for index in files.sorted(by: { entries[$0].id < entries[$1].id }) {
            let entry = entries[index], name = TMDB.normalized(MediaName.parse(URL(filePath: "/" + entry.path, directoryHint: .notDirectory)).episodeTitle ?? "")
            if let same = groups.firstIndex(where: { group in
                (name.hasPrefix(group.name) || group.name.hasPrefix(name)) && alike(entry.duration, entries[group.files[0]].duration, within: 0.25)
            }) {
                groups[same].files.append(index)
                if groups[same].name.isEmpty { groups[same].name = name }
            } else {
                groups.append((name, [index]))
            }
        }
        return groups.map(\.files)
    }

    private static func alike(_ a: Double?, _ b: Double?, within share: Double) -> Bool {
        guard let a, let b, a > 0, b > 0 else { return true }
        return abs(a - b) <= max(a, b) * share
    }

    /// One film to the second, however good its picture: a place in one is the same place in the other.
    static func isSameLength(_ a: LibraryEntry, _ b: LibraryEntry) -> Bool {
        if a.size > 0, a.size == b.size, a.stem == b.stem { return true } // (a copy, before either was read)
        guard let first = a.duration, let second = b.duration, first > 0 else { return false }
        return abs(first - second) <= 3
    }

    // MARK: Which one plays

    /// How a version is remembered: these two may have one name and one size.
    static func key(_ entry: LibraryEntry) -> String { "\(entry.driveID)|\(entry.path)" }

    /// What the viewer likes, for a show's other episodes: "Extended version", "1080p".
    static func kind(_ entry: LibraryEntry) -> String {
        [entry.edition, entry.isFor3D ? "3D" : nil, entry.quality?.resolution, entry.quality?.hdr == nil ? nil : "HDR"].compactMap { $0 }.joined(separator: " ")
    }

    /// The best picture first.
    static func ordered(_ files: [LibraryEntry]) -> [LibraryEntry] {
        files.map { (worth: worth($0), entry: $0) }.sorted { $0.worth == $1.worth ? $0.entry.id < $1.entry.id : $1.worth.lexicographicallyPrecedes($0.worth) }.map(\.entry)
    }

    private static let lines = ["8K": 9, "4K": 8, "1440p": 7, "1080p": 6, "720p": 5, "576p": 4, "540p": 4, "480p": 3, "360p": 2, "240p": 1]
    private static func worth(_ entry: LibraryEntry) -> [Int64] {
        let quality = entry.quality, light = quality?.hdr.map { $0 == "Dolby Vision" ? 3 : $0 == "HLG" ? 1 : 2 } ?? 0
        let sound = entry.facts.map { facts in facts.films.contains { ["Dolby Atmos", "DTS:X"].contains($0.name) } ? 3 : facts.films.contains { $0.channels >= 6 } ? 2 : 1 } ?? 0
        // (Of two as good the film as it came out, then the nearer one.)
        let asItCame = entry.edition.map { ["Theatrical version", "Remastered", "IMAX"].contains($0) ? 1 : 0 } ?? 1
        return [entry.isFor3D ? 0 : 1, Int64(quality?.resolution.flatMap { lines[$0] } ?? (quality?.resolution == nil ? 5 : 1)), Int64(light), Int64(asItCame),
                entry.isFar ? 0 : [.network, .cloud].contains(entry.kind) ? 1 : 2, Int64(sound), entry.size]
    }

    struct Memory {
        var chosen: [String: Double] = [:]
        /// What was last chosen in this show.
        var liked: String?
        /// When each was left, and finished.
        var left: [Int64: Double] = [:], finished: [Int64: Double] = [:]
    }

    /// `files`: a title's, the best first.
    static func pick(_ files: [LibraryEntry], _ memory: Memory) -> LibraryEntry {
        let here = files.filter(\.canPlay), done = files.compactMap { memory.finished[$0.id] }.max() ?? 0
        let choice = files.compactMap { file in memory.chosen[key(file)].map { (file: file, when: $0) } }.max { $0.when < $1.when }
        // In the middle of one: that one, or the same film to the second while its drive is away.
        if let last = files.filter({ memory.left[$0.id] ?? 0 > max(done, choice?.when ?? 0) }).max(by: { memory.left[$0.id]! < memory.left[$1.id]! }) {
            return last.canPlay ? last : here.first { isSameLength($0, last) } ?? last
        }
        if let choice, choice.file.canPlay || here.isEmpty { return choice.file }
        let some = here.isEmpty ? files : here
        return some.first { memory.liked != nil && kind($0) == memory.liked } ?? some[0]
    }

    // MARK: What to call them

    struct Name: Equatable {
        /// What tells it from the others, for the button: "Extended version", "4K", "Films 2026".
        let short: String
        /// In the menu: "Extended version · 4K · Dolby Vision", and under it where it is, its length and its size.
        let full: String, more: String
    }

    static func names(_ files: [LibraryEntry]) -> [Int64: Name] {
        // "Standard version" only where the cut is all that differs; beside a 4K one, "1080p" says more.
        let cuts = files.map { $0.edition ?? ($0.isFor3D ? "3D" : nil) }, isByCut = files.count > 1 && Set(cuts).count == files.count && Set(files.map { $0.quality?.resolution }).count == 1
        func cut(_ index: Int) -> String? { cuts[index] ?? (isByCut ? "Standard version" : nil) }
        func place(_ entry: LibraryEntry) -> String { entry.source?.name ?? "This Mac" }
        // As few words as tell it from the others of its cut; where nothing does, its file's name.
        let ways: [(LibraryEntry) -> String?] = [
            { $0.quality?.resolution }, { $0.quality?.text }, place, { file in file.quality?.resolution.map { $0 + " · " + place(file) } }, { $0.size > 0 ? sizeText($0.size) : nil }, \.stem,
        ]
        return Dictionary(uniqueKeysWithValues: files.indices.map { index in
            let entry = files[index], others = files.indices.filter { $0 != index && cuts[$0] == cuts[index] }.map { files[$0] }
            let own = others.isEmpty && cut(index) != nil ? nil : ways.first { way in way(entry).map { said in !said.isEmpty && !others.contains { way($0) == said } } ?? false }?(entry)
                ?? entry.quality?.resolution ?? entry.stem // (two copies on one drive: nothing tells them apart)
            let full = [cut(index), entry.quality?.text].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
            let more = [entry.canPlay ? place(entry) : entry.missing ? "Missing" : "\(place(entry)), \(entry.kind == .cloud || entry.kind == .server ? "not reachable" : "not connected")",
                        entry.duration.flatMap { $0 > 0 ? length($0) : nil }, entry.size > 0 ? sizeText(entry.size) : nil].compactMap { $0 }.joined(separator: " · ")
            return (entry.id, Name(short: [cut(index), own].compactMap { $0 }.joined(separator: " · "), full: full.isEmpty ? entry.stem : full, more: more))
        })
    }
}

extension ViewerMemory {
    /// The versions the viewer chose in the menu, with when; and for each show which kind they chose last.
    private(set) static var chosenVersions: [String: Double] {
        get { defaults.dictionary(forKey: "versions") as? [String: Double] ?? [:] }
        set { defaults.set(newValue, forKey: "versions") }
    }
    private(set) static var likedVersions: [String: String] {
        get { defaults.dictionary(forKey: "versionKinds") as? [String: String] ?? [:] }
        set { defaults.set(newValue, forKey: "versionKinds") }
    }

    static func chooseVersion(_ file: LibraryEntry, among files: [LibraryEntry]) {
        var chosen = chosenVersions
        for other in files { chosen[Versions.key(other)] = nil }
        chosen[Versions.key(file)] = Date().timeIntervalSince1970
        chosenVersions = chosen
        if file.episode != nil { likedVersions[file.lookup.key] = Versions.kind(file) }
    }
}
