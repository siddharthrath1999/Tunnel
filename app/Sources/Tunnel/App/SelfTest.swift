// A scripted check of the player, run only when TUNNEL_SELFTEST is set:
//   TUNNEL_SELFTEST=1 build/Tunnel.app/Contents/MacOS/Tunnel <film>      checks
//   TUNNEL_SELFTEST=sound ...   whether the sound runs seamlessly
//   TUNNEL_SELFTEST=qa ...      measurements, or drawings of the controls
//   TUNNEL_LOOK=glassBar        runs in the Glass Bar look (default: Clean)
//   TUNNEL_TEST_VOLUME0=1       plays at volume zero instead of muted: a muted
//                               renderer skips sound, so only this shows Apple's
//                               real audio schedule (log stream --level debug)
// It drives the first player window the way a viewer would, prints what it
// sees and quits. It plays muted, uses its own preferences and needs no
// screen recording.
import AppKit
import CoreMedia
import MediaPlayer
import SwiftUI

/// Every piece of sound as it's made: each should start exactly where the
/// last one ended, except after a seek.
final class SoundTrace: @unchecked Sendable {
    private let lock = NSLock()
    private var end = CMTime.invalid
    private var counts = (pieces: 0, breaks: 0)
    private var worstGap = 0.0
    private var examples: [String] = []

    func add(_ start: CMTime, _ length: CMTime) {
        lock.lock(); defer { lock.unlock() }
        guard start.isValid, length.isValid else { end = .invalid; return } // a seek
        counts.pieces += 1
        if end.isValid {
            let gap = (start - end).seconds * 1000
            if abs(gap) > 0.001 {
                counts.breaks += 1
                worstGap = max(worstGap, abs(gap))
                if examples.count < 4 { examples.append(String(format: "%+.3f ms", gap)) }
            }
        }
        end = start + length
    }

    var summary: (pieces: Int, breaks: Int, text: String) {
        lock.lock(); defer { lock.unlock() }
        let text = counts.breaks == 0 ? "\(counts.pieces) pieces, all seamless"
            : String(format: "\(counts.pieces) pieces, \(counts.breaks) breaks (worst %.3f ms; e.g. \(examples.joined(separator: ", ")))", worstGap)
        return (counts.pieces, counts.breaks, text)
    }
}

@MainActor
enum SelfTest {
    static var mode: String? { ProcessInfo.processInfo.environment["TUNNEL_SELFTEST"] }
    static var enabled: Bool { mode != nil }
    static let trace = SoundTrace()
    private static var failures = 0

    /// Before the player starts: watch every piece of sound as it's made.
    static func prepare(_ player: PlayerWindowController) {
        // Tests never play sound out loud, and this runs before playback starts.
        // Muted by default; TUNNEL_TEST_VOLUME0 plays at volume zero instead,
        // which still renders every piece of sound the way a viewer hears it.
        if ProcessInfo.processInfo.environment["TUNNEL_TEST_VOLUME0"] != nil {
            player.model.setVolume(0) // carried into any new session (track switches) too
        } else {
            player.model.setMuted(true)
        }
        if let look = ProcessInfo.processInfo.environment["TUNNEL_LOOK"].flatMap(PlayerLook.init(rawValue:)) {
            ViewerMemory.look = look
        }
        let trace = self.trace
        player.model.session.traceAudio = { trace.add($0, $1) }
    }

    static func run(_ player: PlayerWindowController) {
        switch mode {
        case "qa": measure(player)
        case "sound": sound(player)
        default: checks(player)
        }
    }

    private static func check(_ ok: Bool, _ text: String) {
        if !ok { failures += 1 }
        print("self-test \(ok ? "PASS" : "FAIL"): \(text)")
    }

    private static func after(_ seconds: Double, _ step: @escaping @MainActor () -> Void) {
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { MainActor.assumeIsolated { step() } }
    }

    private static func finish() {
        print("self-test: \(failures == 0 ? "all passed" : "\(failures) failed")")
        NSApp.terminate(nil)
    }

