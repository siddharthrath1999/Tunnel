// Prototype 6: playing from a drive that can disappear. The player remembers
// which drive the file is on (by the drive's ID, which survives renaming), lets
// go of the file when the drive is being ejected, pauses with the drive's name
// when it is unplugged, and carries on when the same drive comes back.
import AppKit
import DiskArbitration
import Foundation

/// The drive a file lives on, as far as the player needs to know.
struct Drive {
    /// Its ID, or a network drive's address.
    let uuid: String
    let name: String
    let volumeURL: URL
    /// The file's path inside the drive, for when the drive comes back under another name.
    let relativePath: String
    /// Finds the file again if it moved within the drive (APFS and Mac OS Extended only).
    let bookmark: Data?
    /// Set for a network drive.
    let network: NetworkDrive?
    /// Set for a film in a cloud folder that isn't on this Mac: it comes in as it plays.
    var cloud: CloudDrive?
    /// A film at the end of a web link: `name` is its server. It's never lost, only slow to answer.
    var isWeb = false
    /// Its bytes come over a network, and may keep the film waiting: it's read well ahead.
    var readsAhead: Bool { network != nil || cloud != nil || isWeb }
    /// It comes in from the internet as it plays: only what the viewer watches is read.
    var isFromAfar: Bool { cloud != nil || isWeb }
}

extension Drive {
    /// nil for files on the startup disk and on drives without an ID.
    init?(path: String) {
        if WebLink.isLink(path) {
            let host = URL(string: path)?.host() ?? "The server"
            self.init(uuid: "web:" + host, name: host, volumeURL: URL(filePath: "/"), relativePath: "", bookmark: nil, network: nil, isWeb: true)
            return
        }
        if let network = NetworkDrive.holding(path) { self.init(path: path, on: network); return }
        let url = URL(fileURLWithPath: path).standardizedFileURL.resolvingSymlinksInPath()
        if let network = NetworkDrive.holding(url.path) { self.init(path: url.path, on: network); return } // through a shortcut
        if let cloud = CloudFile.cloud(of: url.path) {
            let path = NetworkDrive.plain(url.path), inside = path.hasPrefix(cloud.path + "/") ? String(path.dropFirst(cloud.path.count + 1)) : nil
            self.init(uuid: cloud.address, name: cloud.name, volumeURL: inside == nil ? URL(filePath: "/") : cloud.url,
                      relativePath: inside ?? String(path.dropFirst()), bookmark: nil, network: nil, cloud: cloud)
            return
        }
        guard let values = try? url.resourceValues(forKeys: [.volumeUUIDStringKey, .volumeNameKey, .volumeURLKey, .volumeIsInternalKey]),
              values.volumeIsInternal != true,
              let uuid = values.volumeUUIDString, let volume = values.volume else { return nil }
        let volumeURL = volume.standardizedFileURL
        self.init(uuid: uuid, name: values.volumeName ?? volume.lastPathComponent, volumeURL: volumeURL,
                  relativePath: String(url.path.dropFirst(volumeURL.path.count)).trimmingCharacters(in: CharacterSet(charactersIn: "/")),
                  bookmark: try? url.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil), network: nil)
    }

    private init(path: String, on network: NetworkDrive) {
        let inside = String(NetworkDrive.plain(path).dropFirst(network.path.count)).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        self.init(uuid: network.address, name: network.name, volumeURL: network.url, relativePath: inside, bookmark: nil, network: network)
    }

    /// Whether a drive with this ID is mounted right now.
    var isConnected: Bool {
        if let network { return network.isConnected }
        if let cloud { return cloud.isHere }
        if isWeb { return true }
        return (FileManager.default.mountedVolumeURLs(includingResourceValuesForKeys: nil, options: []) ?? []).contains(where: isSameDrive)
    }

    /// Whether `volume` is this drive.
    func isSameDrive(as volume: URL) -> Bool {
        if isWeb { return false }
        if let other = NetworkDrive.holding(volume.path) { return other.address == uuid } // (never asked: it may not answer)
        if cloud != nil { return volumeURL.path == volume.path }
        return network == nil && (try? volume.resourceValues(forKeys: [.volumeUUIDStringKey]))?.volumeUUIDString == uuid
    }

    /// Where the file is now that its drive is mounted at `volume`: found by
    /// bookmark if it moved, otherwise at the same place inside the drive.
    func locate(onVolume volume: URL) -> String? {
        guard isSameDrive(as: volume) else { return nil }
        if let bookmark {
            var stale = false
            if let url = try? URL(resolvingBookmarkData: bookmark, options: [.withoutUI, .withoutMounting], relativeTo: nil, bookmarkDataIsStale: &stale),
               url.path.hasPrefix(volume.standardizedFileURL.path + "/"), FileManager.default.fileExists(atPath: url.path) {
                return url.path
            }
        }
        let candidate = volume.appendingPathComponent(relativePath).path
        return FileManager.default.fileExists(atPath: candidate) ? candidate : nil
    }
}

