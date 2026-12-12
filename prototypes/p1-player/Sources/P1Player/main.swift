// Prototype test player (prototypes 1-3).
//   P1Player <file> [--test] [--measure <seconds>] [--fullscreen] [--sound] [--snapshot <prefix>]
//            [--dv auto|off|hvc1|dvh1] [--subs auto|off|<stream>] [--side left|right] [--pip] [--legacy-feeding] [--ignore-ejects]
// --test runs a scripted check (play, seek, report) and quits; --measure plays
// for that long and reports frames, Apple's power-efficient compositing and CPU
// use. With --test, --pip swaps the seek for picture in picture. Audio is muted
// unless --sound is given. Keys while playing: space pause, ←/→ 10 s,
// F full screen, P picture in picture.
import AppKit
import AVFoundation
import CoreImage

setvbuf(stdout, nil, _IONBF, 0)

let arguments = CommandLine.arguments
guard arguments.count >= 2 else {
    print("usage: P1Player <file> [--test] [--fullscreen] [--sound] [--snapshot <prefix>]")
    exit(2)
}
let path = arguments[1]
let measureSeconds = option("--measure").flatMap(Double.init)
let testMode = arguments.contains("--test") || measureSeconds != nil
let fullScreenTest = arguments.contains("--fullscreen")
func option(_ name: String) -> String? {
    arguments.firstIndex(of: name).flatMap { arguments.indices.contains($0 + 1) ? arguments[$0 + 1] : nil }
}
let snapshotPrefix = option("--snapshot")
guard let dolbyVisionMode = DolbyVisionMode(rawValue: option("--dv") ?? "auto") else {
    print("--dv takes one of: \(DolbyVisionMode.allCases.map(\.rawValue).joined(separator: ", "))")
    exit(2)
}
let subtitleChoice: SubtitleChoice = switch option("--subs") {
case nil, "auto": .auto
case "off": .off
case let text?: Int32(text).map { .stream($0) } ?? .auto
}

final class PlayerView: NSView {
    private let videoLayer: CALayer
    /// Subtitles: an sRGB image in its own layer above the video, never inside
    /// the video frames, so HDR and Dolby Vision frames stay untouched.
    private let subtitleLayer = CALayer()
    var videoAspect = CGSize(width: 16, height: 9)
    var onKey: ((NSEvent) -> Void)?
    /// Called with the video's rectangle on screen, in pixels.
    var onVideoRectChange: ((CGSize) -> Void)?

    init(videoLayer: CALayer) {
        self.videoLayer = videoLayer
        super.init(frame: .zero)
        wantsLayer = true
        layer?.backgroundColor = NSColor.black.cgColor
        layer?.addSublayer(videoLayer)
        subtitleLayer.contentsGravity = .resize
        subtitleLayer.isHidden = true
        layer?.addSublayer(subtitleLayer)
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    var scale: CGFloat { window?.backingScaleFactor ?? 2 }
    var videoRect: CGRect { AVMakeRect(aspectRatio: videoAspect, insideRect: bounds) }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        videoLayer.frame = bounds
        CATransaction.commit()
        let rect = videoRect
        onVideoRectChange?(CGSize(width: rect.width * scale, height: rect.height * scale))
    }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        needsLayout = true
    }

    func show(_ frame: Session.SubtitleFrame) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        if let image = frame.image {
            // libass places the image from the video's top left, in pixels.
            let video = videoRect
            let size = CGSize(width: frame.rect.width / scale, height: frame.rect.height / scale)
            subtitleLayer.frame = CGRect(
                x: video.minX + frame.rect.minX / scale,
                y: video.maxY - frame.rect.minY / scale - size.height,
                width: size.width, height: size.height)
            subtitleLayer.contents = image
            subtitleLayer.isHidden = false
        } else {
            subtitleLayer.contents = nil
            subtitleLayer.isHidden = true
        }
        CATransaction.commit()
    }

    /// The subtitle image now on screen, if any.
    var subtitleImage: CGImage? {
        subtitleLayer.isHidden ? nil : subtitleLayer.contents.map { $0 as! CGImage }
    }

    /// Whether subtitles are on screen, and their size in points.
    var subtitleState: String {
        subtitleLayer.isHidden ? "none on screen"
            : String(format: "on screen, %.0fx%.0f pt", subtitleLayer.frame.width, subtitleLayer.frame.height)
    }

    override var acceptsFirstResponder: Bool { true }
    override func keyDown(with event: NSEvent) { onKey?(event) }
}