    /// The rules that need no film: titles, languages, where to carry on.
    private static func rules() {
        let names: [(String, String, String?)] = [
            ("The Odyssey (2026).mkv", "The Odyssey", "2026"),
            ("The.Odyssey.2026.1080p.WEB-DL.DDP5.1.Atmos.H.265-GRP.mkv", "The Odyssey", "2026"),
            ("Blade.Runner.2049.2017.2160p.UHD.BluRay.x265.mkv", "Blade Runner 2049", "2017"),
            ("Show.Name.S01E02.Low.Tide.1080p.mkv", "Show Name", "S1 · E2  Low Tide"),
            ("1917.mkv", "1917", nil),
            ("p1-hdr10-hevc-eac3-2160p24.mkv", "p1", nil),
        ]
        for (file, title, detail) in names {
            let got = PlayerModel.titles(for: URL(fileURLWithPath: "/films/\(file)"))
            check(got.0 == title && got.1 == detail, "“\(file)” reads as “\(got.0)”\(got.1.map { " · \($0)" } ?? "")")
        }
        let codes = ["eng": "en", "fre": "fr", "spa": "es", "en": "en", "und": nil, "": nil] as [String: String?]
        check(codes.allSatisfy { PlayerModel.languageCode($0.key) == $0.value }, "language tags: eng → en, fre → fr, spa → es, und → none")
        check(!ViewerMemory.isWorthResuming(10, duration: 6000) && ViewerMemory.isWorthResuming(600, duration: 6000)
              && !ViewerMemory.isWorthResuming(5900, duration: 6000), "carry on only between the first half minute and the credits")
        let film = URL(fileURLWithPath: "/films/Not There.mkv")
        ViewerMemory.remember(1234, duration: 6000, for: film)
        let kept = ViewerMemory.resumePoint(for: film, duration: 6000)
        ViewerMemory.remember(5990, duration: 6000, for: film)
        check(kept == 1234 && ViewerMemory.resumePoint(for: film, duration: 6000) == nil, "a film's place is kept, and forgotten once it's finished")
    }

