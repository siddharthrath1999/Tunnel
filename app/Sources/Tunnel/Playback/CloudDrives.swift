// Films in the cloud (D88): Google Drive, OneDrive, Dropbox, iCloud Drive and others keep a folder on
// this Mac that shows every file, though most aren't really here: macOS has the service's own app bring
// one in when something reads it. So Tunnel needs no account and no key. It knows such a folder by its
// place, looks at names and sizes only, and never reads a film that isn't here unless the viewer plays it.
import AppKit

/// A cloud service's folder on this Mac.
struct CloudDrive: Equatable, Sendable {
    /// "/Users/anna/Library/CloudStorage/GoogleDrive-anna@example.com".
    let path: String
    /// "cloud:GoogleDrive-anna@example.com": how the library knows it.
    let address: String
    /// "Google Drive".
    let service: String
    /// Whose it is, when the folder says so: "anna", or a company's name.
    let account: String?

    /// Where macOS keeps these folders, and iCloud Drive's own. (A self-test has pretend ones.)
    private static let pretend = SelfTest.enabled ? ProcessInfo.processInfo.environment["TUNNEL_CLOUD"].map(NetworkDrive.plain) : nil
    static let storage = pretend ?? NSHomeDirectory() + "/Library/CloudStorage"
    static let iCloud = pretend.map { $0 + "/iCloud" } ?? NSHomeDirectory() + "/Library/Mobile Documents/com~apple~CloudDocs"

    static let isPretend = pretend != nil

    /// The cloud folder a path leads into, going by its words alone.
    static func holding(_ path: String) -> CloudDrive? {
        let path = NetworkDrive.plain(path)
        if path == iCloud || path.hasPrefix(iCloud + "/") {
            return CloudDrive(path: iCloud, address: "cloud:iCloud", service: "iCloud Drive", account: nil)
        }
        guard path.hasPrefix(storage + "/") else { return nil }
        let folder = String(path.dropFirst(storage.count + 1).prefix { $0 != "/" })
        guard !folder.isEmpty, !folder.hasPrefix(".") else { return nil }
        let named = folder.prefix { $0 != "-" }, rest = folder.dropFirst(named.count + 1)
        let service = CloudService.all.first { $0.folder == named }?.name ?? String(named)
        // "anna@example.com" is anna; "Personal" and "Box-Box" say nothing.
        let account = rest.replacingOccurrences(of: "SharedLibraries-", with: "").split(separator: "@").first.map(String.init)
        return CloudDrive(path: storage + "/" + folder, address: "cloud:" + folder, service: service,
                          account: account.flatMap { ["Personal", service].contains($0) ? nil : $0 })
    }

    /// "Google Drive"; with whose it is when the library has two of them.
    var name: String {
        let twins = Self.lock.withLock { Self.used.values.contains { $0.service == service && $0.address != address } }
        return twins ? account.map { "\(service) (\($0))" } ?? service : service
    }

    var url: URL { URL(filePath: path, directoryHint: .isDirectory) }
    /// (Apple's own cloud is for iCloud only.)
    var symbol: String { Self.symbol(service) }
    static func symbol(_ name: String) -> String { name.hasPrefix("iCloud") ? "icloud" : "cloud" }

    /// Whether its files can be seen. A service whose app is closed may take them all away (Google Drive
    /// does), and brings them back when it's opened.
    var isHere: Bool {
        guard let folder = opendir(path) else { return false }
        defer { closedir(folder) }
        while let entry = readdir(folder) {
            if entry.pointee.d_name.0 != UInt8(ascii: ".") { return true }
        }
        return false
    }

    /// A self-test's pretend app, run in place of the real one.
    nonisolated(unsafe) static var standIn: (() -> Void)?

    /// Opens the service's app, leaving Tunnel in front.
    @MainActor func openApp() {
        if let open = Self.standIn { return open() }
        guard let app else { return }
        let quietly = NSWorkspace.OpenConfiguration()
        quietly.activates = false
        NSWorkspace.shared.openApplication(at: app, configuration: quietly)
    }

    /// The service's app, if this Mac has it.
    var app: URL? {
        if Self.pretend != nil { return Self.standIn == nil ? nil : url }
        return CloudService.named(service)?.app
    }

