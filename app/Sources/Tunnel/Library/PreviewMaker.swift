// Silent previews (D85), made by Tunnel from the film itself, on this Mac: a few good moments from its
// early part, cut where the film cuts and dissolving into each other, about twenty seconds in all.
//
//   1. Look: a still every so often from the first 4% to 40% of the film. Apple's Vision says how good each
//      looks and where faces are; dark ones and pages of writing are passed over.
//   2. Pick: the best from each stretch, so the moments are spread out and the ending is never given away.
//   3. Cut: around each, the unbroken shot it's in, so a scene starts and ends where the film's own do.
//   4. Make: one small film without sound or black bars, in standard range, which Apple's player plays.
//
// It only reads the film. Nothing leaves the Mac.
//
// A film in the cloud (D113) is read sparingly: a few places, spread over the same part, each only until it has given
// an unbroken shot worth showing. Four of those are enough.
import AVFoundation
import CoreImage
import CoreImage.CIFilterBuiltins
import CTunnel
import Vision

/// What's in a preview: which moments of the film, and where each is in the small film made of them.
struct Preview: Codable, Equatable, Sendable {
    struct Scene: Codable, Equatable, Sendable {
        /// Where it is in the film.
        var at: Double, until: Double
        /// Where it is in the preview.
        var from: Double, to: Double
    }

    /// Raised when Tunnel makes them better: old ones are made again.
    static let version = 1
    var version = Self.version
    /// None: nothing in the film would do, and it isn't tried again.
    var scenes: [Scene] = []

    /// How much of it to show someone who has seen the film up to `place` (nil: they haven't started, or know
    /// it all): only what they've seen. Nil when that's too little.
    func length(seenUpTo place: Double?) -> Double? {
        let shown = place.map { place in scenes.filter { $0.until <= place } } ?? scenes
        return shown.count >= 2 ? shown.last?.to : nil
    }
}

final class PreviewMaker: @unchecked Sendable {
    /// How it may read the film.
    enum Reading: Equatable, Sendable {
        /// It's on a disk.
        case freely
        /// It's in the cloud, and the viewer said yes: a few small pieces come down, this many bytes at the most.
        case sparingly(most: Int)
        /// It's in the cloud: only what's on this Mac already, from when it was played. Nothing comes down.
        case whatIsHere
    }

    private let path: String
    private let duration: Double
    private let reading: Reading
    /// What's in the film, when it was read sparingly: the library didn't know yet.
    private(set) var contents: Library.Contents?
    private let lock = NSLock()
    private var stopped = false
    /// Only while it works, so that `stop(andWait:)` returns with the film's file closed.
    private let working = NSCondition()
    private var isWorking = false
    /// For the self-test: what it did, and how long each part took.
    private(set) var report = ""

    init(path: String, duration: Double, reading: Reading = .freely) { (self.path, self.duration, self.reading) = (path, duration, reading) }

    /// Stops soon: a film is about to play, or its drive is on its way out (`andWait`: not before the file is closed).
    func stop(andWait: Bool = false) {
        lock.withLock { stopped = true }
        guard andWait else { return }
        working.lock()
        while isWorking { working.wait() }
        working.unlock()
    }

    private var isStopped: Bool { lock.withLock { stopped } }

    /// The part of the film moments come from, and the most of them.
    static let part = 0.04...0.40, mostScenes = 5
    /// A scene's length, in seconds, and how long one takes to dissolve into the next.
    private static let shortest = 2.6, longest = 4.6, dissolve = 0.5
    /// The preview is this wide at most, in pixels.
    private static let width = 1920.0

    /// Makes the preview at `output`. An empty one when nothing in the film would do; nil when it was stopped or
    /// went wrong. Takes some seconds: call it away from the main thread.
    func make(at output: URL) -> Preview? {
        working.lock(); isWorking = true; working.unlock()
        let preview = switch reading { // (when it returns, the film's file is closed)
        case .freely: work(at: output)
        case .sparingly(let most): workSparingly(at: output, most: most)
        case .whatIsHere: CloudFile.leavingAway { workSparingly(at: output, most: .max) }
        }
        working.lock(); isWorking = false; working.broadcast(); working.unlock()
        return preview
    }

