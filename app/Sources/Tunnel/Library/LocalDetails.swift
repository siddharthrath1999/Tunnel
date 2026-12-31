// Details and artwork the viewer already keeps beside their files: NFO files
// (the format Kodi, Jellyfin and Emby write) and pictures such as poster.jpg or
// "<film>-fanart.jpg". They come first, before anything from the internet: they
// are the viewer's own and need no connection ("your own artwork and NFO files win").
import Foundation

struct LocalDetails: Equatable, Sendable {
    var title: String?
    var year: Int?
    var plot: String?
    var genres: [String] = []
    var certification: String?
    var poster: URL?
    var backdrop: URL?
    /// An episode's own still ("<episode>-thumb.jpg").
    var thumb: URL?
    var episodeTitle: String?
    var showTitle: String?
    var showPlot: String?
    var showPoster: URL?
    var showBackdrop: URL?
    // For the title's page (D75): a film's, or an episode's show's.
    var extra = Extra()
    var logo: URL?

    struct Extra: Codable, Equatable, Sendable {
        var directors: [Person] = []
        var cast: [Person] = []
        var series: String?
        /// Out of ten.
        var score: Double?
        /// The title's own artwork, inside its drive.
        var logo: String?
        /// IMDb's number for the film or show ("tt0903747").
        var imdb: String?
    }

    static let pictureTypes = ["jpg", "jpeg", "png", "webp"]

    /// What's in each folder, read once and kept while a scan runs: asking the drive about every
    /// name a poster could have, for every film, is slow on a big folder and slower over a network.
    final class Listings {
        private var folders: [String: [String: String]] = [:]
        /// NFO files that aren't on this Mac, only in a cloud folder: they're read once they've been brought in.
        private(set) var away = Set<String>()
        /// For a folder on a server: what's in it, as it was last seen.
        private let server: (address: ServerAddress, tree: ServerTree)?

        init(server: (address: ServerAddress, tree: ServerTree)? = nil) { self.server = server }

        func nfo(_ name: String, in folder: URL) -> NFO? {
            guard let file = file(name, in: folder) else { return nil }
            if let server { return ServerFiles.copy(of: ServerAddress.path(file), from: server.address).flatMap(NFO.read) }
            if CloudFile.isAway(file.path) { away.insert(file.path); return nil }
            return NFO.read(file)
        }

        /// A folder's names, by their lowercase selves (drives don't mind capitals).
        func names(in folder: URL) -> [String: String] {
            if let known = folders[folder.path] { return known }
            let names = if let server { (server.tree.folders[ServerAddress.path(folder)] ?? [:]).filter { !$1.isFolder }.map(\.key) }
                else { (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? [] }
            let listing = Dictionary(names.map { ($0.lowercased().precomposedStringWithCanonicalMapping, $0) }, uniquingKeysWith: { first, _ in first })
            folders[folder.path] = listing
            return listing
        }

        private var ofOneFilm: [String: Bool] = [:]

        /// Its films are all one film: alone, in several versions, or with its trailer beside it. Then "poster.jpg" is that film's.
        func holdsOneFilm(_ folder: URL) -> Bool {
            if let known = ofOneFilm[folder.path] { return known }
            let films = names(in: folder).values.filter { !$0.hasPrefix(".") && Episodes.videoExtensions.contains(($0 as NSString).pathExtension.lowercased()) }
            let isOne = LocalDetails.areOneFilm(films, in: folder.lastPathComponent)
            ofOneFilm[folder.path] = isOne
            return isOne
        }

        /// The file with this name, if the folder has it.
        func file(_ name: String, in folder: URL) -> URL? {
            names(in: folder)[name.lowercased().precomposedStringWithCanonicalMapping].map { folder.appendingPathComponent($0) }
        }
    }

