// The picture: Apple's display layer, with subtitles in their own layer above
// it (never drawn into HDR or Dolby Vision frames). Click to pause or play,
// double-click for full screen, drag to move the window.
import AppKit
import AVFoundation

final class VideoView: NSView {
    private var videoLayer: CALayer?
    private let subtitleLayer = CALayer()
    /// Holds the subtitles, and lifts them clear of the controls while those show.
    private let subtitleHost = CALayer()
    private weak var session: Session?
    private var videoAspect = CGSize(width: 16, height: 9)
    private var frameRate = 24.0
    private var lastSubtitleFrame = Int64.min
    private var lastSubtitleChanges = 0
    private var link: CADisplayLink?
    /// With no subtitles the link only looks now and then whether some came.
    private var resting = false
    private static let rest = CAFrameRateRange(minimum: 2, maximum: 10, preferred: 5)

    var onClick: (() -> Void)?
    var onDoubleClick: (() -> Void)?
    /// Whether a click at this point (window coordinates) belongs to the
    /// controls: the picture then ignores it, however the click reached it.
    var ignoresClick: ((NSPoint) -> Bool)?
    /// Returns true when it handled the key.
    var onKey: ((NSEvent) -> Bool)?
    /// Off while picture in picture draws the captions into its frames instead.
    var subtitlesEnabled = true {
        didSet {
            lastSubtitleFrame = .min
            if !subtitlesEnabled { showSubtitle(nil, rect: .zero) }
            needsLayout = true
        }
    }

    init() {
        super.init(frame: .zero)
        wantsLayer = true
        layer?.backgroundColor = NSColor.black.cgColor
        subtitleLayer.contentsGravity = .resize
        subtitleLayer.isHidden = true
        subtitleHost.addSublayer(subtitleLayer)
        layer?.addSublayer(subtitleHost)
    }

    /// How far the subtitles move up to clear the controls, in points.
    var subtitleLift: CGFloat = 0 {
        didSet {
            guard subtitleLift != oldValue else { return }
            CATransaction.begin()
            CATransaction.setAnimationDuration(0.35)
            CATransaction.setAnimationTimingFunction(CAMediaTimingFunction(name: .easeInEaseOut))
            subtitleHost.transform = CATransform3DMakeTranslation(0, subtitleLift, 0)
            CATransaction.commit()
        }
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    /// Shows `session`'s picture, replacing any earlier session's.
    func attach(_ session: Session, videoSize: CGSize?) {
        videoLayer?.removeFromSuperlayer()
        let layer = session.displayLayer
        self.layer?.insertSublayer(layer, below: subtitleHost)
        videoLayer = layer
        self.session = session
        if let videoSize { videoAspect = videoSize }
        if let v = session.video, v.frame_rate_num > 0, v.frame_rate_den > 0 {
            frameRate = Double(v.frame_rate_num) / Double(v.frame_rate_den)
        }
        showSubtitle(nil, rect: .zero)
        lastSubtitleFrame = .min
        needsLayout = true
        if link == nil {
            let link = displayLink(target: self, selector: #selector(tick(_:)))
            link.add(to: .main, forMode: .common)
            self.link = link
        }
    }

    func detach() {
        link?.invalidate()
        link = nil
    }

    private var scale: CGFloat { window?.backingScaleFactor ?? 2 }
    private var videoRect: CGRect { AVMakeRect(aspectRatio: videoAspect, insideRect: bounds) }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        videoLayer?.frame = bounds
        subtitleHost.frame = bounds
        CATransaction.commit()
        let rect = videoRect
        session?.setSubtitleFrameSize(width: Int(rect.width * scale), height: Int(rect.height * scale))
        lastSubtitleFrame = .min
    }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        needsLayout = true
    }

