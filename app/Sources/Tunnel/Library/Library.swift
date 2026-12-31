// The library (from prototype 6): remembers every drive by its ID (which
// survives renaming), keeps everything while a drive is away, and always says
// which drive to connect. A file that disappears is only marked missing, and
// "remove from library" on a film only hides it, undoably. Items leave the
// library only when the viewer removes the folder or drive they came from, and
// their files are never touched. Used only from LibraryModel's queue.
import CryptoKit
import CTunnel
import Foundation

/// A mounted drive.
struct Volume {
    /// Its ID, or a network drive's or a cloud folder's address.
    let uuid: String
    let name: String
    let format: String
    let capacity: Int64
    let url: URL
    /// Set for a network drive.
    let network: NetworkDrive?
    /// Set for a cloud service's folder: a drive of its own, though it's on the Mac's disk.
    var cloud: CloudDrive?
    /// Set for a server Tunnel reads from by itself: nothing on it has a path on this Mac.
    var server: ServerDrive?

    /// Where something on it is, by its path inside it.
    func place(_ inside: String, isFolder: Bool = false) -> URL {
        if let server { return server.address.url("/" + inside) }
        return inside.isEmpty ? url : url.appending(path: inside, directoryHint: isFolder ? .isDirectory : .notDirectory)
    }

    /// Where it's mounted, as the library notes it.
    var mount: String { server == nil ? url.path : uuid }
}

/// Where a film is, as far as the viewer cares.
enum SourceKind: Equatable, Sendable {
    case thisMac, drive, network, cloud, server

    init(uuid: String, mount: String?, link: String?) {
        self = ServerDrive.isServer(uuid) ? .server : uuid.hasPrefix("cloud:") ? .cloud : link != nil || uuid.contains("://") ? .network : mount == "/" ? .thisMac : .drive
    }
}

extension Volume {
    private static let keys: [URLResourceKey] = [.volumeUUIDStringKey, .volumeNameKey, .volumeLocalizedFormatDescriptionKey, .volumeTotalCapacityKey]

    init(network: NetworkDrive) {
        self.init(uuid: network.address, name: network.name, format: "network drive (\(network.kind))", capacity: network.capacity,
                  url: network.url, network: network)
    }

    init(cloud: CloudDrive) {
        self.init(uuid: cloud.address, name: cloud.name, format: "cloud folder", capacity: 0, url: cloud.url, network: nil, cloud: cloud)
    }

    init?(url: URL) {
        if let drive = NetworkDrive.holding(url.path) {
            guard drive.path == NetworkDrive.plain(url.path) else { return nil }
            self.init(network: drive)
            return
        }
        if let cloud = CloudDrive.holding(url.path), cloud.path == NetworkDrive.plain(url.path) {
            self.init(cloud: cloud)
            return
        }
        guard let v = try? url.resourceValues(forKeys: Set(Volume.keys)), let uuid = v.volumeUUIDString else { return nil }
        self.init(uuid: uuid, name: v.volumeName ?? url.lastPathComponent, format: v.volumeLocalizedFormatDescription ?? "unknown format",
                  capacity: Int64(v.volumeTotalCapacity ?? 0), url: url.standardizedFileURL, network: nil)
    }

    /// Every drive connected now, and the library's cloud folders. (Network drives are never asked: one may not answer.)
    static func all() -> [Volume] {
        // (Foundation's own list can be a moment behind: a drive just connected may not be on it.)
        let network = NetworkDrive.all(), paths = Set(network.map(\.path))
        let local = (FileManager.default.mountedVolumeURLs(includingResourceValuesForKeys: nil, options: []) ?? [])
            .filter { !paths.contains(NetworkDrive.plain($0.path)) }
        return local.compactMap(Volume.init(url:)) + network.map(Volume.init(network:)) + CloudDrive.inUse().map(Volume.init(cloud:)) + ServerDrive.inUse().map(\.volume)
    }

    /// The drive holding `url`.
    static func containing(_ url: URL) -> Volume? {
        guard url.isFileURL else { return ServerDrive(url)?.volume }
        if let drive = NetworkDrive.holding(url.path) { return Volume(network: drive) }
        if let cloud = CloudDrive.holding(url.path) { return Volume(cloud: cloud) }
        guard let volume = try? url.resourceValues(forKeys: [.volumeURLKey]).volume else { return nil }
        return Volume(url: volume)
    }

    var isConnected: Bool { network?.isConnected ?? cloud?.isHere ?? server?.isHere ?? Volume.all().contains { $0.uuid == uuid } }
}

/// Where an item can be played from, or what to tell the viewer.
enum ItemLocation {
    case ready(URL)
    /// Its drive isn't connected: the words name the drive to connect.
    /// The drive to connect, as the page names it: "'Film Archive'", with more words if two drives share a name.
    case driveAway(drive: String)
    /// Its drive is connected but the file isn't on it any more.
    case missing(String)
}

struct ScanReport: CustomStringConvertible {
    enum Outcome { case complete, interrupted(String), notConnected, removed }
    var drive: String
    var folder: String
    var outcome: Outcome = .complete
    var added = 0, unchanged = 0, updated = 0, relinked = 0, back = 0, nowMissing = 0

    var description: String {
        let counts = "\(added) new, \(unchanged) unchanged, \(updated) changed, \(relinked) found after moving, \(back) back, \(nowMissing) now missing"
        switch outcome {
        case .complete: return "'\(drive)', \(folder): complete (\(counts))"
        case .interrupted(let why): return "'\(drive)', \(folder): stopped, \(why) (\(counts) before it stopped)"
        case .notConnected: return "'\(drive)', \(folder): not connected, nothing changed"
        case .removed: return "a folder that has left the library: nothing changed"
        }
    }
}

final class Library {
    let store: Store
    /// What the library noticed, in plain words (the app would show these).
    private(set) var events: [String] = []
    /// The viewer's NFO files that a cloud folder shows and doesn't have here: to be brought in, and read then.
    private var notesAway = Set<String>()
    static var mediaExtensions: Set<String> { Episodes.videoExtensions }

    /// Whether `url` is a file, or a link to one. A folder or a pipe named like a film isn't one,
    /// and opening a pipe waits for a writer forever, so the scan would never end.
    nonisolated static func isFile(_ url: URL) -> Bool {
        let values = try? url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
        if values?.isRegularFile == true { return true }
        guard values?.isSymbolicLink == true else { return false }
        return (try? url.resolvingSymlinksInPath().resourceValues(forKeys: [.isRegularFileKey]))?.isRegularFile == true
    }

    init(path: String) throws {
        store = try Store(path: path)
        try store.exec("""
            CREATE TABLE IF NOT EXISTS drives (
                id INTEGER PRIMARY KEY, uuid TEXT NOT NULL UNIQUE, name TEXT NOT NULL,
                format TEXT, capacity INTEGER, first_seen REAL, last_seen REAL, mount TEXT);
            CREATE TABLE IF NOT EXISTS drive_names (drive_id INTEGER NOT NULL REFERENCES drives(id), name TEXT NOT NULL, since REAL);
            CREATE TABLE IF NOT EXISTS folders (
                id INTEGER PRIMARY KEY, drive_id INTEGER NOT NULL REFERENCES drives(id), path TEXT NOT NULL,
                UNIQUE (drive_id, path));
            CREATE TABLE IF NOT EXISTS items (
                id INTEGER PRIMARY KEY, drive_id INTEGER NOT NULL REFERENCES drives(id), path TEXT NOT NULL,
                size INTEGER, quick_hash TEXT, bookmark BLOB, duration REAL, streams TEXT,
                added REAL, last_seen REAL,
                missing_since REAL,          -- a complete scan of its connected drive didn't find it
                hidden INTEGER DEFAULT 0,    -- "remove from library": hidden, undoable
                resume REAL DEFAULT 0,
                UNIQUE (drive_id, path));
            CREATE TABLE IF NOT EXISTS details (   -- the viewer's own NFO files and artwork, read at each scan
                item_id INTEGER PRIMARY KEY REFERENCES items(id), source TEXT, updated REAL,
                title TEXT, year INTEGER, plot TEXT, genres TEXT, certification TEXT,
                poster TEXT, backdrop TEXT, thumb TEXT, episode_title TEXT,
                show_title TEXT, show_plot TEXT, show_poster TEXT, show_backdrop TEXT);
            CREATE TABLE IF NOT EXISTS tmdb (       -- what TMDB said (D30), kept six months at most
                key TEXT PRIMARY KEY, found INTEGER NOT NULL, json TEXT, fetched REAL NOT NULL);
            CREATE TABLE IF NOT EXISTS scores (     -- other sites' scores, with the viewer's own MDBList key, a week at most
                key TEXT PRIMARY KEY, json TEXT, fetched REAL NOT NULL);
            CREATE TABLE IF NOT EXISTS matches (    -- the viewer's own choice ("Fix the Match…"): TMDB's number, or 0 for none
                key TEXT PRIMARY KEY, id INTEGER NOT NULL);
            CREATE TABLE IF NOT EXISTS artwork (    -- the viewer's own choice ("Change Artwork…", Artwork.swift): TMDB's path and number, or a copy in Tunnel's folder
                key TEXT NOT NULL, kind TEXT NOT NULL, picture TEXT NOT NULL, tmdb INTEGER, origin TEXT, PRIMARY KEY (key, kind));
            CREATE TABLE IF NOT EXISTS scans (
                id INTEGER PRIMARY KEY, folder_id INTEGER, started REAL, finished REAL, outcome TEXT);
            CREATE TABLE IF NOT EXISTS events (id INTEGER PRIMARY KEY, at REAL, text TEXT);
            CREATE INDEX IF NOT EXISTS items_size ON items (drive_id, size);   -- "the same file elsewhere?", asked of every new one
            """)
        // (1.3) How to connect to a network drive again.
        if !(try store.rows("PRAGMA table_info(drives)").contains { $0[1] as? String == "link" }) {
            try store.exec("ALTER TABLE drives ADD COLUMN link TEXT")
        }
        // (1.4) A file's picture, sound and subtitles; and the people, series, score and artwork its NFO file names.
        if !(try store.rows("PRAGMA table_info(items)").contains { $0[1] as? String == "facts" }) {
            try store.exec("ALTER TABLE items ADD COLUMN facts TEXT; ALTER TABLE details ADD COLUMN extra TEXT")
        }
        for row in try store.rows("SELECT mount FROM drives WHERE uuid LIKE 'cloud:%'") {
            (row[0] as? String).flatMap(CloudDrive.holding).map(CloudDrive.use)
        }
        for row in try store.rows("SELECT uuid FROM drives WHERE uuid LIKE '%ftp%://%'") where ServerDrive.isServer(row[0] as! String) {
            (row[0] as? String).flatMap(URL.init(string:)).flatMap { ServerDrive($0) }.map(ServerDrive.use)
        }
        // Films an earlier Tunnel followed into the Trash (put back, they're found again).
        for row in try store.rows("SELECT id, path FROM items WHERE missing_since IS NULL AND path LIKE '%.Trash%'") where Library.isInTrash(row[1] as! String) {
            try store.run("UPDATE items SET missing_since = ? WHERE id = ?", now, row[0] as! Int64)
        }
    }

