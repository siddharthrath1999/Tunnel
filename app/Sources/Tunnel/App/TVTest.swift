// AirPlay (D129), checked without a TV, a window or a sound: `TUNNEL_SELFTEST=tv Tunnel <films…>`. Each film
// is made into a TV's stream twice, in order and with jumps, put together again and read back picture by
// picture; and then played by Apple's own film player, the one that hands films to a TV, from an address
// only this Mac can reach, with jumps. The films in testdata/formats carry their pictures' numbers.
import AppKit
import AVFoundation
import CoreImage
import CTunnel
import Network

enum TVTest {
    @MainActor static func run(_ files: [String]) {
        setvbuf(stdout, nil, _IOLBF, 0)
        let only = ProcessInfo.processInfo.environment["TUNNEL_PROBE"]
        Task.detached(priority: .userInitiated) {
            if let path = files.first, only != "whole", only != "play" { await strangers(path) }
            for path in files where only != "strangers" {
                if only != "play" { await whole(path) }
                if only != "whole" { await play(path) }
            }
            await MainActor.run {
                print("self-test: \(SelfTest.failures == 0 ? "all passed" : "\(SelfTest.failures) failed")")
                exit(SelfTest.failures == 0 ? 0 : 1)
            }
        }
    }

    private static func say(_ ok: Bool, _ text: String) async { await MainActor.run { SelfTest.check(ok, text) } }
    private static func name(_ path: String) -> String { URL(fileURLWithPath: path).lastPathComponent }

    /// What a viewer who picked nothing would have, and the first subtitles there are.
    private static func choice(_ path: String) -> TVStream.Choice {
        var choice = TVStream.Choice(), handle: OpaquePointer?
        if ProcessInfo.processInfo.environment["TUNNEL_SOUND"] == "shaped" { choice.sound = SoundChoice(dialogue: .high, night: true) }
        guard tn_demuxer_open(path, &handle) == 0, let demuxer = handle else { return choice }
        defer { tn_demuxer_close(demuxer) }
        for index in 0..<tn_demuxer_stream_count(demuxer) {
            var info = TNStreamInfo()
            guard tn_demuxer_stream_info(demuxer, index, &info) == 0 else { continue }
            if info.kind == 2, choice.audio == nil, canPlaySound(info) { choice.audio = info.index }
            if info.kind == 3, choice.words == .none { choice.words = .track(info.index) }
        }
        return choice
    }

    static func fetch(_ stream: TVStream, _ name: String) async -> Data? {
        await withCheckedContinuation { done in _ = stream.fetch(name) { done.resume(returning: $0?.data) } }
    }

    // MARK: Somebody else at the door

