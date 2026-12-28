// The cloud services Tunnel knows by name (D103): what each one's folder on the Mac is called, its Mac app and
// where that comes from. The "Add Films and Shows" page lists them all, whether this Mac has them or not.
import AppKit

struct CloudService: Identifiable, Equatable, Sendable {
    /// How its folder in ~/Library/CloudStorage begins; "" for iCloud Drive, whose folder is elsewhere.
    let folder: String
    let name, maker: String
    let apps: [String]
    /// Where its maker offers the Mac app; for iCloud Drive, the place in System Settings that turns it on.
    let site: URL
    /// How a film comes in, as far as it was tried with the real service: only what's being watched, or all of it
    /// before any of it plays.
    var brings = Bringing.untried
    enum Bringing: Sendable { case pieces, wholeFilms, untried }

    var id: String { name }
    var isICloud: Bool { folder.isEmpty }

    static let all = [
        CloudService(folder: "GoogleDrive", name: "Google Drive", maker: "Google", apps: ["com.google.drivefs"],
                     site: URL(string: "https://www.google.com/drive/download/")!, brings: .pieces),
        CloudService(folder: "OneDrive", name: "OneDrive", maker: "Microsoft", apps: ["com.microsoft.OneDrive", "com.microsoft.OneDrive-mac"],
                     site: URL(string: "https://www.microsoft.com/microsoft-365/onedrive/download")!, brings: .wholeFilms),
        CloudService(folder: "Dropbox", name: "Dropbox", maker: "Dropbox", apps: ["com.getdropbox.dropbox"],
                     site: URL(string: "https://www.dropbox.com/install")!, brings: .pieces),
        CloudService(folder: "", name: "iCloud Drive", maker: "Apple", apps: [],
                     site: URL(string: "x-apple.systempreferences:com.apple.systempreferences.AppleIDSettings")!),
        CloudService(folder: "Box", name: "Box", maker: "Box", apps: ["com.box.desktop"],
                     site: URL(string: "https://www.box.com/resources/downloads")!),
        CloudService(folder: "ProtonDrive", name: "Proton Drive", maker: "Proton", apps: ["ch.protonmail.drive"],
                     site: URL(string: "https://proton.me/drive/download")!),
    ]

    static func named(_ name: String) -> CloudService? { all.first { $0.name == name } }

    /// Its app, if this Mac has it.
    var app: URL? {
        if let pretend = Self.standIns { return pretend[name] }
        return apps.lazy.compactMap { NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0) }.first
    }
    /// Its folder in the home folder, where that's a folder of its own and not only a shortcut to the one macOS keeps.
    var plainFolder: URL? {
        let url = URL(filePath: NSHomeDirectory(), directoryHint: .isDirectory).appending(path: name, directoryHint: .isDirectory)
        var info = stat()
        return Self.standIns == nil && !isICloud && lstat(url.path, &info) == 0 && info.st_mode & S_IFMT == S_IFDIR ? url : nil
    }
    /// For self-tests, in place of the apps this Mac has.
    nonisolated(unsafe) static var standIns: [String: URL]? = CloudDrive.isPretend ? [:] : nil

    /// Its own app's picture, as the Dock shows it; for iCloud Drive, macOS's. Nothing is fetched or kept: with a new
    /// version of the app the picture is new too. nil when this Mac doesn't have it.
    @MainActor var picture: NSImage? {
        guard let path = isICloud ? Self.iCloudApp : app?.path, FileManager.default.fileExists(atPath: path) else { return nil }
        return NSWorkspace.shared.icon(forFile: path)
    }
    private static let iCloudApp = "/System/Library/CoreServices/Finder.app/Contents/Applications/iCloud Drive.app"
}