    /// Whether a folder's video files are all one film.
    static func areOneFilm(_ films: [String], in folder: String) -> Bool {
        var first: (title: String, year: Int?)?
        return films.count == 1 || !films.isEmpty && films.allSatisfy { name in
            guard let own = Extras.ownTitle(of: URL(filePath: "/" + folder + "/" + name, directoryHint: .notDirectory)) else { return true }
            defer { first = first ?? own }
            return !own.title.isEmpty && first.map { $0.title == own.title && ($0.year == nil || own.year == nil || $0.year == own.year) } ?? true
        }
    }

    /// What's beside a film or an episode (and, for an episode, in its show's folder).
    static func read(for file: URL, isEpisode: Bool, in listings: Listings = Listings()) -> LocalDetails {
        func nfoFile(_ name: String, in folder: URL) -> NFO? { listings.nfo(name, in: folder) }
        func picture(in folder: URL, named names: [String]) -> URL? {
            for name in names {
                for type in pictureTypes { if let found = listings.file(name + "." + type, in: folder) { return found } }
            }
            return nil
        }
        let folder = file.deletingLastPathComponent()
        let base = file.deletingPathExtension().lastPathComponent
        var details = LocalDetails()
        // Folder-wide names (poster.jpg, movie.nfo) belong to a film only when it has the folder to itself.
        let alone = !isEpisode && listings.holdsOneFilm(folder)
        if isEpisode {
            if let nfo = nfoFile(base + ".nfo", in: folder) {
                details.episodeTitle = nfo.title
                details.plot = nfo.plot
            }
            details.thumb = picture(in: folder, named: [base + "-thumb", base])
            let show = showFolder(of: folder)
            details.logo = picture(in: show, named: ["clearlogo", "logo"])
            if let nfo = nfoFile("tvshow.nfo", in: show) {
                details.extra = nfo.extra
                details.showTitle = nfo.title
                details.showPlot = nfo.plot
                details.year = nfo.year
                details.genres = nfo.genres
                details.certification = nfo.certification
            }
            details.showPoster = picture(in: show, named: ["poster", "folder", "cover"])
            details.showBackdrop = picture(in: show, named: ["fanart", "backdrop", "background", "landscape"])
        } else {
            let nfo = nfoFile(base + ".nfo", in: folder) ?? (alone ? nfoFile("movie.nfo", in: folder) : nil)
            if let nfo {
                details.title = nfo.title
                details.extra = nfo.extra
                details.year = nfo.year
                details.plot = nfo.plot
                details.genres = nfo.genres
                details.certification = nfo.certification
            }
            details.logo = picture(in: folder, named: [base + "-clearlogo", base + "-logo"] + (alone ? ["clearlogo", "logo"] : []))
            details.poster = picture(in: folder, named: [base + "-poster", base] + (alone ? ["poster", "folder", "cover"] : []))
            details.backdrop = picture(in: folder, named: [base + "-fanart", base + "-backdrop", base + "-landscape"]
                                       + (alone ? ["fanart", "backdrop", "background", "landscape"] : []))
        }
        // Photos of the cast, as Kodi keeps them: ".actors/Ada_Quill.jpg" beside the film or the show.
        if !details.extra.cast.isEmpty || !details.extra.directors.isEmpty {
            let photos = (isEpisode ? showFolder(of: folder) : folder).appendingPathComponent(".actors", isDirectory: true)
            func withPhoto(_ person: Person) -> Person {
                var person = person
                person.photo = picture(in: photos, named: [person.name.replacingOccurrences(of: " ", with: "_")])?.path
                return person
            }
            details.extra.directors = details.extra.directors.map(withPhoto)
            details.extra.cast = details.extra.cast.map(withPhoto)
        }
        return details
    }

    /// A show's folder: the one above "Season 1" or "Specials", else the episode's own.
    static func showFolder(of folder: URL) -> URL {
        let name = folder.lastPathComponent.lowercased()
        let isSeason = name.hasPrefix("season") || name == "specials" || name.range(of: #"^s\d{1,2}$"#, options: .regularExpression) != nil
        return isSeason ? folder.deletingLastPathComponent() : folder
    }
}

/// The parts of an NFO file Tunnel shows. An NFO that isn't XML (some hold
/// only a web address) says nothing.
struct NFO {
    var title: String?
    var year: Int?
    var plot: String?
    var genres: [String] = []
    var certification: String?
    var extra = LocalDetails.Extra()

