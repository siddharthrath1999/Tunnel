// Prototype 6: playing from a drive that can disappear. The player remembers
// which drive the file is on (by the drive's ID, which survives renaming), lets
// go of the file when the drive is being ejected, pauses with the drive's name
// when it is unplugged, and carries on when the same drive comes back.
import DiskArbitration
import Foundation

/// The drive a file lives on, as far as the player needs to know.
struct Drive {
    let uuid: String
    let name: String
    let volumeURL: URL
    /// The file's path inside the drive, for when the drive comes back under another name.
    let relativePath: String
    /// Finds the file again if it moved within the drive (APFS and Mac OS Extended only).
    let bookmark: Data?

    /// nil for files on the startup disk and on drives without an ID.
    init?(path: String) {
        let url = URL(fileURLWithPath: path).standardizedFileURL.resolvingSymlinksInPath()
        guard let values = try? url.resourceValues(forKeys: [.volumeUUIDStringKey, .volumeNameKey, .volumeURLKey, .volumeIsInternalKey]),
              values.volumeIsInternal != true,
              let uuid = values.volumeUUIDString, let volume = values.volume else { return nil }
        self.uuid = uuid
        name = values.volumeName ?? volume.lastPathComponent
        volumeURL = volume.standardizedFileURL
        relativePath = String(url.path.dropFirst(volumeURL.path.count)).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        bookmark = try? url.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil)
    }

    /// Whether a drive with this ID is mounted right now.
    var isConnected: Bool {
        let volumes = FileManager.default.mountedVolumeURLs(includingResourceValuesForKeys: [.volumeUUIDStringKey], options: []) ?? []
        return volumes.contains { (try? $0.resourceValues(forKeys: [.volumeUUIDStringKey]))?.volumeUUIDString == uuid }
    }

    /// Whether `volume` is this drive.
    func isSameDrive(as volume: URL) -> Bool {
        (try? volume.resourceValues(forKeys: [.volumeUUIDStringKey]))?.volumeUUIDString == uuid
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
final class DriveWatcher {
    private let session: DASession
    private let queue = DispatchQueue(label: "app.tunnel.p1.drives")
    private let mounted: (URL) -> Void
    private let unmounting: (URL) -> Void

    init?(mounted: @escaping (URL) -> Void, unmounting: @escaping (URL) -> Void) {
        guard let session = DASessionCreate(kCFAllocatorDefault) else { return nil }
        self.session = session
        self.mounted = mounted
        self.unmounting = unmounting
        let context = Unmanaged.passUnretained(self).toOpaque()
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

    deinit { DASessionSetDispatchQueue(session, nil) }

    private static func volumePath(_ disk: DADisk) -> URL? {
        guard let description = DADiskCopyDescription(disk) as? [CFString: Any],
              let value = description[kDADiskDescriptionVolumePathKey] else { return nil }
        return (value as! CFURL) as URL
    }
}
