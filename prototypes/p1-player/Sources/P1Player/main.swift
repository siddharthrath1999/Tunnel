// Prototype 1 test player.
//   P1Player <file> [--test] [--fullscreen] [--sound] [--snapshot <prefix>]
// --test runs a scripted check (play, seek, report) and quits; audio is muted
// unless --sound is given. Keys while playing: space pause, ←/→ 10 s, F full screen.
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
let testMode = arguments.contains("--test")
let fullScreenTest = arguments.contains("--fullscreen")
let snapshotPrefix = arguments.firstIndex(of: "--snapshot").flatMap {
    arguments.indices.contains($0 + 1) ? arguments[$0 + 1] : nil
}

final class PlayerView: NSView {
    private let videoLayer: CALayer
    var onKey: ((NSEvent) -> Void)?

    init(videoLayer: CALayer) {
        self.videoLayer = videoLayer
        super.init(frame: .zero)
        wantsLayer = true
        layer?.backgroundColor = NSColor.black.cgColor
        layer?.addSublayer(videoLayer)
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        videoLayer.frame = bounds
        CATransaction.commit()
    }

    override var acceptsFirstResponder: Bool { true }
    override func keyDown(with event: NSEvent) { onKey?(event) }
}

let session: Session
do {
    session = try Session(path: path)
} catch {
    print("error: \(error)")
    exit(1)
}
log("opened \(URL(fileURLWithPath: path).lastPathComponent)\n\(session.describe())")
if testMode && !arguments.contains("--sound") { session.audioRenderer.isMuted = true }

NotificationCenter.default.addObserver(
    forName: AVSampleBufferVideoRenderer.didFailToDecodeNotification,
    object: session.videoRenderer, queue: .main
) { note in
    log("video decode failed: \(note.userInfo ?? [:])")
}

let app = NSApplication.shared
app.setActivationPolicy(.regular)
let window = NSWindow(
    contentRect: NSRect(x: 0, y: 0, width: 1280, height: 720),
    styleMask: [.titled, .closable, .resizable, .miniaturizable],
    backing: .buffered, defer: false)
window.title = "Tunnel prototype 1 — \(URL(fileURLWithPath: path).lastPathComponent)"
let view = PlayerView(videoLayer: session.displayLayer)
window.contentView = view
window.center()
window.makeKeyAndOrderFront(nil)
window.makeFirstResponder(view)
view.onKey = { event in
    switch event.keyCode {
    case 49: session.togglePause()        // space
    case 123: session.seek(by: -10)       // ←
    case 124: session.seek(by: 10)        // →
    case 3: window.toggleFullScreen(nil)  // F
    default: break
    }
}
app.activate(ignoringOtherApps: true)
session.start()

func report(_ label: String) {
    session.status { line in DispatchQueue.main.async { log("\(label): \(line)") } }
}

func snapshot(_ name: String) {
    guard let prefix = snapshotPrefix else { return }
    guard let buffer = session.videoRenderer.displayedPixelBuffer() else {
        log("snapshot \(name): no frame on screen")
        return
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

if testMode {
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