    /// What another device in the house gets from the server without knowing its word: nothing, and it can't keep the TV out.
    private static func strangers(_ path: String) async {
        guard let stream = try? TVStream(path: path, choice: choice(path)), let server = try? TVServer(stream, .here), let address = await server.start(), let port = address.port else { return await say(false, "the server starts") }
        defer { server.stop(); stream.close() }
        /// Sends this as it is, and gives back all that comes until the line is quiet or closed.
        func ask(_ text: String, wait: Double = 1) async -> String {
            let line = NWConnection(host: "127.0.0.1", port: NWEndpoint.Port(rawValue: UInt16(port))!, using: .tcp)
            line.start(queue: .global())
            line.send(content: Data(text.utf8), completion: .idempotent)
            let got: String = await withCheckedContinuation { done in
                nonisolated(unsafe) var told = false
                let lock = NSLock()
                func tell(_ text: String) { if lock.withLock({ defer { told = true }; return !told }) { done.resume(returning: text) } }
                line.receive(minimumIncompleteLength: 1, maximumLength: 1 << 20) { data, _, _, _ in tell(data.map { String(decoding: $0, as: UTF8.self) } ?? "closed") }
                DispatchQueue.global().asyncAfter(deadline: .now() + wait) { tell("nothing") }
            }
            line.cancel()
            return got
        }
        let start = address.path, word = address.pathComponents[1], end = " HTTP/1.1\r\nHost: x\r\n\r\n"
        let right = await ask("GET \(start)\(end)")
        await say(right.hasPrefix("HTTP/1.1 200"), "who knows the word gets the stream")
        var given: [String] = []
        for bad in ["/", "/\(TVStream.start)", "/\(word)", "/\(word)x/\(TVStream.start)", "/\(word.dropLast())/\(TVStream.start)", "/../\(TVStream.start)", "/\(word)/../../etc/passwd", "/\(word)/%2e%2e", "/\(word)/p-1.m4s",
                    "/\(word)/p99999999999999999999.m4s", "/\(word)/p7777777.m4s", "\(start)/x", "*", ""] {
            let answer = await ask("GET \(bad)\(end)")
            if !answer.hasPrefix("HTTP/1.1 404") || !answer.contains("Content-Length: 0") { given.append("\(bad) → \(answer.prefix(40))") }
        }
        await say(given.isEmpty, "any other address gets nothing at all: \(given)")
        let post = await ask("POST \(start)\(end)"), junk = await ask("\r\n\r\n"), long = await ask("GET /" + String(repeating: "a", count: 200_000) + end)
        await say(post.hasPrefix("HTTP/1.1 405") && junk.hasPrefix("HTTP/1.1 405") && !long.hasPrefix("HTTP/1.1 200"), "nor does anything but a read, nothing at all, or an address without end")
        var ranges: [String] = []
        for (range, wanted) in [("bytes=0-0", "206"), ("bytes=5-2", "416"), ("bytes=99999999999-", "416"), ("bytes=0-9223372036854775807", "206"), ("bytes=-5", "200"), ("bytes=a-b", "200"), ("bytes=", "200"), ("bytes=0-1,3-4", "20")] {
            let answer = await ask("GET \(start) HTTP/1.1\r\nRange: \(range)\r\n\r\n")
            if !answer.hasPrefix("HTTP/1.1 \(wanted)") { ranges.append("\(range) → \(answer.prefix(20))") }
        }
        await say(ranges.isEmpty, "odd ranges are answered or refused: \(ranges)")
        // A crowd that only holds the lines.
        let crowd = (0..<90).map { _ in NWConnection(host: "127.0.0.1", port: NWEndpoint.Port(rawValue: UInt16(port))!, using: .tcp) }
        for line in crowd { line.start(queue: .global()) }
        try? await Task.sleep(for: .seconds(1))
        let still = await ask("GET \(start)\(end)", wait: 3)
        for line in crowd { line.cancel() }
        await say(still.hasPrefix("HTTP/1.1 200"), "ninety lines held open by somebody else don't keep the TV out")
    }

    // MARK: Put together again

    private struct Read {
        var pictures: [(time: Double, number: Int?)] = [], sound: [(time: Double, length: Double)] = [], planes: [[Float]] = [], rate = 0.0, kind: AudioFormatID = 0, trouble: String?
        /// The longest wait between two pictures, and the longest hole or overlap in the sound.
        var gap: Double { zip(pictures, pictures.dropFirst()).map { $1.time - $0.time }.max() ?? 0 }
        var hole: Double { zip(sound, sound.dropFirst()).map { abs($1.time - $0.time - $0.length) }.max() ?? 0 }
    }

