// Watches a player show one of testdata/smooth's films, from outside, and counts the pictures that
// never reached the screen: in full screen, playing straight on and after a jump of ten seconds.
// Each picture has its number written in it (scripts/make-smooth-clips.sh). Used by scripts/check-smooth.sh.
//   measure-smooth <process> [vlc]
// Ends with 0 if it was smooth, 1 if not, 3 if there was nothing to read.
import AppKit
import ScreenCaptureKit

setvbuf(stdout, nil, _IOLBF, 0)
_ = NSApplication.shared
let words = CommandLine.arguments
guard words.count > 1, let pid = pid_t(words[1]) else { print("measure-smooth <process> [vlc]"); exit(3) }
let vlc = words.contains("vlc")
let fps = 24.0, shape = 16.0 / 9

final class Eye: NSObject, SCStreamOutput, @unchecked Sendable {
    private var seen: [(time: Double, number: Int)] = [] // each number as it first showed
    private let lock = NSLock()
    static let tick: Double = { var t = mach_timebase_info(); mach_timebase_info(&t); return Double(t.numer) / Double(t.denom) / 1e9 }()
    var pictures: [(time: Double, number: Int)] { lock.withLock { seen } }

    func stream(_ stream: SCStream, didOutputSampleBuffer buffer: CMSampleBuffer, of type: SCStreamOutputType) {
        guard let about = (CMSampleBufferGetSampleAttachmentsArray(buffer, createIfNecessary: false) as? [[SCStreamFrameInfo: Any]])?.first,
              about[.status] as? Int == SCFrameStatus.complete.rawValue, let shown = about[.displayTime] as? UInt64,
              let picture = buffer.imageBuffer else { return }
        CVPixelBufferLockBaseAddress(picture, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(picture, .readOnly) }
        let row = CVPixelBufferGetBytesPerRow(picture)
        let w = Double(CVPixelBufferGetWidth(picture)), h = Double(CVPixelBufferGetHeight(picture))
        let bytes = CVPixelBufferGetBaseAddress(picture)!.assumingMemoryBound(to: UInt8.self)
        let wide = min(w, h * shape), high = wide / shape
        let y = Int((h - high) / 2 + high * 0.30)
        func light(_ block: Int) -> UInt8 { bytes[y * row + Int((w - wide) / 2 + wide * (Double(block) + 0.5) / 16) * 4 + 1] }
        guard light(0) > 170, light(1) < 80 else { return }
        let number = (0..<14).reduce(0) { light($1 + 2) > 128 ? $0 | 1 << $1 : $0 }
        lock.withLock { if seen.last?.number != number { seen.append((Double(shown) * Self.tick, number)) } }
    }
}

func wait(_ seconds: Double) async { try? await Task.sleep(for: .seconds(max(0, seconds))) }

/// The player's window, once it has one.
func findWindow() async -> (SCWindow, SCDisplay)? {
    for _ in 0..<60 {
        if let content = try? await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: true),
           let window = content.windows.filter({ $0.owningApplication?.processID == pid && $0.frame.width > 300 && $0.windowLayer == 0 })
               .max(by: { $0.frame.width * $0.frame.height < $1.frame.width * $1.frame.height }),
           let display = content.displays.first(where: { $0.frame.contains(CGPoint(x: window.frame.midX, y: window.frame.midY)) }) {
            return (window, display)
        }
        await wait(0.1)
    }
    return nil
}

func press(_ key: CGKeyCode, _ flags: CGEventFlags = []) {
    for down in [true, false] {
        let event = CGEvent(keyboardEventSource: nil, virtualKey: key, keyDown: down)!
        event.flags = flags
        event.postToPid(pid)
    }
}

guard let (window, display) = await findWindow() else { print("no window came"); exit(3) }
let set = SCStreamConfiguration()
set.width = 640
set.height = Int(640 * display.frame.height / display.frame.width)
set.showsCursor = false
set.queueDepth = 8
set.minimumFrameInterval = CMTime(value: 1, timescale: 60)
set.pixelFormat = kCVPixelFormatType_32BGRA
let filter = SCContentFilter(display: display, including: [window.owningApplication!], exceptingWindows: [])
let eye = Eye()
let stream = SCStream(filter: filter, configuration: set, delegate: nil)
try stream.addStreamOutput(eye, type: .screen, sampleHandlerQueue: DispatchQueue(label: "eye"))
try await stream.startCapture()
// The film fills the screen: that's how films are watched, and where 1.4.1 left most pictures out.
let opened = CACurrentMediaTime()
if !vlc {
    await wait(0.4)
    press(3) // F
}
while eye.pictures.count < 6, CACurrentMediaTime() - opened < 10 { await wait(0.05) }
guard eye.pictures.count >= 6 else { print("no numbers to read in full screen"); exit(3) }
await wait(0.4)

let start = CACurrentMediaTime()
await wait(4)
let pressed = CACurrentMediaTime()
press(124, vlc ? [.maskCommand, .maskAlternate] : []) // ten seconds on
await wait(3.5)
try? await stream.stopCapture()

/// How many numbers between the first and the last never showed, and the longest one stood.
func gaps(_ part: [(time: Double, number: Int)]) -> (missing: Int, longest: Double) {
    guard let first = part.map(\.number).min(), let last = part.map(\.number).max() else { return (0, 0) }
    return (last - first + 1 - Set(part.map(\.number)).count, zip(part, part.dropFirst()).map { $1.time - $0.time }.max() ?? 0)
}
let all = eye.pictures
let before = all.filter { $0.time >= start && $0.time < pressed }, on = gaps(before)
guard let from = before.last?.number, before.count > 20 else { print("it stood still"); exit(1) }
let after = all.filter { $0.time >= pressed && $0.number > from + Int(5 * fps) }, jump = gaps(after)
var wrong: [String] = []
// (A film that stands still misses nothing either: about a hundred pictures are seen before the jump, and eighty after it.)
if before.count < 60 || after.count < 50 { wrong.append("too few pictures seen to tell") }
if on.missing > 2 || on.longest > 0.15 { wrong.append("not smooth") }
guard let landed = after.first?.time else { print("the jump showed no picture"); exit(1) }
// (The picture it lands on may stand a moment longer, while the sound gets going.)
if jump.missing > 2 || jump.longest > 0.25 { wrong.append("not smooth after the jump") }
if landed - pressed > 1.2 { wrong.append("slow to land") }
print(String(format: "%3d of %3d missing, longest %3.0f ms · jump lands in %4.0f ms, then %3d of %3d missing, longest %3.0f ms%@",
             on.missing, before.count + on.missing, on.longest * 1000, (landed - pressed) * 1000,
             jump.missing, after.count + jump.missing, jump.longest * 1000, wrong.isEmpty ? "" : "  <- " + wrong.joined(separator: ", ")))
exit(wrong.isEmpty ? 0 : 1)
