// `P9AirPlay --check <folder> <films…>`: makes twelve seconds of each into a stream, serves it on this Mac alone, and plays it
// silently, without a window, in Apple's own film player: the one that sends films to a TV. Prints a row per film: what was
// done to it, how fast that went, how soon it began and landed after a jump, and what Apple made of it.
import AVFoundation
import CoreImage

enum Check {
    static func one(_ film: String, in folder: URL, lossless: Bool, from start: Double) async -> String {
        let name = (film as NSString).lastPathComponent
        do {
            let plan = try Repack.plan(film, lossless: lossless), start = Repack.beginning(film, plan, near: start)
            try? FileManager.default.removeItem(at: folder)
            try Repack.writeMaster(film, plan, from: start, seconds: 12, into: folder)
            let making = Date()
            let made = try Repack.run(Repack.ffmpeg, Repack.arguments(film, plan, from: start, seconds: 12, into: folder))
            let took = Date().timeIntervalSince(making)
            let row = "| \(name) | \(plan.picture) | \(plan.sound) | \(plan.words) | \(String(format: "%.1f", took)) s"
            guard made.status == 0 else { return "\(row) | FAILED to make: \(made.errors.prefix(200).replacingOccurrences(of: "\n", with: " ")) |" }
            let server = try Server(folder, .local)
            defer { server.stop() }
            guard let url = await server.start() else { return "\(row) | FAILED: no server |" }
            return "\(row) | \(await play(url, keep: folder.deletingLastPathComponent().appendingPathComponent(name + ".jpg"))) |"
        } catch { return "| \(name) | FAILED: \(error.localizedDescription) |" }
    }

    @MainActor static func play(_ url: URL, keep: URL) async -> String {
        let item = AVPlayerItem(url: url), player = AVPlayer(playerItem: item)
        let output = AVPlayerItemVideoOutput(pixelBufferAttributes: [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr10BiPlanarVideoRange])
        item.add(output)
        player.isMuted = true
        player.allowsExternalPlayback = false
        func failed() -> String? { item.status == .failed ? "FAILED: \((item.error as NSError?).map { "\($0.domain) \($0.code) \($0.localizedDescription) \(($0.userInfo[NSUnderlyingErrorKey] as? NSError).map { "\($0.domain) \($0.code)" } ?? "")" } ?? "?")" : nil }
        /// Waits for a picture from `time` on; how long that took.
        func picture(after time: Double) async -> (CVPixelBuffer, Double)? {
            let began = Date()
            while Date().timeIntervalSince(began) < 10, item.status != .failed {
                let now = item.currentTime()
                if output.hasNewPixelBuffer(forItemTime: now), now.seconds >= time, let buffer = output.copyPixelBuffer(forItemTime: now, itemTimeForDisplay: nil) { return (buffer, Date().timeIntervalSince(began)) }
                try? await Task.sleep(for: .milliseconds(10))
            }
            return nil
        }
        player.play()
        guard let first = await picture(after: 0) else { return failed() ?? "FAILED: no picture came (\(item.status.rawValue), \(player.reasonForWaitingToPlay?.rawValue ?? "playing"), \(item.errorLog()?.events.map { "\($0.errorStatusCode) \($0.errorComment ?? "")" } ?? []))" }
        var pictures = 1, last = first.0
        let until = Date(timeIntervalSinceNow: 2)
        while Date() < until {
            if output.hasNewPixelBuffer(forItemTime: item.currentTime()), let next = output.copyPixelBuffer(forItemTime: item.currentTime(), itemTimeForDisplay: nil) { pictures += 1; last = next }
            try? await Task.sleep(for: .milliseconds(4))
        }
        let clock = item.currentTime().seconds
        var facts: [String] = []
        for track in item.tracks {
            for format in (try? await track.assetTrack?.load(.formatDescriptions)) ?? [] {
                let kind = CMFormatDescriptionGetMediaSubType(format), name = String((0..<4).map { Character(UnicodeScalar(UInt8(kind >> (24 - 8 * $0) & 255))) }).trimmingCharacters(in: .whitespaces)
                let layout = CMAudioFormatDescriptionGetStreamBasicDescription(format).map { " \($0.pointee.mChannelsPerFrame) ch" } ?? ""
                let atoms = (CMFormatDescriptionGetExtension(format, extensionKey: kCMFormatDescriptionExtension_SampleDescriptionExtensionAtoms) as? [String: Any])?.keys.filter { $0.hasPrefix("dv") } ?? []
                facts.append(name + layout + (atoms.isEmpty ? "" : " + \(atoms.joined())"))
            }
        }
        let transfer = CVBufferCopyAttachment(last, kCVImageBufferTransferFunctionKey, nil) as? String ?? "?"
        print("  … \(pictures) pictures, clock \(clock), \(facts)")
        let words = (try? await item.asset.loadMediaSelectionGroup(for: .legible))??.options.filter { $0.mediaType != .closedCaption }.count ?? 0
        let size = "\(CVPixelBufferGetWidth(last))×\(CVPixelBufferGetHeight(last))"
        if let small = Optional(CIImage(cvPixelBuffer: last)).map({ $0.transformed(by: .init(scaleX: 320 / $0.extent.width, y: 320 / $0.extent.width)) }) {
            try? CIContext().writeJPEGRepresentation(of: small, to: keep, colorSpace: CGColorSpace(name: CGColorSpace.sRGB)!)
        }
        let jumping = Date()
        player.seek(to: CMTime(seconds: 8, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero, completionHandler: { _ in }) // (not waited for: with some sound it never ends)
        let jump = await picture(after: 7.9).map { ($0.0, Date().timeIntervalSince(jumping)) }
        player.pause()
        player.replaceCurrentItem(with: nil)
        return "\(size) \(transfer.replacingOccurrences(of: "ITU_R_", with: "").replacingOccurrences(of: "SMPTE_ST_", with: "")), \(facts.joined(separator: ", ")), \(words) subtitles, \(pictures) pictures in 2 s, began \(String(format: "%.2f", first.1)) s, clock \(String(format: "%.1f", clock)), jump \(jump.map { String(format: "%.2f s", $0.1) } ?? "FAILED")"
    }
}
