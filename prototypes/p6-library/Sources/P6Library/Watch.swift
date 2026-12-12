// Noticing drives as they come, go and get renamed, through Disk Arbitration.
import DiskArbitration
import Foundation

final class DriveWatcher {
    private let session: DASession
    private let changed: (URL?) -> Void

    /// Calls `changed` on `queue` with a drive's new mount point whenever one is
    /// mounted, unmounted (nil) or renamed.
    init?(queue: DispatchQueue, changed: @escaping (URL?) -> Void) {
        guard let session = DASessionCreate(kCFAllocatorDefault) else { return nil }
        self.session = session
        self.changed = changed
        DARegisterDiskDescriptionChangedCallback(session, nil, [kDADiskDescriptionVolumePathKey] as CFArray, { disk, _, context in
            guard let context else { return }
            let description = DADiskCopyDescription(disk) as? [CFString: Any]
            let path = description?[kDADiskDescriptionVolumePathKey].map { ($0 as! CFURL) as URL }
            Unmanaged<DriveWatcher>.fromOpaque(context).takeUnretainedValue().changed(path)
        }, Unmanaged.passUnretained(self).toOpaque())
        DASessionSetDispatchQueue(session, queue) // after registering, so nothing is missed
    }

    func stop() { DASessionSetDispatchQueue(session, nil) }

    deinit { stop() }
}