    private static func whole(_ path: String) async {
        let name = name(path), choice = choice(path)
        do {
            let began = CFAbsoluteTimeGetCurrent(), stream = try TVStream(path: path, choice: choice), count = stream.starts.count - 1
            guard stream.duration <= 130 else { return }
            var pieces: [Int: Data] = [:]
            for number in 0..<count { pieces[number] = await fetch(stream, "p\(number).m4s") }
            let took = CFAbsoluteTimeGetCurrent() - began, header = await fetch(stream, "start.mp4") ?? Data()
            let isNumbered = path.contains("/formats/"), one = await read(header, (0..<count).compactMap { pieces[$0] }, decoded: isNumbered)
            // Again with a jump before every piece.
            let other = try TVStream(path: path, choice: choice)
            var jumped: [Int: Data] = [:]
            for number in (0..<count).sorted(by: { ($0 % 2, -$0) < ($1 % 2, -$1) }) { jumped[number] = await fetch(other, "p\(number).m4s") }
            let two = await read(header, (0..<count).compactMap { jumped[$0] }, decoded: isNumbered)
            if two.pictures.count != one.pictures.count { print("  … pieces of \((0..<count).map { "\(pieces[$0]?.count ?? -1)/\(jumped[$0]?.count ?? -1)" }), starting at \(stream.starts)") }
            let same = (0..<count).filter { pieces[$0] == jumped[$0] }.count

            var fine = pieces.count == count && one.trouble == nil && two.trouble == nil && one.pictures.isEmpty == stream.report.hasPrefix("picture none")
            fine = fine && one.pictures.count == two.pictures.count && zip(one.pictures, two.pictures).allSatisfy { abs($0.time - $1.time) < 0.002 && $0.number == $1.number }
            if choice.audio != nil { fine = fine && !one.sound.isEmpty && one.hole < 0.002 && two.hole < 0.002 }
            // Which picture shows when: 24 a second, and numbered.
            var off = 0.0, numbered = 0
            let late = path.contains("cut mid-scene") ? 2.219 : 0 // (made from 2.5 s on)
            if isNumbered {
                for picture in one.pictures.dropFirst() { if let number = picture.number { numbered += 1; off = max(off, abs(picture.time - TVStream.lead + late - Double(number) / 24)) } }
                if off > 0.09 { print("  … \(one.pictures.enumerated().map { String(format: "%d %.3f %d", $0, $1.time - TVStream.lead, $1.number ?? -1) }.joined(separator: ", "))") }
                fine = fine && numbered > one.pictures.count * 9 / 10 && off < 0.09
            }
            let last = one.pictures.last?.time ?? 0, heard = one.sound.last.map { $0.time + $0.length } ?? 0
            await say(fine, "\(name): \(stream.report); \(count) pieces in \(String(format: "%.1f", took)) s (\(same) the same after a jump), \(one.pictures.count) and \(two.pictures.count) pictures"
                + String(format: " from %.3f to %.3f s, at most %.3f s apart", (one.pictures.first?.time ?? 0) - TVStream.lead, last - TVStream.lead, one.gap) + (isNumbered ? String(format: ", %d with the right number, %.3f s off", numbered, off) : "")
                + String(format: "; sound from %.3f to %.3f s, %.4f and %.4f s of holes, of %.2f s", (one.sound.first?.time ?? 0) - TVStream.lead, heard - TVStream.lead, one.hole, two.hole, stream.duration) + (one.trouble ?? two.trouble).map { "; \($0)" }.orNothing)
            if path.contains("/shaped/") { await placed(path, one) }
        } catch { await say(false, "\(name): \(error)") }
    }