let session: Session
do {
    session = try Session(path: path, dolbyVision: dolbyVisionMode, subtitles: subtitleChoice,
                          legacyFeeding: arguments.contains("--legacy-feeding"))
} catch {
    print("error: \(error)")
    exit(1)
}
log("opened \(URL(fileURLWithPath: path).lastPathComponent)\n\(session.describe())")
if testMode && !arguments.contains("--sound") { session.audioRenderer.isMuted = true }

// Drives that come and go (prototype 6): let go of the file on eject, carry on
// when the drive comes back.
let driveWatcher = session.drive == nil ? nil : DriveWatcher(
    mounted: { session.driveMounted($0) },
    // --ignore-ejects: don't let go on eject, to test a drive yanked out mid-read.
    unmounting: { if !arguments.contains("--ignore-ejects") { session.driveUnmounting($0) } }
)
if let drive = session.drive { log("file is on drive '\(drive.name)' (\(drive.uuid))") }

// On macOS 27 the receivers report decode failures themselves.
if !session.usesReceivers {
    NotificationCenter.default.addObserver(
        forName: AVSampleBufferVideoRenderer.didFailToDecodeNotification,
        object: session.videoRenderer, queue: .main
    ) { note in
        log("video decode failed: \(note.userInfo ?? [:])")
    }
}

let app = NSApplication.shared
app.setActivationPolicy(.regular)
let window = NSWindow(
    contentRect: NSRect(x: 0, y: 0, width: 1280, height: 720),
    styleMask: [.titled, .closable, .resizable, .miniaturizable],
    backing: .buffered, defer: false)
window.title = "Tunnel prototype — \(URL(fileURLWithPath: path).lastPathComponent)" +
    (session.dolbyVision.map { " — \($0)" } ?? "")
let view = PlayerView(videoLayer: session.displayLayer)
if let v = session.video, v.width > 0, v.height > 0 {
    let sar = v.sar_num > 0 && v.sar_den > 0 ? Double(v.sar_num) / Double(v.sar_den) : 1
    view.videoAspect = CGSize(width: Double(v.width) * sar, height: Double(v.height))
}
view.onVideoRectChange = { size in session.setSubtitleFrameSize(width: Int(size.width), height: Int(size.height)) }
window.contentView = view

/// Checks the subtitles at most once per video frame (they can't usefully
/// change faster than the picture under them) and redraws when they change.
final class SubtitleTicker: NSObject {
    let frameRate: Double = {
        guard let v = session.video, v.frame_rate_num > 0, v.frame_rate_den > 0 else { return 24 }
        return Double(v.frame_rate_num) / Double(v.frame_rate_den)
    }()
    var lastFrame = Int64.min

    /// Off while picture in picture draws the captions into the frames instead.
    var enabled = true