/// "1:05.3" for 65.3 seconds.
func clockText(_ seconds: Double) -> String {
    String(format: "%d:%04.1f", Int(seconds) / 60, seconds.truncatingRemainder(dividingBy: 60))
}

/// Watches drives through Disk Arbitration: tells the player when a drive is
/// mounted (or renamed) and, before any drive is unmounted, gives it the chance
/// to close files on it, so a normal eject works while a film is playing.
/// A network drive only comes and goes: `gone` says one did.
final class DriveWatcher {
    /// What Disk Arbitration's messages reach. It outlives the watcher by as long as one may still be on
    /// its way: the first comes as soon as the watching begins, and a film can be closed that very moment.
    private final class Listener {
        let mounted: (URL) -> Void
        let unmounting: (URL) -> Void
        let gone: () -> Void
        /// Network drives connected when the watching began: macOS announces them too.
        var already = Set(NetworkDrive.all().map(\.path)) // on `queue`

        init(mounted: @escaping (URL) -> Void, unmounting: @escaping (URL) -> Void, gone: @escaping () -> Void) {
            self.mounted = mounted
            self.unmounting = unmounting
            self.gone = gone
        }

        static func at(_ context: UnsafeMutableRawPointer) -> Listener { Unmanaged.fromOpaque(context).takeUnretainedValue() }
    }

    private let session: DASession
    private let queue = DispatchQueue(label: "app.tunnel.p1.drives")
    private let listener: Unmanaged<Listener>
    private var ejecting: NSObjectProtocol?

    init?(mounted: @escaping (URL) -> Void, unmounting: @escaping (URL) -> Void, gone: @escaping () -> Void = {}) {
        guard let session = DASessionCreate(kCFAllocatorDefault) else { return nil }
        self.session = session
        listener = .passRetained(Listener(mounted: mounted, unmounting: unmounting, gone: gone))
        let context = listener.toOpaque()
        let network = [kDADiskDescriptionVolumeNetworkKey: kCFBooleanTrue] as CFDictionary
        DARegisterDiskAppearedCallback(session, network, { disk, context in
            guard let context, let path = DriveWatcher.volumePath(disk) else { return }
            let listener = Listener.at(context)
            if listener.already.remove(NetworkDrive.plain(path.path)) == nil { listener.mounted(path) }
        }, context)
        DARegisterDiskDisappearedCallback(session, network, { _, context in
            guard let context else { return }
            Listener.at(context).gone()
        }, context)
        // (Ejected in Finder: Disk Arbitration doesn't ask about network drives.)
        ejecting = NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.willUnmountNotification, object: nil, queue: nil) { note in
            guard let path = note.userInfo?[NSWorkspace.volumeURLUserInfoKey] as? URL, NetworkDrive.holding(path.path) != nil else { return }
            unmounting(path)
        }
        DARegisterDiskDescriptionChangedCallback(session, nil, [kDADiskDescriptionVolumePathKey] as CFArray, { disk, _, context in
            guard let context, let path = DriveWatcher.volumePath(disk) else { return }
            Listener.at(context).mounted(path)
        }, context)
        DARegisterDiskUnmountApprovalCallback(session, nil, { disk, context in
            if let context, let path = DriveWatcher.volumePath(disk) { Listener.at(context).unmounting(path) }
            return nil // never block an eject
        }, context)
        DASessionSetDispatchQueue(session, queue) // after registering, so nothing is missed
    }

    deinit {
        if let ejecting { NSWorkspace.shared.notificationCenter.removeObserver(ejecting) }
        DASessionSetDispatchQueue(session, nil) // no more messages, but for one already on `queue`: let go after it
        nonisolated(unsafe) let session = session, listener = listener
        queue.async {
            withExtendedLifetime(session) {}
            listener.release()
        }
    }

    private static func volumePath(_ disk: DADisk) -> URL? {
        guard let description = DADiskCopyDescription(disk) as? [CFString: Any],
              let value = description[kDADiskDescriptionVolumePathKey] else { return nil }
        return (value as! CFURL) as URL
    }
}