    /// Reads the pieces back as one film, with Apple's reader. (`decoded`: looks at every picture's number too,
    /// which takes long for a big one. Without, Apple's player is what decodes them: see `play`.)
    private static func read(_ header: Data, _ pieces: [Data], decoded: Bool) async -> Read {
        var read = Read()
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("tunnel-tv-\(ProcessInfo.processInfo.processIdentifier).mp4")
        defer { try? FileManager.default.removeItem(at: url) }
        // (Apple's reader counts each track from where its first piece begins, which that piece says.)
        var begins: [Double] = []
        if let first = pieces.first?.prefix(65_536) {
            var from = first.startIndex
            while let found = first.range(of: Data("tfdt".utf8), in: from..<first.endIndex) {
                begins.append(first[(found.upperBound + 4)..<(found.upperBound + 12)].reduce(0.0) { $0 * 256 + Double($1) })
                from = found.upperBound
            }
        }
        do {
            try pieces.reduce(into: header) { $0 += $1 }.write(to: url)
            let asset = AVURLAsset(url: url), reader = try AVAssetReader(asset: asset)
            let film = try await asset.loadTracks(withMediaType: .video).first, sound = try await asset.loadTracks(withMediaType: .audio).first
            if let film {
                let begins = (begins.first ?? 0) / Double(TVBoxes.pictureTicks)
                let output = AVAssetReaderTrackOutput(track: film, outputSettings: decoded ? [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA] : nil)
                output.alwaysCopiesSampleData = false
                reader.add(output)
                guard reader.startReading() else { throw reader.error ?? CocoaError(.fileReadUnknown) }
                while let sample = output.copyNextSampleBuffer() {
                    if !decoded { for one in (try? sample.sampleTimingInfos()) ?? [] where sample.numSamples > 0 { read.pictures.append((begins + one.presentationTimeStamp.seconds, nil)) } }
                    guard let image = sample.imageBuffer else { continue }
                    read.pictures.append((begins + sample.presentationTimeStamp.seconds, number(image)))
                }
                read.pictures.sort { $0.time < $1.time }
                if reader.status == .failed { read.trouble = "the picture: \(reader.error.map { "\($0)" } ?? "?")" }
            }
            if let sound {
                read.kind = try await sound.load(.formatDescriptions).first.map { CMFormatDescriptionGetMediaSubType($0) } ?? 0
                let begins = (begins.last ?? 0) / Double(try await sound.load(.naturalTimeScale))
                let reader = try AVAssetReader(asset: asset), output = AVAssetReaderTrackOutput(track: sound, outputSettings: [AVFormatIDKey: kAudioFormatLinearPCM, AVLinearPCMBitDepthKey: 32, AVLinearPCMIsFloatKey: true, AVLinearPCMIsNonInterleaved: false])
                reader.add(output)
                guard reader.startReading() else { throw reader.error ?? CocoaError(.fileReadUnknown) }
                while let sample = output.copyNextSampleBuffer() {
                    guard sample.numSamples > 0, let asbd = sample.formatDescription.flatMap({ CMAudioFormatDescriptionGetStreamBasicDescription($0)?.pointee }), let data = try? sample.dataBuffer?.dataBytes() else { continue }
                    let channels = Int(asbd.mChannelsPerFrame)
                    if read.planes.isEmpty { read.planes = Array(repeating: [], count: channels); read.rate = asbd.mSampleRate }
                    read.sound.append((begins + sample.presentationTimeStamp.seconds, sample.duration.seconds))
                    data.withUnsafeBytes { raw in
                        let samples = raw.bindMemory(to: Float.self)
                        for i in 0..<(samples.count / channels) { for c in 0..<channels { read.planes[c].append(samples[i * channels + c]) } }
                    }
                }
                if reader.status == .failed { read.trouble = "the sound: \(reader.error.map { "\($0)" } ?? "?")" }
            }
        } catch { read.trouble = "\(error)" }
        return read
    }

    private static let drawing = CIContext()
    private static func number(_ image: CVPixelBuffer) -> Int? {
        let picture = CIImage(cvPixelBuffer: image)
        return drawing.createCGImage(picture, from: picture.extent).flatMap(SelfTest.pictureNumber)
    }