    private func work(at output: URL) -> Preview? {
        guard duration >= 120, !isStopped else { return isStopped ? nil : Preview() }
        let began = Date()
        let stills = lookAround()
        guard !isStopped else { return nil }
        let looked = Date()
        guard let stills, !stills.isEmpty else { return Preview() }
        // (Dolby Vision without a standard picture underneath gave no stills, so it never gets here.)
        guard let reader = SceneReader(path) else { return nil }
        var shots: [(at: Double, until: Double)] = []
        for still in Self.pick(stills, duration: duration) {
            guard !isStopped else { return nil }
            guard shots.count < Self.mostScenes else { break }
            guard let shot = shot(around: still.time, reader), !shots.contains(where: { abs($0.at - shot.at) < 5 }) else { continue }
            shots.append(shot)
        }
        shots.sort { $0.at < $1.at }
        let cut = Date()
        guard shots.count >= 2 else { return isStopped ? nil : Preview() }
        let scenes = write(shots, from: reader, crop: Self.bars(stills), to: output)
        report = String(format: "%d stills in %.1f s, %d scenes found in %.1f s, made in %.1f s: ", stills.count, looked.timeIntervalSince(began),
                        shots.count, cut.timeIntervalSince(looked), Date().timeIntervalSince(cut))
            + shots.map { String(format: "%@ for %.1f s", clockText($0.at), $0.until - $0.at) }.joined(separator: ", ")
        guard let scenes, !isStopped else { try? FileManager.default.removeItem(at: output); return nil }
        return Preview(scenes: scenes)
    }

    // MARK: A film in the cloud

    /// Enough scenes for one; and how long it may take to find them, in seconds.
    private static let fewScenes = 4, patience = 60.0
    /// The shortest film that gets one. (A self-test has a short film in a real cloud.)
    private static let shortestFilm = SelfTest.enabled ? ProcessInfo.processInfo.environment["TUNNEL_PREVIEW_SHORTEST"].flatMap(Double.init) ?? 120 : 120

    /// Places from 0 to 1, each as far as can be from those before it: the first few already cover all of it.
    static func spread(_ count: Int) -> [Double] {
        (1...count).map { n in
            var (rest, part, place) = (n, 0.5, 0.0)
            while rest > 0 { (place, part, rest) = (place + part * Double(rest % 2), part / 2, rest / 2) }
            return place
        }
    }

    private func workSparingly(at output: URL, most: Int) -> Preview? {
        let began = Date(), before = CloudFile.here(path)
        guard var reader = SceneReader(path) else { return nil }
        let contents = reader.contents
        self.contents = contents
        let duration = duration > 0 ? duration : contents.duration ?? 0
        guard !isStopped else { return nil }
        guard duration >= Self.shortestFilm, reader.hasStandardPicture else { return Preview() }
        /// What came down for it. (Where the service doesn't say, everything that was read.)
        func fetched() -> Int {
            let grown = Int(CloudFile.here(path) - before)
            return grown > 0 ? grown : read + reader.bytes
        }
        var read = 0
        /// Past a part that couldn't be read.
        func openAgain() -> Bool {
            guard reader.isBroken else { return true }
            guard let another = SceneReader(path) else { return false }
            read += reader.bytes
            reader = another
            return true
        }
        let from = duration * Self.part.lowerBound, to = duration * Self.part.upperBound, onlyHere = reading == .whatIsHere
        var shots: [(at: Double, until: Double)] = [], stills: [Still] = [], looks = 0
        for place in Self.spread(onlyHere ? 31 : 15) {
            guard !isStopped else { return nil }
            guard shots.count < Self.fewScenes, fetched() < most, Date().timeIntervalSince(began) < Self.patience else { break }
            let time = from + (to - from) * place
            guard !shots.contains(where: { abs($0.at - time) < 12 }) else { continue }
            guard openAgain() else { return nil }
            looks += 1
            guard let shot = moment(near: time, reader, &stills, until: { fetched() >= most }), !shots.contains(where: { abs($0.at - shot.at) < 5 }) else { continue }
            shots.append(shot)
        }
        shots.sort { $0.at < $1.at }
        let found = Date()
        guard !isStopped else { return nil }
        // (Nothing would do in all it looked at. With only a part of the film here, or a slow connection, it's no verdict.)
        guard shots.count >= 2 else { return !onlyHere && !stills.isEmpty && (looks >= 10 || fetched() >= most) ? Preview() : nil }
        guard openAgain() else { return nil }
        let scenes = write(shots, from: reader, crop: Self.bars(stills), to: output)
        report = String(format: "%d scenes in %d places in %.1f s, %.1f MB read, %.1f MB fetched, made in %.1f s: ", shots.count, looks, found.timeIntervalSince(began),
                        Double(read + reader.bytes) / 1e6, Double(CloudFile.here(path) - before) / 1e6, Date().timeIntervalSince(found))
            + shots.map { String(format: "%@ for %.1f s", clockText($0.at), $0.until - $0.at) }.joined(separator: ", ")
        guard let scenes, !isStopped else { try? FileManager.default.removeItem(at: output); return nil }
        return Preview(scenes: scenes)
    }

