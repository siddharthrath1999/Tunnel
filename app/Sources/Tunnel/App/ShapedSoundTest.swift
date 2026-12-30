// Dialogue Boost and Night Mode (D120). `TUNNEL_SELFTEST=shaped Tunnel <sounds…>`, on testdata/shaped
// (scripts/make-shaped-sound-clips.sh), without a window and faster than they'd play: every speaker's
// burst comes out of that speaker, at its time and as loud as it was, and the pieces follow each other
// without a gap.
import AppKit
import AVFoundation
import CTunnel

enum ShapedSoundTest {
    /// What a sound comes out as: a list of samples for every channel, from `start` on.
    private struct Sound { var start = CMTime.invalid, rate = 0.0, planes: [[Float]] = [], breaks = 0, pieces = 0, mask: UInt32 = 0 }

    @MainActor static func run(_ files: [String]) {
        setvbuf(stdout, nil, _IOLBF, 0)
        Task.detached(priority: .userInitiated) {
            for path in files { await placed(path); await joined(path) }
            await MainActor.run {
                print("self-test: \(SelfTest.failures == 0 ? "all passed" : "\(SelfTest.failures) failed")")
                exit(SelfTest.failures == 0 ? 0 : 1)
            }
        }
    }

    private static func say(_ ok: Bool, _ text: String) async { await MainActor.run { SelfTest.check(ok, text) } }

    /// Every piece of a film's sound, through a stage or as Apple would get it (nil).
    private static func pieces(_ path: String, _ choice: SoundChoice?) async throws -> [CMSampleBuffer] {
        let session = try Session(path: path)
        var all: [CMSampleBuffer] = []
        reading: while true {
            switch await session.nextSample(video: false, run: 0) {
            case .sample(let sample): all.append(sample)
            case .notYet: try? await Task.sleep(for: .milliseconds(1))
            case .finished: break reading
            }
        }
        return choice.map { through(all, SoundStage($0)) } ?? all
    }

    private static func sound(_ pieces: [CMSampleBuffer]) -> Sound {
        var sound = Sound()
        var end = CMTime.invalid
        for piece in pieces {
            guard let format = piece.formatDescription, let asbd = CMAudioFormatDescriptionGetStreamBasicDescription(format)?.pointee,
                  asbd.mFormatID == kAudioFormatLinearPCM, let data = try? piece.dataBuffer?.dataBytes() else { continue }
            let channels = Int(asbd.mChannelsPerFrame)
            if sound.planes.isEmpty {
                sound.planes = Array(repeating: [], count: channels)
                (sound.start, sound.rate) = (piece.presentationTimeStamp, asbd.mSampleRate)
                sound.mask = CMAudioFormatDescriptionGetChannelLayout(format, sizeOut: nil)?.pointee.mChannelBitmap.rawValue ?? 0
            }
            if end.isValid, end != piece.presentationTimeStamp { sound.breaks += 1 }
            end = piece.presentationTimeStamp + piece.duration
            sound.pieces += 1
            data.withUnsafeBytes { raw in
                let samples = raw.bindMemory(to: Float.self)
                for i in 0..<(samples.count / channels) { for c in 0..<channels { sound.planes[c].append(samples[i * channels + c]) } }
            }
        }
        return sound
    }

    /// Where a channel's burst is, in seconds, and how high.
    private static func burst(_ sound: Sound, _ c: Int) -> (at: Double, height: Float) {
        var best = 0
        let plane = sound.planes[c]
        for i in plane.indices where abs(plane[i]) > abs(plane[best]) { best = i }
        return (sound.start.seconds + Double(best) / sound.rate, plane.isEmpty ? 0 : abs(plane[best]))
    }