    private var now: Double { Date().timeIntervalSince1970 }

    /// What the library knows of each folder whose drive is here, for telling what's new in it.
    func knownFolders() throws -> [KnownFolder] {
        let mounted = Dictionary(Volume.all().map { ($0.uuid, $0) }, uniquingKeysWith: { first, _ in first })
        return try store.rows("SELECT f.id, f.path, f.drive_id, d.uuid FROM folders f JOIN drives d ON d.id = f.drive_id ORDER BY f.id").compactMap { row in
            guard let volume = mounted[row[3] as! String], volume.server == nil else { return nil } // (a server is looked at by ServerWatch)
            let path = row[1] as! String
            var files: [String: KnownFolder.File] = [:]
            for item in try store.rows("""
                SELECT path, size, missing_since FROM items WHERE drive_id = ? AND (? = '' OR substr(path, 1, length(?) + 1) = ? || '/')
                """, row[2] as! Int64, path, path, path) {
                files[item[0] as! String] = KnownFolder.File(size: item[1] as? Int64 ?? 0, missing: item[2] != nil)
            }
            return KnownFolder(id: row[0] as! Int64, drive: volume.url.path, path: path, files: files)
        }
    }

    private func note(_ text: String) {
        events.append(text)
        _ = try? store.run("INSERT INTO events (at, text) VALUES (?, ?)", now, text)
    }

    // MARK: Drives

    /// Records a mounted drive by its ID, noticing a new name. Returns its row id.
    @discardableResult
    func remember(_ volume: Volume) throws -> Int64 {
        if let cloud = volume.cloud { CloudDrive.use(cloud) }
        if let server = volume.server { ServerDrive.use(server) }
        defer { if let link = volume.network?.link { _ = try? store.run("UPDATE drives SET link = ? WHERE uuid = ?", link, volume.uuid) } }
        if let row = try store.rows("SELECT id, name FROM drives WHERE uuid = ?", volume.uuid).first {
            let id = row[0] as! Int64, old = row[1] as! String
            if old != volume.name {
                try store.run("UPDATE drives SET name = ? WHERE id = ?", volume.name, id)
                try store.run("INSERT INTO drive_names (drive_id, name, since) VALUES (?, ?, ?)", id, volume.name, now)
                note("Drive '\(old)' is now called '\(volume.name)'.")
            }
            try store.run("UPDATE drives SET last_seen = ?, format = ?, capacity = ?, mount = ? WHERE id = ?", now, volume.format, volume.capacity, volume.mount, id)
            return id
        }
        let id = try store.run("INSERT INTO drives (uuid, name, format, capacity, first_seen, last_seen, mount) VALUES (?, ?, ?, ?, ?, ?, ?)",
                               volume.uuid, volume.name, volume.format, volume.capacity, now, now, volume.mount)
        try store.run("INSERT INTO drive_names (drive_id, name, since) VALUES (?, ?, ?)", id, volume.name, now)
        note("New drive: '\(volume.name)' (\(volume.format)\(volume.capacity > 0 ? ", " + sizeText(volume.capacity) : "")).")
        return id
    }

    /// The mounted volume of a known drive, if it's connected.
    func volume(forDrive id: Int64) -> Volume? {
        guard let uuid = try? store.rows("SELECT uuid FROM drives WHERE id = ?", id).first?[0] as? String else { return nil }
        return Volume.all().first { $0.uuid == uuid }
    }

    /// Notices new names of connected drives the library knows.
    func refreshDrives() throws {
        var known = Set(try store.rows("SELECT uuid FROM drives").compactMap { $0[0] as? String })
        for volume in Volume.all() {
            // A few servers give their folders an ID, and an earlier Tunnel knew them by it.
            if volume.network != nil, !known.contains(volume.uuid),
               try store.rows("SELECT id FROM drives WHERE name = ? AND uuid NOT LIKE '%://%'", volume.name).first != nil,
               let id = (try? volume.url.resourceValues(forKeys: [.volumeUUIDStringKey]))?.volumeUUIDString, known.contains(id) {
                try store.run("UPDATE drives SET uuid = ? WHERE uuid = ?", volume.uuid, id)
                known.insert(volume.uuid)
            }
            if known.contains(volume.uuid) { try remember(volume) }
        }
        try moveCloudFolders()
    }

    /// Before 1.6 a cloud service's folder counted as one on this Mac: it gets a drive of its own, and its
    /// films keep their history.
    private func moveCloudFolders() throws {
        for row in try store.rows("SELECT f.id, f.path, f.drive_id FROM folders f JOIN drives d ON d.id = f.drive_id WHERE d.mount = '/'") {
            let id = row[0] as! Int64, path = row[1] as! String, driveID = row[2] as! Int64
            guard let cloud = CloudDrive.holding("/" + path) else { continue }
            let root = String(cloud.path.dropFirst())
            let inside = String(path.dropFirst(root.count)).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            try store.transaction {
                let new = try remember(Volume(cloud: cloud))
                guard try store.rows("SELECT id FROM folders WHERE drive_id = ? AND path = ?", new, inside).isEmpty else { return }
                try store.run("UPDATE folders SET drive_id = ?, path = ? WHERE id = ?", new, inside, id)
                try store.run("UPDATE OR IGNORE items SET drive_id = ?, path = substr(path, ?) WHERE drive_id = ? AND substr(path, 1, ?) = ?",
                              new, Int64(root.count + 2), driveID, Int64(root.count + 1), root + "/")
                note("The library's '\(inside)' is in \(cloud.name).")
            }
            if cloud.isHere { _ = try scan(folder: id) } // (where its pictures are is read again)
        }
    }

    // MARK: Folders and scanning

    /// Adds a folder on any drive and scans it.
    func addFolder(_ url: URL) throws -> ScanReport {
        try scan(folder: try folderRow(for: url))
    }

    /// The folder's row, added if it's new (its drive too).
    private func folderRow(for chosen: URL) throws -> Int64 {
        // Chosen through a shortcut (a link in Downloads to a folder elsewhere), it's kept by its real
        // path, as its files are: that path leads through its own drive, and finds them again when
        // they've gone or the folder is removed.
        let url = chosen.isFileURL ? chosen.resolvingSymlinksInPath() : chosen
        guard let volume = Volume.containing(url) else { throw StoreError(description: "\(url.path) isn't on a drive with an ID") }
        let driveID = try remember(volume)
        let inside = relativePath(url, in: volume)
        try store.run("INSERT OR IGNORE INTO folders (drive_id, path) VALUES (?, ?)", driveID, inside)
        return try store.rows("SELECT id FROM folders WHERE drive_id = ? AND path = ?", driveID, inside)[0][0] as! Int64
    }

    /// Re-checks every folder: connected drives are walked again, the others left alone.
    func refresh(pausePerFile: TimeInterval = 0) throws -> [ScanReport] {
        try refreshDrives()
        return try store.rows("SELECT id FROM folders ORDER BY id").map { try scan(folder: $0[0] as! Int64, pausePerFile: pausePerFile) }
    }

    /// Re-checks the folders on one drive (when it's plugged in, or the viewer asks).
    func refresh(drive driveID: Int64) throws -> [ScanReport] {
        try store.rows("SELECT id FROM folders WHERE drive_id = ? ORDER BY id", driveID).map { try scan(folder: $0[0] as! Int64) }
    }

    /// The known drive with this ID, if the viewer added a folder from it.
    func driveID(uuid: String) throws -> Int64? {
        try store.rows("SELECT d.id FROM drives d WHERE d.uuid = ? AND EXISTS (SELECT 1 FROM folders f WHERE f.drive_id = d.id)", uuid).first?[0] as? Int64
    }

    // MARK: Removing folders and drives (the viewer's choice; files are never touched)

    /// Takes a folder out of the library, with every film and episode from it that no other
    /// folder of the viewer's holds. A drive left without folders is forgotten too.
    /// Returns the items taken out, so their pictures can go as well.
    @discardableResult
    func removeFolder(_ id: Int64) throws -> [Int64] {
        guard let row = try store.rows("SELECT f.drive_id, f.path, d.name FROM folders f JOIN drives d ON d.id = f.drive_id WHERE f.id = ?", id).first
        else { return [] }
        let driveID = row[0] as! Int64, path = row[1] as! String, driveName = row[2] as! String
        return try store.transaction {
            try store.run("DELETE FROM folders WHERE id = ?", id)
            try store.run("DELETE FROM scans WHERE folder_id = ?", id)
            let others = try store.rows("SELECT path FROM folders WHERE drive_id = ?", driveID).map { $0[0] as! String }
            let gone: [Int64]
            if others.isEmpty {
                gone = try forgetDrive(driveID) // nothing else from that drive is in the library
            } else {
                gone = try store.rows("""
                    SELECT id, path FROM items WHERE drive_id = ? AND (? = '' OR substr(path, 1, length(?) + 1) = ? || '/')
                    """, driveID, path, path, path).filter { item in
                    let inside = item[1] as! String
                    return !others.contains { $0.isEmpty || inside.hasPrefix($0 + "/") } // another folder holds it
                }.map { $0[0] as! Int64 }
                try deleteItems(gone)
            }
            note("Removed \(path.isEmpty ? "all of '\(driveName)'" : "'\(path)' on '\(driveName)'") from the library, with \(gone.count) item\(gone.count == 1 ? "" : "s"). No file was touched.")
            return gone
        }
    }

