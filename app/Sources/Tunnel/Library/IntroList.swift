// IntroDB's list of where recaps, intros and credits are, made by viewers (D119, D122): for episodes whose
// chapters don't say and whose neighbours don't tell. Only when the viewer has said yes. The whole list is fetched,
// about 2 MB, once a week at most, and looked through on this Mac: nobody is told what's being watched. It's
// known by IMDb's number for a show or film, which comes with TMDB's details, an NFO file or a folder's name.
//
// Its times come from one person each, mostly, and 1 in 15 or so is off by some seconds: they show the Skip button,
// but nothing is ever skipped by itself on their word (PlayerModel).
import Compression
import CryptoKit
import Foundation

@MainActor @Observable
final class IntroList {
    static let shared = IntroList()

    /// What IntroDB's licence asks to be shown.
    nonisolated static let credit = "Contains data from IntroDB (introdb.app), available under the ODbL."
    nonisolated static let website = URL(string: "https://introdb.app")!
    nonisolated private static let place = URL(string: "https://data.introdb.app/latest/")!
    nonisolated private static let name = "segments.csv.gz"
    nonisolated static let keepFor: TimeInterval = 7 * 24 * 3600

    /// What's kept beside the list: which one it is, the day it was made, and when IntroDB was last asked.
    struct Kept: Codable, Equatable, Sendable { var sha256: String; var made: Date?; var asked: Date }

    private(set) var kept: Kept? = IntroList.read()
    private(set) var isFetching = false
    /// The last try failed.
    private(set) var failed = false
    @ObservationIgnored private var triedAt = Date.distantPast
    /// There's another list, or none any more: the films playing look again.
    nonisolated static let changed = Notification.Name("TunnelIntroListChanged")

    /// Shows and films (IMDb's numbers) that played without anybody knowing where their intro is, since Tunnel opened.
    private(set) var gaps = Set<String>()
    func noticedGap(_ imdb: String) { gaps.insert(imdb) }

    /// Whether a title's page asks about it: once, until the viewer answers, and only where it could have helped.
    func asks(about imdb: String?) -> Bool { Preferences.shared.introList == nil && imdb.map(gaps.contains) ?? false }

    /// For Settings: which list is here.
    var state: String {
        if isFetching { return "Fetching…" }
        guard let kept else { return failed ? "Couldn’t be fetched" : "" }
        return "From " + (kept.made ?? kept.asked).formatted(.dateTime.day().month(.abbreviated))
    }

    /// The viewer switched it on or off: off, the list goes too.
    func use(_ yes: Bool) {
        Preferences.shared.introList = yes
        if yes { refresh(asked: true) } else {
            (kept, failed) = (nil, false)
            try? FileManager.default.removeItem(at: Self.folder)
            NotificationCenter.default.post(name: Self.changed, object: nil)
        }
    }

    /// Fetches the list if there's none, or it's a week old. (Again an hour after it failed, or at once when the viewer asks.)
    func refresh(asked: Bool = false) {
        guard Preferences.shared.introList == true, !isFetching, asked || Date().timeIntervalSince(triedAt) > 3600 else { return }
        if let kept, Date().timeIntervalSince(kept.asked) < Self.keepFor, Date() >= kept.asked { return }
        (isFetching, triedAt) = (true, Date())
        let before = kept
        Task {
            let new = await Task.detached(priority: .utility) { try? await Self.fetch(instead: before) }.value
            isFetching = false
            guard Preferences.shared.introList == true else { return use(false) } // (switched off meanwhile)
            failed = new == nil
            guard let new else { return }
            kept = new
            if new.sha256 != before?.sha256 { NotificationCenter.default.post(name: Self.changed, object: nil) }
        }
    }

    // MARK: Fetching

    enum Problem: Error { case unreachable, notTheList }

    /// For the self-test: stands in for IntroDB. (A test copy never asks the real one, unless TUNNEL_INTRODB=real.)
    nonisolated(unsafe) static var standIn: (@Sendable (_ file: String) throws -> Data)?

    nonisolated private static let folder: URL = {
        let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        let tests = ProcessInfo.processInfo.environment["TUNNEL_SELFTEST"] != nil
        return caches.appendingPathComponent("app.tunnel.Tunnel/\(tests ? "IntroDB (tests)\(ViewerMemory.testSpace)" : "IntroDB")", isDirectory: true)
    }()