    private static func placed(_ path: String) async {
        let name = URL(fileURLWithPath: path).deletingPathExtension().lastPathComponent
        // Its channels and its first burst, as ffmpeg finds them (encoders put a little silence in front).
        let places = (try? String(contentsOf: URL(fileURLWithPath: path).deletingLastPathComponent().appendingPathComponent("places.txt"), encoding: .utf8)) ?? ""
        let place: [Substring]? = places.split(separator: "\n").map { $0.split(separator: " ") }.first { (words: [Substring]) -> Bool in words.count == 3 && words[0] == name }
        guard let place, let channels = Int(place[1]), let first = Double(place[2]) else { return await say(false, "\(name): it isn't in places.txt") }
        do {
            let began = CFAbsoluteTimeGetCurrent()
            let made = sound(try await pieces(path, SoundChoice())) // (decoded and passed on, and nothing done to it)
            var worst = 0.0, quietest: Float = 1, loudest: Float = 0, where_: [String] = []
            for c in made.planes.indices {
                let (at, height) = burst(made, c)
                worst = max(worst, abs(at - (first + 0.5 * Double(c))))
                (quietest, loudest) = (min(quietest, height), max(loudest, height))
                where_.append(String(format: "%.4f", at))
            }
            let speakers = String(format: "%d channels (0x%X) at %.0f Hz", made.planes.count, made.mask, made.rate)
            let bursts = String(format: "bursts at %@ s, %.1f ms off at most, %.2f to %.2f high", where_.joined(separator: " "), worst * 1000, quietest, loudest)
            let text = "\(speakers), \(bursts), \(made.pieces) pieces, \(made.breaks) breaks" + String(format: ", %.2f s of work", CFAbsoluteTimeGetCurrent() - began)
            await say(made.planes.count == channels && made.breaks == 0 && worst < 0.003 && quietest > 0.2, "\(name): every burst from its speaker at its time (\(text))")
        } catch { await say(false, "\(name): \(error)") }
    }

    /// A change in the middle of a burst: what comes after it follows on from what was handed over
    /// before, sample by sample; and so does the film's own sound once both are off again.
    private static func joined(_ path: String) async {
        let name = URL(fileURLWithPath: path).deletingPathExtension().lastPathComponent
        do {
            let own = try await pieces(path, nil), whole = sound(through(own, SoundStage(SoundChoice())))
            guard !whole.planes.isEmpty else { return await say(false, "\(name): nothing to join") }
            let burst = burst(whole, 0).at
            func off(_ part: Sound, _ from: Double, _ to: Double) -> Float { // the most they differ between two moments
                var most: Float = 0
                let shift = Int(((part.start.seconds - whole.start.seconds) * whole.rate).rounded())
                for i in Int(((from - part.start.seconds) * whole.rate).rounded())..<Int(((to - part.start.seconds) * whole.rate).rounded())
                    where part.planes[0].indices.contains(i) && whole.planes[0].indices.contains(i + shift) {
                    for c in part.planes.indices { most = max(most, abs(part.planes[c][i] - whole.planes[c][i + shift])) }
                }
                return most
            }
            let cut = CMTime(value: CMTimeValue((burst * whole.rate).rounded()), timescale: CMTimeScale(whole.rate))
            var text: [String] = [], fine = true
            for choice in [SoundChoice(dialogue: .high, night: false), SoundChoice(dialogue: .off, night: true)] {
                let near = own.filter { ($0.presentationTimeStamp + $0.duration).seconds > cut.seconds - 0.9 }
                let on = sound(through(near, SoundStage(choice, before: SoundChoice(), cut: cut)))
                let leaving = SoundStage(SoundChoice(), before: choice, cut: cut, stays: 0)
                var last = CMTime.invalid
                for piece in own where leaving.leftAt == nil { for made in leaving.process(piece) { last = made.presentationTimeStamp + made.duration } }
                let step = on.planes.isEmpty ? 1 : off(on, cut.seconds, cut.seconds + 0.001)
                fine = fine && on.start == cut && on.breaks == 0 && step < 0.02 && last.isValid && last == leaving.leftAt && own.contains { $0.presentationTimeStamp == last }
                text.append(String(format: "%.4f off at the change, the film's own again from %.3f s", step, last.seconds))
            }
            await say(fine, "\(name): changes follow on from what was playing (\(text.joined(separator: "; ")))")
        } catch { await say(false, "\(name): \(error)") }
    }

    private static func through(_ own: [CMSampleBuffer], _ stage: SoundStage) -> [CMSampleBuffer] { own.flatMap { stage.process($0) } + stage.finish() }

    // MARK: In a playing film