    /// "Google Drive isn’t open": why its films can't play now.
    var notHere: String { Self.notHere(service: service, name: name) }
    static func notHere(service: String, name: String) -> String { service == "iCloud Drive" ? "iCloud Drive isn’t on" : "\(name) isn’t open" }

    static func isServiceApp(_ bundle: String?) -> Bool { bundle.map { id in CloudService.all.contains { $0.apps.contains(id) } } ?? false }

    // MARK: The library's own

    // (macOS asks the viewer before an app first looks into one of these folders, so Tunnel looks only
    // into those the library has.)
    private static let lock = NSLock()
    private nonisolated(unsafe) static var used: [String: CloudDrive] = [:]

    static func use(_ drive: CloudDrive) { lock.withLock { used[drive.address] = drive } }
    static func forget(_ address: String) { lock.withLock { used[address] = nil } }
    /// The library's cloud folders whose files can be seen now.
    static func inUse() -> [CloudDrive] { lock.withLock { Array(used.values) }.filter(\.isHere) }

    /// The cloud folders on this Mac, for the viewer to add from (nothing in them is looked at).
    static func onThisMac() -> [CloudDrive] {
        let folders = ((try? FileManager.default.contentsOfDirectory(atPath: storage)) ?? []).sorted()
        let found = folders.compactMap { holding(storage + "/" + $0) }.filter { $0.address != "cloud:iCloud" && isFolder($0.path) }
        return found + (isFolder(iCloud) ? [holding(iCloud)].compactMap { $0 } : [])
    }

    private static func isFolder(_ path: String) -> Bool {
        var info = stat()
        return stat(path, &info) == 0 && info.st_mode & S_IFMT == S_IFDIR
    }

    /// Goes through a folder's list of files, and the folders inside: a service brings in each list the
    /// first time it's asked for, which can take a while. Not on the main thread or the library's queue.
    static func list(_ folder: URL) {
        let walker = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles, .skipsPackageDescendants])
        while walker?.nextObject() != nil {}
    }
}

/// Files that a cloud folder shows, though what's in them isn't on this Mac.
enum CloudFile {
    /// Whether reading it would bring it down from the internet. (Asking doesn't.)
    static func isAway(_ path: String) -> Bool {
        NetworkDrive.holding(path) == nil && isAwayHere(path) // (a network drive is never asked: it may not answer)
    }

    /// The cloud a file has to come from: iCloud, for one in no cloud folder (macOS can keep the Desktop and
    /// Documents folders there).
    static func cloud(of path: String) -> CloudDrive? { isAway(path) ? CloudDrive.holding(path) ?? CloudDrive.holding(CloudDrive.iCloud) : nil }

    /// The same for a file known not to be on a network drive.
    static func isAwayHere(_ path: String) -> Bool {
        var info = stat()
        guard stat(path, &info) == 0 else { return false }
        if SelfTest.enabled, getxattr(path, "app.tunnel.pretend-away", nil, 0, 0, 0) >= 0 { return true }
        return info.st_flags & UInt32(SF_DATALESS) != 0
    }

    /// How much of a file is on this Mac, in bytes. A film played from the cloud leaves what was played.
    static func here(_ path: String) -> Int64 {
        var info = stat()
        return stat(path, &info) == 0 ? Int64(info.st_blocks) * 512 : 0
    }

