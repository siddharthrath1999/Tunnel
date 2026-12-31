// The trial on a real TV: opens a film, makes the next ten minutes of it into a stream, and plays it in Apple's own player with
// the AirPlay button. What happens on the way is said in a line at the bottom, for a photo or a few words back.
import AppKit
import AVKit
import SwiftUI

@MainActor @Observable
final class Trial {
    var film: URL?
    var player = AVPlayer()
    var onTV = false
    var line = "Open a film to begin."
    var busy = false
    var start = 0.0 // (in minutes)
    var lossless = false
    @ObservationIgnored private var making: Process?
    @ObservationIgnored private var server: Server?
    @ObservationIgnored private var watching: [NSKeyValueObservation] = []
    private let folder = (Bundle.main.bundleURL.pathExtension == "app" ? Bundle.main.bundleURL.deletingLastPathComponent() : URL(fileURLWithPath: "build")).appendingPathComponent("airplay-trial")

    func choose() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.movie, .data] // (an MKV has no kind of its own on every Mac)
        if panel.runModal() == .OK, let url = panel.url { open(url) }
    }

    func open(_ url: URL) {
        film = url
        stop()
        busy = true
        line = "Getting “\(url.lastPathComponent)” ready…"
        let (folder, start, lossless) = (folder, start * 60, lossless)
        Task {
            do {
                let (plan, start) = try await Task.detached {
                    let plan = try Repack.plan(url.path, lossless: lossless), start = Repack.beginning(url.path, plan, near: start)
                    try? FileManager.default.removeItem(at: folder)
                    try Repack.writeMaster(url.path, plan, from: start, seconds: 600, into: folder)
                    return (plan, start)
                }.value
                let process = Process()
                process.executableURL = URL(fileURLWithPath: Repack.ffmpeg)
                process.arguments = Repack.arguments(url.path, plan, from: start, seconds: 600, into: folder)
                process.standardInput = FileHandle.nullDevice
                try process.run()
                making = process
                let list = folder.appendingPathComponent("media.m3u8")
                for _ in 0..<300 where ((try? String(contentsOf: list, encoding: .utf8))?.components(separatedBy: "#EXTINF").count ?? 0) < 3 && process.isRunning { try? await Task.sleep(for: .milliseconds(100)) }
                let server = try Server(folder, .home)
                guard let address = await server.start() else { throw URLError(.cannotConnectToHost) }
                self.server = server
                let item = AVPlayerItem(url: address)
                watching = [item.observe(\.status) { [weak self] item, _ in Task { @MainActor in if item.status == .failed { self?.line = "It didn't play: \(item.error?.localizedDescription ?? "no reason given")" } } },
                            player.observe(\.isExternalPlaybackActive) { [weak self] player, _ in Task { @MainActor in self?.onTV = player.isExternalPlaybackActive } }]
                player.replaceCurrentItem(with: item)
                player.isMuted = Window.quiet
                player.play()
                line = "Picture: \(plan.picture). Sound: \(plan.sound). Subtitles: \(plan.words)."
            } catch { line = "It didn't work: \(error.localizedDescription)" }
            busy = false
        }
    }

    func stop() {
        player.replaceCurrentItem(with: nil)
        making?.terminate()
        making?.waitUntilExit()
        server?.stop()
        try? FileManager.default.removeItem(at: folder) // (its own: ten minutes of a film can be large)
        (making, server) = (nil, nil)
    }
}

struct TVButton: NSViewRepresentable {
    let player: AVPlayer
    func makeNSView(context: Context) -> AVRoutePickerView {
        let view = AVRoutePickerView()
        view.player = player
        view.isRoutePickerButtonBordered = false
        return view
    }
    func updateNSView(_ view: AVRoutePickerView, context: Context) {}
}

struct TrialView: View {
    @State var trial: Trial
    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 14) {
                Button("Open a Film…") { trial.choose() }
                Text("Begin at minute")
                TextField("", value: $trial.start, format: .number).frame(width: 50).onSubmit { trial.film.map(trial.open) }
                Toggle("Lossless sound", isOn: $trial.lossless).onChange(of: trial.lossless) { trial.film.map(trial.open) }
                Spacer()
                Text(trial.onTV ? "Playing on the TV" : "Choose your TV here").foregroundStyle(trial.onTV ? .green : .secondary)
                TVButton(player: trial.player).frame(width: 30, height: 30)
            }
            .padding(12)
            VideoPlayer(player: trial.player).overlay { if trial.busy { ProgressView().controlSize(.large) } }
            Text(trial.line).font(.callout).textSelection(.enabled).padding(10).frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(minWidth: 760, minHeight: 500)
    }
}

@MainActor enum Window {
    static let trial = Trial()
    /// For checking it while somebody uses the Mac: silent, and behind every other window.
    static let quiet = ProcessInfo.processInfo.environment["P9_QUIET"] == "1"
    final class Delegate: NSObject, NSApplicationDelegate {
        func applicationShouldTerminateAfterLastWindowClosed(_ app: NSApplication) -> Bool { true }
        func applicationWillTerminate(_ note: Notification) { MainActor.assumeIsolated { trial.stop() } }
    }
    static let delegate = Delegate()

    static func open(_ film: String?) {
        let app = NSApplication.shared
        app.setActivationPolicy(quiet ? .accessory : .regular)
        app.delegate = delegate
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 960, height: 620), styleMask: [.titled, .closable, .resizable, .miniaturizable], backing: .buffered, defer: false)
        window.title = "Tunnel: AirPlay Trial"
        window.contentView = NSHostingView(rootView: TrialView(trial: trial))
        window.center()
        if quiet { window.orderBack(nil) } else { window.makeKeyAndOrderFront(nil); app.activate() }
        if let film { trial.open(URL(fileURLWithPath: film)) }
        if quiet {
            Task { @MainActor in
                for _ in 0..<15 {
                    try? await Task.sleep(for: .seconds(1))
                    print("\(trial.line) | at \(trial.player.currentTime().seconds) s, \(trial.player.timeControlStatus == .playing ? "playing" : "waiting"), from \((trial.player.currentItem?.asset as? AVURLAsset)?.url.host == "127.0.0.1" ? "this Mac's inside" : "this Mac's address in the house")")
                }
                app.terminate(nil)
            }
        }
        app.run()
    }
}