    /// The viewer's side: clicks, skipping, pausing, media keys, full screen,
    /// tracks, the sound itself and the controls fading.
    private static func checks(_ player: PlayerWindowController) {
        let model = player.model
        var controlPoint = NSPoint(x: 0, y: 80)
        print("self-test: \(model.url.lastPathComponent): \(model.audioTracks.count) audio, \(model.subtitleTracks.count) subtitle tracks; " +
              "title “\(model.title)”\(model.detail.map { ", “\($0)”" } ?? ""); sound \(model.session.audioPath ?? "none")")
        print("self-test: subtitles at the start: \(model.subtitleTracks.first { $0.id == model.selectedSubtitle }?.name ?? "off")")
        rules()

        after(2.5) {
            check(model.isPlaying && model.time > 0.5, String(format: "playing after start (%.1f s)", model.time))
            let sound = trace.summary
            if !model.audioTracks.isEmpty { check(sound.pieces > 20 && sound.breaks == 0, "sound runs seamlessly: \(sound.text)") }
            if let container = player.window?.contentView {
                let name = { (view: NSView?) in view.map { String(describing: type(of: $0)) } ?? "nothing" }
                let middle = container.hitTest(NSPoint(x: container.bounds.midX, y: container.bounds.midY))
                check(middle is VideoView, "a click in the middle of the picture reaches the picture (hit \(name(middle)))")
                model.touch()
                // The middle of the lowest row of controls, in the window's own coordinates.
                if let overlay = container.subviews.compactMap({ $0 as? OverlayHostingView<PlayerOverlay> }).first,
                   let row = overlay.regions.rects.max(by: { $0.maxY < $1.maxY }) {
                    controlPoint = NSPoint(x: row.midX, y: overlay.bounds.height - row.midY)
                }
                let strip = container.hitTest(controlPoint)
                check(!(strip is VideoView), "with the controls showing, a click on their row reaches them (hit \(name(strip)))")
                let margin = container.hitTest(NSPoint(x: container.bounds.midX, y: 8))
                check(margin is VideoView, "a click just below the controls still reaches the picture")
            }
            let target = min(20, model.duration / 4)
            model.seek(to: target)
            var seen: [Double] = []
            for i in 0..<20 { after(Double(i) * 0.05) { seen.append(model.time) } }
            after(1.0) {
                check(seen.allSatisfy { $0 >= target - 0.05 && $0 < target + 2 },
                      "after a seek the time never jumps back (\(seen.prefix(6).map { String(format: "%.1f", $0) }.joined(separator: " ")) …)")
            }
        }
        var before = 0.0
        let roomForPresses = model.duration >= 90
        after(4) {
            let target = min(20, model.duration / 4)
            check(abs(model.time - target) < 2.5, String(format: "seek to %.0f s lands at %.1f s", target, model.time))
            before = model.time
            guard roomForPresses else { return print("self-test: quick presses skipped: the clip is too short") }
            model.skip(10)
            after(0.05) { model.skip(10) }
            after(0.10) { model.skip(10) }
        }
        after(6) {
            if roomForPresses {
                check(abs(model.time - (before + 32)) < 2.5, String(format: "three quick presses of +10 from %.1f s land at %.1f s", before, model.time))
            }
            model.seek(to: min(20, model.duration / 4)) // room for the rest, even in a short clip
            model.togglePlay()
        }
        after(6.8) {
            check(!model.isPlaying, "pause")
            NowPlaying.shared.press("playPause")
        }
        after(7.6) {
            check(model.isPlaying, "the play/pause media key plays again")
            let info = MPNowPlayingInfoCenter.default().nowPlayingInfo
            check(info?[MPMediaItemPropertyTitle] as? String == model.title, "Now Playing shows “\(model.title)”")
            player.windowWillEnterFullScreen(Notification(name: NSWindow.willEnterFullScreenNotification))
            let entered = model.isFullScreen
            player.windowDidExitFullScreen(Notification(name: NSWindow.didExitFullScreenNotification))
            check(entered && !model.isFullScreen, "the full-screen button switches to “exit” in full screen and back after")
            if model.subtitleTracks.contains(where: { $0.enabled }) {
                let before = model.selectedSubtitle
                model.toggleSubtitles()
                print("self-test: subtitles \(before.map(String.init) ?? "off") → \(model.selectedSubtitle.map(String.init) ?? "off")")
            }
        }
        var timeBeforeSwitch = 0.0
        after(9) {
            check(model.isPlaying, "still playing after the subtitle switch")
            if model.audioTracks.count > 1, let other = model.audioTracks.first(where: { $0.id != model.selectedAudio && $0.enabled }) {
                timeBeforeSwitch = model.time
                model.selectAudio(other.id)
                print("self-test: audio → \(other.name) (\(other.detail))")
            }
        }
        after(11.5) {
            if timeBeforeSwitch > 0 {
                check(model.isPlaying && model.time >= timeBeforeSwitch,
                      String(format: "after the audio switch it carries on from %.1f s (now %.1f s)", timeBeforeSwitch, model.time))
            }
        }
        after(15.5) {
            check(!model.controlsVisible, "controls hide after 3 s without movement")
            if let container = player.window?.contentView {
                let strip = container.hitTest(controlPoint)
                check(strip is VideoView, "with the controls hidden, a click where they were reaches the picture")
            }
            // Opening the film again carries on where this one is.
            model.seek(to: min(model.duration / 2, 600))
            after(1.0) {
                model.togglePlay() // pausing keeps the place
                guard ViewerMemory.isWorthResuming(model.time, duration: model.duration),
                      let again = try? PlayerModel(url: model.url) else { return finish() }
                again.setMuted(true)
                again.start()
                after(1.5) {
                    check(abs((again.resumedFrom ?? -1) - model.time) < 1 && abs(again.time - model.time) < 3,
                          String(format: "opening it again carries on from %@ (left at %@)", timeText(again.time), timeText(model.time)))
                    again.stop()
                    finish()
                }
            }
        }
    }