    /// At most once per video frame, since subtitles can't usefully change faster than the
    /// picture under them, and when there's something new to show: after a jump in a paused film,
    /// the line already on screen there arrives once the picture stands still.
    @objc private func tick(_ link: CADisplayLink) {
        guard subtitlesEnabled, let session else { return }
        guard session.hasSubtitles else { // none, or none any more
            if !subtitleLayer.isHidden { showSubtitle(nil, rect: .zero) }
            if !resting { (link.preferredFrameRateRange, resting) = (Self.rest, true) }
            return
        }
        if resting { (link.preferredFrameRateRange, resting) = (.default, false) }
        let time = session.synchronizer.currentTime()
        let frame = Int64((time.seconds * frameRate).rounded(.down))
        let changes = session.subtitleChanges
        guard frame != lastSubtitleFrame || changes != lastSubtitleChanges else { return }
        (lastSubtitleFrame, lastSubtitleChanges) = (frame, changes)
        if let picture = session.subtitleFrame(at: time) { showSubtitle(picture.image, rect: picture.rect) }
    }

    /// The subtitles on screen, and where, as parts of the film's picture from its top left (for the self-test).
    var shownSubtitle: (image: CGImage, place: CGRect)? {
        guard !subtitleLayer.isHidden, let contents = subtitleLayer.contents, CFGetTypeID(contents as CFTypeRef) == CGImage.typeID else { return nil }
        let video = videoRect, frame = subtitleLayer.frame
        return (contents as! CGImage, CGRect(x: (frame.minX - video.minX) / video.width, y: (video.maxY - frame.maxY) / video.height,
                                             width: frame.width / video.width, height: frame.height / video.height))
    }

    private func showSubtitle(_ image: CGImage?, rect: CGRect) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        if let image {
            // The engine places the image from the video's top left, in pixels.
            let video = videoRect
            let size = CGSize(width: rect.width / scale, height: rect.height / scale)
            subtitleLayer.frame = CGRect(x: video.minX + rect.minX / scale,
                                         y: video.maxY - rect.minY / scale - size.height,
                                         width: size.width, height: size.height)
            subtitleLayer.contents = image
            subtitleLayer.isHidden = false
        } else {
            subtitleLayer.contents = nil
            subtitleLayer.isHidden = true
        }
        CATransaction.commit()
    }

    // MARK: Mouse and keys

    override var acceptsFirstResponder: Bool { true }
    /// The first click on the picture of a window in the background only brings it forward, as
    /// everywhere on the Mac: it doesn't pause the film. (The controls do act on a first click.)
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { false }

    override func mouseDown(with event: NSEvent) {
        if ignoresClick?(event.locationInWindow) == true { return }
        if event.clickCount == 2 {
            onDoubleClick?()
            return
        }
        guard let window else { return }
        let start = event.locationInWindow
        // A click toggles playback; a drag moves the window.
        while let next = window.nextEvent(matching: [.leftMouseUp, .leftMouseDragged]) {
            if next.type == .leftMouseUp {
                onClick?()
                return
            }
            let point = next.locationInWindow
            if hypot(point.x - start.x, point.y - start.y) > 4 {
                window.performDrag(with: event)
                return
            }
        }
    }

    override func keyDown(with event: NSEvent) {
        if onKey?(event) != true { super.keyDown(with: event) }
    }
}

/// The window's content: the picture with the controls above it. It watches
/// the pointer so the controls can appear and fade.
final class PlayerContainerView: NSView {
    var onPointerMove: (() -> Void)?
    var onPointerExit: (() -> Void)?
    private var area: NSTrackingArea?

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let area { removeTrackingArea(area) }
        let area = NSTrackingArea(rect: bounds, options: [.mouseMoved, .mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect],
                                  owner: self, userInfo: nil)
        addTrackingArea(area)
        self.area = area
    }

    override func mouseMoved(with event: NSEvent) { onPointerMove?() }
    override func mouseEntered(with event: NSEvent) { onPointerMove?() }
    override func mouseExited(with event: NSEvent) { onPointerExit?() }
}