    @objc func tick(_ link: CADisplayLink) {
        guard enabled else { return }
        let time = session.synchronizer.currentTime()
        let frame = Int64((time.seconds * frameRate).rounded(.down))
        guard frame != lastFrame else { return }
        lastFrame = frame
        if let picture = session.subtitleFrame(at: time) { view.show(picture) }
    }
}
let subtitleTicker = SubtitleTicker()
if session.subtitle != nil {
    view.displayLink(target: subtitleTicker, selector: #selector(SubtitleTicker.tick(_:)))
        .add(to: .main, forMode: .common)
}
if let side = option("--side"), let screen = NSScreen.main {
    // Half the screen each, for side-by-side comparisons (e.g. --dv auto vs --dv off).
    let area = screen.visibleFrame
    let width = area.width / 2
    var frame = window.frameRect(forContentRect: NSRect(x: 0, y: 0, width: width, height: width * 9 / 16))
    frame.origin.x = side == "right" ? area.midX : area.minX
    frame.origin.y = area.midY - frame.height / 2
    window.setFrame(frame, display: true)
} else {
    window.center()
}
window.makeKeyAndOrderFront(nil)
window.makeFirstResponder(view)
view.onKey = { event in
    switch event.keyCode {
    case 49: session.togglePause()        // space
    case 123: session.seek(by: -10)       // ←
    case 124: session.seek(by: 10)        // →
    case 3: window.toggleFullScreen(nil)  // F
    case 35: pictureInPicture.toggle()      // P
    default: break
    }
}
let pictureInPicture = PictureInPicture(session: session)
pictureInPicture.onChange = { active in
    if active {
        // The main window's subtitle layer can't follow the video there.
        subtitleTicker.enabled = false
        view.show(Session.SubtitleFrame(image: nil, rect: .zero))
    }
    session.setBurnIn(active) { burning in
        if active {
            log(burning ? "picture in picture: captions burned into the frames"
                : session.subtitle == nil ? "picture in picture: no subtitles"
                : "picture in picture: no captions (Dolby Vision frames can't be drawn into)")
        } else {
            subtitleTicker.lastFrame = .min
            subtitleTicker.enabled = true
            view.needsLayout = true // back to the window's subtitle size
        }
    }
}
app.activate(ignoringOtherApps: true)
session.start()

/// Which picture mode Apple's decoder is actually producing, read from the
/// metadata on the frame now on screen. Dolby Vision counts as active only when
/// Apple attaches its per-frame Dolby Vision metadata (the RPU) to the frame.
func pictureMode() -> String {
    guard let buffer = session.videoRenderer.displayedPixelBuffer() else { return "no frame yet" }
    let attachments = (CVBufferCopyAttachments(buffer, .shouldPropagate) as? [String: Any]) ?? [:]
    if attachments.keys.contains(where: { $0.contains("DolbyVisionRPU") }) { return "Dolby Vision active" }
    let transfer = attachments[kCVImageBufferTransferFunctionKey as String] as? String ?? ""
    if transfer == (kCVImageBufferTransferFunction_SMPTE_ST_2084_PQ as String) { return "HDR10" }
    if transfer == (kCVImageBufferTransferFunction_ITU_R_2100_HLG as String) { return "HLG" }
    return "SDR"
}

func report(_ label: String) {
    session.status { line in
        DispatchQueue.main.async {
            let subtitles = session.subtitle == nil ? "" : " · subtitles \(view.subtitleState)"
            log("\(label): \(line) · picture \(pictureMode())\(subtitles)")
        }
    }
}

/// CPU time this process has used, in seconds (decoding and compositing happen
/// in system processes and aren't counted here).
func cpuSeconds() -> Double {
    var usage = rusage()
    getrusage(RUSAGE_SELF, &usage)
    let time = { (t: timeval) in Double(t.tv_sec) + Double(t.tv_usec) / 1_000_000 }
    return time(usage.ru_utime) + time(usage.ru_stime)
}

/// The decoded frame's pixel format and the metadata Apple attached to it.
func frameReport(_ buffer: CVPixelBuffer) -> String {
    let format = fourCCString(CVPixelBufferGetPixelFormatType(buffer))
    let attachments = (CVBufferCopyAttachments(buffer, .shouldPropagate) as? [String: Any]) ?? [:]
    let items = attachments.keys.sorted().map { key -> String in
        let value = attachments[key]!
        let text = (value as? Data).map { "<\($0.count) bytes>" } ?? "\(value)"
        let short = text.replacingOccurrences(of: "\n", with: " ").replacingOccurrences(of: "  ", with: "")
        return "\(key.replacingOccurrences(of: "CVImageBuffer", with: ""))=\(short.prefix(48))"
    }
    return "\(CVPixelBufferGetWidth(buffer))x\(CVPixelBufferGetHeight(buffer)) \(format); " + items.joined(separator: "; ")
}

func snapshot(_ name: String) {
    guard let buffer = session.videoRenderer.displayedPixelBuffer() else {
        log("snapshot \(name): no frame on screen")
        return
    }
    log("frame \(name): \(frameReport(buffer))")
    guard let prefix = snapshotPrefix else { return }
    if let subtitles = view.subtitleImage {
        // The overlay isn't part of the video frame, so it's saved on its own.
        let url = URL(fileURLWithPath: "\(prefix)-\(name)-subtitles.png") as CFURL
        if let destination = CGImageDestinationCreateWithURL(url, "public.png" as CFString, 1, nil) {
            CGImageDestinationAddImage(destination, subtitles, nil)
            if CGImageDestinationFinalize(destination) {
                log("subtitles \(name): \((url as URL).path) (\(subtitles.width)x\(subtitles.height))")
            }
        }
    }
    let image = CIImage(cvPixelBuffer: buffer).transformed(by: CGAffineTransform(scaleX: 0.25, y: 0.25))
    let url = URL(fileURLWithPath: "\(prefix)-\(name).png")
    do {
        try CIContext().writePNGRepresentation(
            of: image, to: url, format: .RGBA8, colorSpace: CGColorSpace(name: CGColorSpace.sRGB)!)
        log("snapshot \(name): \(url.path) (\(CVPixelBufferGetWidth(buffer))x\(CVPixelBufferGetHeight(buffer)))")
    } catch {
        log("snapshot \(name) failed: \(error)")
    }
}

func metrics(_ label: String) {
    session.videoRenderer.loadVideoPerformanceMetrics { m in
        guard let m else { log("\(label) metrics: none"); return }
        log("\(label) metrics: frames \(m.totalNumberOfFrames), dropped \(m.numberOfDroppedFrames), " +
            "corrupted \(m.numberOfCorruptedFrames), optimised compositing \(m.numberOfFramesDisplayedUsingOptimizedCompositing)")
    }
}

if let seconds = measureSeconds {
    // Plain playback for `seconds` after a settling time, then one line of numbers.
    let main = DispatchQueue.main
    if fullScreenTest { main.asyncAfter(deadline: .now() + 0.5) { window.toggleFullScreen(nil) } }
    var start = (cpu: 0.0, wall: 0.0, frames: 0, optimised: 0, dropped: 0, redraws: 0)
    main.asyncAfter(deadline: .now() + 3) {
        session.videoRenderer.loadVideoPerformanceMetrics { m in
            start = (cpuSeconds(), CACurrentMediaTime(), m?.totalNumberOfFrames ?? 0,
                     m?.numberOfFramesDisplayedUsingOptimizedCompositing ?? 0,
                     m?.numberOfDroppedFrames ?? 0, session.subtitleRedraws)
        }
    }
    main.asyncAfter(deadline: .now() + 3 + seconds) {
        report("during measurement")
        session.videoRenderer.loadVideoPerformanceMetrics { m in
            let wall = CACurrentMediaTime() - start.wall
            let frames = (m?.totalNumberOfFrames ?? 0) - start.frames
            let optimised = (m?.numberOfFramesDisplayedUsingOptimizedCompositing ?? 0) - start.optimised
            log(String(format: "measured %.1f s %@, subtitles %@: frames %d, optimised compositing %d (%.0f%%), dropped %d, subtitle redraws %d, player CPU %.1f%% of one core",
                       wall, fullScreenTest ? "full screen" : "windowed", session.subtitle == nil ? "off" : "on",
                       frames, optimised, frames > 0 ? 100 * Double(optimised) / Double(frames) : 0,
                       (m?.numberOfDroppedFrames ?? 0) - start.dropped, session.subtitleRedraws - start.redraws,
                       100 * (cpuSeconds() - start.cpu) / wall))
            main.asyncAfter(deadline: .now() + 0.5) { exit(0) }
        }
    }
} else if testMode && arguments.contains("--pip") {
    let main = DispatchQueue.main
    main.asyncAfter(deadline: .now() + 3) { report("before picture in picture"); pictureInPicture.toggle() }
    main.asyncAfter(deadline: .now() + 7) {
        report("in picture in picture"); snapshot("pip"); metrics("picture in picture")
        session.burnInReport { text in if let text { log("burn-in: \(text)") } }
    }
    main.asyncAfter(deadline: .now() + 9) { pictureInPicture.toggle() }
    main.asyncAfter(deadline: .now() + 12) { report("final"); main.asyncAfter(deadline: .now() + 0.5) { exit(0) } }
} else if testMode {
    let main = DispatchQueue.main
    main.asyncAfter(deadline: .now() + 3) { report("after 3 s"); snapshot("start") }
    main.asyncAfter(deadline: .now() + 5) {
        let requested = session.currentTime + 20
        session.seek(to: requested) { ms in
            main.async { log(String(format: "seek to %.1f s: engine side took %.1f ms", requested, ms)) }
        }
    }
    main.asyncAfter(deadline: .now() + 5.5) { report("0.5 s after seek") }
    main.asyncAfter(deadline: .now() + 8) { report("3 s after seek"); snapshot("after-seek"); metrics("windowed") }
    var end = 10.0
    if fullScreenTest {
        main.asyncAfter(deadline: .now() + 9) { window.toggleFullScreen(nil) }
        main.asyncAfter(deadline: .now() + 17) { report("full screen"); metrics("full screen") }
        end = 19
    }
    main.asyncAfter(deadline: .now() + end) { report("final"); main.asyncAfter(deadline: .now() + 0.5) { exit(0) } }
}

app.run()