    /// Takes a drive out of the library, with every folder, film and episode from it.
    @discardableResult
    func removeDrive(_ id: Int64) throws -> [Int64] {
        guard let name = try store.rows("SELECT name FROM drives WHERE id = ?", id).first?[0] as? String else { return [] }
        return try store.transaction {
            let gone = try forgetDrive(id)
            note("Removed '\(name)' from the library, with \(gone.count) item\(gone.count == 1 ? "" : "s"). Nothing on the drive was touched.")
            return gone
        }
    }

    /// Points a folder somewhere else. The new place joins first, so a film in both keeps its history.
    func changeFolder(_ id: Int64, to url: URL) throws -> (report: ScanReport, gone: [Int64]) {
        let newID = try folderRow(for: url)
        let report = try scan(folder: newID)
        return (report, newID == id ? [] : try removeFolder(id))
    }

    /// Everything the library knows about a drive, gone (inside a transaction).
    private func forgetDrive(_ driveID: Int64) throws -> [Int64] {
        let ids = try store.rows("SELECT id FROM items WHERE drive_id = ?", driveID).map { $0[0] as! Int64 }
        try deleteItems(ids)
        try store.run("DELETE FROM scans WHERE folder_id IN (SELECT id FROM folders WHERE drive_id = ?)", driveID)
        try store.run("DELETE FROM folders WHERE drive_id = ?", driveID)
        try store.run("DELETE FROM drive_names WHERE drive_id = ?", driveID)
        if let uuid = try store.rows("SELECT uuid FROM drives WHERE id = ?", driveID).first?[0] as? String {
            CloudDrive.forget(uuid)
            ServerDrive.forget(uuid)
        }
        try store.run("DELETE FROM drives WHERE id = ?", driveID)
        return ids
    }

    private func deleteItems(_ ids: [Int64]) throws {
        for start in stride(from: 0, to: ids.count, by: 400) {
            let list = ids[start..<min(start + 400, ids.count)].map(String.init).joined(separator: ",") // our own row ids
            try store.run("DELETE FROM details WHERE item_id IN (\(list))")
            try store.run("DELETE FROM items WHERE id IN (\(list))")
        }
    }

    /// Walks one folder. Files count as missing only after a complete walk of a
    /// drive that is still connected at the end. Nothing is ever deleted.
    /// `only` looks at just these folders of it, not the ones inside them (paths inside the drive);
    /// `except` leaves these files as they are: they're still being copied.
    func scan(folder folderID: Int64, only places: Set<String>? = nil, except unfinished: Set<String> = [],
              pausePerFile: TimeInterval = 0) throws -> ScanReport {
        guard let row = try store.rows("SELECT f.drive_id, f.path, d.name FROM folders f JOIN drives d ON d.id = f.drive_id WHERE f.id = ?", folderID).first
        else { return ScanReport(drive: "", folder: "", outcome: .removed) } // (the viewer removed it while it waited its turn)
        let driveID = row[0] as! Int64, folder = row[1] as! String, lastName = row[2] as! String
        var report = ScanReport(drive: lastName, folder: folder.isEmpty ? "whole drive" : folder)
        let started = now
        guard let volume = volume(forDrive: driveID) else {
            report.outcome = .notConnected
            let count = try store.rows("SELECT COUNT(*) FROM items WHERE drive_id = ?", driveID)[0][0] as! Int64
            note("'\(lastName)' isn't connected, so its \(count) items stay as they are.")
            try store.run("INSERT INTO scans (folder_id, started, finished, outcome) VALUES (?, ?, ?, ?)", folderID, started, now, "not connected")
            return report
        }
        try remember(volume)
        report.drive = volume.name
        if let server = volume.server {
            guard try read(folder, folderID, on: server, volume, driveID: driveID, except: unfinished, into: &report) else { return report }
            try store.run("INSERT INTO scans (folder_id, started, finished, outcome) VALUES (?, ?, ?, ?)", folderID, started, now, report.description)
            return report
        }
        let root = folder.isEmpty ? volume.url : volume.url.appendingPathComponent(folder)
        var seen = Set<Int64>()
        var problem: String?
        // Whether the drive is still there, asked twice a second rather than for every file
        // (asking means listing every mounted disk), and whenever a file can't be read.
        var lastAsked = Date()
        func stillConnected() -> Bool {
            guard Date().timeIntervalSince(lastAsked) > 0.5 else { return true }
            lastAsked = Date()
            return volume.isConnected
        }
        let keys: [URLResourceKey] = [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey]
        let nextFile: () -> URL?
        if let places {
            var urls: [URL] = []
            for place in places.sorted() {
                let url = volume.url.appendingPathComponent(place)
                guard FileManager.default.fileExists(atPath: url.path) else { continue } // gone, with what was in it
                do {
                    urls += try FileManager.default.contentsOfDirectory(at: url, includingPropertiesForKeys: keys, options: .skipsHiddenFiles)
                } catch { problem = problem ?? "couldn't read \(url.lastPathComponent): \(error.localizedDescription)" }
            }
            if !FileManager.default.fileExists(atPath: root.path) { problem = "the folder isn't there" }
            var left = urls.makeIterator()
            nextFile = { left.next() }
        } else {
            let walker = FileManager.default.enumerator(at: root, includingPropertiesForKeys: keys,
                                                        options: [.skipsHiddenFiles, .skipsPackageDescendants]) { url, error in
                problem = problem ?? "couldn't read \(url.lastPathComponent): \(error.localizedDescription)"
                return true
            }
            nextFile = { walker?.nextObject() as? URL }
        }
        let listings = LocalDetails.Listings()
        defer { notesAway.formUnion(listings.away) }
        while let url = nextFile() {
            guard Library.mediaExtensions.contains(url.pathExtension.lowercased()), Library.isFile(url) else { continue }
            if unfinished.contains(relativePath(url, in: volume)) { continue }
            if pausePerFile > 0 { Thread.sleep(forTimeInterval: pausePerFile) }
            if volume.network != nil { NetworkReading.giveWay() } // the film playing comes first
            guard pausePerFile > 0 ? volume.isConnected : stillConnected() else { problem = "the drive was disconnected"; break }
            do {
                let (id, change) = try CloudFile.leavingAway { try file(url, on: volume, driveID: driveID) }
                seen.insert(id)
                try keep(LocalDetails.read(for: url, isEpisode: EpisodeNumber.parse(url) != nil, in: listings), for: id, on: volume)
                switch change {
                case .added: report.added += 1
                case .unchanged: report.unchanged += 1
                case .updated: report.updated += 1
                case .relinked: report.relinked += 1
                case .back: report.back += 1
                }
            } catch {
                if !volume.isConnected { problem = "the drive was disconnected"; break }
                problem = problem ?? "couldn't read \(url.lastPathComponent): \(error)"
            }
        }
        if problem == nil, !volume.isConnected { problem = "the drive was disconnected" }
        if let problem {
            report.outcome = .interrupted(problem)
            note("Scan of '\(volume.name)' stopped: \(problem). Nothing was removed or marked missing.")
        } else {
            for row in try store.rows("""
                SELECT id, path, bookmark, missing_since FROM items
                WHERE drive_id = ? AND (? = '' OR path LIKE ? || '/%')
                """, driveID, folder, folder) where !seen.contains(row[0] as! Int64) {
                let id = row[0] as! Int64, path = row[1] as! String
                if let places, !places.contains((path as NSString).deletingLastPathComponent) { continue }
                if unfinished.contains(path) { continue }
                // Moved somewhere outside this folder? Its bookmark knows (APFS and Mac OS Extended).
                if let bookmark = row[2] as? Data, let moved = resolve(bookmark, on: volume, for: id) {
                    try relink(id, to: moved, on: volume, from: path)
                    report.relinked += 1
                } else if row[3] == nil {
                    try store.run("UPDATE items SET missing_since = ? WHERE id = ?", now, id)
                    report.nowMissing += 1
                }
            }
            if report.nowMissing > 0 {
                note("\(report.nowMissing) file\(report.nowMissing == 1 ? " is" : "s are") no longer on '\(volume.name)'. Kept in the library, marked missing.")
            }
        }
        if places == nil {
            try store.run("INSERT INTO scans (folder_id, started, finished, outcome) VALUES (?, ?, ?, ?)", folderID, started, now, report.description)
        }
        return report
    }