    static func read(_ url: URL) -> NFO? {
        guard let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize, size < 2_000_000, // (before it is read into memory)
              let data = try? Data(contentsOf: url), data.count < 2_000_000 else { return nil }
        let reader = Reader()
        let parser = XMLParser(data: data)
        parser.delegate = reader
        guard parser.parse(), reader.root != nil else { return nil }
        var nfo = NFO()
        nfo.title = reader.values["title"]?.first
        nfo.plot = reader.values["plot"]?.first ?? reader.values["outline"]?.first
        nfo.genres = reader.values["genre"] ?? []
        nfo.certification = reader.values["mpaa"]?.first.map { $0.replacingOccurrences(of: "Rated ", with: "") }
        let year = reader.values["year"]?.first ?? reader.values["premiered"]?.first.map { String($0.prefix(4)) }
            ?? reader.values["aired"]?.first.map { String($0.prefix(4)) }
        nfo.year = year.flatMap { Int($0) }
        nfo.extra.directors = (reader.values["director"] ?? []).map { Person(name: $0) }
        nfo.extra.cast = reader.actors.sorted { $0.order < $1.order }.prefix(20).map(\.person)
        nfo.extra.series = reader.values["set"]?.first
        nfo.extra.score = reader.score ?? reader.values["rating"]?.first.flatMap(Double.init).flatMap { $0 > 0 && $0 <= 10 ? $0 : nil }
        nfo.extra.imdb = ["uniqueid imdb", "imdbid", "imdb_id", "id", "uniqueid"].lazy.flatMap { reader.values[$0] ?? [] }.first(where: IntroList.isNumber)
        return nfo.title == nil && nfo.plot == nil && nfo.year == nil && nfo.genres.isEmpty ? nil : nfo
    }

    /// Collects the text of the root element's own children (title, plot, genre...).
    private final class Reader: NSObject, XMLParserDelegate {
        var root: String?
        var values: [String: [String]] = [:]
        /// <actor> with its <name>, <role> and <order>.
        var actors: [(order: Int, person: Person)] = []
        /// The main of the <ratings>, out of ten.
        var score: Double?
        private var depth = 0
        private var current: String?
        private var text = ""
        private var inner = ""
        private var fields: [String: String] = [:]
        private var scale = 10.0, isMain = false

        func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?, qualifiedName: String?, attributes: [String: String] = [:]) {
            depth += 1
            if depth == 1 { root = name }
            if depth == 2 { current = name.lowercased(); text = ""; fields = [:] }
            if depth == 2, current == "uniqueid", attributes["type"]?.lowercased() == "imdb" { current = "uniqueid imdb" }
            if depth >= 3 { inner = "" }
            if depth == 3, current == "ratings" {
                scale = attributes["max"].flatMap(Double.init) ?? 10
                isMain = attributes["default"] == "true"
            }
        }

        func parser(_ parser: XMLParser, foundCharacters string: String) {
            if depth == 2 { text += string } else if depth > 2 { inner += string }
        }

        func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) {
            let value = inner.trimmingCharacters(in: .whitespacesAndNewlines)
            if depth == 3, !value.isEmpty { fields[name.lowercased()] = value }
            if depth == 4, current == "ratings", name.lowercased() == "value", let number = Double(value), number > 0, scale > 0, isMain || score == nil {
                score = min(number / scale * 10, 10)
            }
            if depth == 2, current == "actor", let person = fields["name"] {
                actors.append((fields["order"].flatMap(Int.init) ?? actors.count, Person(name: person, role: fields["role"])))
            }
            if depth == 2, current == "set", let name = fields["name"] { text = name }
            if depth == 2, let current {
                let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
                if !value.isEmpty { values[current, default: []].append(value) }
                self.current = nil
            }
            depth -= 1
        }
    }
}