    /// testdata/shaped: a burst from every speaker, half a second apart. In 5.1 the speakers behind share a place.
    private static func placed(_ path: String, _ read: Read) async {
        let name = URL(fileURLWithPath: path).deletingPathExtension().lastPathComponent
        let places = (try? String(contentsOf: URL(fileURLWithPath: path).deletingLastPathComponent().appendingPathComponent("places.txt"), encoding: .utf8)) ?? ""
        guard let place = places.split(separator: "\n").map({ $0.split(separator: " ") }).first(where: { $0.count == 3 && $0[0] == name }), let channels = Int(place[1]), let first = Double(place[2]) else { return }
        guard let start = read.sound.first?.time, !read.planes.isEmpty else { return await say(false, "\(name): no sound") }
        // (Apple's reader leaves out what it takes for the encoder's run-up at the start of a file, and counts from
        // there. Players of streams don't: there a packet is heard at the time it carries.)
        let isShaped = ProcessInfo.processInfo.environment["TUNNEL_SOUND"] == "shaped"
        let runUp = (name.hasPrefix("he-aac") && !isShaped ? 5186 : read.kind == kAudioFormatMPEG4AAC ? 2112 : 256) / read.rate
        var text: [String] = [], worst = 0.0
        for c in 0..<channels {
            let at = first + 0.5 * Double(c), middle = Int((at + TVStream.lead - start) * read.rate), near = max(0, middle - Int(0.2 * read.rate))..<max(0, middle + Int(0.2 * read.rate))
            var best = (channel: -1, at: 0.0, height: Float(0))
            for channel in read.planes.indices { for i in near where i < read.planes[channel].count { if abs(read.planes[channel][i]) > best.height { best = (channel, Double(i) / read.rate + start - TVStream.lead + runUp, abs(read.planes[channel][i])) } } }
            // (Night Mode flattens a burst's top: its middle is where it is, by its weight.)
            if isShaped, best.channel >= 0 {
                var weight = 0.0, sum = 0.0
                for i in near where i < read.planes[best.channel].count {
                    let height = Double(abs(read.planes[best.channel][i]))
                    if height > Double(best.height) * 0.3 { weight += height * height; sum += height * height * Double(i) }
                }
                best.at = sum / weight / read.rate + start - TVStream.lead + runUp
            }
            worst = max(worst, abs(best.at - at))
            text.append(String(format: "%d→%d %+.1f ms %.2f", c, best.channel, (best.at - at) * 1000, best.height))
        }
        await say(worst < 0.0015, "\(name): every burst at its time (\(text.joined(separator: ", ")))")
    }

    // MARK: Played