    /// A folder on a server: goes by the list of it that was fetched before (`ServerDrive.look`), so nothing here
    /// waits for the server. Its films are known by name and size alone, as in the cloud. False when the list holds
    /// nothing the library hasn't read already.
    private func read(_ folder: String, _ folderID: Int64, on server: ServerDrive, _ volume: Volume, driveID: Int64,
                      except unfinished: Set<String>, into report: inout ScanReport) throws -> Bool {
        let place = volume.place(folder, isFolder: true)
        guard let tree = ServerDrive.news(of: place) else { return false }
        let listings = LocalDetails.Listings(server: (server.address, tree))
        try store.transaction {
            var seen = Set<Int64>()
            for (path, item) in tree.films {
                let inside = String(path.dropFirst())
                if unfinished.contains(inside) { continue }
                let (id, change) = try film(inside, size: item.size, on: server, driveID: driveID)
                seen.insert(id)
                let isEpisode = EpisodeNumber.parse(URL(filePath: path, directoryHint: .notDirectory)) != nil
                try keep(LocalDetails.read(for: server.address.url(path), isEpisode: isEpisode, in: listings), for: id, on: volume)
                switch change {
                case .added: report.added += 1
                case .unchanged: report.unchanged += 1
                case .updated: report.updated += 1
                case .relinked: report.relinked += 1
                case .back: report.back += 1
                }
            }
            for row in try store.rows("""
                SELECT id, path FROM items WHERE drive_id = ? AND missing_since IS NULL AND (? = '' OR substr(path, 1, length(?) + 1) = ? || '/')
                """, driveID, folder, folder, folder) where !seen.contains(row[0] as! Int64) {
                let path = row[1] as! String
                guard !unfinished.contains(path), tree.isGone("/" + path) else { continue }
                try store.run("UPDATE items SET missing_since = ? WHERE id = ?", now, row[0] as! Int64)
                report.nowMissing += 1
            }
            if report.nowMissing > 0 {
                note("\(report.nowMissing) file\(report.nowMissing == 1 ? " is" : "s are") no longer on '\(volume.name)'. Kept in the library, marked missing.")
            }
        }
        ServerDrive.hasRead(place, tree)
        return true
    }

    private func film(_ inside: String, size: Int64, on server: ServerDrive, driveID: Int64) throws -> (Int64, Change) {
        if let row = try store.rows("SELECT id, size, missing_since FROM items WHERE drive_id = ? AND path = ?", driveID, inside).first {
            let id = row[0] as! Int64
            if row[1] as? Int64 == size {
                try store.run("UPDATE items SET last_seen = ?, missing_since = NULL WHERE id = ?", now, id)
                return (id, row[2] == nil ? .unchanged : .back)
            }
            try store.run("UPDATE items SET size = ?, duration = NULL, streams = NULL, facts = NULL, last_seen = ?, missing_since = NULL WHERE id = ?", size, now, id)
            return (id, .updated)
        }
        // The same film elsewhere on the server (moved or renamed) keeps its history: no two share a size to the byte.
        for row in try store.rows("SELECT id, path, missing_since FROM items WHERE drive_id = ? AND size = ?", driveID, size) {
            let id = row[0] as! Int64, old = row[1] as! String
            guard row[2] != nil || ServerDrive.isGone("/" + old, on: server.address) else { continue }
            try store.run("UPDATE items SET path = ?, last_seen = ?, missing_since = NULL WHERE id = ?", inside, now, id)
            note("Found '\(fileTitle(old))' at its new place on '\(server.name)': \(inside).")
            return (id, .relinked)
        }
        return (try store.run("INSERT INTO items (drive_id, path, size, added, last_seen) VALUES (?, ?, ?, ?, ?)", driveID, inside, size, now, now), .added)
    }

    private enum Change { case added, unchanged, updated, relinked, back }

    /// Keeps what's beside a file (paths inside its drive, so they still make sense when it comes back).
    private func keep(_ details: LocalDetails, for id: Int64, on volume: Volume) throws {
        func inside(_ url: URL?) -> String? { url.map { relativePath($0, in: volume) } }
        var extra = details.extra
        extra.logo = inside(details.logo)
        func inside(_ person: Person) -> Person {
            var person = person
            person.photo = person.photo.map { volume.server == nil ? relativePath(URL(filePath: $0, directoryHint: .notDirectory), in: volume) : String($0.dropFirst()) }
            return person
        }
        (extra.directors, extra.cast) = (extra.directors.map(inside), extra.cast.map(inside))
        try store.run("""
            INSERT OR REPLACE INTO details (item_id, source, updated, title, year, plot, genres, certification, poster, backdrop,
                                            thumb, episode_title, show_title, show_plot, show_poster, show_backdrop, extra)
            VALUES (?, 'local', ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
            """, id, now, details.title, details.year, details.plot, details.genres.isEmpty ? nil : details.genres.joined(separator: "\n"),
            details.certification, inside(details.poster), inside(details.backdrop), inside(details.thumb), details.episodeTitle,
            details.showTitle, details.showPlot, inside(details.showPoster), inside(details.showBackdrop),
            extra == .init() ? nil : String(decoding: try JSONEncoder().encode(extra), as: UTF8.self))
    }

    private func file(_ url: URL, on volume: Volume, driveID: Int64) throws -> (Int64, Change) {
        let inside = relativePath(url, in: volume)
        let size = Int64(try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0)
        // (In a cloud folder, but not on this Mac: its name and size have to do.)
        let away = CloudFile.isAway(url.path)
        if let row = try store.rows("SELECT id, size, missing_since FROM items WHERE drive_id = ? AND path = ?", driveID, inside).first {
            let id = row[0] as! Int64
            if row[1] as? Int64 == size {
                try store.run("UPDATE items SET last_seen = ?, missing_since = NULL WHERE id = ?", now, id)
                return (id, row[2] == nil ? .unchanged : .back)
            }
            if away {
                try store.run("""
                    UPDATE items SET size = ?, quick_hash = NULL, bookmark = ?, duration = NULL, streams = NULL, facts = NULL, last_seen = ?, missing_since = NULL
                    WHERE id = ?
                    """, size, bookmark(url), now, id)
                return (id, .updated)
            }
            let hash = try quickHash(url, size: size)
            let probe = self.probe(url)
            try store.run("""
                UPDATE items SET size = ?, quick_hash = ?, bookmark = ?, duration = ?, streams = ?, last_seen = ?, missing_since = NULL
                WHERE id = ?
                """, size, hash, bookmark(url), probe.duration, probe.streams, now, id)
            try keepFacts(probe.facts, for: id)
            return (id, .updated)
        }
        let hash = away ? nil : try quickHash(url, size: size)
        // The same file elsewhere on this drive (moved or renamed): keep its history. (Of one that's in
        // the cloud only its size is known; no two films share one to the byte.)
        for row in try store.rows("SELECT id, path FROM items WHERE drive_id = ? AND size = ? AND (? IS NULL OR quick_hash IS NULL OR quick_hash = ?)",
                                  driveID, size, hash, hash) {
            let id = row[0] as! Int64, oldPath = row[1] as! String
            if oldPath == inside { return (id, .unchanged) } // the same name, its accents stored another way
            if !FileManager.default.fileExists(atPath: volume.url.appendingPathComponent(oldPath).path) {
                try relink(id, to: url, on: volume, from: oldPath)
                return (id, .relinked)
            }
        }
        let probe = away ? nil : self.probe(url)
        let id = try store.run("""
            INSERT INTO items (drive_id, path, size, quick_hash, bookmark, duration, streams, added, last_seen)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
            """, driveID, inside, size, hash, bookmark(url), probe?.duration, probe?.streams, now, now)
        if let probe { try keepFacts(probe.facts, for: id) }
        return (id, .added)
    }

    private func relink(_ id: Int64, to url: URL, on volume: Volume, from oldPath: String) throws {
        let inside = relativePath(url, in: volume)
        try store.run("UPDATE items SET path = ?, bookmark = ?, last_seen = ?, missing_since = NULL WHERE id = ?",
                      inside, bookmark(url), now, id)
        note("Found '\(fileTitle(oldPath))' at its new place on '\(volume.name)': \(inside).")
    }

    /// A film in the Trash is gone from its folder, though its bookmark still finds it.
    static func isInTrash(_ path: String) -> Bool {
        path.split(separator: "/").contains { $0 == ".Trash" || $0 == ".Trashes" }
    }

    /// Where a bookmark points now, if that's a file on `volume` no other item holds.
    private func resolve(_ bookmark: Data, on volume: Volume, for id: Int64) -> URL? {
        var stale = false
        guard let url = try? URL(resolvingBookmarkData: bookmark, options: [.withoutUI, .withoutMounting], relativeTo: nil, bookmarkDataIsStale: &stale),
              url.path.hasPrefix(volume.url.path == "/" ? "/" : volume.url.path + "/"), !Library.isInTrash(url.path), FileManager.default.fileExists(atPath: url.path) else { return nil }
        let inside = relativePath(url, in: volume)
        let holder = try? store.rows("SELECT id FROM items WHERE path = ? AND id != ?", inside, id).first
        return holder == nil ? url : nil
    }

    private func keepFacts(_ facts: FileFacts?, for id: Int64) throws {
        // (An empty answer is kept too, so a file that can't be read isn't opened again at every look.)
        try store.run("UPDATE items SET facts = ? WHERE id = ?", try facts.map { String(decoding: try JSONEncoder().encode($0), as: UTF8.self) } ?? "", id)
    }

    /// What was read of a file is missing (it joined before 1.4), or an older Tunnel read it, which looked at less.
    private static let isOld = "(facts IS NULL OR (facts != '' AND facts NOT LIKE '%\"version\":\(FileFacts.version)%'))"

    func withoutFacts() throws -> Set<Int64> {
        Set(try store.rows("SELECT id FROM items WHERE \(Self.isOld) AND hidden = 0 AND missing_since IS NULL").compactMap { $0[0] as? Int64 })
    }

    /// Looks at one file's picture and sound now: true when there's something new.
    func lookAtFacts(_ id: Int64) throws -> Bool {
        guard let row = try store.rows("SELECT facts FROM items WHERE id = ? AND \(Self.isOld)", id).first,
              case .ready(let url) = try locate(id), url.isFileURL, !CloudFile.isAway(url.path) else { return false }
        let contents = CloudFile.leavingAway { probe(url) }
        guard contents.facts != nil || row[0] == nil else { return false } // (what was known stays)
        try keep(contents, for: id)
        return true
    }

    /// What a film's file holds: its length, its streams in a few words, its picture and sound.
    struct Contents: Sendable {
        var duration: Double?
        var streams: String
        var facts: FileFacts?
    }

    private func keep(_ contents: Contents, for id: Int64) throws {
        try keepFacts(contents.facts, for: id)
        try store.run("UPDATE items SET duration = coalesce(duration, ?), streams = coalesce(streams, ?) WHERE id = ?", contents.duration, contents.streams, id)
    }