    nonisolated private static func read() -> Kept? {
        guard FileManager.default.fileExists(atPath: folder.appendingPathComponent(name).path) else { return nil }
        return (try? Data(contentsOf: folder.appendingPathComponent("list.json"))).flatMap { try? JSONDecoder().decode(Kept.self, from: $0) }
    }

    nonisolated private static func get(_ file: String, atMost most: Int) async throws -> Data {
        if let standIn { return try standIn(file) }
        guard !SelfTest.enabled || ProcessInfo.processInfo.environment["TUNNEL_INTRODB"] == "real" else { throw Problem.unreachable }
        var request = URLRequest(url: place.appendingPathComponent(file), cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 30)
        request.allowsConstrainedNetworkAccess = false // (not in Low Data Mode)
        let session = URLSession(configuration: .ephemeral)
        defer { session.finishTasksAndInvalidate() }
        let (data, response) = try await session.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200, data.count <= most else { throw Problem.unreachable }
        return data
    }

    /// Asks which list is the latest, and fetches it unless that's the one here.
    nonisolated private static func fetch(instead before: Kept?) async throws -> Kept {
        struct Manifest: Decodable {
            struct File: Decodable { let name, sha256: String }
            let generated_at: String?
            let files: [File]
        }
        guard let manifest = try? JSONDecoder().decode(Manifest.self, from: try await get("manifest.json", atMost: 1 << 20)),
              let latest = manifest.files.first(where: { $0.name == name })?.sha256.lowercased() else { throw Problem.unreachable }
        let new = Kept(sha256: latest, made: manifest.generated_at.flatMap { try? Date($0, strategy: .iso8601) }, asked: Date())
        if before?.sha256 != latest {
            let list = try await get(name, atMost: 64 << 20)
            guard SHA256.hash(data: list).map({ String(format: "%02x", $0) }).joined() == latest, let text = unpacked(list), Columns(text) != nil else { throw Problem.notTheList }
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try list.write(to: folder.appendingPathComponent(name), options: .atomic)
        }
        try JSONEncoder().encode(new).write(to: folder.appendingPathComponent("list.json"), options: .atomic)
        return new
    }

    // MARK: Looking

    /// What the list says of an episode, or a film.
    struct Times: Equatable, Sendable {
        var recap, intro, credits: ClosedRange<Double>?
        /// Scenes after the credits.
        var scenes: [ClosedRange<Double>] = []

        /// The ones that can be true of a file this long. Times that go past its end were taken from another cut.
        func fitting(_ duration: Double) -> Times? {
            let all = [recap, intro, credits].compactMap { $0 } + scenes
            guard duration > 0, all.allSatisfy({ $0.upperBound < duration + 15 }) else { return nil }
            func usable(_ range: ClosedRange<Double>?, _ length: ClosedRange<Double>, before latest: Double) -> ClosedRange<Double>? {
                range.flatMap { length.contains($0.upperBound - $0.lowerBound) && $0.upperBound < latest ? $0 : nil }
            }
            var times = Times(recap: usable(recap, 5...300, before: duration * 0.4), intro: usable(intro, 5...180, before: duration * 0.5),
                              credits: credits.flatMap { $0.lowerBound > duration * 0.6 && $0.lowerBound < duration - 5 ? $0 : nil })
            if let credits = times.credits { times.scenes = scenes.filter { $0.lowerBound > credits.lowerBound + 5 && $0.upperBound - $0.lowerBound >= 5 } }
            return times == Times() ? nil : times
        }
    }

    /// Looks a title up in the list that's here; nil when there's none, or the title isn't in it. Reads and unpacks
    /// the list (a few hundredths of a second): not on the main thread.
    nonisolated static func times(of imdb: String, season: Int?, episode: Int?) -> Times? {
        guard let list = try? Data(contentsOf: folder.appendingPathComponent(name)), let text = unpacked(list) else { return nil }
        return times(of: imdb, season: season, episode: episode, in: text)
    }

    /// Where the list's columns are, by the names in its first line.
    struct Columns {
        let title, season, episode, kind, from, to: Int