    /// TUNNEL_PROBE=shaped: Dialogue Boost and Night Mode turned on and off in a film that plays, is
    /// paused, sped up, jumps and ends. The film's clock never stops for it, and every piece of sound
    /// starts where the last one ended.
    @MainActor static func play(_ player: PlayerWindowController) async {
        let model = player.model, prefs = Preferences.shared, trace = SelfTest.trace
        func wait(_ seconds: Double) async { try? await Task.sleep(for: .seconds(seconds)) }
        func until(_ seconds: Double, _ done: () -> Bool) async -> Bool {
            let end = CACurrentMediaTime() + seconds
            while !done(), CACurrentMediaTime() < end { await wait(0.02) }
            return done()
        }
        /// Processor time this app has taken, in seconds.
        func work() -> Double {
            var usage = rusage()
            getrusage(RUSAGE_SELF, &usage)
            return Double(usage.ru_utime.tv_sec + usage.ru_stime.tv_sec) + Double(usage.ru_utime.tv_usec + usage.ru_stime.tv_usec) / 1e6
        }
        /// Does something, and sees that the film goes on without a break in its sound or its clock.
        /// `within`: how soon the change is to be heard, in seconds.
        func goes(_ what: String, shaped: Bool, for seconds: Double = 1.3, within: Double? = nil, starting: Bool = false, _ act: () -> Void) async {
            let before = trace.summary, cuts = trace.elsewhere
            let from = (model.session.currentTime, CACurrentMediaTime())
            act()
            await wait(seconds)
            let rate = (model.session.currentTime - from.0) / (CACurrentMediaTime() - from.1)
            let after = trace.summary, renderer = model.session.audioRenderer
            let ahead = Double(model.session.soundReport.split(separator: " ").dropLast(2).last ?? "") ?? 9
            let text = String(format: "%d pieces, %d breaks, the film at %.3f×", after.pieces - before.pieces, after.breaks - before.breaks, rate)
            SelfTest.check(after.pieces > before.pieces && after.breaks == before.breaks && trace.elsewhere == cuts && (abs(rate - model.speed) < 0.03 * model.speed || starting && rate > 0.75)
                           && ahead <= within ?? 9 && renderer.status == .rendering && model.session.soundIsShaped == shaped,
                           "\(what): the sound goes on without a gap (\(text); \(model.session.soundReport))")
        }
        SelfTest.check(await until(8) { model.isPlaying && model.time > 0.5 } && !model.session.soundIsShaped, "the film plays, its sound as it is (\(model.session.audioPath ?? "none"))")
        let quiet = work()
        await wait(4)
        let own = (work() - quiet) / 4
        await goes("Dialogue Boost on Medium", shaped: true) { prefs.dialogueBoost = .medium }
        await goes("on High", shaped: true, for: 2) { prefs.dialogueBoost = .high }
        await goes("Night Mode as well", shaped: true, within: 0.6) { prefs.nightMode = true }
        let busy = work()
        await wait(4)
        print(String(format: "qa: both on take %.1f%% of a core (%.1f%% with the film's own sound, %.1f%% with both)", ((work() - busy) / 4 - own) * 100, own * 100, (work() - busy) / 4 * 100))
        await goes("Dialogue Boost off", shaped: true, within: 0.6) { prefs.dialogueBoost = .off }
        await goes("Night Mode off too", shaped: true, within: 0.6) { prefs.nightMode = false }
        await goes("and on again, to compare", shaped: true, within: 0.6) { prefs.nightMode = true }
        SoundStage.usualStay = 0.2 // (for the rest, the film's own sound is back sooner)
        await goes("off for good, the film's own sound again", shaped: false, for: 2, within: 0.6) { prefs.nightMode = false }
        prefs.nightMode = true
        await goes("eight changes in a second", shaped: true, for: 1.3) {
            for turn in 0..<8 { DispatchQueue.main.asyncAfter(deadline: .now() + 0.12 * Double(turn)) { MainActor.assumeIsolated { prefs.dialogueBoost = [.high, .off, .medium][turn % 3] } } }
        }
        await goes("and then left alone", shaped: true) {}
        SelfTest.check(prefs.dialogueBoost == .off && model.session.soundReport.hasPrefix("from"), "the last of them counts, and none had to start the sound anew")

        model.setSpeed(2)
        await wait(0.6)
        await goes("off at twice the speed", shaped: false, for: 1.5) { (prefs.dialogueBoost, prefs.nightMode) = (.off, false) }
        await goes("on at twice the speed", shaped: true) { prefs.dialogueBoost = .medium }
        model.setSpeed(1)
        await wait(0.6)

        model.togglePlay(from: "the sound's check")
        await wait(0.6)
        await goes("paused and played on as it was", shaped: true, for: 1.6, starting: true) { model.togglePlay(from: "the sound's check") }
        model.togglePlay(from: "the sound's check")
        await wait(0.6)
        let still = model.session.currentTime
        prefs.nightMode = true
        await wait(0.6)
        prefs.dialogueBoost = .off
        await wait(0.6)
        SelfTest.check(!model.isPlaying && abs(model.session.currentTime - still) < 0.001, "changed while paused, it stays paused where it was (\(model.session.soundReport))")
        await goes("playing on from there", shaped: true, for: 1.6, starting: true) { model.togglePlay(from: "the sound's check") }

        for (n, place) in [0.5, 0.3, 0.7].enumerated() {
            model.seek(to: model.duration * place)
            await wait([0, 0.1, 0.4][n])
            prefs.dialogueBoost = n % 2 == 0 ? .high : .off
            let landed = await until(3) { abs(model.session.currentTime - model.duration * place) < 1.5 && model.session.audioRenderer.status == .rendering }
            let there = model.session.currentTime
            _ = await until(3) { model.session.currentTime > there + 0.3 }
            SelfTest.check(landed, "changed right after a jump, the film lands where it was sent (\(model.session.soundReport))")
            await goes("and goes on", shaped: true) {}
        }
        // Its last moments, and its beginning again.
        model.seek(to: model.duration - 4)
        await wait(1)
        prefs.dialogueBoost = .medium
        SelfTest.check(await until(8) { model.ended } && abs(model.time - model.duration) < 0.6, String(format: "the film ends where it ends (%.2f of %.2f s)", model.time, model.duration))
        model.togglePlay(from: "the sound's check")
        SelfTest.check(await until(3) { model.isPlaying && model.time > 0.4 && model.time < 5 }, String(format: "and plays from the start again (%.2f s)", model.time))
        await goes("with its sound", shaped: true) {}
        await goes("both off", shaped: false, for: 2) { (prefs.dialogueBoost, prefs.nightMode) = (.off, false) }
        print("qa: sound: \(trace.summary.text)")
    }