    /// The viewer opened a film from the cloud: the player has read what the library left alone. True when that's new.
    func learn(_ contents: Contents, of id: Int64) throws -> Bool {
        guard contents.facts != nil, try !store.rows("SELECT id FROM items WHERE id = ? AND \(Self.isOld)", id).isEmpty else { return false }
        try keep(contents, for: id)
        return true
    }

    /// The notes to bring in since this was last asked.
    func takeNotesAway() -> [String] {
        defer { notesAway = [] }
        return notesAway.sorted()
    }

    /// Reads the folders these files are in again, and those inside them (a show's note is a folder above its seasons).
    func lookBeside(_ files: [String]) throws {
        let beside = Set(files.map { (NetworkDrive.plain($0) as NSString).deletingLastPathComponent })
        for folder in try knownFolders() {
            let places = Set(folder.files.keys.map { ($0 as NSString).deletingLastPathComponent }).filter { inside in
                let place = folder.place(inside)
                return beside.contains { $0 == place || place.hasPrefix($0 + "/") }
            }
            if !places.isEmpty { _ = try scan(folder: folder.id, only: places) }
        }
    }

    /// The engine's view of a file: length, streams, and its picture and sound in words. A file it can't read is
    /// still listed.
    private func probe(_ url: URL) -> Contents {
        var handle: OpaquePointer?
        let rc = tn_demuxer_open(url.path, &handle)
        guard rc == 0, let handle else { return Contents(duration: nil, streams: "can't be read yet (\(engineErrorText(rc)))", facts: nil) }
        defer { tn_demuxer_close(handle) }
        return Self.contents(of: handle)
    }

    static func contents(of handle: OpaquePointer) -> Contents {
        var kinds: [String] = []
        for index in 0..<tn_demuxer_stream_count(handle) {
            var info = TNStreamInfo()
            guard tn_demuxer_stream_info(handle, index, &info) == 0 else { continue }
            switch info.kind {
            case 1: kinds.append("video \(info.width)x\(info.height)")
            case 2: kinds.append("audio \(info.channels) ch")
            case 3: kinds.append("subtitles")
            default: break
            }
        }
        return Contents(duration: tn_demuxer_duration(handle), streams: kinds.joined(separator: ", "), facts: FileFacts(handle))
    }

    // MARK: Playing and showing

    /// Where to play an item from, or the words to show instead.
    func locate(_ id: Int64) throws -> ItemLocation {
        guard let row = try store.rows("SELECT i.path, i.bookmark, i.drive_id, d.name FROM items i JOIN drives d ON d.id = i.drive_id WHERE i.id = ?", id).first
        else { return .missing("This film isn't in your library any more.") }
        let path = row[0] as! String, driveID = row[2] as! Int64, lastName = row[3] as! String
        guard let volume = volume(forDrive: driveID) else {
            return .driveAway(drive: "'\(lastName)'\(try identify(driveID))")
        }
        try remember(volume)
        if let server = volume.server {
            guard try isMissing(id) || ServerDrive.isGone("/" + path, on: server.address) else { return .ready(volume.place(path)) }
            return .missing("'\(fileTitle(path))' isn't on '\(volume.name)' any more. It was at /\(path).")
        }
        let url = volume.url.appendingPathComponent(path)
        if FileManager.default.fileExists(atPath: url.path) { return .ready(url) }
        if let bookmark = row[1] as? Data, let moved = resolve(bookmark, on: volume, for: id) {
            try relink(id, to: moved, on: volume, from: path)
            return .ready(moved)
        }
        return .missing("'\(fileTitle(path))' isn't on '\(volume.name)' any more. It was at \(path).")
    }

    /// Words that tell a drive apart from other known drives with the same
    /// name, plus an earlier name the viewer may still know it by.
    private func identify(_ driveID: Int64) throws -> String {
        let me = try store.rows("SELECT name, format, capacity, last_seen FROM drives WHERE id = ?", driveID)[0]
        let name = me[0] as! String
        var parts: [String] = []
        let twins = try store.rows("SELECT COUNT(*) FROM drives WHERE name = ? AND id != ?", name, driveID)[0][0] as! Int64
        if twins > 0 {
            parts += [me[1] as? String ?? "unknown format", sizeText(me[2] as? Int64 ?? 0), "last connected " + dateText(me[3] as? Double ?? 0)]
        }
        if let earlier = try store.rows("SELECT name FROM drive_names WHERE drive_id = ? AND name != ? ORDER BY since DESC LIMIT 1", driveID, name).first?[0] as? String {
            parts.append("formerly '\(earlier)'")
        }
        return parts.isEmpty ? "" : " (" + parts.joined(separator: ", ") + ")"
    }

    func setResume(_ id: Int64, seconds: Double) throws {
        try store.run("UPDATE items SET resume = ? WHERE id = ?", seconds, id)
    }

    func resume(_ id: Int64) throws -> Double {
        try store.rows("SELECT resume FROM items WHERE id = ?", id)[0][0] as? Double ?? 0
    }

    /// "Remove from library": hides the item; `unhide` brings it back.
    func hide(_ id: Int64, _ hidden: Bool = true) throws {
        try store.run("UPDATE items SET hidden = ? WHERE id = ?", hidden, id)
    }

    /// How many films and episodes the viewer removed from the library (they can be put back).
    func hiddenCount() throws -> Int {
        Int(try store.rows("SELECT COUNT(*) FROM items WHERE hidden != 0")[0][0] as! Int64)
    }

    /// Puts back everything the viewer removed from the library.
    func unhideAll() throws {
        try store.run("UPDATE items SET hidden = 0 WHERE hidden != 0")
    }

    /// The first item whose file is called `fileName`, wherever it is.
    func item(named fileName: String) throws -> Int64? {
        try store.rows("SELECT id FROM items WHERE path = ? OR path LIKE ? ORDER BY id LIMIT 1", fileName, "%/" + fileName).first?[0] as? Int64
    }

    func path(of id: Int64) throws -> String { try store.rows("SELECT path FROM items WHERE id = ?", id)[0][0] as! String }
    func isMissing(_ id: Int64) throws -> Bool { try store.rows("SELECT missing_since FROM items WHERE id = ?", id)[0][0] != nil }
    func driveName(uuid: String) throws -> String? { try store.rows("SELECT name FROM drives WHERE uuid = ?", uuid).first?[0] as? String }

    /// Every row ever added, hidden and missing ones included.
    func itemCount() throws -> Int { Int(try store.rows("SELECT COUNT(*) FROM items")[0][0] as! Int64) }

    /// One line per item, as the library would show it.
    func list() throws -> [String] {
        let connected = Set(Volume.all().map(\.uuid))
        return try store.rows("""
            SELECT i.id, i.path, i.duration, i.resume, i.missing_since, i.hidden, d.name, d.uuid
            FROM items i JOIN drives d ON d.id = i.drive_id ORDER BY d.name, i.path
            """).map { r in
            let place: String
            if !connected.contains(r[7] as! String) { place = "on '\(r[6] as! String)' (disconnected)" }
            else if r[4] != nil { place = "missing from '\(r[6] as! String)'" }
            else { place = "on '\(r[6] as! String)'" }
            let length = (r[2] as? Double).map { String(format: "%.0f s", $0) } ?? "unreadable"
            let resume = (r[3] as? Double ?? 0) > 0 ? String(format: ", resume at %.0f s", r[3] as! Double) : ""
            let hidden = (r[5] as? Int64 ?? 0) != 0 ? ", hidden" : ""
            return "#\(r[0] as! Int64) \(fileTitle(r[1] as! String)): \(place), \(r[1] as! String), \(length)\(resume)\(hidden)"
        }
    }

    // MARK: Helpers

    private func relativePath(_ url: URL, in volume: Volume) -> String {
        if volume.server != nil { return String(ServerAddress.path(url).drop { $0 == "/" }) }
        let full = url.standardizedFileURL.path, root = volume.url.path
        return String(full.dropFirst(root == "/" ? 1 : root.count)).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
    }

    private func bookmark(_ url: URL) -> Data? {
        // (On a network drive a bookmark remembers nothing more than the path.)
        NetworkDrive.holding(url.path) != nil ? nil : try? url.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil)
    }

    /// Size plus the first and last 64 KB: tells a moved file from a different one.
    private func quickHash(_ url: URL, size: Int64) throws -> String {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var hasher = SHA256()
        withUnsafeBytes(of: size.littleEndian) { hasher.update(bufferPointer: $0) }
        hasher.update(data: try handle.read(upToCount: 65_536) ?? Data())
        if size > 131_072 {
            try handle.seek(toOffset: UInt64(size - 65_536))
            hasher.update(data: try handle.read(upToCount: 65_536) ?? Data())
        }
        return hasher.finalize().prefix(12).map { String(format: "%02x", $0) }.joined()
    }
}

func fileTitle(_ path: String) -> String {
    ((path as NSString).lastPathComponent as NSString).deletingPathExtension
}

func sizeText(_ bytes: Int64) -> String {
    ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
}

func dateText(_ seconds: Double) -> String {
    let formatter = DateFormatter()
    formatter.dateStyle = .medium
    formatter.timeStyle = .short
    return formatter.string(from: Date(timeIntervalSince1970: seconds))
}

// MARK: What the library window shows

