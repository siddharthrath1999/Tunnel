// "Change Artwork…" (decision D127): another poster or wide picture for a film or a show, from TMDB's, from its own
// folder, or any picture on the Mac. The viewer's choice goes before every other picture and stays until they put the
// original back. Nothing in their own folders is written, moved or changed: a picture of theirs is copied into Tunnel's
// folder, smaller, so it stays when its drive goes away. One of TMDB's is kept like all of TMDB's, six months at most,
// and then fetched again. This file has the rules and what's kept; ArtworkView.swift has the page.
import AppKit
import ImageIO
import UniformTypeIdentifiers

/// The two pictures of a title there are to choose.
enum ArtKind: String, CaseIterable, Sendable {
    case poster, wide

    var name: String { self == .poster ? "Poster" : "Wide Picture" }
    /// Where a title's own is: a film's, or its show's for an episode.
    func place(in entry: LibraryEntry) -> WritableKeyPath<LibraryEntry, URL?> {
        switch self {
        case .poster: entry.episode == nil ? \.poster : \.showPoster
        case .wide: entry.episode == nil ? \.backdrop : \.showBackdrop
        }
    }
    /// How big TMDB's comes, as for every other of its posters and wide pictures.
    var width: String { self == .poster ? "w500" : "w1280" }
    /// The longest side of the copy of one of the viewer's own.
    var longestSide: Int { self == .poster ? 1500 : 2560 }
}

/// A picture the viewer chose for a title.
struct ArtChoice: Hashable, Sendable {
    /// For one of TMDB's: the number of the title it's of, there.
    var tmdb: Int?
    /// TMDB's own path for it ("/abc.jpg"), or the name of the copy in Tunnel's folder.
    let picture: String
    /// Where the viewer's own was when they chose it.
    var origin: String?

    var file: URL { tmdb == nil ? Artwork.folder.appendingPathComponent(picture) : TMDB.pictures.appendingPathComponent(Artwork.name(ofTMDB: picture)) }
}

enum Artwork {
    /// Copies of the viewer's own pictures that they chose. Beside the library, not among the caches: macOS may empty those.
    static let folder = LibraryModel.databaseURL.deletingLastPathComponent()
        .appendingPathComponent(SelfTest.enabled ? "tunnel-artwork-tests\(ViewerMemory.testSpace)" : "Artwork", isDirectory: true)

    /// What one of TMDB's is kept as, among its other pictures.
    static func name(ofTMDB path: String) -> String { "chosen-" + (path as NSString).lastPathComponent }

    /// Whether Tunnel keeps this picture itself: it needs no second copy for when a drive is away.
    static func isKept(_ source: URL?) -> Bool { source.map { $0.path.hasPrefix(TMDB.pictures.path) || $0.path.hasPrefix(folder.path) } ?? false }

    /// The entries with what the viewer chose for them. `chosen` goes by lookup key, as matches do; every file of a title
    /// (its versions, a show's episodes) gets what was chosen for any of them. One of TMDB's counts while the title is
    /// still the one it was a picture of (Fix the Match).
    static func applied(_ chosen: [String: [ArtKind: ArtChoice]], to entries: [LibraryEntry], tmdb: Set<String>, own: Set<String>) -> [LibraryEntry] {
        guard !chosen.isEmpty else { return entries }
        var titles: [String: (choices: [ArtKind: ArtChoice], ids: Set<Int>)] = [:]
        for entry in entries where entry.extra == nil {
            guard let choices = chosen[entry.lookup.key] else { continue }
            titles[entry.artKey, default: ([:], [])].choices.merge(choices) { first, _ in first }
        }
        guard !titles.isEmpty else { return entries }
        for entry in entries where entry.extra == nil {
            if let id = entry.tmdbID { titles[entry.artKey]?.ids.insert(id) }
        }
        return entries.map { entry in
            guard entry.extra == nil, let title = titles[entry.artKey] else { return entry }
            var entry = entry
            for (kind, choice) in title.choices {
                if let id = choice.tmdb { guard title.ids.contains(id) else { continue } } else if !own.contains(choice.picture) { continue }
                entry.chosenArt[kind] = choice
                if choice.tmdb != nil, !tmdb.contains(name(ofTMDB: choice.picture)) { // (six months old and gone: fetched again)
                    entry.artToFetch.append(.init(path: choice.picture, name: name(ofTMDB: choice.picture), width: kind.width))
                    continue
                }
                let place = kind.place(in: entry)
                entry.originalArt[kind] = entry[keyPath: place]
                entry[keyPath: place] = choice.file
            }
            return entry
        }
    }

    // MARK: In a title's folder

    private static let types = LocalDetails.pictureTypes + ["heic"]
    /// What media centres keep beside a film that's neither a poster nor a wide picture.
    private static let others = ["logo", "clearart", "discart", "cdart", "banner", "-thumb", "characterart", "keyart-text"]
    private static let first = ["poster", "folder", "cover", "fanart", "backdrop", "background", "landscape"]

    /// The pictures among a folder's `names` that belong to a title there: all of them when the folder is only that
    /// title's, else those named like one of its files.
    static func pictures(among names: [String], alone: Bool, stems: [String], atMost: Int = 24) -> [String] {
        let stems = stems.map { $0.lowercased() }
        func rank(_ name: String) -> Int { first.firstIndex { name.lowercased().contains($0) } ?? first.count }
        return names.filter { name in
            let small = name.lowercased(), type = (small as NSString).pathExtension
            guard !name.hasPrefix("."), types.contains(type), !others.contains(where: small.contains) else { return false }
            return alone || stems.contains { small.hasPrefix($0) }
        }
        .sorted { (rank($0), $0.lowercased()) < (rank($1), $1.lowercased()) }.prefix(atMost).map { $0 }
    }