    /// Why a service that brings whole films can't bring this one: it doesn't fit, with a little left for the Mac.
    /// `free` is what macOS can make room for (copies of cloud files it may let go of count as free).
    static func trouble(bringing size: Int64, with service: CloudService?, free: Int64? = nil) -> PlayerError? {
        guard let service, service.brings == .wholeFilms,
              let free = free ?? (try? URL(filePath: CloudDrive.storage).resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]).volumeAvailableCapacityForImportantUsage) ?? nil,
              size + 1_000_000_000 > free else { return nil }
        return .noRoom(service: service.name, size: size, free: free)
    }

    /// Runs `work` with macOS told not to bring anything down for this thread: a read of a file that
    /// isn't here fails at once.
    static func leavingAway<T>(_ work: () throws -> T) rethrows -> T {
        let before = getiopolicy_np(IOPOL_TYPE_VFS_MATERIALIZE_DATALESS_FILES, IOPOL_SCOPE_THREAD)
        setiopolicy_np(IOPOL_TYPE_VFS_MATERIALIZE_DATALESS_FILES, IOPOL_SCOPE_THREAD, IOPOL_MATERIALIZE_DATALESS_FILES_OFF)
        defer { setiopolicy_np(IOPOL_TYPE_VFS_MATERIALIZE_DATALESS_FILES, IOPOL_SCOPE_THREAD, max(before, 0)) }
        return try work()
    }

    /// The viewer's own notes and posters beside their films are small: those are brought in, a few at a time.
    private static let small = 20 << 20
    private static let bringing: OperationQueue = {
        let queue = OperationQueue()
        queue.maxConcurrentOperationCount = 4
        queue.qualityOfService = .utility
        return queue
    }()

    /// Reads a small file through, so that it's here. Calls back, on a thread of its own, with whether it is.
    static func bring(_ path: String, then done: @escaping @Sendable (Bool) -> Void) {
        bringing.addOperation {
            NetworkReading.giveWay() // the film playing comes first
            let size = (try? FileManager.default.attributesOfItem(atPath: path)[.size] as? Int) ?? nil
            let here = size.map { $0 <= small } == true && FileManager.default.contents(atPath: path) != nil
            if here, SelfTest.enabled { removexattr(path, "app.tunnel.pretend-away", 0) }
            done(here)
        }
    }

    static func bring(_ path: String) async -> Bool {
        await withCheckedContinuation { continuation in bring(path) { continuation.resume(returning: $0) } }
    }
}

/// How far a service is with bringing a whole film to this Mac, as macOS tells it (Finder's little circle goes by
/// the same). A service that brings pieces says nothing worth showing: each is here in a moment.
@MainActor
final class FilmComingIn {
    private var token: Any?
    private var progress: Progress?
    private var clock: Timer?
    private var ticks = 0

    init(_ film: URL, tell: @escaping @MainActor (Double) -> Void) {
        token = Progress.addSubscriber(forFileURL: film) { [weak self] progress in
            DispatchQueue.main.async { MainActor.assumeIsolated { self?.follow(progress) } }
            return { DispatchQueue.main.async { MainActor.assumeIsolated { self?.follow(nil) } } }
        }
        clock = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, let progress = self.progress, progress.totalUnitCount > 0 else { return }
                self.ticks += 1
                if self.ticks > 1 { tell(min(max(progress.fractionCompleted, 0), 1)) }
            }
        }
    }

    private func follow(_ progress: Progress?) { (self.progress, ticks) = (progress, 0) }

    func stop() {
        token.map(Progress.removeSubscriber)
        clock?.invalidate()
        (token, clock, progress) = (nil, nil, nil)
    }
}

// MARK: In the library's words

extension DriveSummary {
    var symbol: String {
        switch kind {
        case .cloud: CloudDrive.symbol(name)
        case .server: wants == nil ? "server.rack" : "lock"
        case .network where connected: "externaldrive.connected.to.line.below"
        case .thisMac: "internaldrive"
        default: connected ? "externaldrive" : "externaldrive.badge.xmark"
        }
    }

    /// "Google Drive isn’t open", "“nas.local” isn’t answering", "“Films 2026” not connected".
    var notHere: String { kind.notHere(name) }
}

extension SourceKind {
    func notHere(_ name: String) -> String {
        switch self {
        case .cloud: CloudDrive.notHere(service: name, name: name)
        case .server: "“\(name)” isn’t answering"
        default: "“\(name)” not connected"
        }
    }
}

extension LibraryEntry {
    /// "“Films 2026” not connected", or "Google Drive isn’t open".
    var notHere: String { kind.notHere(drive) }

    /// "On “Films 2026”", "In Google Drive", or "In Google Drive, not on this Mac yet".
    var place: String {
        if isAway { return "In \(kind == .cloud ? drive : "iCloud Drive"), not on this Mac yet" }
        return kind == .cloud ? "In \(drive)" : "On “\(drive)”"
    }
}