/// One item as the library window shows it.
struct LibraryEntry: Identifiable, Equatable, Sendable {
    let id: Int64
    /// Where it is now, or where it was when its drive was last connected.
    let url: URL
    /// Where it is inside its drive ("Films/The Long Evening (2024)/The Long Evening.mkv").
    let path: String
    /// The film's title, or an episode's show.
    var title: String
    /// The year for a film; "S1 · E2  Low Tide" for an episode.
    var detail: String?
    /// The title it's one of several files of (Versions.swift), and what it is of another film or show (Extras.swift).
    var group: Int64?
    var extra: Extra?
    var episode: EpisodeNumber?
    let duration: Double?
    /// What TMDB says it is, in seconds, for a film whose own file hasn't been read yet (it's in the cloud, say).
    var runtime: Double?
    let added: Double
    let drive: String
    /// The drive's row in the library (a name can be shared by two drives).
    let driveID: Int64
    /// The file's size when last looked at: with its name, how Tunnel knows where the viewer stopped.
    let size: Int64
    let connected: Bool
    var missing: Bool
    /// What kind of place it's in.
    let kind: SourceKind
    /// In a cloud folder and not on this Mac: reading it would bring it down.
    let isAway: Bool
    /// Every read of it comes from far away: only playing it does that.
    var isFar: Bool { isAway || kind == .server }
    /// "video 3840x2160, audio 6 ch, subtitles", from the engine.
    let streams: String?
    // From the viewer's own NFO files and artwork.
    var plot: String?
    var year: Int?
    var genres: [String] = []
    var certification: String?
    /// What age ratings warn about in it, where TMDB knows.
    var ratingNotes: [String] = []
    /// Without a rating of its own: whether any country rates it for adults, where TMDB knows.
    var adultsElsewhere: Bool?
    /// Whether it's for adults only; nil when nobody says.
    var forAdults: Bool? { AgeRating.isForAdults(certification) ?? adultsElsewhere }
    var poster: URL?
    var backdrop: URL?
    var thumb: URL?
    /// TMDB's picture for it, still to be fetched: only for an episode that can't have one of its own yet.
    var still: Still?
    struct Still: Hashable, Sendable { let path, name: String; var width = "w780" }
    /// The pictures the viewer chose instead, what was there before, and those of TMDB's still to be fetched (Artwork.swift).
    var chosenArt: [ArtKind: ArtChoice] = [:]
    var originalArt: [ArtKind: URL] = [:]
    var artToFetch: [Still] = []
    var showPlot: String?
    var showPoster: URL?
    var showBackdrop: URL?
    /// What it's looked up as online.
    let lookup: TMDB.Lookup
    /// Which of TMDB's titles it is: found by its title, or as the viewer chose.
    var match = TMDB.Match.automatic
    /// The TMDB title its details come from now.
    var tmdbID: Int? = nil
    /// TMDB says a scene comes during or after the film's credits.
    var sceneAfterCredits = false
    /// IMDb's number for the film or the show, which IntroDB's list goes by.
    var imdb: String?
    /// Its details came from TMDB before Tunnel asked it for all it does now (TMDB.asks).
    var asksForMore = false
    /// Older rules found its details, under another title or year than its own: it's looked for once more.
    var isUnsure = false
    /// Nobody online clearly knew it: what it may be, the likeliest first (maybe nothing). Nil for any other.
    var guesses: [TMDB.Candidate]?
    /// It has neither a poster nor a story, and only the viewer can say what it is ("Needs a Look", D102).
    var needsALook: Bool { guesses != nil && !missing && (episode == nil ? poster == nil && plot == nil : showPoster == nil && showPlot == nil) }
    /// Who made it, its scores, series and title artwork (an episode's are its show's).
    var info = TitleInfo()
    /// The file's picture, sound and subtitles; nil for one that hasn't been looked at since 1.4.
    var facts: FileFacts?
}

/// A drive, or the Mac's own disk, as the sidebar shows it.
struct DriveSummary: Identifiable, Equatable, Sendable {
    let id: Int64
    /// Its ID, or a network drive's, a cloud folder's or a server's address.
    let uuid: String
    let name: String
    let connected: Bool
    let free: Int64?
    let capacity: Int64
    let kind: SourceKind
    var isThisMac: Bool { kind == .thisMac }
    var isNetwork: Bool { kind == .network }
    var isCloud: Bool { kind == .cloud }
    var isServer: Bool { kind == .server }
    /// Where it's mounted, while it's connected.
    let url: URL?
    /// For a server: how to reach it, and what it wants the viewer to say first.
    var server: ServerAddress?
    var wants: WebProblem?
    /// What it sends can be read by others on the way: the viewer was told so when they added it.
    var isUnprotected: Bool { server?.kind == .ftp }
    /// The folders added from it.
    let folders: [FolderSummary]
}

/// A folder the viewer added, as the sidebar and Settings show it.
struct FolderSummary: Identifiable, Equatable, Sendable {
    let id: Int64
    let driveID: Int64
    /// Where it is inside its drive ("" for the whole drive).
    let path: String
    /// "Movies", or the drive's name for the whole drive.
    let name: String
    /// Where it is now, while its drive is connected.
    let url: URL?
    /// Where it is on a server, connected or not.
    var address: URL?
    /// Films and episodes from it in the library (not the ones the viewer removed).
    let count: Int

    /// What to call a place the viewer chose: iCloud Drive's own folder has a name nobody knows.
    static func name(of path: String) -> String {
        if let cloud = CloudDrive.holding(path), cloud.path == NetworkDrive.plain(path) { return cloud.name }
        return (path as NSString).lastPathComponent
    }

    static func name(of place: URL) -> String { place.isFileURL ? name(of: place.path) : ["", "/"].contains(place.lastPathComponent) ? place.host() ?? "the server" : place.lastPathComponent }

    /// Whether an item at `path` inside the same drive comes from this folder.
    func holds(_ itemPath: String) -> Bool { path.isEmpty || itemPath.hasPrefix(path + "/") }
}

extension Library {
    func entries() throws -> [LibraryEntry] {
        let mounted = Dictionary(Volume.all().map { ($0.uuid, $0) }, uniquingKeysWith: { first, _ in first })
        let servers = Dictionary(uniqueKeysWithValues: try store.rows("SELECT uuid FROM drives WHERE uuid LIKE '%ftp%://%'").compactMap { row in
            (row[0] as? String).flatMap { uuid in URL(string: uuid).flatMap(ServerAddress.init).map { (uuid, $0) } }
        })
        let fromTMDB = try tmdbFound(), missed = try tmdbMissed(), chosen = try matches(), scores = try scoresKept().mapValues(\.scores)
        // (Listed once: asking for each picture of each title would be thousands of questions.)
        let pictures = Set((try? FileManager.default.contentsOfDirectory(atPath: TMDB.pictures.path)) ?? [])
        let decoder = JSONDecoder()
        func decoded<T: Decodable>(_ type: T.Type, _ value: Any?) -> T? {
            (value as? String).flatMap { $0.isEmpty ? nil : try? decoder.decode(type, from: Data($0.utf8)) }
        }
        let entries = try store.rows("""
            SELECT i.id, i.path, i.duration, i.added, i.missing_since, d.name, d.uuid, d.mount, i.streams,
                   t.title, t.year, t.plot, t.genres, t.certification, t.poster, t.backdrop, t.thumb, t.episode_title,
                   t.show_title, t.show_plot, t.show_poster, t.show_backdrop, i.drive_id, i.size, i.facts, t.extra, d.link
            FROM items i JOIN drives d ON d.id = i.drive_id LEFT JOIN details t ON t.item_id = i.id
            WHERE i.hidden = 0 ORDER BY i.added DESC, i.path
            """).map { r -> LibraryEntry in
            let path = r[1] as! String
            let volume = mounted[r[6] as! String], server = servers[r[6] as! String]
            let base = volume?.url.path ?? (r[7] as? String ?? "/Volumes/\(r[5] as! String)")
            // (`URL(fileURLWithPath:)` would ask the drive about each one, and a network drive may not answer.)
            func place(_ inside: String) -> URL {
                server?.url("/" + inside) ?? URL(filePath: (base as NSString).appendingPathComponent(inside), directoryHint: .notDirectory)
            }
            func file(_ value: Any?) -> URL? { (value as? String).map(place) }
            let url = place(path)
            // The file's name and folders (a film in its own "Title (Year)" folder takes the folder's).
            let name = MediaName.parse(server == nil ? url : URL(filePath: "/" + path, directoryHint: .notDirectory))
            let episode = name.episode.map { EpisodeNumber(show: name.title.lowercased(), season: name.season ?? 1, episode: $0) }
            var (title, detail) = name.titles
            let year = r[10] as? Int64
            if let episode {
                if let show = r[18] as? String { title = show }
                if let name = r[17] as? String { detail = "\(episode.code)  \(name)" }
            } else {
                if let own = r[9] as? String { title = own }
                if let year { detail = String(year) }
            }
            let kind = SourceKind(uuid: r[6] as! String, mount: base, link: r[26] as? String)
            var entry = LibraryEntry(id: r[0] as! Int64, url: url, path: path, title: title, detail: detail, episode: episode,
                                duration: r[2] as? Double, added: r[3] as? Double ?? 0, drive: r[5] as! String,
                                driveID: r[22] as! Int64, size: r[23] as? Int64 ?? 0,
                                connected: volume != nil, missing: r[4] != nil, kind: kind,
                                isAway: volume != nil && [.cloud, .thisMac].contains(kind) && CloudFile.isAwayHere(url.path), streams: r[8] as? String,
                                plot: r[11] as? String, year: year.map(Int.init) ?? (episode == nil ? name.year : nil),
                                genres: (r[12] as? String)?.components(separatedBy: "\n") ?? [], certification: r[13] as? String,
                                poster: file(r[14]), backdrop: file(r[15]), thumb: file(r[16]),
                                showPlot: r[19] as? String, showPoster: file(r[20]), showBackdrop: file(r[21]),
                                lookup: Self.lookup(name, title: r[9] as? String, year: year.map(Int.init), show: r[18] as? String))
            let key = entry.lookup.key
            entry.match = chosen[key] ?? .automatic
            entry.facts = decoded(FileFacts.self, r[24])
            let own = decoded(LocalDetails.Extra.self, r[25]) ?? .init()
            let tmdb = entry.match == .none ? nil : fromTMDB[key]
            if entry.match == .automatic { entry.guesses = missed[key] }
            entry.info = Self.info(own, tmdb, pictures: pictures, file: file)
            if case .chosen = entry.match { entry.imdb = tmdb?.imdb } // (the viewer said which it is)
            entry.imdb = entry.imdb ?? own.imdb ?? IntroList.number(inPath: path, ofEpisode: episode != nil) ?? tmdb?.imdb
            if let tmdb {
                // A file's name can't hold every title ("Dune - Part Two"), and may be misspelt or a year off:
                // the title as it's really written, and its own year.
                if (episode == nil ? r[9] : r[18]) == nil { entry.title = TitleMatch.written(title, found: tmdb.title) }
                if episode == nil, year == nil, let real = tmdb.year {
                    if entry.detail != nil { entry.detail = String(real) }
                    entry.year = real
                }
                fill(&entry, from: tmdb, pictures: pictures)
            }
            if let id = entry.tmdbID, let others = scores["\(entry.lookup.kind.rawValue)|\(id)"] {
                entry.info.scores = others.filter { $0.site != .tmdb || entry.info.scores.isEmpty } + entry.info.scores
            }
            return entry
        }
        let own = Set((try? FileManager.default.contentsOfDirectory(atPath: Artwork.folder.path)) ?? [])
        return Artwork.applied(try chosenArt(), to: Versions.grouped(Extras.apart(Self.withoutSamples(entries))), tmdb: pictures, own: own)
    }

