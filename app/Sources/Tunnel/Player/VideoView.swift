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
    /// Where the subtitles are in the film's picture, as parts of it from its top left.
    private var subtitlePart = CGRect.zero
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
    /// Whether the press made at this time closes an open panel: it does nothing else then.
    var closesPanel: ((TimeInterval) -> Bool)?
    private var pressClosedPanel = false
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

    /// How far up the controls reach while they show, in points (0: they're hidden). A line that's
    /// in their way moves up just as far as it needs; one that isn't stays where it is.
    var controlsReach: CGFloat = 0 {
        didSet { if controlsReach != oldValue { liftSubtitles(gliding: true) } }
    }
    private var subtitleLift: CGFloat = 0
    private var sharedLift: CGFloat = 0

    /// Puts the subtitles' holder where the line on screen is clear of the controls. A glide sets out from wherever
    /// the last one has got to, and at its speed: each adds what's left of its own way to the new place.
    private func liftSubtitles(gliding: Bool) {
        var lift = subtitleLayer.isHidden || controlsReach == 0 ? 0 : max(0, controlsReach - subtitleLayer.frame.minY)
        // Lines end a few points apart (a "g" reaches lower than an "a"): they share the largest lift, so they stand level.
        if controlsReach == 0 { sharedLift = 0 }
        if lift > 0 {
            if lift < sharedLift, sharedLift - lift < 24 { lift = sharedLift }
            sharedLift = lift
        }
        let from = subtitleLift
        subtitleLift = lift
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        // (Not `frame`, and no transform: a frame set on a layer that's been moved puts it where the move leads to
        // that frame, so the lift was lost in full screen, and taken off again once the controls went.)
        subtitleHost.bounds = CGRect(origin: .zero, size: bounds.size)
        subtitleHost.position = CGPoint(x: bounds.midX, y: bounds.midY + lift)
        if gliding, lift != from, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            let glide = CASpringAnimation(perceptualDuration: 0.42, bounce: 0)
            glide.keyPath = "position"
            glide.isAdditive = true
            glide.fromValue = NSValue(point: NSPoint(x: 0, y: from - lift))
            glide.toValue = NSValue(point: .zero)
            glide.duration = glide.settlingDuration
            glide.fillMode = .backwards
            subtitleHost.add(glide, forKey: nil)
        }
        CATransaction.commit()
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
        sharedLift = 0
        // The line on screen goes along with the picture as it grows or shrinks, until it's drawn again at its new size.
        placeSubtitle()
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

    /// Where the subtitles are at this instant, part of the way through a move too, in the view's points (for the self-test).
    var subtitlePlaceNow: CGRect? {
        guard !subtitleLayer.isHidden, let whole = layer?.presentation(), let host = subtitleHost.presentation(), let line = subtitleLayer.presentation() else { return nil }
        return whole.convert(host.convert(line.frame, to: host), from: host)
    }

    private func showSubtitle(_ image: CGImage?, rect: CGRect) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        subtitleLayer.contents = image
        subtitleLayer.isHidden = image == nil
        if image != nil {
            // The engine places the image from the video's top left, in pixels.
            let video = videoRect
            subtitlePart = CGRect(x: rect.minX / scale / video.width, y: rect.minY / scale / video.height,
                                  width: rect.width / scale / video.width, height: rect.height / scale / video.height)
            placeSubtitle()
        }
        CATransaction.commit()
    }

    private func placeSubtitle() {
        let video = videoRect, part = subtitlePart
        subtitleLayer.frame = CGRect(x: video.minX + part.minX * video.width, y: video.maxY - part.maxY * video.height,
                                     width: part.width * video.width, height: part.height * video.height)
        liftSubtitles(gliding: false)
    }

    // MARK: Mouse and keys

    override var acceptsFirstResponder: Bool { true }
    /// The first click on the picture of a window in the background only brings it forward, as
    /// everywhere on the Mac: it doesn't pause the film. (The controls do act on a first click.)
    /// (A test in a corner of the screen never comes forward, so its clicks count straight away.)
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { SelfTest.inCorner }

    override func mouseDown(with event: NSEvent) {
        if ignoresClick?(event.locationInWindow) == true { return }
        if event.clickCount == 1 { pressClosedPanel = closesPanel?(event.timestamp) ?? false } else if pressClosedPanel { return }
        if event.clickCount == 2 {
            onDoubleClick?()
            return
        }
        guard let window else { return }
        let start = event.locationInWindow
        // A click toggles playback; a drag moves the window.
        while let next = window.nextEvent(matching: [.leftMouseUp, .leftMouseDragged]) {
            if next.type == .leftMouseUp {
                if !pressClosedPanel { onClick?() }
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