    /// TUNNEL_SELFTEST=sound: plays a little, seeks, plays on, and counts any
    /// piece of sound that doesn't start exactly where the last one ended.
    private static func sound(_ player: PlayerWindowController) {
        let model = player.model
        after(2) {
            if let problem = model.session.soundProblem {
                check(model.notice?.title.contains("can’t play") == true, "can't play \(problem): the viewer is told (“\(model.notice?.title ?? "nothing")”)")
            }
        }
        after(4) { model.seek(to: min(60, model.duration / 3)) }
        after(8) {
            let sound = trace.summary
            let path = model.session.audioPath ?? "no sound"
            print("sound: \(model.url.lastPathComponent): \(path): \(sound.text)")
            let renderer = model.session.audioRenderer
            let rendering = renderer.status == .rendering
            if model.session.audio != nil, !rendering {
                print("sound: Apple's renderer is not playing it: status \(renderer.status.rawValue), \(renderer.error.map { "\($0)" } ?? "no error")")
            }
            check(model.session.audio == nil || (sound.pieces > 50 && sound.breaks == 0 && rendering),
                  "\(model.url.lastPathComponent) sound plays\(model.session.audio == nil ? " (none to play)" : ", seamlessly")")
            finish()
        }
    }

    static func measure(_ player: PlayerWindowController) {
        let model = player.model
        func after(_ seconds: Double, _ step: @escaping @MainActor () -> Void) {
            DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { MainActor.assumeIsolated { step() } }
        }
        let environment = ProcessInfo.processInfo.environment
        if let folder = environment["TUNNEL_THUMBS_DIR"] { // preview pictures at three points, saved as images
            let reader = Thumbnails(path: model.url.path)
            for (i, fraction) in [0.2, 0.5, 0.8].enumerated() {
                after(0.5 + Double(i) * 0.8) {
                    let started = CACurrentMediaTime()
                    reader.picture(at: model.duration * fraction) { image in
                        let ms = Int((CACurrentMediaTime() - started) * 1000)
                        guard let image else { return print("qa: no preview at \(Int(fraction * 100))% (\(ms) ms)") }
                        let url = URL(fileURLWithPath: folder).appendingPathComponent("\(model.url.deletingPathExtension().lastPathComponent)-\(Int(fraction * 100)).png")
                        try? NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])?.write(to: url)
                        print("qa: preview at \(Int(fraction * 100))%: \(image.width)×\(image.height) in \(ms) ms")
                    }
                }
            }
            after(4) { NSApp.terminate(nil) }
            return
        }
        if let folder = environment["TUNNEL_SNAPSHOT_DIR"], let frame = environment["TUNNEL_SNAPSHOT_FRAME"] {
            after(2) { snapshot(model, frame: URL(fileURLWithPath: frame), to: URL(fileURLWithPath: folder)) }
            after(5) { NSApp.terminate(nil) }
            return
        }
        print("qa: title “\(model.title)”\(model.detail.map { ", detail “\($0)”" } ?? "")")
        for t in model.audioTracks { print("qa: audio track “\(t.name)” · \(t.detail)") }
        for t in model.subtitleTracks { print("qa: subtitle track “\(t.name)” · \(t.detail)") }
        func trace(_ label: String, from start: Double) {
            var samples: [String] = []
            for i in 0...24 {
                after(Double(i) * 0.05) {
                    samples.append(String(format: "%.1f", model.time))
                    if i == 24 { print("qa: \(label) (from \(String(format: "%.1f", start)) s), time on screen every 50 ms: \(samples.joined(separator: " "))") }
                }
            }
        }
        after(3) {
            let start = model.time
            model.skip(10)
            trace("one press of +10", from: start)
        }
        after(6) {
            let start = model.time
            model.skip(10)
            after(0.15) { model.skip(10) }
            after(0.30) { model.skip(10) }
            after(2.0) { print(String(format: "qa: three quick presses of +10 from %.1f s: now %.1f s (2 s later; three presses should give about %.1f s)", start, model.time, start + 32)) }
        }
        after(10) {
            let start = model.time
            model.skip(-10)
            trace("one press of −10", from: start)
        }
        after(13) { NSApp.terminate(nil) }
    }

    /// Draws the controls as the window does, over a still from the film, so
    /// they can be looked at without screen recording.
    /// Draws every state of both looks over a still from the film, so they can
    /// be looked at without screen recording. Liquid Glass can't be drawn into
    /// a picture, so a drawn stand-in takes its place.
    static func snapshot(_ model: PlayerModel, frame: URL, to folder: URL) {
        guard let image = NSImage(contentsOf: frame) else { return print("qa: no frame at \(frame.path)") }
        model.touch()
        model.hoverTimeline(at: model.duration * 0.42) // fetch a preview picture first
        func scene(_ preview: OverlayPreview) -> some View {
            ZStack {
                Image(nsImage: image).resizable().aspectRatio(contentMode: .fill)
                PlayerOverlay(model: model, regions: HitRegions())
            }
            .frame(width: 1280, height: 720)
            .clipped()
            .environment(\.glassRendering, .drawn)
            .environment(\.overlayPreview, preview)
        }
        after(1.5) {
            for look in PlayerLook.allCases {
                let states: [(String, OverlayPreview)] = [
                    ("1-playing", OverlayPreview(look: look)),
                    ("2-pointer", OverlayPreview(look: look, hover: true, scrubFraction: 0.42, volumeOpen: true)),
                    ("3-resume", OverlayPreview(look: look, resumeFrom: 4323)),
                    ("4-skip", OverlayPreview(look: look, pulse: Pulse(kind: .skip(30)))),
                    ("5-volume", OverlayPreview(look: look, pulse: Pulse(kind: .volume(0.6, muted: false)))),
                    ("6-paused", OverlayPreview(look: look, pauseScreen: true)),
                    ("7-end", OverlayPreview(look: look, endScreen: true)),
                ]
                for (name, preview) in states {
                    write(scene(preview), to: folder.appendingPathComponent("\(look.rawValue)-\(name).png"))
                }
            }
            model.session.onNotice?(PlaybackNotice(title: "“Samsung T7” was disconnected",
                                                   message: "Stopped at 1:12:03. Plug the drive back in and it carries on from there.",
                                                   detail: nil))
            after(0.3) {
                write(scene(OverlayPreview(look: .clean)), to: folder.appendingPathComponent("clean-8-notice.png"))
                let films = [RecentFilm(url: model.url, title: model.title, detail: model.detail, time: 4323, duration: model.duration),
                             RecentFilm(url: URL(fileURLWithPath: "/b.mkv"), title: "Lighthouse Keepers", detail: "S2 · E3  Low Tide", time: 1500, duration: 3300)]
                write(WelcomeView(recent: films, open: {}, play: { _ in }, drop: { _ in })
                        .frame(width: 580, height: 470 + 2 * 64)
                        .background(Color(red: 9 / 255, green: 9 / 255, blue: 11 / 255))
                        .environment(\.glassRendering, .drawn),
                      to: folder.appendingPathComponent("welcome.png"))
                write(TrackMenu(model: model)
                        .background(RoundedRectangle(cornerRadius: 18).fill(Color(white: 0.13)))
                        .environment(\.colorScheme, .dark),
                      to: folder.appendingPathComponent("menu.png"))
            }
        }
    }

    static func write<V: View>(_ view: V, to url: URL) {
        let renderer = ImageRenderer(content: view)
        renderer.scale = 1
        guard let image = renderer.cgImage,
              let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
        else { return print("qa: could not draw \(url.lastPathComponent)") }
        try? png.write(to: url)
        print("qa: drew \(url.path)")
    }
}
