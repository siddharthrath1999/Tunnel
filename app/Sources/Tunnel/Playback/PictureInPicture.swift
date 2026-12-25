// Picture in picture (prototype 3). Apple's public API for custom players
// takes the sample-buffer display layer itself as its content source, so the
// window shows exactly what Tunnel enqueues: no other layer comes along.
import AVFoundation
import AVKit

final class PictureInPicture: NSObject, AVPictureInPictureControllerDelegate,
    AVPictureInPictureSampleBufferPlaybackDelegate {
    private let session: Session
    private var controller: AVPictureInPictureController?
    private var possible: NSKeyValueObservation?
    /// Called on the main thread when picture in picture starts (true) or stops (false).
    var onChange: ((Bool) -> Void)?

    init(session: Session) {
        self.session = session
        super.init()
        guard AVPictureInPictureController.isPictureInPictureSupported() else {
            log("picture in picture: not supported on this Mac")
            return
        }
        let source = AVPictureInPictureController.ContentSource(
            sampleBufferDisplayLayer: session.displayLayer, playbackDelegate: self)
        let controller = AVPictureInPictureController(contentSource: source)
        controller.delegate = self
        possible = controller.observe(\.isPictureInPicturePossible, options: [.new]) { c, _ in
            log("picture in picture possible: \(c.isPictureInPicturePossible)")
        }
        self.controller = controller
    }

    /// The film's window closed, or its session was replaced. macOS's controller and this object hold
    /// each other, so without this they'd keep the session, and the film's file open, for good.
    func close() {
        possible?.invalidate()
        possible = nil
        defer { onChange = nil }
        guard let controller else { return }
        if controller.isPictureInPictureActive {
            controller.stopPictureInPicture()
            onChange?(false)
        }
        controller.delegate = nil
        controller.contentSource = nil
        self.controller = nil
    }

    var isActive: Bool { controller?.isPictureInPictureActive ?? false }

    func toggle() {
        guard let controller else { return }
        if controller.isPictureInPictureActive {
            controller.stopPictureInPicture()
        } else {
            controller.startPictureInPicture()
        }
    }

    /// Tells the system the play state or time range changed.
    func invalidate() { controller?.invalidatePlaybackState() }

    // MARK: Playback, driven by the picture-in-picture window's controls

    func pictureInPictureController(_ c: AVPictureInPictureController, setPlaying playing: Bool) {
        session.setPlaying(playing)
    }

    func pictureInPictureControllerTimeRangeForPlayback(_ c: AVPictureInPictureController) -> CMTimeRange {
        CMTimeRange(start: session.startTime, duration: CMTime(seconds: session.duration, preferredTimescale: 600))
    }

    func pictureInPictureControllerIsPlaybackPaused(_ c: AVPictureInPictureController) -> Bool {
        !session.isPlaying
    }

    func pictureInPictureController(_ c: AVPictureInPictureController,
                                    didTransitionToRenderSize size: CMVideoDimensions) {
        log("picture in picture window: \(size.width)x\(size.height) px")
    }

    func pictureInPictureController(_ c: AVPictureInPictureController, skipByInterval interval: CMTime,
                                    completion: @escaping () -> Void) {
        session.seek(to: session.currentTime + interval.seconds) { completion() }
    }

    // MARK: Starting and stopping

    func pictureInPictureControllerDidStartPictureInPicture(_ c: AVPictureInPictureController) {
        log("picture in picture started")
        onChange?(true)
    }

    func pictureInPictureControllerDidStopPictureInPicture(_ c: AVPictureInPictureController) {
        log("picture in picture stopped")
        onChange?(false)
    }

    func pictureInPictureController(_ c: AVPictureInPictureController,
                                    failedToStartPictureInPictureWithError error: Error) {
        log("picture in picture failed to start: \(error)")
    }

    func pictureInPictureController(
        _ c: AVPictureInPictureController,
        restoreUserInterfaceForPictureInPictureStopWithCompletionHandler done: @escaping (Bool) -> Void
    ) {
        done(true)
    }
}