    /// Without the "Sample.mkv" that comes beside some films: a minute of the film, not another one.
    static func withoutSamples(_ entries: [LibraryEntry]) -> [LibraryEntry] {
        func folder(_ path: String) -> String { (path as NSString).deletingLastPathComponent }
        let samples = entries.filter { entry in
            guard entry.size < 300_000_000, entry.path.range(of: "sample", options: .caseInsensitive) != nil else { return false }
            let name = ((entry.path as NSString).lastPathComponent as NSString).deletingPathExtension.lowercased()
            return isSampleFolder(folder(entry.path)) || name.range(of: #"^sample$|^sample[ ._\-]|[ ._\-]sample$"#, options: .regularExpression) != nil
        }
        guard !samples.isEmpty else { return entries }
        var biggest: [String: Int64] = [:]
        for entry in entries {
            let place = "\(entry.driveID)/" + folder(entry.path)
            biggest[place] = max(biggest[place] ?? 0, entry.size)
        }
        let dropped = Set(samples.filter { entry in
            let own = folder(entry.path), film = isSampleFolder(own) ? folder(own) : own
            return biggest["\(entry.driveID)/" + film] ?? 0 > entry.size * 8
        }.map(\.id))
        return entries.filter { !dropped.contains($0.id) }
    }

    private static func isSampleFolder(_ path: String) -> Bool { ["sample", "samples"].contains((path as NSString).lastPathComponent.lowercased()) }

    /// What a file is looked up as: by its own NFO's title, or its name's.
    private static func lookup(_ name: MediaName, title: String?, year: Int?, show: String?) -> TMDB.Lookup {
        name.episode == nil ? TMDB.Lookup(kind: .movie, title: title ?? name.title, year: year ?? name.year, withYear: title == nil && year == nil ? name.withYear : nil)
            : TMDB.Lookup(kind: .tv, title: show ?? name.title, year: name.year, withYear: show == nil ? name.withYear : nil)
    }

    /// When Tunnel reads names better than it did, what the viewer chose for a title follows it to its new
    /// name ("Show Season 1" is "Show" now). A choice made for the new one already stays.
    func matchesFollowNames() throws {
        let chosen = try store.rows("SELECT key, id FROM matches").reduce(into: [String: Int64]()) { $0[$1[0] as! String] = $1[1] as? Int64 ?? 0 }
        let art = try chosenArt()
        guard !chosen.isEmpty || !art.isEmpty else { return }
        let mounted = Dictionary(Volume.all().map { ($0.uuid, $0) }, uniquingKeysWith: { first, _ in first })
        var moves: [String: [String: Int]] = [:] // new key: old keys, and how many files had each
        for r in try store.rows("""
            SELECT i.path, d.name, d.uuid, d.mount, t.title, t.year, t.show_title
            FROM items i JOIN drives d ON d.id = i.drive_id LEFT JOIN details t ON t.item_id = i.id
            """) {
            let uuid = r[2] as! String
            let base = URL(string: uuid).flatMap(ServerAddress.init) != nil ? "/" : mounted[uuid]?.url.path ?? (r[3] as? String ?? "/Volumes/\(r[1] as! String)")
            let place = URL(filePath: (base as NSString).appendingPathComponent(r[0] as! String), directoryHint: .notDirectory)
            func lookup(_ version: Int) -> TMDB.Lookup {
                Self.lookup(MediaName.parse(place, version: version), title: r[4] as? String, year: (r[5] as? Int64).map(Int.init), show: r[6] as? String)
            }
            let now = lookup(MediaName.version)
            for version in MediaName.earlier {
                let before = lookup(version)
                guard before.key != now.key, before.kind == now.kind, chosen[before.key] != nil || art[before.key] != nil else { continue }
                moves[now.key, default: [:]][before.key, default: 0] += 1
                break
            }
        }
        for (new, olds) in moves {
            func most(_ has: (String) -> Bool) -> String? { has(new) ? nil : olds.filter { has($0.key) }.max { ($0.value, $1.key) < ($1.value, $0.key) }?.key }
            for (kind, choice) in most({ art[$0] != nil }).flatMap({ art[$0] }) ?? [:] { try chooseArt(kind, choice, for: [new]) }
            guard let old = most({ chosen[$0] != nil }), let id = chosen[old] else { continue }
            try store.run("INSERT OR REPLACE INTO matches (key, id) VALUES (?, ?)", new, id)
            try store.run("INSERT OR REPLACE INTO tmdb (key, found, json, fetched) SELECT ?, found, json, fetched FROM tmdb WHERE key = ?", new, old)
        }
    }

    /// What TMDB adds where the viewer's own files are silent: their own always win. Where the
    /// viewer chose the title themselves its words win, and only their own pictures stay.
    private func fill(_ entry: inout LibraryEntry, from tmdb: TMDB.Details, pictures: Set<String>) {
        if tmdb.source == nil { entry.tmdbID = tmdb.id }
        if case .chosen(tmdb.id) = entry.match {
            entry.title = tmdb.title
            (entry.year, entry.genres, entry.certification) = (tmdb.year, tmdb.genres, tmdb.certification)
            if entry.episode == nil {
                entry.plot = tmdb.overview
                entry.detail = tmdb.year.map(String.init)
            } else {
                entry.showPlot = tmdb.overview
            }
        }
        func kept(_ kind: String) -> URL? { pictures.contains(TMDB.pictureName(tmdb, kind)) ? TMDB.picture(tmdb, kind) : nil }
        entry.isUnsure = entry.match == .automatic && (tmdb.matcher ?? 0) < MediaName.version
            && !TitleMatch.isExact(entry.lookup.title, entry.lookup.year, tmdb.title, tmdb.year)
        entry.asksForMore = tmdb.source == nil && (TMDB.knowsLess(tmdb, entry.episode == nil ? .movie : .tv) || entry.episode.map { !tmdb.knows(season: $0.season) } ?? false)
        entry.ratingNotes = tmdb.ratingNotes ?? []
        entry.adultsElsewhere = tmdb.forAdults
        if let episode = entry.episode {
            if entry.showPlot == nil { entry.showPlot = tmdb.overview }
            if entry.showPoster == nil { entry.showPoster = kept("poster") }
            if entry.showBackdrop == nil { entry.showBackdrop = kept("backdrop") }
            if entry.year == nil { entry.year = tmdb.year }
            if entry.genres.isEmpty { entry.genres = tmdb.genres }
            if entry.certification == nil { entry.certification = tmdb.certification }
            let number = "\(episode.season)x\(episode.episode)"
            if entry.plot == nil { entry.plot = tmdb.stories?[number] }
            // (One that's on this Mac shows a frame of its own.)
            if entry.thumb == nil, entry.isFar, let path = tmdb.stills?[number] {
                entry.thumb = kept("still-" + number)
                if entry.thumb == nil { entry.still = .init(path: path, name: TMDB.stillName(tmdb, number)) }
            }
            let named = entry.detail.map { $0.contains("  ") } ?? false
            if !named, let name = tmdb.episodes?["\(episode.season)x\(episode.episode)"] {
                entry.detail = "\(episode.code)  \(name)"
            }
        } else {
            if entry.plot == nil { entry.plot = tmdb.overview }
            if entry.poster == nil { entry.poster = kept("poster") }
            if entry.backdrop == nil { entry.backdrop = kept("backdrop") }
            if entry.year == nil { entry.year = tmdb.year }
            if entry.genres.isEmpty { entry.genres = tmdb.genres }
            if entry.certification == nil { entry.certification = tmdb.certification }
            entry.sceneAfterCredits = tmdb.sceneAfterCredits ?? false
            entry.runtime = tmdb.runtime.map { Double($0) * 60 }
        }
    }

    /// Who made it, its series, artwork and TMDB's score: the viewer's own files first, then TMDB. A person
    /// both name keeps the file's words and takes TMDB's photo.
    private static func info(_ own: LocalDetails.Extra, _ tmdb: TMDB.Details?, pictures: Set<String>, file: (Any?) -> URL?) -> TitleInfo {
        var info = TitleInfo()
        func credits(_ mine: [Person], _ theirs: [Person]?) -> [Credit] {
            let theirs = theirs ?? []
            let known = Dictionary(theirs.map { (TMDB.normalized($0.name), $0) }, uniquingKeysWith: { first, _ in first })
            return (mine.isEmpty ? theirs : mine).map { person in
                let same = person.id != nil ? person : known[TMDB.normalized(person.name)]
                var picture = person.id == nil ? file(person.photo) : nil
                if picture == nil, let id = same?.id, pictures.contains(TMDB.photoName(id)) { picture = TMDB.pictures.appendingPathComponent(TMDB.photoName(id)) }
                return Credit(name: person.name, role: person.role, picture: picture, id: same?.id.map { "tmdb-\($0)" } ?? TMDB.normalized(person.name))
            }
        }
        info.directors = credits(own.directors, tmdb?.directors)
        info.cast = credits(own.cast, tmdb?.cast)
        info.series = (own.series ?? tmdb?.collection).map(TitleInfo.seriesName)
        // (When the viewer's own files put it in another series, TMDB's films of its own say nothing about that one.)
        if let theirs = tmdb?.series, let name = info.series, TMDB.normalized(TitleInfo.seriesName(theirs.name)) == TMDB.normalized(name) { info.wholeSeries = theirs }
        info.logo = file(own.logo)
        if info.logo == nil, let tmdb, tmdb.logoPaths != nil, pictures.contains(TMDB.pictureName(tmdb, "logo")) { info.logo = TMDB.picture(tmdb, "logo") }
        if let score = tmdb?.trustedScore ?? own.score { info.scores = [Score(site: .tmdb, hundredths: score * 10)] }
        return info
    }

    /// What the drive-away page says: when the drive was last connected, its size, and where the item is on it.
    func driveFacts(for id: Int64) throws -> (lastSeen: Double, capacity: Int64, path: String)? {
        guard let row = try store.rows("SELECT d.last_seen, d.capacity, i.path FROM items i JOIN drives d ON d.id = i.drive_id WHERE i.id = ?", id).first
        else { return nil }
        return (row[0] as? Double ?? 0, row[1] as? Int64 ?? 0, row[2] as! String)
    }

    /// How to connect to an item's drive again, and its name: nil for one that isn't a network drive.
    func link(for id: Int64) throws -> (link: String, drive: String)? {
        guard let row = try store.rows("SELECT d.link, d.name FROM items i JOIN drives d ON d.id = i.drive_id WHERE i.id = ?", id).first,
              let link = row[0] as? String else { return nil }
        return (link, row[1] as! String)
    }

    // MARK: TMDB (D30)

    /// Everything TMDB found, by lookup key.
    func tmdbFound() throws -> [String: TMDB.Details] {
        var found: [String: TMDB.Details] = [:]
        for row in try store.rows("SELECT key, json FROM tmdb WHERE found = 1") {
            if let json = (row[1] as? String)?.data(using: .utf8), let details = try? JSONDecoder().decode(TMDB.Details.self, from: json) {
                found[row[0] as! String] = details
            }
        }
        return found
    }

    /// When each key was last asked about, whether TMDB knew it, and if not, whether Tunnel thought of what it may
    /// be (since 1.8).
    func tmdbAsked() throws -> [String: (found: Bool, fetched: Double, guessed: Bool)] {
        Dictionary(uniqueKeysWithValues: try store.rows("SELECT key, found, fetched, json IS NOT NULL FROM tmdb").map { row in
            (row[0] as! String, ((row[1] as? Int64 ?? 0) != 0, row[2] as? Double ?? 0, (row[3] as? Int64 ?? 0) != 0))
        })
    }

    /// The titles nobody clearly knew, by lookup key, with what they may be.
    func tmdbMissed() throws -> [String: [TMDB.Candidate]] {
        Dictionary(uniqueKeysWithValues: try store.rows("SELECT key, json FROM tmdb WHERE found = 0").map { row in
            (row[0] as! String, (row[1] as? String).flatMap { try? JSONDecoder().decode([TMDB.Candidate].self, from: Data($0.utf8)) } ?? [])
        })
    }

    /// Keeps what TMDB said (nil: it didn't clearly know this title, which may be one of `guesses`). An answer that
    /// comes after the viewer chose something else is dropped.
    func keepTMDB(_ key: String, _ details: TMDB.Details?, guesses: [TMDB.Candidate] = []) throws {
        switch try matches()[key] ?? .automatic {
        case .automatic: break
        case .chosen(let id): guard details?.id == id, details?.source == nil else { return }
        case .none: return
        }
        try forgetTMDB(key: key, unless: details)
        let json = String(decoding: try details.map { try JSONEncoder().encode($0) } ?? JSONEncoder().encode(guesses), as: UTF8.self)
        try store.run("INSERT OR REPLACE INTO tmdb (key, found, json, fetched) VALUES (?, ?, ?, ?)", key, details != nil, json, now)
    }

    /// The viewer's own choices, by lookup key.
    func matches() throws -> [String: TMDB.Match] {
        Dictionary(uniqueKeysWithValues: try store.rows("SELECT key, id FROM matches").map { row in
            let id = Int(row[1] as? Int64 ?? 0)
            return (row[0] as! String, id == 0 ? .none : .chosen(id))
        })
    }

    /// Remembers the viewer's choice for a title, with what TMDB says about it; or goes back to
    /// matching it automatically. Whatever was known before is forgotten.
    func choose(_ match: TMDB.Match, for key: String, _ details: TMDB.Details? = nil) throws {
        switch match {
        case .automatic: try store.run("DELETE FROM matches WHERE key = ?", key)
        case .chosen(let id): try store.run("INSERT OR REPLACE INTO matches (key, id) VALUES (?, ?)", key, Int64(id))
        case .none: try store.run("INSERT OR REPLACE INTO matches (key, id) VALUES (?, 0)", key)
        }
        try forgetTMDB(key: key, unless: details)
        if let details { try keepTMDB(key, details) }
    }

    /// Forgets what's known under one key, with its pictures unless `new` or another title uses them.
    private func forgetTMDB(key: String, unless new: TMDB.Details?) throws {
        let all = try tmdbFound()
        if let old = all[key] {
            let stillUsed = ([new].compactMap { $0 } + all.filter { $0.key != key }.values).contains { $0.id == old.id && $0.source == old.source }
            if !stillUsed { TMDB.removePictures(of: old) }
        }
        try store.run("DELETE FROM tmdb WHERE key = ?", key)
    }

    /// Forgets what TMDB said before `before` (everything, when nil), with its pictures.
    @discardableResult
    func forgetTMDB(before: Double?) throws -> Int {
        let rows = try store.rows("SELECT json FROM tmdb WHERE found = 1 AND fetched < ?", before ?? Double.greatestFiniteMagnitude)
        for row in rows {
            if let json = (row[0] as? String)?.data(using: .utf8), let details = try? JSONDecoder().decode(TMDB.Details.self, from: json) {
                TMDB.removePictures(of: details)
            }
        }
        // People's photos belong to no one title: they go by their own age (each new title they're in renews them). So do
        // the pictures the viewer chose, which are fetched again.
        for photo in (try? FileManager.default.contentsOfDirectory(at: TMDB.pictures, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
        where photo.lastPathComponent.hasPrefix("person-") || photo.lastPathComponent.hasPrefix("chosen-") {
            let made = (try? photo.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate?.timeIntervalSince1970 ?? 0
            if made < before ?? .greatestFiniteMagnitude { try? FileManager.default.removeItem(at: photo) }
        }
        try store.run("DELETE FROM tmdb WHERE fetched < ?", before ?? Double.greatestFiniteMagnitude)
        return rows.count
    }

    // MARK: Other sites' scores (MDBList.swift)

    /// The scores kept, by "movie|438631"; none older than MDBList allows.
    func scoresKept() throws -> [String: (scores: [Score], fetched: Double)] {
        Dictionary(uniqueKeysWithValues: try store.rows("SELECT key, json, fetched FROM scores WHERE fetched > ?", now - MDBList.keepFor).map { row in
            (row[0] as! String, ((row[1] as? String).flatMap { try? JSONDecoder().decode([Score].self, from: Data($0.utf8)) } ?? [], row[2] as? Double ?? 0))
        })
    }

    func keepScores(_ found: [String: [Score]]) throws {
        try store.run("DELETE FROM scores WHERE fetched < ?", now - MDBList.keepFor)
        for (key, scores) in found {
            try store.run("INSERT OR REPLACE INTO scores (key, json, fetched) VALUES (?, ?, ?)", key, String(decoding: try JSONEncoder().encode(scores), as: UTF8.self), now)
        }
    }

    func forgetScores() throws { try store.run("DELETE FROM scores") }

    /// Forgets the titles nobody knew, so they're asked about again (Try Again, or better matching).
    func forgetMisses() throws { try store.run("DELETE FROM tmdb WHERE found = 0") }

    func drives() throws -> [DriveSummary] {
        let mounted = Dictionary(Volume.all().map { ($0.uuid, $0) }, uniquingKeysWith: { first, _ in first })
        return try store.rows("SELECT id, uuid, name, capacity, link, mount FROM drives ORDER BY name").map { r in
            let id = r[0] as! Int64, name = r[2] as! String
            let volume = mounted[r[1] as! String]
            let kind = SourceKind(uuid: r[1] as! String, mount: volume?.url.path ?? r[5] as? String, link: r[4] as? String)
            let server = kind == .server ? URL(string: r[1] as! String).flatMap(ServerAddress.init) : nil
            let free = kind == .cloud || kind == .server ? nil : volume?.network?.free ?? volume.flatMap { try? $0.url.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]).volumeAvailableCapacityForImportantUsage }
            let folders = try store.rows("SELECT id, path FROM folders WHERE drive_id = ? ORDER BY path", id).map { row in
                let folderID = row[0] as! Int64, path = row[1] as! String
                let count = try store.rows("""
                    SELECT COUNT(*) FROM items WHERE drive_id = ? AND hidden = 0 AND (? = '' OR substr(path, 1, length(?) + 1) = ? || '/')
                    """, id, path, path, path)[0][0] as! Int64
                return FolderSummary(id: folderID, driveID: id, path: path,
                                     name: path.isEmpty ? name : (path as NSString).lastPathComponent,
                                     url: volume?.place(path, isFolder: true), address: server?.url("/" + path), count: Int(count))
            }
            let trouble = server.flatMap { FilmServer.at($0).trouble }
            return DriveSummary(id: id, uuid: r[1] as! String, name: name, connected: volume != nil, free: free, capacity: r[3] as? Int64 ?? 0,
                                kind: kind, url: volume?.url, server: server, wants: trouble?.needsViewer == true ? trouble : nil,
                                folders: folders)
        }
    }
}