        init?(_ text: Data) {
            guard let end = text.firstIndex(of: UInt8(ascii: "\n")) else { return nil }
            let names = String(decoding: text[text.startIndex..<end], as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines).components(separatedBy: ",")
            guard let title = names.firstIndex(of: "imdb_id"), title == 0, let season = names.firstIndex(of: "season"), let episode = names.firstIndex(of: "episode"),
                  let kind = names.firstIndex(of: "segment"), let from = names.firstIndex(of: "start_ms"), let to = names.firstIndex(of: "end_ms") else { return nil }
            (self.title, self.season, self.episode, self.kind, self.from, self.to) = (title, season, episode, kind, from, to)
        }
    }

    nonisolated static func times(of imdb: String, season: Int?, episode: Int?, in text: Data) -> Times? {
        guard isNumber(imdb), let columns = Columns(text) else { return nil }
        var times = Times(), rest = text[...]
        // (A title's lines aren't sure to stand together, so all of the list is looked through.)
        let start = Data(("\n" + imdb + ",").utf8)
        while let line = rest.range(of: start) {
            let end = rest[line.upperBound...].firstIndex(of: UInt8(ascii: "\n")) ?? rest.endIndex
            let fields = String(decoding: rest[(line.lowerBound + 1)..<end], as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines).components(separatedBy: ",")
            rest = rest[end...]
            guard fields.count > max(columns.season, columns.episode, columns.kind, columns.from, columns.to),
                  Int(fields[columns.season]) == season ?? 0, Int(fields[columns.episode]) == episode ?? 0,
                  let from = Double(fields[columns.from]), let to = Double(fields[columns.to]), from >= 0, to > from else { continue }
            let range = from / 1000...to / 1000
            switch fields[columns.kind] {
            case "recap": times.recap = times.recap ?? range
            case "intro": times.intro = times.intro ?? range
            case "outro": times.credits = times.credits ?? range
            case "post-credits": times.scenes.append(range)
            default: break
            }
        }
        times.scenes.sort { $0.lowerBound < $1.lowerBound }
        return times == Times() ? nil : times
    }

    /// Whether this is one of IMDb's numbers for a title ("tt0903747").
    nonisolated static func isNumber(_ text: String) -> Bool { text.wholeMatch(of: #/tt\d{7,9}/#) != nil }

    /// One in a file's or a folder's name, as some name them: "Northbound (2024) {imdb-tt1234567}".
    nonisolated static func number(in name: String) -> String? {
        name.firstMatch(of: #/(?i)(?:^|[^a-z0-9])(tt\d{7,9})(?!\d)/#).map { $0.1.lowercased() }
    }

    /// The number in a file's place: a film's own name says it best, an episode's may hold the episode's own number.
    nonisolated static func number(inPath place: String, ofEpisode: Bool) -> String? {
        let parts = place.split(separator: "/").suffix(4).map(String.init)
        return (ofEpisode ? parts.dropLast().reversed() + parts.suffix(1) : parts.reversed()).lazy.compactMap(number(in:)).first
    }

    /// A .gz file's contents; nil for one that's damaged, or unpacks to something absurd.
    nonisolated static func unpacked(_ file: Data) -> Data? {
        let bytes = [UInt8](file.prefix(1024)) // (its beginning: sizes and names)
        guard bytes.count > 18, bytes[0] == 0x1f, bytes[1] == 0x8b, bytes[2] == 8 else { return nil }
        var at = 10
        if bytes[3] & 4 != 0 { at += 2 + Int(bytes[10]) + Int(bytes[11]) << 8 }
        for flag in [UInt8(8), 16] where bytes[3] & flag != 0 { // a name, a comment
            guard at < bytes.count, let end = bytes[at...].firstIndex(of: 0) else { return nil }
            at = end + 1
        }
        if bytes[3] & 2 != 0 { at += 2 }
        guard at < file.count - 8 else { return nil }
        var packed = file.dropFirst(at).dropLast(8), text = Data()
        guard let filter = try? InputFilter(.decompress, using: .zlib, readingFrom: { (count: Int) -> Data? in
            guard !packed.isEmpty else { return nil }
            defer { packed = packed.dropFirst(count) }
            return Data(packed.prefix(count))
        }) else { return nil }
        do {
            while let piece = try filter.readData(ofLength: 1 << 20) {
                text.append(piece)
                if text.count > 512 << 20 { return nil }
            }
        } catch { return nil }
        return text.isEmpty ? nil : text
    }
}