    /// The first unbroken shot worth showing from the full picture at `time` on. It's given up soon where the picture
    /// is dark or plain, and after nine seconds anyway.
    private func moment(near time: Double, _ reader: SceneReader, _ stills: inout [Still], until isEnough: () -> Bool) -> (at: Double, until: Double)? {
        guard reader.jump(to: time) else { return nil }
        var first: Double?, start = 0.0, last = 0.0, before: [Float]?, changes: [Float] = [], good: Bool?, dark = false
        func shot() -> (at: Double, until: Double)? {
            let shot = (at: start + 0.06, until: min(last - 0.1, start + 0.06 + Self.longest))
            return good == true && !dark && shot.until - shot.at >= Self.shortest ? shot : nil
        }
        while let frame = autoreleasepool(invoking: { reader.next() }) {
            guard !isStopped else { return nil }
            let now = frame.pts.seconds
            guard now.isFinite else { break }
            let (look, light) = Self.sketch(frame.image)
            if let before {
                let change = zip(look, before).reduce(0) { $0 + abs($1.0 - $1.1) } / Float(look.count)
                let usual = changes.suffix(12).sorted()[safe: min(12, changes.count) / 2] ?? 0
                if change > 0.3, change > usual * 3.5 {
                    if let shot = shot() { return shot }
                    (start, good, dark) = (now, nil, false)
                    changes.removeAll()
                } else {
                    changes.append(change)
                }
            } else {
                (first, start) = (now, now)
            }
            if light < 0.03 { dark = true }
            (before, last) = (look, now)
            if good == nil, now - start >= 0.8 {
                let still = autoreleasepool { Thumbnails.render(frame.image, width: 640, pixelAspect: Thumbnails.pixelShape(frame.image)).map { Self.judge($0, at: now) } }
                still.map { stills.append($0) }
                good = (still?.worth ?? -1) > 0.15
            }
            let looked = now - (first ?? now)
            if now - start > Self.longest + 0.2 || looked > 9 || (good == false && looked > 4) || isEnough() { return shot() }
        }
        return shot()
    }

    // MARK: Looking

    struct Still {
        var time: Double
        /// How good a moment it is; below nothing, not at all.
        var worth: Double
        /// How much of the picture's top, bottom, left and right is black, as shares of it; nil when it's too dark to tell.
        var bars: (top: Double, bottom: Double, left: Double, right: Double)?
    }

    private func lookAround() -> [Still]? {
        let pictures = Thumbnails(path: path, width: 640)
        defer { pictures.letGo(forGood: true) }
        let from = duration * Self.part.lowerBound, to = duration * Self.part.upperBound
        let count = min(60, max(20, Int((to - from) / 5)))
        var stills: [Still] = [], failures = 0
        for n in 0..<count {
            guard !isStopped else { return nil }
            guard failures < 8 else { break }
            NetworkReading.giveWay { self.isStopped }
            let time = from + (to - from) * (Double(n) + 0.5) / Double(count)
            guard let seen = pictures.look(at: time) else { failures += 1; continue }
            // (A film with few full pictures gives the same one twice.)
            if let last = stills.last, abs(last.time - seen.time) < 1 { continue }
            stills.append(autoreleasepool { Self.judge(seen.picture, at: seen.time) })
        }
        return stills
    }

