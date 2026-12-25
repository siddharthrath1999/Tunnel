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
    var isNetwork: Bool { network != nil }
}

extension Drive {
    /// nil for files on the startup disk and on drives without an ID.
    init?(path: String) {
        if let network = NetworkDrive.holding(path) { self.init(path: path, on: network); return }
        let url = URL(fileURLWithPath: path).standardizedFileURL.resolvingSymlinksInPath()
        if let network = NetworkDrive.holding(url.path) { self.init(path: url.path, on: network); return } // through a shortcut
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
        return (FileManager.default.mountedVolumeURLs(includingResourceValuesForKeys: nil, options: []) ?? []).contains(where: isSameDrive)
    }

    /// Whether `volume` is this drive.
    func isSameDrive(as volume: URL) -> Bool {
        if let other = NetworkDrive.holding(volume.path) { return other.address == uuid } // (never asked: it may not answer)
        return !isNetwork && (try? volume.resourceValues(forKeys: [.volumeUUIDStringKey]))?.volumeUUIDString == uuid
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
    private let session: DASession
    private let queue = DispatchQueue(label: "app.tunnel.p1.drives")
    private let mounted: (URL) -> Void
    private let unmounting: (URL) -> Void
    private let gone: () -> Void
    /// Network drives connected when the watching began: macOS announces them too.
    private var already = Set(NetworkDrive.all().map(\.path)) // on `queue`
    private var ejecting: NSObjectProtocol?

    init?(mounted: @escaping (URL) -> Void, unmounting: @escaping (URL) -> Void, gone: @escaping () -> Void = {}) {
        guard let session = DASessionCreate(kCFAllocatorDefault) else { return nil }
        self.session = session
        self.mounted = mounted
        self.unmounting = unmounting
        self.gone = gone
        let context = Unmanaged.passUnretained(self).toOpaque()
        let network = [kDADiskDescriptionVolumeNetworkKey: kCFBooleanTrue] as CFDictionary
        DARegisterDiskAppearedCallback(session, network, { disk, context in
            guard let context, let path = DriveWatcher.volumePath(disk) else { return }
            let watcher = Unmanaged<DriveWatcher>.fromOpaque(context).takeUnretainedValue()
            if watcher.already.remove(NetworkDrive.plain(path.path)) == nil { watcher.mounted(path) }
        }, context)
        DARegisterDiskDisappearedCallback(session, network, { _, context in
            guard let context else { return }
            Unmanaged<DriveWatcher>.fromOpaque(context).takeUnretainedValue().gone()
        }, context)
        // (Ejected in Finder: Disk Arbitration doesn't ask about network drives.)
        ejecting = NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.willUnmountNotification, object: nil, queue: nil) { [weak self] note in
            guard let path = note.userInfo?[NSWorkspace.volumeURLUserInfoKey] as? URL, NetworkDrive.holding(path.path) != nil else { return }
            self?.unmounting(path)
        }
        DARegisterDiskDescriptionChangedCallback(session, nil, [kDADiskDescriptionVolumePathKey] as CFArray, { disk, _, context in
            guard let context, let path = DriveWatcher.volumePath(disk) else { return }
            Unmanaged<DriveWatcher>.fromOpaque(context).takeUnretainedValue().mounted(path)
        }, context)
        DARegisterDiskUnmountApprovalCallback(session, nil, { disk, context in
            if let context, let path = DriveWatcher.volumePath(disk) {
                Unmanaged<DriveWatcher>.fromOpaque(context).takeUnretainedValue().unmounting(path)
            }
            return nil // never block an eject
        }, context)
        DASessionSetDispatchQueue(session, queue) // after registering, so nothing is missed
    }

    deinit {
        DASessionSetDispatchQueue(session, nil)
        if let ejecting { NSWorkspace.shared.notificationCenter.removeObserver(ejecting) }
    }

    private static func volumePath(_ disk: DADisk) -> URL? {
        guard let description = DADiskCopyDescription(disk) as? [CFString: Any],
              let value = description[kDADiskDescriptionVolumePathKey] else { return nil }
        return (value as! CFURL) as URL
    }
}