    /// The pictures beside a title's files. Asks drives, so never on the main thread.
    static func besideFiles(_ files: [LibraryEntry]) -> [URL] {
        var folders: [URL: [LibraryEntry]] = [:]
        for file in files where file.canPlay {
            let own = file.url.deletingLastPathComponent()
            folders[file.episode == nil ? own : LocalDetails.showFolder(of: own), default: []].append(file)
        }
        return folders.sorted { $0.key.path < $1.key.path }.prefix(4).flatMap { folder, files in
            let names = folder.isFileURL ? (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? [] : Array(ServerDrive.names(in: folder).keys)
            let films = names.filter { !$0.hasPrefix(".") && Episodes.videoExtensions.contains(($0 as NSString).pathExtension.lowercased()) }
            func show(_ name: String) -> String { TMDB.normalized(MediaName.parse(URL(filePath: "/\(folder.lastPathComponent)/\(name)", directoryHint: .notDirectory)).title) }
            let alone = files[0].episode == nil ? LocalDetails.areOneFilm(films, in: folder.lastPathComponent) : Set(films.map(show)).count <= 1
            return pictures(among: names, alone: alone, stems: files.map(\.stem)).map { folder.appendingPathComponent($0) }
        }
    }

    /// Copies a picture into Tunnel's folder, as big as Tunnel ever shows it. Nil: it can't be read.
    static func keep(_ source: URL, as kind: ArtKind) async -> ArtChoice? {
        let name = UUID().uuidString + ".jpg", copy = folder.appendingPathComponent(name)
        guard await CardPictures.readArt(source, kept: copy, keepCopy: true, longestSide: kind.longestSide) != nil,
              FileManager.default.fileExists(atPath: copy.path) else { return nil }
        return ArtChoice(picture: name, origin: source.isFileURL ? source.path : source.absoluteString)
    }

    static func decoded(_ data: Data, longestSide: Int) -> NSImage? {
        CGImageSourceCreateWithData(data as CFData, nil).flatMap {
            CGImageSourceCreateThumbnailAtIndex($0, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: longestSide,
                                                        kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceShouldCacheImmediately: true] as CFDictionary)
        }.map { NSImage(cgImage: $0, size: .zero) }
    }

    /// Whether a picture is a poster's shape or a wide one's; a square one is taken for a poster.
    static func kind(width: Double, height: Double) -> ArtKind? {
        guard width > 0, height > 0, width < height * 3, height < width * 3 else { return nil } // (a strip is neither)
        return width >= height * 1.2 ? .wide : .poster
    }
}

extension TMDB {
    /// One of the pictures TMDB has of a title.
    struct Picture: Hashable, Sendable {
        let path: String
        /// The language of the words on it; nil: there are none.
        let language: String?
    }

    /// Every poster and wide picture TMDB has of a title, the likeliest first: posters in the viewer's language, then in
    /// English, then without words; wide ones without words first, as Tunnel writes the title over them.
    static func pictures(_ kind: Kind, id: Int) async throws -> [ArtKind: [Picture]] {
        let answer = try await images(kind, id: id), own = String(language.prefix(2))
        func sorted(_ list: Any?, _ order: [String?]) -> [Picture] {
            var seen = Set<String>()
            let all = (list as? [[String: Any]] ?? []).compactMap { one in
                (one["file_path"] as? String).map { Picture(path: $0, language: (one["iso_639_1"] as? String).flatMap { $0.isEmpty || $0 == "xx" ? nil : $0 }) }
            }.filter { seen.insert($0.path).inserted }
            func rank(_ picture: Picture) -> Int { order.firstIndex { $0 == picture.language } ?? order.count }
            return all.enumerated().sorted { (rank($0.element), $0.offset) < (rank($1.element), $1.offset) }.prefix(60).map(\.element)
        }
        return [.poster: sorted(answer["posters"], [own, "en", nil]), .wide: sorted(answer["backdrops"], [nil, own, "en"])]
    }
}

extension Library {
    /// The pictures the viewer chose, by lookup key.
    func chosenArt() throws -> [String: [ArtKind: ArtChoice]] {
        var chosen: [String: [ArtKind: ArtChoice]] = [:]
        for row in try store.rows("SELECT key, kind, picture, tmdb, origin FROM artwork") {
            guard let kind = ArtKind(rawValue: row[1] as! String) else { continue }
            chosen[row[0] as! String, default: [:]][kind] = ArtChoice(tmdb: (row[3] as? Int64).map(Int.init), picture: row[2] as! String, origin: row[4] as? String)
        }
        return chosen
    }

    /// Remembers a choice under every name the title goes by; nil puts the original back. Pictures nobody chose any more go.
    func chooseArt(_ kind: ArtKind, _ choice: ArtChoice?, for keys: [String]) throws {
        for key in keys {
            if let choice {
                try store.run("INSERT OR REPLACE INTO artwork (key, kind, picture, tmdb, origin) VALUES (?, ?, ?, ?, ?)", key, kind.rawValue, choice.picture, choice.tmdb.map { Int64($0) }, choice.origin)
            } else {
                try store.run("DELETE FROM artwork WHERE key = ? AND kind = ?", key, kind.rawValue)
            }
        }
        let used = Set(try chosenArt().values.flatMap(\.values).map(\.file.lastPathComponent))
        for (folder, isOurs) in [(Artwork.folder, { (_: String) in true }), (TMDB.pictures, { (name: String) in name.hasPrefix("chosen-") })] {
            for name in (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? [] where isOurs(name) && !used.contains(name) {
                try? FileManager.default.removeItem(at: folder.appendingPathComponent(name))
            }
        }
    }
}