    static func judge(_ picture: CGImage, at time: Double) -> Still {
        let grey = Grey(picture)
        var still = Still(time: time, worth: -1, bars: grey.bars)
        // Too dark or bright to make out, a plain card, or a page of writing.
        guard (0.05...0.85).contains(grey.mean), grey.spread > 0.045, CreditsFinder.measure(picture).lines < 2 else { return still }
        let beauty = VNCalculateImageAestheticsScoresRequest(), faces = VNDetectFaceRectanglesRequest()
        try? VNImageRequestHandler(cgImage: picture).perform([beauty, faces])
        let seen = beauty.results?.first, biggest = faces.results?.map(\.boundingBox.height).max() ?? 0
        still.worth = Double(seen?.overallScore ?? 0) + (biggest > 0 ? 0.25 : 0) + min(biggest, 0.5) * 0.4
            + min(grey.mean, 0.35) * 0.6 + grey.spread * 0.6 - (seen?.isUtility == true ? 0.5 : 0)
        return still
    }

    /// The moments to try, the best first: one from each fifth of the part looked at, then the next best that
    /// aren't close to those.
    static func pick(_ stills: [Still], duration: Double) -> [Still] {
        let good = stills.filter { $0.worth > 0.15 }.sorted { $0.worth > $1.worth }
        let from = duration * part.lowerBound, stretch = duration * (part.upperBound - part.lowerBound) / Double(mostScenes)
        var picked: [Still] = [], stretches = Set<Int>()
        for still in good where stretches.insert(Int((still.time - from) / stretch)).inserted { picked.append(still) }
        for still in good where picked.count < mostScenes * 3 && !picked.contains(where: { abs($0.time - still.time) < stretch * 0.3 }) { picked.append(still) }
        return picked
    }

    /// The black bars to leave out: as much as every still that can tell has.
    static func bars(_ stills: [Still]) -> (top: Double, bottom: Double, left: Double, right: Double) {
        let known = stills.compactMap(\.bars)
        guard known.count >= 3 else { return (0, 0, 0, 0) }
        func least(_ side: (((top: Double, bottom: Double, left: Double, right: Double)) -> Double)) -> Double {
            let share = known.map(side).min() ?? 0
            return share > 0.01 && share < 0.3 ? share + 0.004 : 0 // (a little more: a bar's edge is often soft)
        }
        return (least(\.top), least(\.bottom), least(\.left), least(\.right))
    }

    /// A small grey copy of a picture, to measure.
    private struct Grey {
        static let width = 160, height = 120
        private(set) var mean = 0.0, spread = 0.0
        private(set) var bars: (top: Double, bottom: Double, left: Double, right: Double)?

        init(_ picture: CGImage) {
            let (width, height) = (Self.width, Self.height)
            var grey = [UInt8](repeating: 0, count: width * height)
            grey.withUnsafeMutableBytes { bytes in
                guard let context = CGContext(data: bytes.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width,
                                              space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return }
                context.interpolationQuality = .medium
                context.draw(picture, in: CGRect(x: 0, y: 0, width: width, height: height))
            }
            let light = grey.map { Double($0) / 255 }
            mean = light.reduce(0, +) / Double(light.count)
            spread = (light.reduce(0) { $0 + ($1 - mean) * ($1 - mean) } / Double(light.count)).squareRoot()
            guard mean > 0.09 else { return }
            func dark(_ pixels: some Sequence<Int>) -> Bool { !pixels.contains { grey[$0] > 22 } }
            func row(_ y: Int) -> Bool { dark((0..<width).lazy.map { y * width + $0 }) }
            func column(_ x: Int) -> Bool { dark((0..<height).lazy.map { $0 * width + x }) }
            bars = (Double((0..<height).first { !row($0) } ?? 0) / Double(height), Double((0..<height).first { !row(height - 1 - $0) } ?? 0) / Double(height),
                    Double((0..<width).first { !column($0) } ?? 0) / Double(width), Double((0..<width).first { !column(width - 1 - $0) } ?? 0) / Double(width))
        }
    }

