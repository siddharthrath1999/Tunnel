// Measures a video player from the outside, so Tunnel and VLC are held to the same thing: a key is
// pressed, and the time runs until the picture is on screen. Used by scripts/compare-vlc.sh.
//   measure-player open   <app> <times> <film> [options for the app]
//   measure-player jump   <app> <times> <film> [options for the app]     ten seconds on, then back, in full screen
//   measure-player start  <app> <film> [options for the app]             opens it in full screen and prints its process number
// The film carries its own second in the picture (compare-vlc.sh makes it): a magenta block, then nine
// bits. The terminal needs macOS's leave to see the screen and to press keys; both go only to the app given.
import AppKit
import ScreenCaptureKit

let wide = 720, high = 450 // the screen, made small

final class Screen: NSObject, SCStreamOutput, @unchecked Sendable {
    struct Seen { var time = 0.0, marker = false, second: Int? }
    private let lock = NSLock()
    private var seen: [Seen] = []
    private var stream: SCStream?

    func start() async throws {
        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        let display = content.displays.first { $0.displayID == CGMainDisplayID() }!
        let setup = SCStreamConfiguration()
        (setup.width, setup.height, setup.showsCursor, setup.queueDepth) = (wide, high, false, 6)
        (setup.minimumFrameInterval, setup.pixelFormat) = (CMTime(value: 1, timescale: 60), kCVPixelFormatType_32BGRA)
        stream = SCStream(filter: SCContentFilter(display: display, excludingWindows: []), configuration: setup, delegate: nil)
        try stream!.addStreamOutput(self, type: .screen, sampleHandlerQueue: DispatchQueue(label: "screen"))
        try await stream!.startCapture()
    }

    func stream(_ stream: SCStream, didOutputSampleBuffer sample: CMSampleBuffer, of type: SCStreamOutputType) {
        guard let info = (CMSampleBufferGetSampleAttachmentsArray(sample, createIfNecessary: false) as? [[SCStreamFrameInfo: Any]])?.first,
              info[.status] as? Int == SCFrameStatus.complete.rawValue, let shown = info[.displayTime] as? UInt64,
              let picture = sample.imageBuffer else { return }
        CVPixelBufferLockBaseAddress(picture, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(picture, .readOnly) }
        let row = CVPixelBufferGetBytesPerRow(picture), bytes = CVPixelBufferGetBaseAddress(picture)!.assumingMemoryBound(to: UInt8.self)
        func colour(_ x: Int, _ y: Int) -> (r: Int, g: Int, b: Int) {
            let p = bytes + y * row + x * 4
            return (Int(p[2]), Int(p[1]), Int(p[0]))
        }
        func magenta(_ c: (r: Int, g: Int, b: Int)) -> Bool { c.r > 170 && c.g < 110 && c.b > 170 }
        var count = 0
        for y in stride(from: 0, to: high, by: 3) { for x in stride(from: 0, to: wide, by: 3) where magenta(colour(x, y)) { count += 1 } }
        // In full screen a 16:9 film fills the screen's width.
        let tall = wide * 9 / 16, y = (high - tall) / 2 + tall * 66 / 100
        func cell(_ i: Int) -> (r: Int, g: Int, b: Int) { colour(Int(Double(wide) * (0.14 + 0.08 * Double(i))), y) }
        var second: Int?
        if magenta(cell(0)) { second = (0..<9).reduce(0) { $0 | (cell($1 + 1).g > 128 ? 1 << $1 : 0) } }
        lock.lock(); defer { lock.unlock() }
        seen.append(Seen(time: Screen.seconds(shown), marker: count > 60, second: second))
        if seen.count > 2000 { seen.removeFirst(1000) }
    }

    private static let unit: Double = { var t = mach_timebase_info(); mach_timebase_info(&t); return Double(t.numer) / Double(t.denom) / 1e9 }()
    static func seconds(_ mach: UInt64) -> Double { Double(mach) * unit }
    static var now: Double { seconds(mach_absolute_time()) }

    var last: Seen? { lock.lock(); defer { lock.unlock() }; return seen.last }

    private func first(from start: Double, _ wanted: (Seen) -> Bool) -> Seen? {
        lock.lock(); defer { lock.unlock() }
        return seen.first { $0.time >= start && wanted($0) }
    }

    /// When what's asked for was first on screen after `start`.
    func wait(from start: Double, atMost: Double, _ wanted: (Seen) -> Bool) async -> Double? {
        while Screen.now - start < atMost {
            if let found = first(from: start, wanted) { return found.time - start }
            try? await Task.sleep(for: .milliseconds(4))
        }
        return nil
    }
}

