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

    private static let pictureTypes = ["jpg", "jpeg", "png", "webp"]

    /// What's in each folder, read once and kept while a scan runs: asking the drive about every
    /// name a poster could have, for every film, is slow on a big folder and slower over a network.
    final class Listings {
        private var folders: [String: [String: String]] = [:]

        /// A folder's names, by their lowercase selves (drives don't mind capitals).
        func names(in folder: URL) -> [String: String] {
            if let known = folders[folder.path] { return known }
            let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
            let listing = Dictionary(names.map { ($0.lowercased().precomposedStringWithCanonicalMapping, $0) }, uniquingKeysWith: { first, _ in first })
            folders[folder.path] = listing
            return listing
        }

        /// The file with this name, if the folder has it.
        func file(_ name: String, in folder: URL) -> URL? {
            names(in: folder)[name.lowercased().precomposedStringWithCanonicalMapping].map { folder.appendingPathComponent($0) }
        }
    }

    /// What's beside a film or an episode (and, for an episode, in its show's folder).
    static func read(for file: URL, isEpisode: Bool, in listings: Listings = Listings()) -> LocalDetails {
        func nfoFile(_ name: String, in folder: URL) -> NFO? { listings.file(name, in: folder).flatMap(NFO.read) }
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
        let alone = !isEpisode && videos(among: listings.names(in: folder)) == 1
        if isEpisode {
            if let nfo = nfoFile(base + ".nfo", in: folder) {
                details.episodeTitle = nfo.title
                details.plot = nfo.plot
            }
            details.thumb = picture(in: folder, named: [base + "-thumb", base])
            let show = showFolder(of: folder)
            if let nfo = nfoFile("tvshow.nfo", in: show) {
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
                details.year = nfo.year
                details.plot = nfo.plot
                details.genres = nfo.genres
                details.certification = nfo.certification
            }
            details.poster = picture(in: folder, named: [base + "-poster", base] + (alone ? ["poster", "folder", "cover"] : []))
            details.backdrop = picture(in: folder, named: [base + "-fanart", base + "-backdrop", base + "-landscape"]
                                       + (alone ? ["fanart", "backdrop", "background", "landscape"] : []))
        }
        return details
    }

    /// A show's folder: the one above "Season 1" or "Specials", else the episode's own.
    static func showFolder(of folder: URL) -> URL {
        let name = folder.lastPathComponent.lowercased()
        let isSeason = name.hasPrefix("season") || name == "specials" || name.range(of: #"^s\d{1,2}$"#, options: .regularExpression) != nil
        return isSeason ? folder.deletingLastPathComponent() : folder
    }

    private static func videos(among names: [String: String]) -> Int {
        names.values.filter { !$0.hasPrefix(".") && Episodes.videoExtensions.contains(($0 as NSString).pathExtension.lowercased()) }.count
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

    static func read(_ url: URL) -> NFO? {
        guard let data = try? Data(contentsOf: url), data.count < 2_000_000 else { return nil }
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
        return nfo.title == nil && nfo.plot == nil && nfo.year == nil && nfo.genres.isEmpty ? nil : nfo
    }

    /// Collects the text of the root element's own children (title, plot, genre...).
    private final class Reader: NSObject, XMLParserDelegate {
        var root: String?
        var values: [String: [String]] = [:]
        private var depth = 0
        private var current: String?
        private var text = ""

        func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?, qualifiedName: String?, attributes: [String: String] = [:]) {
            depth += 1
            if depth == 1 { root = name }
            if depth == 2 { current = name.lowercased(); text = "" }
        }

        func parser(_ parser: XMLParser, foundCharacters string: String) {
            if depth == 2 { text += string }
        }

        func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) {
            if depth == 2, let current {
                let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
                if !value.isEmpty { values[current, default: []].append(value) }
                self.current = nil
            }
            depth -= 1
        }
    }
}