    // MARK: Cutting

    /// The unbroken shot a moment is in, or a longer one right beside it.
    private func shot(around time: Double, _ reader: SceneReader) -> (at: Double, until: Double)? {
        let from = max(0, time - 4), to = time + 8
        guard reader.jump(to: from) else { return nil }
        var cuts: [Double] = [], last: Double?, before: [Float]?, changes: [Float] = [], dark: [ClosedRange<Double>] = []
        while let frame = autoreleasepool(invoking: { reader.next(from: CMTime(seconds: from, preferredTimescale: 90_000)) }) {
            guard !isStopped else { return nil }
            let now = frame.pts.seconds
            guard now.isFinite, now < to else { break }
            let (look, light) = Self.sketch(frame.image)
            if let before {
                let change = zip(look, before).reduce(0) { $0 + abs($1.0 - $1.1) } / Float(look.count)
                let usual = changes.suffix(12).sorted()[safe: min(12, changes.count) / 2] ?? 0
                if change > 0.3, change > usual * 3.5 { cuts.append(now); changes.removeAll() } else { changes.append(change) }
            } else {
                cuts.append(now)
            }
            if light < 0.03 { dark.append(now...now + 0.05) }
            (before, last) = (look, now)
        }
        guard let last else { return nil }
        let shots = zip(cuts, cuts.dropFirst() + [last]).map { (at: $0 + 0.06, until: $1 - 0.1) }
        let near = shots.filter { $0.until > time - 0.5 && $0.at < time + 3.5 && $0.until - $0.at >= Self.shortest }
        // The one it's in if that's long enough, else the longest.
        guard var shot = near.first(where: { $0.at <= time && $0.until >= time }) ?? near.max(by: { $0.until - $0.at < $1.until - $1.at }) else { return nil }
        if shot.until - shot.at > Self.longest {
            shot.at = min(max(shot.at, time - 1), shot.until - Self.longest)
            shot.until = shot.at + Self.longest
        }
        return dark.contains { $0.lowerBound > shot.at && $0.upperBound < shot.until } ? nil : shot
    }

    /// A picture in 24 by 14 greys, evened out so that a cut between two dark pictures shows as well as between
    /// bright ones; and how light it is.
    private static func sketch(_ image: CVPixelBuffer) -> (look: [Float], light: Float) {
        let (columns, rows) = (24, 14)
        var cells = [Float](repeating: 0, count: columns * rows)
        CVPixelBufferLockBaseAddress(image, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(image, .readOnly) }
        guard let base = CVPixelBufferGetBaseAddressOfPlane(image, 0) else { return (cells, 0) }
        let width = CVPixelBufferGetWidthOfPlane(image, 0), height = CVPixelBufferGetHeightOfPlane(image, 0), stride = CVPixelBufferGetBytesPerRowOfPlane(image, 0)
        let deep = stride >= width * 2 // (two bytes a pixel: the upper one says enough)
        for row in 0..<rows {
            for column in 0..<columns {
                var sum = 0
                for y in 0..<4 {
                    let line = base.advanced(by: (row * 4 + y) * height / (rows * 4) * stride).assumingMemoryBound(to: UInt8.self)
                    for x in 0..<4 {
                        let place = (column * 4 + x) * width / (columns * 4)
                        sum += Int(line[deep ? place * 2 + 1 : place])
                    }
                }
                cells[row * columns + column] = Float(max(0, sum - 16 * 16)) / (16 * 219)
            }
        }
        let mean = cells.reduce(0, +) / Float(cells.count)
        let spread = (cells.reduce(0) { $0 + ($1 - mean) * ($1 - mean) } / Float(cells.count)).squareRoot()
        return (cells.map { $0 / max(0.03, spread) }, mean)
    }

    // MARK: Making

