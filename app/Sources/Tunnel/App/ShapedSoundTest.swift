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
            for path in files { if path.contains("/ticking") { await ticking(path) } else { await placed(path); await joined(path) } }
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

    // MARK: Lip Sync (D121)

    /// What the renderer was given from a start or a jump on, less what it has let go of again.
    private struct Take { var pieces: [CMSampleBuffer] = [], moves: [(from: Double, by: Double)] = [], until = Double.infinity }
    private final class Takes: @unchecked Sendable {
        private let lock = NSLock()
        private var list = [Take()]
        var all: [Take] { lock.withLock { list } }
        func cut(at time: CMTime, now: Double, by move: Double) {
            lock.withLock {
                guard time.isValid else { // a jump, or all of it anew
                    list[list.count - 1].until = min(list[list.count - 1].until, now)
                    return list.append(Take(moves: [(-.infinity, move)]))
                }
                list[list.count - 1].pieces.removeAll { $0.presentationTimeStamp >= time }
                list[list.count - 1].moves.removeAll { $0.from >= time.seconds }
                list[list.count - 1].moves.append((time.seconds, move))
            }
        }
        func add(_ sample: CMSampleBuffer, by move: Double) {
            lock.withLock {
                if list[list.count - 1].pieces.isEmpty { list[list.count - 1].moves = [(-.infinity, move)] }
                list[list.count - 1].pieces.append(sample)
            }
        }
    }

    /// testdata/shaped/ticking.*: a tick every second over a steady tone, played for real (without a window or a
    /// sound), and moved about while it plays, is paused and jumps. Of what the renderer was given, every tick
    /// has to be just as far from its second as the sound was moved, with no gap, and no click at a change.
    private static func ticking(_ path: String) async {
        let name = URL(fileURLWithPath: path).lastPathComponent
        guard let session = try? Session(path: path), let whole = try? await pieces(path, SoundChoice()) else { return await say(false, "\(name) opens") }
        let film = sound(whole), first = burst(film, 0).at, base = first - first.rounded() // (encoders put a little silence in front)
        let takes = Takes(), clock = session.synchronizer
        session.audioRenderer.volume = 0
        session.traceAudio = { [weak session] time, length, sample in
            let move = session?.soundMove ?? 0
            if let sample { takes.add(sample, by: move) } else { takes.cut(at: time, now: clock.currentTime().seconds, by: move) }
        }
        func wait(_ seconds: Double) async { try? await Task.sleep(for: .seconds(seconds)) }
        var steps: [String] = []
        func move(_ to: Double, for seconds: Double) async {
            session.moveSound(by: to)
            await wait(seconds)
            steps.append(String(format: "%+.2f: %@", to, session.soundReport))
        }
        session.moveSound(by: -0.2) // (as a film that was moved before opens)
        session.start()
        await wait(1.5)
        await move(0, for: 2.3)
        await move(0.1, for: 1.2)
        for turn in 1...8 { await move(0.1 + 0.05 * Double(turn), for: 0.06) } // the button held down
        await move(0.5, for: 1.2)
        await move(-0.35, for: 1.2)
        session.togglePause()
        await wait(0.3)
        await move(0.15, for: 0.3)
        session.togglePause()
        await wait(1.2)
        session.seek(to: 20)
        await wait(1.2)
        await move(-3, for: 1.5)
        await move(1, for: 1.5) // (four seconds back: more than is still here)
        session.seek(to: 32)
        await wait(1.5)
        let still = session.isPlaying && session.audioRenderer.status == .rendering
        let ended = clock.currentTime().seconds
        session.close()
        await say(still && abs(ended - 33.5) < 0.8, String(format: "\(name): it plays on through all that (at %.1f s of the 33.5; %@)", ended, steps.joined(separator: "; ")))

        var ticks = 0, wrong: [String] = [], breaks = 0, worst = 0.0, joint: Float = 0, step: Float = 0, cuts = 0
        for take in takes.all where !take.pieces.isEmpty {
            // Decoded as it would be: what's PCM already as it is, the film's own through a stage of its own.
            var pcm: [CMSampleBuffer] = [], own: [CMSampleBuffer] = []
            func decode() { if !own.isEmpty { pcm += through(own, SoundStage(SoundChoice())) }; own = [] }
            for piece in take.pieces {
                if piece.formatDescription?.audioStreamBasicDescription?.mFormatID == kAudioFormatLinearPCM { decode(); pcm.append(piece) } else { own.append(piece) }
            }
            decode()
            let heard = sound(pcm), plane = heard.planes.first ?? []
            guard !plane.isEmpty else { wrong.append("nothing to hear"); continue }
            breaks += heard.breaks
            let start = heard.start.seconds, end = min(start + Double(plane.count) / heard.rate, take.until)
            func at(_ time: Double) -> Int { min(max(0, Int(((time - start) * heard.rate).rounded())), plane.count - 1) }
            for (n, move) in take.moves.enumerated() {
                let from = max(move.from, start) + (n == 0 ? 0.06 : 0.03), to = min(n + 1 < take.moves.count ? take.moves[n + 1].from : .infinity, end) - 0.03
                if n > 0, move.from > start, move.from < end {
                    // The first sample after a change is the one that was to come without it; from there on it's smooth
                    // (a tick isn't: a change right at one is passed over).
                    let was = take.moves[n - 1].by, i = Int(((move.from - was - film.start.seconds) * film.rate).rounded())
                    let nearTick = [was, move.by].contains { abs((move.from + 0.01 - $0 - base).remainder(dividingBy: 1)) < 0.025 }
                    if !nearTick, film.planes[0].indices.contains(i), was != move.by {
                        cuts += 1
                        // (After a jump the sound has the file's time again, which is rounded: up to half a millisecond off.)
                        let off = start > 15 ? 0 : abs(plane[at(move.from)] - film.planes[0][i])
                        if off > 0.01 { wrong.append(String(format: "from %+.2f to %+.2f at %.4f s it begins %.3f off", was, move.by, move.from, off)) }
                        joint = max(joint, off)
                        for i in at(move.from) + 1...at(move.from + 0.021) { step = max(step, abs(plane[i] - plane[i - 1])) }
                    }
                }
                for second in stride(from: (from - move.by).rounded(.up), through: 40, by: 1) where second >= 1 && second + move.by < to {
                    ticks += 1
                    let place = second + base + move.by
                    var best = at(place)
                    for i in at(max(from, place - 0.3))...at(min(to, place + 0.3)) where abs(plane[i]) > abs(plane[best]) { best = i }
                    let off = start + Double(best) / heard.rate - place
                    worst = max(worst, abs(off))
                    if abs(off) > 0.002 || abs(plane[best]) < 0.3 { wrong.append(String(format: "the tick of %.0f s, moved %+.2f, is %.3f s off (%.2f high)", second, move.by, off, plane[best])) }
                }
            }
        }
        await say(ticks > 9 && wrong.isEmpty && breaks == 0, "\(name): every tick is where it should be (\(ticks) ticks, \(String(format: "%.2f", worst * 1000)) ms off at most, \(breaks) breaks)\(wrong.isEmpty ? "" : ": " + wrong.joined(separator: "; "))")
        await say(cuts > 2 && joint < 0.01 && step < 0.015, String(format: "\(name): no click at the \(cuts) changes (%.4f off as they begin, %.4f from one sample to the next)", joint, step))
    }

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
        /// `within`: how soon the change is to be heard, in seconds, on speakers that aren't late.
        func goes(_ what: String, shaped: Bool, for seconds: Double = 1.3, within: Double? = nil, starting: Bool = false, _ act: () -> Void) async {
            let before = trace.summary, cuts = trace.elsewhere
            let from = (model.session.currentTime, CACurrentMediaTime())
            act()
            await wait(seconds)
            let rate = (model.session.currentTime - from.0) / (CACurrentMediaTime() - from.1)
            let after = trace.summary, renderer = model.session.audioRenderer
            let ahead = Double(model.session.soundReport.split(separator: " ").dropLast(2).last ?? "") ?? 9
            let text = String(format: "%d pieces, %d breaks, the film at %.3f×", after.pieces - before.pieces, after.breaks - before.breaks, rate)
            SelfTest.check(after.pieces > before.pieces && after.breaks == before.breaks && trace.elsewhere == cuts && (abs(rate - model.speed) < 0.03 * model.speed || starting && (1 - rate) * seconds < 0.4 + Speakers.delay)
                           && ahead / max(1, Double(model.speed)) - Speakers.delay <= within ?? 9 && renderer.status == .rendering && model.session.soundIsShaped == shaped,
                           "\(what): the sound goes on without a gap (\(text); \(model.session.soundReport))")
        }
        SelfTest.check(await until(8) { model.isPlaying && model.time > 0.5 } && !model.session.soundIsShaped, "the film plays, its sound as it is (\(model.session.audioPath ?? "none"))")
        let quiet = work()
        await wait(4)
        let own = (work() - quiet) / 4
        await goes("Dialogue Boost on Medium", shaped: true, for: 3.5) { prefs.dialogueBoost = .medium }
        await goes("on High", shaped: true, for: 2) { prefs.dialogueBoost = .high }
        await goes("Night Mode as well", shaped: true, within: 0.55) { prefs.nightMode = true }
        let busy = work()
        await wait(4)
        print(String(format: "qa: both on take %.1f%% of a core (%.1f%% with the film's own sound, %.1f%% with both)", ((work() - busy) / 4 - own) * 100, own * 100, (work() - busy) / 4 * 100))
        await goes("Dialogue Boost off", shaped: true, within: 0.55) { prefs.dialogueBoost = .off }
        // (With Dolby Atmos the film's own sound is back at once, and Apple gets a little more of that ahead.)
        let atmos = model.session.playsAtmos
        await goes("Night Mode off too", shaped: !atmos, within: 0.55) { prefs.nightMode = false }
        await goes("and on again, to compare", shaped: true, within: atmos ? 0.95 : 0.55) { prefs.nightMode = true }
        SoundStage.usualStay = 0.2 // (for the rest, the film's own sound is back sooner)
        await goes("off for good, the film's own sound again", shaped: false, for: 2, within: 0.55) { prefs.nightMode = false }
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
        model.tickForTest() // (the jump is still on its way)
        SelfTest.check(await until(3) { model.isPlaying && model.time > 0.4 && model.time < 5 }, String(format: "and plays from the start again (%.2f s)", model.time))
        await goes("with its sound", shaped: true) {}
        await goes("both off", shaped: false, for: 2) { (prefs.dialogueBoost, prefs.nightMode) = (.off, false) }

        // A feeder that macOS never wakes (once in hundreds of films): the film goes on by itself.
        if model.session.usesReceivers {
            for video in [true, false] where !video || model.session.video != nil {
                let before = trace.summary.pieces, pictures = model.session.enqueuedVideo
                model.session.loseFeederForTest(video: video)
                await wait(4.5)
                let there = model.session.currentTime
                await wait(1)
                SelfTest.check(model.session.currentTime > there + 0.9 && trace.summary.pieces > before + 90 && (model.session.video == nil || model.session.enqueuedVideo > pictures + 80),
                               "macOS stops asking for \(video ? "pictures" : "sound"): the film goes on by itself (\(trace.summary.pieces - before) pieces, \(model.session.enqueuedVideo - pictures) pictures)")
            }
        }
        print("qa: sound: \(trace.summary.text)")
    }

    /// TUNNEL_PROBE=speakers. Other headphones, say: macOS lets go of the sound it has, or asks for it again. The
    /// film gives it the sound once more from where it is, and neither the picture nor the clock stops for it.
    @MainActor static func otherSpeakers(_ player: PlayerWindowController) async {
        let session = player.model.session, trace = SelfTest.trace, renderer = session.audioRenderer
        func wait(_ seconds: Double) async { try? await Task.sleep(for: .seconds(seconds)) }
        for _ in 0..<40 where session.currentTime < 1.5 { await wait(0.2) }
        func goesOn(_ what: String, asked: Int? = nil, _ act: () -> Void) async {
            let shaped = session.soundIsShaped, before = (trace.summary, session.refills, session.enqueuedVideo), from = (session.currentTime, CACurrentMediaTime())
            act()
            await wait(1.6)
            let seconds = CACurrentMediaTime() - from.1, rate = (session.currentTime - from.0) / seconds
            let pictures = Double(session.enqueuedVideo - before.2) / seconds, pieces = trace.summary.pieces - before.0.pieces, refills = session.refills - before.1
            let text = String(format: "asked for again %d times, %d pieces, the film at %.3f×, %.0f pictures a second; %@", refills, pieces, rate, pictures, session.soundReport)
            SelfTest.check(refills >= 1 && refills <= 3 && pieces > 20 && trace.summary.breaks == before.0.breaks && abs(rate - 1) < 0.03 && pictures < 75
                           && session.soundReport.hasPrefix("anew") && renderer.status == .rendering && session.soundIsShaped == shaped, "\(what): only the sound is given again (\(text))")
        }
        await goesOn("macOS lets go of the sound") { session.loseSoundForTest() }
        Preferences.shared.nightMode = true
        await wait(2.5)
        await goesOn("and with Night Mode on") { session.loseSoundForTest() }
        Preferences.shared.nightMode = false
        await wait(2)
        // Really another device: one of this check's own, that nobody else sees, on top of the Mac's speakers.
        guard let own = Speakers.madeForTest() else { return print("qa: no other speakers could be made here") }
        await goesOn("the film goes to other speakers") { renderer.audioOutputDeviceUniqueID = own.uid }
        let usual = Speakers.current // (Apple doesn't take a nil once it has had a name: it throws)
        await goesOn("and back") { renderer.audioOutputDeviceUniqueID = usual }
        own.remove()
        print("qa: macOS said: \(session.receiverProblems.suffix(6))")
    }

    // MARK: Where they're switched

    /// TUNNEL_PROBE=sound-panel, on testdata/app-multi-track.mkv: both, and Lip Sync, in the Audio and Subtitles panel, by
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
        NotificationCenter.default.addObserver(forName: NSPopover.willCloseNotification, object: nil, queue: nil) { _ in
            MainActor.assumeIsolated {
                let click = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: .leftMouseDown)
                print(String(format: "the panel closes: menuOpen %@, the real mouse clicked %.1f s ago, app active %@", "\(model.menuOpen)", click, "\(NSApp.isActive)"))
                print(Thread.callStackSymbols.dropFirst(3).prefix(24).map { String($0.dropFirst(4).prefix(150)) }.joined(separator: "\n"))
            }
        }
        if SelfTest.inCorner {
            for name in [NSPopover.willShowNotification, NSPopover.didShowNotification] {
                NotificationCenter.default.addObserver(forName: name, object: nil, queue: nil) { note in
                    nonisolated(unsafe) let popover = note.object as? NSPopover
                    MainActor.assumeIsolated {
                        popover?.animates = false
                        popover?.behavior = .applicationDefined // (or a click of whoever is using the Mac closes it)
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
        check(model.menuCursor != last && model.menuCursor?.row == model.lipSyncRow, "and Lip Sync is below it")
        await lipSync(player, window, thing, clicks)
        model.menuOpen = false
        await wait(0.6)

        // From the menu bar, and with another audio track.
        for item in items() where ["Medium", "Night Mode"].contains(item.title) { NSApp.sendAction(item.action!, to: player, from: item) }
        check(menuBar() == "Off, Medium ✓, High, Night Mode ✓", "the menu bar switches them too (\(menuBar()))")
        if let other = model.audioTracks.first(where: { $0.id != model.selectedAudio && $0.enabled }) {
            model.selectAudio(other.id)
            await wait(2)
            check(model.session.soundMove == model.lipSync.total && model.lipSync.total != 0, String(format: "another audio track is moved as well (%+.2f s)", model.session.soundMove))
            check(model.selectedAudio == other.id && model.session.soundIsShaped && model.isPlaying, "another audio track plays with them as well (\(model.session.audioPath ?? "none"))")
        }
        let kept = ViewerMemory.defaults
        check(kept.string(forKey: "dialogueBoost") == "medium" && kept.bool(forKey: "nightMode"), "and they're kept for the next film")
        (prefs.dialogueBoost, prefs.nightMode) = (.off, false)
        await wait(0.3)
    }

    /// Lip Sync's row (D121): its buttons and keys, whom it's kept for, other speakers, and the menu bar.
    /// The panel is open, and the keyboard on it. Leaves the sound 0.10 s later.
    @MainActor private static func lipSync(_ player: PlayerWindowController, _ window: NSWindow, _ thing: (String) -> MouseTest.Thing?,
                                           _ clicks: (String, () -> Void, () -> Bool) async -> Void) async {
        let model = player.model, check = SelfTest.check
        func wait(_ seconds: Double) async { try? await Task.sleep(for: .seconds(seconds)) }
        func plug(_ name: String) async {
            Speakers.pretend = name
            NotificationCenter.default.post(name: Speakers.changed, object: nil)
            await wait(0.1)
        }
        func now() -> String { String(format: "%+.2f for the film, %+.2f for the speakers", model.lipSync.film, model.lipSync.speakers) }
        await plug("the television")
        model.keepLipSync(for: .film)
        let still = thing("Sound later")?.frame, tall = window.frame.height

        await clicks("Sound later", { model.moveSound(later: nil) }) { model.lipSync.total == 0.05 }
        await clicks("Sound earlier", { model.moveSound(later: nil) }) { model.lipSync.total == -0.05 }
        await NetworkTest.photograph(window, "panel-sync")
        check(thing("Sound later")?.frame == still && window.frame.height == tall, "the buttons stay where they were when the sound is moved")
        model.moveSound(later: nil)
        model.moveSound(later: true)
        await wait(0.3)
        await clicks("The sound is 0.05 s later. Put it back in time", { if model.lipSync.total == 0 { model.moveSound(later: true) } }) { model.lipSync.total == 0 }
        if let frame = thing("Sound later")?.frame { // held down: more and more
            let middle = NSPoint(x: frame.midX, y: frame.midY)
            MouseTest.post(.leftMouseDown, middle, in: window)
            await wait(1.6)
            MouseTest.post(.leftMouseUp, middle, in: window)
            await wait(0.2)
            let held = model.lipSync.total
            await wait(0.5)
            check(held >= 0.2 && held == model.lipSync.total, "held down, it goes on, and stops when let go of (\(LipSync.words(held)))")
            for _ in 0..<40 where model.session.soundMove != held { await wait(0.1) }
            check(model.session.soundMove == held && model.isPlaying, String(format: "and the sound follows (%+.2f s, %@)", model.session.soundMove, model.session.soundReport))
        }

        // For the film alone, or for the speakers.
        model.seek(to: 2) // (a short film)
        model.moveSound(later: nil)
        model.moveSound(later: true)
        await wait(0.3)
        await clicks("Keep it for these speakers", { model.keepLipSync(for: .film) }) { model.lipSync.scope == .speakers && model.lipSync.speakers == 0.05 && model.lipSync.film == 0 }
        await clicks("Keep it for this film", { model.keepLipSync(for: .speakers) }) { model.lipSync.scope == .film && model.lipSync.speakers == 0 && model.lipSync.film == 0.05 }
        MouseTest.move(NSPoint(x: 4, y: 4), in: window)

        // By keyboard.
        model.moveSound(later: nil)
        model.menuCursor = MenuSpot(column: .audio, row: model.lipSyncRow)
        model.menuMove(rows: 1)
        check(model.menuCursor?.row == model.lipSyncRow, "in time, it's the last row")
        for way in [1, 1, 1, -1] { model.menuSideways(way) }
        check(model.lipSync.total == 0.1 && model.menuCursor?.row == model.lipSyncRow, "← and → move the sound there (\(now()))")
        model.menuMove(rows: 1)
        model.menuChoose()
        check(model.lipSync.speakers == 0.1 && model.lipSync.film == 0, "a row on, Return keeps it for the speakers (\(now()))")
        await wait(0.2)
        await NetworkTest.photograph(window, "panel-sync-keys")

        // Other speakers have a time of their own, and these keep theirs.
        await plug("headphones")
        check(model.lipSync.total == 0, "on other speakers it's in time (\(now()))")
        check(model.menuCursor?.row == model.lipSyncRow, "and the keyboard isn't left on a row that's gone")
        model.moveSound(later: false)
        check(model.lipSync.film == -0.05 && ViewerMemory.lipSync(for: model.url).total == -0.05, "there the film can have its own (\(now()))")
        await plug("the television")
        check(model.lipSync.film == -0.05 && model.lipSync.speakers == 0.1 && model.lipSync.total == 0.05, "and back on the first, both count (\(now()))")
        let other = ViewerMemory.lipSync(for: model.url.deletingLastPathComponent().appendingPathComponent("Another Film.mkv"))
        check(other.film == 0 && other.speakers == 0.1 && other.scope == .speakers, "another film has only the speakers' part")
        model.menuCursor = MenuSpot(column: .audio, row: model.lipSyncRow)
        model.menuChoose()
        check(model.lipSync.total == 0, "Return puts it in time (\(now()))")

        // The menu bar, and its keys.
        model.seek(to: 2)
        let playback = NSApp.mainMenu?.items.compactMap(\.submenu).first { $0.title == "Playback" }
        let sync = (playback?.items.first { $0.title == "Lip Sync" }?.submenu?.items ?? []).filter { !$0.isSeparatorItem }
        func bar() -> String { sync.map { player.validateMenuItem($0) ? $0.title + ($0.state == .on ? " ✓" : "") + ($0.keyEquivalent.isEmpty ? "" : " \($0.keyEquivalent)") : "(\($0.title))" }.joined(separator: ", ") }
        check(bar() == "Sound Earlier [, Sound Later ], In Time ✓", "the menu bar has it too (\(bar()))")
        await plug("a third pair") // (nothing kept for it)
        model.moveSound(later: nil)
        for item in sync where item.title == "Sound Later" { for _ in 0..<2 { NSApp.sendAction(item.action!, to: player, from: item) } }
        check(bar() == "Sound Earlier [, Sound Later ], Back in Time (Now 0.10 s later)" && model.lipSync.total == 0.1, "and says how far it's moved (\(bar()))")
        if case .lipSync(0.1)? = model.pulse?.kind { check(true, "with a word on screen") } else { check(false, "with a word on screen") }
        for _ in 0..<40 where model.session.soundMove != 0.1 { await wait(0.1) }
        check(model.session.soundMove == 0.1 && model.isPlaying, String(format: "and the sound follows (%+.2f s)", model.session.soundMove))
        for _ in 0..<130 { model.moveSound(later: true) }
        check(model.lipSync.total == LipSync.reach && !player.validateMenuItem(sync[1]), "it goes no further than \(LipSync.words(LipSync.reach))")
        model.moveSound(later: nil)
        for _ in 0..<2 { model.moveSound(later: true) }

        // Subtitles made from the voices go with the film's part, and no others.
        let made = SubtitleFile(id: 10_000, url: URL(filePath: "/made.srt"), language: "en", origin: .made), beside = SubtitleFile(id: 10_001, url: URL(filePath: "/beside.srt"), language: "en", origin: .beside)
        let both = LipSync(film: 0.2, speakers: 0.1)
        check(PlayerModel.timing(of: made, among: [made, beside], both).offset == 0.2 && PlayerModel.timing(of: beside, among: [made, beside], both).offset == 0, "subtitles made by listening move with the film's voices, others stay")
    }
}