    @MainActor private static func play(_ path: String) async {
        let name = name(path), isNumbered = path.contains("/formats/")
        do {
            let choice = choice(path), began = Date()
            let stream = try await Task.detached { try TVStream(path: path, choice: choice) }.value, server = try TVServer(stream, .here)
            defer { server.stop(); stream.close() }
            guard let url = await server.start() else { return await say(false, "\(name): no server") }
            let opened = Date().timeIntervalSince(began)
            let item = AVPlayerItem(url: url), player = AVPlayer(playerItem: item)
            let output = AVPlayerItemVideoOutput(pixelBufferAttributes: [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA])
            item.add(output)
            player.isMuted = true
            player.allowsExternalPlayback = false
            let isHeardOnly = stream.report.hasPrefix("picture none")
            /// Waits for a picture from `time` on: how long that took, and how far its number is from its time.
            func picture(after time: Double) async -> (took: Double, off: Double?)? {
                let began = Date()
                while Date().timeIntervalSince(began) < 12, item.status != .failed {
                    let now = item.currentTime()
                    var shown = CMTime.invalid
                    if isHeardOnly, now.seconds > max(time, 0.05) { return (Date().timeIntervalSince(began), nil) }
                    if now.seconds >= time, output.hasNewPixelBuffer(forItemTime: now), let buffer = output.copyPixelBuffer(forItemTime: now, itemTimeForDisplay: &shown) {
                        let took = Date().timeIntervalSince(began)
                        return (took, isNumbered ? number(buffer).map { abs(shown.seconds + (path.contains("cut mid-scene") ? 2.219 : 0) - Double($0) / 24) } ?? 99 : nil)
                    }
                    try? await Task.sleep(for: .milliseconds(5))
                }
                return nil
            }
            player.play()
            func why() -> String {
                let error = item.error as NSError?
                return "\(item.status.rawValue) \(error.map { "\($0.domain) \($0.code) \($0.userInfo[NSUnderlyingErrorKey] ?? "")" } ?? player.reasonForWaitingToPlay?.rawValue ?? "playing") \(item.errorLog()?.events.map { "\($0.errorStatusCode) \($0.errorComment ?? "")" } ?? [])"
            }
            guard let first = await picture(after: 0) else {
                _ = stream.fetch(TVStream.start) { answer in print(answer.map { String(decoding: $0.data, as: UTF8.self) } ?? "no list") }
                return await say(false, "\(name): no picture came (\(stream.report); \(why()))")
            }
            // (It goes on once the player has enough to: later with four films at a time on one Mac's encoder.)
            while item.currentTime().seconds < 0.15, Date().timeIntervalSince(began) < 8 { try? await Task.sleep(for: .milliseconds(5)) }
            let runs = Date().timeIntervalSince(began)
            var pictures = 1
            let from = item.currentTime().seconds, until = Date(timeIntervalSinceNow: 1.5)
            while Date() < until {
                if output.hasNewPixelBuffer(forItemTime: item.currentTime()), output.copyPixelBuffer(forItemTime: item.currentTime(), itemTimeForDisplay: nil) != nil { pictures += 1 }
                try? await Task.sleep(for: .milliseconds(4))
            }
            let ran = item.currentTime().seconds - from
            var jumps: [String] = [], fine = ran > 0.8 && (pictures > 12 || isHeardOnly) && (first.off ?? 0) < (path.contains("cut mid-scene") ? 0.4 : 0.1) // (its first picture is held from 0 s on)
            for fraction in [0.72, 0.31, 0.9, 0.55] {
                let to = (stream.duration * fraction * 10).rounded() / 10
                player.seek(to: CMTime(seconds: to, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero, completionHandler: { _ in })
                try? await Task.sleep(for: .milliseconds(30))
                let landed = await picture(after: to - 0.05)
                fine = fine && landed != nil && (landed?.off ?? 0) < 0.1 && abs(item.currentTime().seconds - to) < 1.5
                jumps.append(landed.map { String(format: "%.1f s in %.2f", to, $0.took) + ($0.off.map { String(format: " (%.3f off)", $0) } ?? "") } ?? "\(to) s: nothing (\(why()))")
            }
            var facts: [String] = []
            for track in item.tracks { for format in (try? await track.assetTrack?.load(.formatDescriptions)) ?? [] {
                facts.append(fourCCString(CMFormatDescriptionGetMediaSubType(format)).trimmingCharacters(in: .whitespaces) + (CMAudioFormatDescriptionGetStreamBasicDescription(format).map { " \($0.pointee.mChannelsPerFrame) ch" } ?? ""))
            } }
            let words = (try? await item.asset.loadMediaSelectionGroup(for: .legible))??.options.filter { $0.mediaType != .closedCaption }.count ?? 0
            player.replaceCurrentItem(with: nil)
            await say(fine, "\(name): plays (\(stream.report); Apple says \(facts.joined(separator: ", ")), \(words) subtitles); " + String(format: "opened in %.2f s, began after %.2f s, ran after %.2f, %.2f s on and %d pictures in 1.5 s, making a piece takes %.2f of its time; jumps to ", opened, first.took, runs, ran, pictures, stream.pace) + jumps.joined(separator: ", "))
        } catch { await say(false, "\(name): \(error)") }
    }

}

// TUNNEL_SELFTEST=qa TUNNEL_PROBE=tv-player with an episode that has chapters and a next one: a film on a TV, for
// the viewer. This Mac stands in for the TV: Apple's player has the film, unheard, and is said to be on one.
extension TVTest {
    @MainActor static func player(_ player: PlayerWindowController) async {
        let first = player.model, check = SelfTest.check
        func wait(_ seconds: Double) async { try? await Task.sleep(for: .seconds(seconds)) }
        func until(_ seconds: Double, _ isSo: () -> Bool) async -> Bool {
            let end = Date().addingTimeInterval(seconds)
            while !isSo(), Date() < end { await wait(0.05) }
            return isSo()
        }
        /// Goes on by itself on the TV, from about there.
        func goesOn(_ model: PlayerModel, from place: Double, within: Double = 2.5) async -> (Bool, String) {
            let moves = await until(12) { model.onTV && model.time > place + 0.4 && !model.tv.isWaiting }
            let at = model.time
            await wait(0.6)
            return (moves && model.isPlaying && at < place + within && model.time > at + 0.25, String(format: "at %.1f s, then %.1f", at, model.time))
        }
        guard let window = player.window else { return }
        // TUNNEL_TV_LIST=real only opens macOS's own list once, which looks for TVs on the network at home: ask first.
        if TVPlayer.mayLook {
            first.touch()
            await wait(1)
            first.chooseTV()
            let opens = await until(5) { first.tv.isChoosing }
            await wait(4)
            check(opens && first.tv.isChoosing && !first.onTV && first.isPlaying, "macOS's list of TVs opens, and the film goes on meanwhile (\(first.tv.saying))")
            return
        }
        TVPlayer.pretends = true
        NSApp.accessibilitySetValue(true as NSNumber, forAttribute: NSAccessibility.Attribute(rawValue: "AXEnhancedUserInterface"))
        func thing(_ label: String) -> MouseTest.Thing? { MouseTest.things(in: window).first { $0.label == label && $0.role == "AXButton" } }
        func menu(_ title: String) -> NSMenuItem? { NSApp.mainMenu?.items.compactMap(\.submenu).flatMap(\.items).first { $0.title == title } }
        first.touch()
        await wait(0.5)
        check(thing("Play on a TV").map { $0.frame.width >= 44 && $0.frame.height >= 44 } ?? false, "the TV button is in the bar, with a name (\(thing("Play on a TV").map { "\($0.frame)" } ?? "none"))")
        check(first.tv.showList != nil, "the key and the menu bar can open its list")
        let hides = menu("Play on This Mac").map { !player.validateMenuItem($0) && $0.isHidden } ?? false
        check(hides, "“Play on This Mac” isn't in the menu bar while it does")

        // The list opened, and closed again without a choice: nothing changes here.
        first.tv.menuOpened()
        let ready = await until(6) { first.tv.saying.contains("1") && first.tv.asked > 2 }
        check(ready && !first.onTV && first.isPlaying && first.session.isPlaying, "with the list open the film goes on here, and its stream gets ready (\(first.tv.saying))")
        first.tv.menuClosed()
        await wait(1)
        check(!first.onTV && first.session.isPlaying && first.tv.player.isMuted, "closed without a choice, it goes on here")

        // A TV is chosen.
        let before = first.time
        first.tv.menuOpened()
        await wait(0.5)
        first.tv.menuClosed()
        first.tv.pretend(active: true)
        var (goes, how) = await goesOn(first, from: before, within: 4)
        check(goes, "chosen, the film goes on on the TV where it was (\(before) s; \(how); \(first.tv.saying))")
        check(!first.session.isPlaying, "and waits here")
        check(thing("Speed") == nil && thing("Picture in picture") == nil && thing("Audio and subtitles") != nil && thing("Play on This Mac") != nil, "the page says so, with a way back; speed and picture in picture aren't there")
        let nameless = LayoutTest.nameless(in: window)
        check(nameless.isEmpty, "everything on it that can be pressed has a name to say\(nameless.isEmpty ? "" : ", but not " + nameless.joined(separator: "; "))")
        await NetworkTest.photograph(window, "tv-page")
        first.setSpeed(2)
        first.stepFrame(forward: true)
        check(first.speed == 1 && first.isPlaying, "a speed or a step of one picture changes nothing on a TV")

        // Play, pause, jumps, the volume.
        first.togglePlay()
        await wait(0.5)
        let paused = first.time
        await wait(0.8)
        check(!first.isPlaying && abs(first.time - paused) < 0.05 && first.controlsVisible && !first.showPauseScreen, String(format: "pause stops it (%.2f, %.2f s)", paused, first.time))
        first.togglePlay()
        (goes, how) = await goesOn(first, from: paused)
        check(goes, "and play goes on (\(how))")
        await wait(0.6)
        first.tv.player.pause()
        let follows = await until(2) { !first.isPlaying }
        await wait(1.2)
        first.tv.player.play()
        let again = await until(3) { first.isPlaying }
        check(follows && again, "a press on the TV's own remote control shows here too (\(follows), \(again))")
        first.seek(to: 60)
        (goes, how) = await goesOn(first, from: 60)
        check(goes, "a jump lands (\(how))")
        first.skip(-10); first.skip(-10)
        check(first.place > 39 && first.place < 45, String(format: "two quick skips add up (%.1f s)", first.place))
        first.setVolume(0.4)
        check(first.tv.player.volume == 0.4, "the volume goes there too")
        first.seek(to: 10)
        let offered = await until(6) { first.shownSkip?.label == "Skip Intro" && !first.loading }
        first.takeSkip()
        (goes, how) = await goesOn(first, from: 23)
        check(offered && goes, "Skip Intro works (\(how))")
        await wait(4)
        check(first.controlsVisible && !first.showPauseScreen, "the controls stay, as on a remote control")

        // The sound and the subtitles change on the way.
        let sent = first.tv.saying, there = first.time
        Preferences.shared.dialogueBoost = .high
        var changed = await until(8) { first.tv.saying != sent }
        _ = await until(1) { first.tv.isWaiting }
        (goes, how) = await goesOn(first, from: there, within: 8)
        check(changed && goes, "Dialogue Boost is sent along (\(first.tv.saying); \(how))")
        Preferences.shared.dialogueBoost = .off
        changed = await until(8) { first.tv.saying.hasPrefix(sent.prefix(40)) && first.tv.saying.contains("as it is") }
        (goes, how) = await goesOn(first, from: there, within: 14)
        check(goes, "and left out again (\(how))")

        // Up Next: the next episode, on the same TV.
        first.seek(to: first.duration - 4)
        let next = await until(20) { player.model !== first }
        let second = player.model
        (goes, how) = await goesOn(second, from: 0, within: 6)
        check(next && goes && !first.onTV && second.volume == 0.4, "the next episode follows on the TV (\(second.url.lastPathComponent), \(how); \(second.tv.saying))")

        // The TV goes away.
        let last = second.time
        second.tv.pretend(active: false)
        check(second.tv.player.isMuted, "the TV gone, nothing is heard from the Mac")
        let back = await until(12) { !second.onTV }
        await wait(0.8)
        check(back && !second.isPlaying && !second.session.isPlaying && second.notice?.title == "The TV stopped playing" && abs(second.time - last) < 0.6,
              String(format: "the film is back here, paused where it was, and says why (%.1f and %.1f s, “%@”)", last, second.time, second.notice?.title ?? ""))
        await NetworkTest.photograph(window, "tv-gone")

        // To the TV again, paused; and back by the page's button.
        second.tv.menuOpened()
        await wait(0.8)
        second.tv.menuClosed()
        second.tv.pretend(active: true)
        await wait(1.5)
        let held = second.time
        check(second.onTV && !second.isPlaying && abs(held - second.session.currentTime) < 0.6, "a paused film goes over paused")
        second.togglePlay()
        (goes, how) = await goesOn(second, from: held)
        check(goes, "and plays from there (\(how))")
        if let button = thing("Play on This Mac") {
            // (Where the TV was when it was let go of: a busy Mac may take the click late.)
            var left = second.time
            let clicked = Date()
            await MouseTest.click(NSPoint(x: button.frame.midX, y: button.frame.midY), in: window)
            let here = await until(8) {
                if second.onTV { left = second.time }
                return !second.onTV && second.session.isPlaying
            }
            let took = Date().timeIntervalSince(clicked), back = second.session.currentTime
            await wait(1)
            check(here && second.isPlaying && abs(back - left) < 1 && second.time > back + 0.3,
                  String(format: "“Play on This Mac” brings it back where it was, playing (left at %.1f, back at %.1f s, then %.1f; %.1f s after the click)", left, back, second.time, took))
        } else { check(false, "“Play on This Mac” is on the page") }

        // By macOS's list: this Mac chosen again.
        second.tv.menuOpened()
        await wait(0.8)
        second.tv.menuClosed()
        second.tv.pretend(active: true)
        await wait(2.5)
        second.tv.menuOpened()
        second.tv.menuClosed()
        second.tv.pretend(active: false)
        let chosen = await until(3) { !second.onTV && second.session.isPlaying }
        check(chosen && second.notice == nil, "this Mac chosen in the list, it goes on here without a word")

        // The film's file has to go (its drive is ejected).
        second.tv.menuOpened()
        await wait(0.8)
        second.tv.menuClosed()
        second.tv.pretend(active: true)
        await wait(1)
        second.tv.letGoForTest()
        let left = await until(4) { !second.onTV }
        check(left && !second.isPlaying, "its file closed, the TV is let go of")
        await wait(0.3)
    }
}

private extension Optional where Wrapped == String { var orNothing: String { self ?? "" } }