    private static let context = CIContext(options: [.cacheIntermediates: false, .workingFormat: CIFormat.RGBAh])
    private static let television = CGColorSpace(name: CGColorSpace.itur_709)!

    private func write(_ shots: [(at: Double, until: Double)], from reader: SceneReader, crop: (top: Double, bottom: Double, left: Double, right: Double),
                       to output: URL) -> [Preview.Scene]? {
        try? FileManager.default.removeItem(at: output)
        guard let writer = try? AVAssetWriter(outputURL: output, fileType: .mp4) else { return nil }
        writer.shouldOptimizeForNetworkUse = true // (its index first, so that it opens at once)
        var input: AVAssetWriterInput?, adaptor: AVAssetWriterInputPixelBufferAdaptor?, size = CGSize.zero
        var scenes: [Preview.Scene] = []
        var base = 0.0 // where the scene being written starts in the preview
        var tail: [CIImage] = [], holding: [CVPixelBuffer] = [] // the end of the one before, to dissolve from
        var written = -1.0

        func open(for picture: CVPixelBuffer) -> Bool {
            let shape = shapeOf(picture, crop: crop)
            let width = min(Self.width, shape.width)
            size = CGSize(width: (width / 2).rounded() * 2, height: (width * shape.height / shape.width / 2).rounded() * 2)
            let made = AVAssetWriterInput(mediaType: .video, outputSettings: [
                AVVideoCodecKey: AVVideoCodecType.hevc,
                AVVideoWidthKey: size.width, AVVideoHeightKey: size.height,
                AVVideoColorPropertiesKey: [AVVideoColorPrimariesKey: AVVideoColorPrimaries_ITU_R_709_2,
                                            AVVideoTransferFunctionKey: AVVideoTransferFunction_ITU_R_709_2,
                                            AVVideoYCbCrMatrixKey: AVVideoYCbCrMatrix_ITU_R_709_2],
                AVVideoCompressionPropertiesKey: [
                    AVVideoAverageBitRateKey: max(900_000, 4_800_000 * size.width * size.height / (1920 * 1080)),
                    AVVideoProfileLevelKey: kVTProfileLevel_HEVC_Main10_AutoLevel, // (ten bits: no bands in a dark sky)
                    AVVideoMaxKeyFrameIntervalDurationKey: 3,
                    kVTCompressionPropertyKey_MaximizePowerEfficiency as String: true,
                ],
            ])
            made.expectsMediaDataInRealTime = false
            let pictures = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: made, sourcePixelBufferAttributes: [
                kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr10BiPlanarVideoRange,
                kCVPixelBufferWidthKey as String: size.width, kCVPixelBufferHeightKey as String: size.height,
                kCVPixelBufferIOSurfacePropertiesKey as String: [String: Any](), kCVPixelBufferMetalCompatibilityKey as String: true,
            ])
            guard writer.canAdd(made) else { return false }
            writer.add(made)
            guard writer.startWriting() else { return false }
            writer.startSession(atSourceTime: .zero)
            (input, adaptor) = (made, pictures)
            return true
        }
        func render(_ image: CIImage) -> CVPixelBuffer? {
            guard let pool = adaptor?.pixelBufferPool else { return nil }
            var buffer: CVPixelBuffer?
            CVPixelBufferPoolCreatePixelBuffer(nil, pool, &buffer)
            guard let buffer else { return nil }
            CVBufferSetAttachments(buffer, [kCVImageBufferColorPrimariesKey: kCVImageBufferColorPrimaries_ITU_R_709_2,
                                            kCVImageBufferTransferFunctionKey: kCVImageBufferTransferFunction_ITU_R_709_2,
                                            kCVImageBufferYCbCrMatrixKey: kCVImageBufferYCbCrMatrix_ITU_R_709_2] as CFDictionary, .shouldPropagate)
            Self.context.render(image, to: buffer, bounds: CGRect(origin: .zero, size: size), colorSpace: Self.television)
            return buffer
        }
        func append(_ buffer: CVPixelBuffer, at time: Double) -> Bool {
            guard time > written, let input, let adaptor else { return time <= written }
            while !input.isReadyForMoreMediaData {
                guard !isStopped, writer.status == .writing else { return false }
                Thread.sleep(forTimeInterval: 0.002)
            }
            written = time
            return adaptor.append(buffer, withPresentationTime: CMTime(seconds: time, preferredTimescale: 90_000))
        }

