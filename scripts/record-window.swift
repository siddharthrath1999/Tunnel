// Records one app's library window as it is on screen, without its shadow and without the pointer, for
// scripts/make-library-pictures.sh. The terminal needs macOS's leave to see the screen.
//   record-window <process number> <seconds> <out.mov>
// Prints when its first picture was shown, on the clock ProcessInfo.systemUptime keeps, so a tour's own
// start (TUNNEL_DEMO_KEYS) can be found in it.
import AppKit
import AVFoundation
import ScreenCaptureKit

/// The website's own background, behind the window's round corners. (Kept here because the setup below doesn't keep it.)
enum Background { static let colour = CGColor(srgbRed: 10 / 255, green: 10 / 255, blue: 12 / 255, alpha: 1) }

final class Recorder: NSObject, SCStreamOutput, @unchecked Sendable {
    let writer: AVAssetWriter, input: AVAssetWriterInput
    let queue = DispatchQueue(label: "pictures")
    private var last: CMTime? // when the newest picture was shown
    private var done = false

    init(_ url: URL, _ width: Int, _ height: Int) throws {
        try? FileManager.default.removeItem(at: url)
        writer = try AVAssetWriter(outputURL: url, fileType: .mov)
        input = AVAssetWriterInput(mediaType: .video, outputSettings: [AVVideoCodecKey: AVVideoCodecType.proRes422LT, AVVideoWidthKey: width, AVVideoHeightKey: height])
        input.expectsMediaDataInRealTime = true
        writer.add(input)
    }

    func stream(_ stream: SCStream, didOutputSampleBuffer sample: CMSampleBuffer, of type: SCStreamOutputType) {
        guard let info = (CMSampleBufferGetSampleAttachmentsArray(sample, createIfNecessary: false) as? [[SCStreamFrameInfo: Any]])?.first,
              info[.status] as? Int == SCFrameStatus.complete.rawValue, !done else { return }
        if last == nil {
            writer.startWriting()
            writer.startSession(atSourceTime: sample.presentationTimeStamp)
            print("first \(sample.presentationTimeStamp.seconds)")
        }
        if input.isReadyForMoreMediaData { input.append(sample) }
        last = sample.presentationTimeStamp
    }

    /// The last picture stays to the end: macOS sends one only when something changes.
    func finish() async {
        queue.sync {
            done = true
            guard let last else { return }
            input.markAsFinished()
            writer.endSession(atSourceTime: max(CMClockGetTime(CMClockGetHostTimeClock()), last + CMTime(value: 1, timescale: 30)))
        }
        await writer.finishWriting()
        if writer.status != .completed { print("not finished: \(writer.error.map { "\($0)" } ?? "no reason given")") }
    }
}

_ = NSApplication.shared // macOS's windows can only be asked about once this is there
let arguments = CommandLine.arguments
guard arguments.count == 4, let process = Int32(arguments[1]), let seconds = Double(arguments[2]) else { print("record-window <process> <seconds> <out.mov>"); exit(2) }
let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
let isRehearsal = ProcessInfo.processInfo.environment["TUNNEL_SLOT"] != nil // (test copies in a corner have a layer of their own)
guard let window = content.windows.filter({ $0.owningApplication?.processID == process && ($0.windowLayer == 0 || isRehearsal) })
    .max(by: { $0.frame.width * $0.frame.height < $1.frame.width * $1.frame.height }) else { print("no window"); exit(1) }
let setup = SCStreamConfiguration()
(setup.width, setup.height) = (Int(window.frame.width) * 2, Int(window.frame.height) * 2)
(setup.showsCursor, setup.ignoreShadowsSingleWindow, setup.queueDepth) = (false, true, 8)
setup.minimumFrameInterval = CMTime(value: 1, timescale: 30)
setup.backgroundColor = Background.colour
let recorder = try Recorder(URL(fileURLWithPath: arguments[3]), setup.width, setup.height)
// Through the screen, with every other app left out: a window recorded by itself gets a "being shared" badge over its buttons.
guard let screen = content.displays.first(where: { $0.frame.contains(CGPoint(x: window.frame.midX, y: window.frame.midY)) }) else { print("no screen"); exit(1) }
setup.sourceRect = window.frame.offsetBy(dx: -screen.frame.minX, dy: -screen.frame.minY)
let stream = SCStream(filter: SCContentFilter(display: screen, excludingApplications: content.applications.filter { $0.processID != process }, exceptingWindows: []), configuration: setup, delegate: nil)
try stream.addStreamOutput(recorder, type: .screen, sampleHandlerQueue: recorder.queue)
try await stream.startCapture()
try await Task.sleep(for: .seconds(seconds))
try await stream.stopCapture()
await recorder.finish()