    // MARK: Where they're switched

    /// TUNNEL_PROBE=sound-panel, on testdata/app-multi-track.mkv: both in the Audio and Subtitles panel, by
    /// mouse all over their buttons and by keyboard, and in the menu bar; and another audio track keeps them.
    /// Works in a corner of the screen; TUNNEL_BEHIND=1 with TUNNEL_LOOK=<folder> keeps pictures. On a film
    /// without sound (`formats/…`), it only looks that there's nothing to press.
    @MainActor static func panel(_ player: PlayerWindowController) async {
        let model = player.model, prefs = Preferences.shared, check = SelfTest.check
        func wait(_ seconds: Double) async { try? await Task.sleep(for: .seconds(seconds)) }
        func popover() -> NSWindow? { NSApp.windows.first { $0.isVisible && String(describing: type(of: $0)).contains("Popover") } }
        func items() -> [NSMenuItem] {
            let menus: [NSMenu] = NSApp.mainMenu?.items.compactMap(\.submenu) ?? []
            let playback: [NSMenuItem] = menus.first { $0.title == "Playback" }?.items ?? []
            let boost: [NSMenuItem] = playback.first { $0.title == "Dialogue Boost" }?.submenu?.items ?? []
            return boost + playback.filter { $0.title == "Night Mode" }
        }
        /// What the menu bar shows: each item's name, with a tick or, greyed, in brackets.
        func menuBar() -> String {
            items().map { item in
                let works = player.validateMenuItem(item)
                return works ? item.title + (item.state == .on ? " ✓" : "") : "(\(item.title))"
            }.joined(separator: ", ")
        }
        if SelfTest.inCorner {
            for name in [NSPopover.willShowNotification, NSPopover.didShowNotification] {
                NotificationCenter.default.addObserver(forName: name, object: nil, queue: nil) { note in
                    nonisolated(unsafe) let popover = note.object as? NSPopover
                    MainActor.assumeIsolated {
                        popover?.animates = false
                        popover?.contentViewController?.view.window?.alphaValue = ProcessInfo.processInfo.environment["TUNNEL_BEHIND"] == nil ? 0.02 : 1
                    }
                }
            }
        }
        // (SwiftUI only says what's on screen when asked to.)
        NSApp.accessibilitySetValue(true as NSNumber, forAttribute: NSAccessibility.Attribute(rawValue: "AXEnhancedUserInterface"))
        await wait(1)
        model.touch()
        model.menuOpen = true
        await wait(1)
        guard let window = popover() else { return check(false, "the panel opens") }
        func thing(_ label: String) -> MouseTest.Thing? { MouseTest.things(in: window).filter { $0.label == label && $0.role != "AXStaticText" }.min { $0.frame.width < $1.frame.width } }
        guard model.hasSound else {
            await NetworkTest.photograph(window, "panel-silent")
            check(menuBar() == "(Off), (Medium), (High), (Night Mode)", "a film without sound: greyed in the menu bar (\(menuBar()))")
            check(thing("Night Mode") == nil && thing("Medium") == nil, "and nothing of it in the panel")
            return
        }
        check(menuBar() == "Off ✓, Medium, High, Night Mode", "both off at first, and the menu bar says so (\(menuBar()))")
        await NetworkTest.photograph(window, "panel-off")
        /// Clicks a button at its left, middle and right, high and low: each time it does its work.
        func clicks(_ label: String, _ before: () -> Void, _ isSo: () -> Bool) async {
            guard let frame = thing(label)?.frame else { return check(false, "“\(label)” is in the panel; there is \(MouseTest.things(in: window).map { "\($0.label) (\($0.role))" })") }
            var missed: [String] = []
            for (x, y) in [(0.5, 0.5), (0.1, 0.5), (0.9, 0.5), (0.5, 0.12), (0.5, 0.88)] {
                before()
                await wait(0.15)
                await MouseTest.click(NSPoint(x: frame.minX + frame.width * x, y: frame.minY + frame.height * y), in: window)
                await wait(0.3)
                if !isSo() { missed.append("\(x), \(y)") }
            }
            check(missed.isEmpty && model.menuOpen, "“\(label)” works all over (\(Int(frame.width)) × \(Int(frame.height)) points)\(missed.isEmpty ? "" : ", but not at " + missed.joined(separator: "; "))")
        }
        await clicks("Medium", { prefs.dialogueBoost = .off }) { prefs.dialogueBoost == .medium }
        await clicks("Off", { prefs.dialogueBoost = .medium }) { prefs.dialogueBoost == .off }
        await clicks("High", { prefs.dialogueBoost = .off }) { prefs.dialogueBoost == .high }
        await clicks("Night Mode", { prefs.nightMode = false }) { prefs.nightMode }
        await wait(1)
        check(model.session.soundIsShaped && model.isPlaying, "the film plays on, with both (\(model.session.soundReport))")
        check(menuBar() == "Off, Medium, High ✓, Night Mode ✓", "the menu bar follows (\(menuBar()))")
        MouseTest.move(NSPoint(x: 4, y: 4), in: window)
        await NetworkTest.photograph(window, "panel-on")

        // By keyboard: from the audio track in use down to both.
        let tracks = model.audioTracks.count
        model.menuCursor = MenuSpot(column: .audio, row: 0)
        for _ in 0..<tracks { model.menuMove(rows: 1) }
        check(model.menuCursor == MenuSpot(column: .audio, row: tracks), "↓ goes on from the audio tracks to Dialogue Boost")
        await NetworkTest.photograph(window, "panel-keys")
        var gone: [SoundChoice.Dialogue] = []
        for _ in 0..<3 { model.menuChoose(); gone.append(prefs.dialogueBoost) }
        check(gone == [.off, .medium, .high], "Return goes round: \(gone.map(\.title).joined(separator: ", "))")
        model.menuMove(rows: 1)
        model.menuChoose()
        check(!prefs.nightMode && model.menuOpen, "and on Night Mode, one row on, switches it")
        let last = model.menuCursor
        model.menuMove(rows: 1)
        check(model.menuCursor == last, "which is the last row")
        model.menuOpen = false
        await wait(0.6)

        // From the menu bar, and with another audio track.
        for item in items() where ["Medium", "Night Mode"].contains(item.title) { NSApp.sendAction(item.action!, to: player, from: item) }
        check(menuBar() == "Off, Medium ✓, High, Night Mode ✓", "the menu bar switches them too (\(menuBar()))")
        if let other = model.audioTracks.first(where: { $0.id != model.selectedAudio && $0.enabled }) {
            model.selectAudio(other.id)
            await wait(2)
            check(model.selectedAudio == other.id && model.session.soundIsShaped && model.isPlaying, "another audio track plays with them as well (\(model.session.audioPath ?? "none"))")
        }
        let kept = ViewerMemory.defaults
        check(kept.string(forKey: "dialogueBoost") == "medium" && kept.bool(forKey: "nightMode"), "and they're kept for the next film")
        (prefs.dialogueBoost, prefs.nightMode) = (.off, false)
        await wait(0.3)
    }
}