        for (number, shot) in shots.enumerated() {
            guard reader.jump(to: shot.at) else { continue }
            let isLast = number == shots.count - 1
            var first: Double?, latest = -1.0, count = 0, held: [(buffer: CVPixelBuffer, time: Double)] = []
            var failed = false
            while !failed {
                guard !isStopped else { writer.cancelWriting(); return nil }
                let more: Bool = autoreleasepool {
                    guard let frame = reader.next(from: CMTime(seconds: shot.at, preferredTimescale: 90_000)), frame.pts.isValid, frame.pts.seconds < shot.until else { return false }
                    let now = frame.pts.seconds
                    // At most thirty pictures a second: a quiet moving picture behind words needs no more.
                    guard first == nil || now - latest > 1 / 31.0 else { return true }
                    if input == nil, !open(for: frame.image) { failed = true; return false }
                    latest = now
                    let start = first ?? now
                    first = start
                    var image = fitted(frame.image, crop: crop, to: size)
                    if count < tail.count { // dissolving from the scene before
                        let mix = CIFilter.dissolveTransition()
                        (mix.inputImage, mix.targetImage, mix.time) = (tail[count], image, Float(count + 1) / Float(tail.count + 1))
                        image = mix.outputImage ?? image
                    }
                    count += 1
                    guard let buffer = render(image) else { failed = true; return false }
                    if !isLast, now > shot.until - Self.dissolve {
                        held.append((buffer, base + now - start)) // the next scene dissolves over these
                    } else if !append(buffer, at: base + now - start) { failed = true }
                    return !failed
                }
                if !more { break }
            }
            guard !failed else { writer.cancelWriting(); return nil }
            guard let first, latest > first else { continue }
            let end = base + latest - first
            scenes.append(Preview.Scene(at: first, until: latest, from: base, to: held.first?.time ?? end))
            holding = held.map(\.buffer)
            tail = holding.map { CIImage(cvPixelBuffer: $0) }
            base = held.first?.time ?? end + 0.04
        }
        guard let input, writer.status == .writing, scenes.count >= 2 else { writer.cancelWriting(); return nil }
        input.markAsFinished()
        let done = DispatchSemaphore(value: 0)
        writer.finishWriting { done.signal() }
        done.wait()
        return writer.status == .completed ? scenes : nil
    }

    /// The picture's size as it's meant to be seen, without its bars.
    private func shapeOf(_ picture: CVPixelBuffer, crop: (top: Double, bottom: Double, left: Double, right: Double)) -> CGSize {
        let aspect = Thumbnails.pixelShape(picture)
        return CGSize(width: Double(CVPixelBufferGetWidth(picture)) * aspect * (1 - crop.left - crop.right),
                      height: Double(CVPixelBufferGetHeight(picture)) * (1 - crop.top - crop.bottom))
    }

    private func fitted(_ picture: CVPixelBuffer, crop: (top: Double, bottom: Double, left: Double, right: Double), to size: CGSize) -> CIImage {
        let image = Thumbnails.standardRange(picture), full = image.extent
        // (Core Image counts from the bottom.)
        let part = CGRect(x: full.minX + full.width * crop.left, y: full.minY + full.height * crop.bottom,
                          width: full.width * (1 - crop.left - crop.right), height: full.height * (1 - crop.top - crop.bottom))
        let resize = CIFilter.lanczosScaleTransform()
        resize.inputImage = image.cropped(to: part).transformed(by: CGAffineTransform(translationX: -part.minX, y: -part.minY)).clampedToExtent()
        resize.scale = Float(size.height / part.height)
        resize.aspectRatio = Float((size.width / part.width) / (size.height / part.height))
        return (resize.outputImage ?? image).cropped(to: CGRect(origin: .zero, size: size))
    }
}

private extension Array {
    subscript(safe index: Int) -> Element? { indices.contains(index) ? self[index] : nil }
}