func press(_ key: CGKeyCode, _ flags: CGEventFlags, _ process: pid_t) {
    for down in [true, false] {
        let event = CGEvent(keyboardEventSource: nil, virtualKey: key, keyDown: down)!
        event.flags = flags
        event.postToPid(process)
    }
}
func fail(_ why: String) -> Never { print("measure-player: \(why)"); exit(1) }
func launch(_ app: String, _ film: String, _ options: [String]) async -> NSRunningApplication {
    let setup = NSWorkspace.OpenConfiguration()
    setup.arguments = options + [film]
    setup.environment = ProcessInfo.processInfo.environment.filter { $0.key.hasPrefix("TUNNEL_") }
    (setup.activates, setup.createsNewApplicationInstance, setup.addsToRecentItems) = (true, true, false)
    do { return try await NSWorkspace.shared.openApplication(at: URL(filePath: app), configuration: setup) } catch { fail("\(error)") }
}
func quit(_ app: NSRunningApplication) async {
    app.terminate()
    for _ in 0..<50 where !app.isTerminated { try? await Task.sleep(for: .milliseconds(100)) }
    if !app.isTerminated { kill(app.processIdentifier, SIGKILL) }
}
func fills(_ process: pid_t) -> Bool {
    let screen = CGDisplayBounds(CGMainDisplayID())
    let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
    return list.contains {
        let size = $0[kCGWindowBounds as String] as? [String: Double]
        return $0[kCGWindowOwnerPID as String] as? pid_t == process && size?["Width"] == screen.width && (size?["Height"] ?? 0) > screen.height - 60
    }
}
func fullScreen(_ app: NSRunningApplication, vlc: Bool) async {
    for _ in 0..<3 {
        press(3, vlc ? .maskCommand : [], app.processIdentifier) // F, and ⌘F in VLC
        for _ in 0..<30 { try? await Task.sleep(for: .milliseconds(100)); if fills(app.processIdentifier) { return } }
    }
    fail("it doesn't go to full screen")
}
func list(_ times: [Double]) -> String {
    let sorted = times.sorted()
    guard !sorted.isEmpty else { return "none" }
    return String(format: "median %.0f ms, fastest %.0f, slowest %.0f (%d)", sorted[sorted.count / 2] * 1000, sorted[0] * 1000, sorted.last! * 1000, sorted.count)
}

setvbuf(stdout, nil, _IOLBF, 0)
var words = Array(CommandLine.arguments.dropFirst())
guard words.count >= 3 else { fail("see the top of scripts/measure-player.swift") }
let mode = words.removeFirst(), app = words.removeFirst(), vlc = app.contains("VLC")
let times = mode == "start" ? 0 : Int(words.removeFirst())!
let film = words.removeFirst()
if mode == "start" {
    let player = await launch(app, film, words)
    try? await Task.sleep(for: .seconds(2))
    await fullScreen(player, vlc: vlc)
    print(player.processIdentifier)
    exit(0)
}
let screen = Screen()
try await screen.start()
try? await Task.sleep(for: .seconds(0.5))
if screen.last?.marker == true { fail("the film is already on screen") }
switch mode {
case "open":
    var took: [Double] = []
    for round in 0...times {
        let start = Screen.now
        let player = await launch(app, film, words)
        let time = await screen.wait(from: start, atMost: 15) { $0.marker }
        if round > 0, let time { took.append(time) } // (the first reads the app itself from the disk)
        try? await Task.sleep(for: .seconds(1))
        await quit(player)
        _ = await screen.wait(from: Screen.now, atMost: 3) { !$0.marker }
        try? await Task.sleep(for: .seconds(1))
    }
    print("open: \(list(took))")
case "jump":
    let player = await launch(app, film, words)
    guard await screen.wait(from: Screen.now, atMost: 15, { $0.marker }) != nil else { fail("no picture") }
    try? await Task.sleep(for: .seconds(1))
    await fullScreen(player, vlc: vlc)
    try? await Task.sleep(for: .seconds(4))
    for (name, key, by) in [("on", CGKeyCode(124), 10), ("back", CGKeyCode(123), -10)] {
        var took: [Double] = [], missed = 0
        for _ in 0..<times {
            guard let from = screen.last?.second else { missed += 1; try? await Task.sleep(for: .seconds(1)); continue }
            let start = Screen.now
            press(key, vlc ? [.maskCommand, .maskAlternate] : [], player.processIdentifier)
            let time = await screen.wait(from: start, atMost: 5) { seen in
                guard let second = seen.second else { return false }
                return by > 0 ? second >= from + 8 && second <= from + 13 : second <= from - 6 && second >= from - 13
            }
            if let time { took.append(time) } else { missed += 1; print("  from \(from) s: now \(screen.last?.second ?? -1) s") }
            try? await Task.sleep(for: .seconds(1.6))
        }
        print("jump \(name): \(list(took))\(missed > 0 ? ", \(missed) not seen" : "")")
    }
    await quit(player)
default: fail("no such measure: \(mode)")
}
exit(0)
