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

    /// What's beside a film or an episode (and, for an episode, in its show's folder).
    static func read(for file: URL, isEpisode: Bool) -> LocalDetails {
        let folder = file.deletingLastPathComponent()
        let base = file.deletingPathExtension().lastPathComponent
        var details = LocalDetails()
        // Folder-wide names (poster.jpg, movie.nfo) belong to a film only when it has the folder to itself.
        let alone = !isEpisode && videos(in: folder) == 1
        if isEpisode {
            if let nfo = NFO.read(folder.appendingPathComponent(base + ".nfo")) {
                details.episodeTitle = nfo.title
                details.plot = nfo.plot
            }
            details.thumb = picture(in: folder, named: [base + "-thumb", base])
            let show = showFolder(of: folder)
            if let nfo = NFO.read(show.appendingPathComponent("tvshow.nfo")) {
                details.showTitle = nfo.title
                details.showPlot = nfo.plot
                details.year = nfo.year
                details.genres = nfo.genres
                details.certification = nfo.certification
            }
            details.showPoster = picture(in: show, named: ["poster", "folder", "cover"])
            details.showBackdrop = picture(in: show, named: ["fanart", "backdrop", "background", "landscape"])
        } else {
            let nfo = NFO.read(folder.appendingPathComponent(base + ".nfo")) ?? (alone ? NFO.read(folder.appendingPathComponent("movie.nfo")) : nil)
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

    /// The first picture with one of these names, in any of the usual types.
    private static func picture(in folder: URL, named names: [String]) -> URL? {
        for name in names {
            for type in pictureTypes {
                let candidate = folder.appendingPathComponent(name).appendingPathExtension(type)
                if FileManager.default.fileExists(atPath: candidate.path) { return candidate }
            }
        }
        return nil
    }

    /// A show's folder: the one above "Season 1" or "Specials", else the episode's own.
    private static func showFolder(of folder: URL) -> URL {
        let name = folder.lastPathComponent.lowercased()
        let isSeason = name.hasPrefix("season") || name == "specials" || name.range(of: #"^s\d{1,2}$"#, options: .regularExpression) != nil
        return isSeason ? folder.deletingLastPathComponent() : folder
    }

    private static func videos(in folder: URL) -> Int {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
        return names.filter { !$0.hasPrefix(".") && Episodes.videoExtensions.contains(($0 as NSString).pathExtension.lowercased()) }.count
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
