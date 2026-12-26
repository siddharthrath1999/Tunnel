// TUNNEL_PROBE=halves TUNNEL_ORIGINAL=<film>, on a film from testdata/tv (scripts/make-tv-clips.sh;
// scripts/check-tv.sh runs them all): every picture Tunnel makes of a TV recording's halves,
// compared with the original the recording was made from. Beside it, the same for the two easy
// ways: showing both halves together (what Tunnel did before 1.2), and filling each half's
// missing lines from the lines around them.
import CoreImage
import CoreMedia
import CoreVideo
import CTunnel
import QuartzCore

/// Not thread-safe. Hands out a film's pictures in order, the way `Session` gets them.
private final class FilmReader {
    private let demuxer: OpaquePointer
    private let info: TNStreamInfo
    private let format: CMVideoFormatDescription?
    private let engine: PictureDecoder?
    private let apple: AppleDecoder?
    private let decoder: FrameSource
    let whole: WholePictures?

    /// `raw`: the pictures just as they were stored.
    init?(_ path: String, raw: Bool) {
        var handle: OpaquePointer?
        guard tn_demuxer_open(path, &handle) == 0, let handle else { return nil }
        demuxer = handle
        let streams = (0..<tn_demuxer_stream_count(handle)).compactMap { index -> TNStreamInfo? in
            var info = TNStreamInfo()
            return tn_demuxer_stream_info(handle, index, &info) == 0 && info.kind == 1 ? info : nil
        }
        guard let info = streams.first else { return nil }
        self.info = info
        format = try? makeVideoFormat(info, dolbyVision: .off)
        engine = format == nil ? try? PictureDecoder(handle, info) : nil
        apple = format == nil ? nil : AppleDecoder(info)
        guard let decoder: any FrameSource = engine ?? apple else { return nil }
        whole = raw ? nil : WholePictures(decoder)
        self.decoder = whole ?? decoder
    }

    deinit { tn_demuxer_close(demuxer) }

    func next() -> DecodedFrame? {
        while true {
            switch decoder.next(after: nil, until: .infinity) {
            case .frame(let frame): return frame
            case .later: continue
            case .wantsPackets: if decoder.isOver { return nil }
            }
            var packet = TNPacket()
            guard tn_demuxer_read(demuxer, &packet) == 0 else { decoder.finish(); continue }
            guard packet.stream_index == info.index else { continue }
            if let engine { engine.send(from: demuxer); continue }
            guard let format, let bytes = packet.data, let block = makeBlockBuffer(bytes, Int(packet.size)) else { continue }
            var timing = CMSampleTimingInfo(duration: streamTime(packet.duration, info), presentationTimeStamp: streamTime(packet.pts, info),
                                            decodeTimeStamp: streamTime(packet.dts, info))
            var size = Int(packet.size), sample: CMSampleBuffer?
            CMSampleBufferCreateReady(allocator: nil, dataBuffer: block, formatDescription: format, sampleCount: 1, sampleTimingEntryCount: 1,
                                      sampleTimingArray: &timing, sampleSizeEntryCount: 1, sampleSizeArray: &size, sampleBufferOut: &sample)
            if let sample { apple?.send(sample, fields: packet.fields) }
        }
    }
}

/// A picture's brightness: 8 bits a pixel, without the padding.
private struct Plane {
    let width: Int, height: Int
    var pixels: [UInt8]

    /// `every`: only so many of its columns.
    init(_ image: CVPixelBuffer, every step: Int = 1) {
        width = CVPixelBufferGetWidth(image) / step
        height = CVPixelBufferGetHeight(image)
        pixels = [UInt8](repeating: 0, count: width * height)
        CVPixelBufferLockBaseAddress(image, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(image, .readOnly) }
        guard let base = CVPixelBufferGetBaseAddressOfPlane(image, 0) else { return }
        let stride = CVPixelBufferGetBytesPerRowOfPlane(image, 0)
        pixels.withUnsafeMutableBytes { out in
            for y in 0..<height {
                let row = base.advanced(by: y * stride)
                if step == 1 { out.baseAddress!.advanced(by: y * width).copyMemory(from: row, byteCount: width); continue }
                for x in 0..<width { out[y * width + x] = row.load(fromByteOffset: x * step, as: UInt8.self) }
            }
        }
    }

    /// The still caption at the top left of the test films.
    var caption: (columns: Range<Int>, rows: Range<Int>) { (width * 90 / 1920..<width * 258 / 1920, height * 80 / 1080..<height * 180 / 1080) }

    /// How close it is to `other`, in dB: over 40 looks the same.
    func likeness(to other: Plane, captionOnly: Bool = false) -> Double {
        guard width == other.width, height == other.height else { return 0 }
        let (columns, rows) = captionOnly ? caption : (0..<width, 0..<height)
        let total = pixels.withUnsafeBufferPointer { a in
            other.pixels.withUnsafeBufferPointer { b in
                var sum: UInt64 = 0
                for y in rows {
                    var row: UInt32 = 0
                    for i in (y * width + columns.lowerBound)..<(y * width + columns.upperBound) {
                        let d = Int32(a[i]) - Int32(b[i])
                        row &+= UInt32(bitPattern: d &* d)
                    }
                    sum += UInt64(row)
                }
                return sum
            }
        }
        return total == 0 ? 99 : 10 * log10(255 * 255 * Double(columns.count * rows.count) / Double(total))
    }

    /// Only the half with lines `first`, `first` + 2...; the others filled in from those around them.
    func filled(first: Int) -> Plane {
        var out = self
        for y in 0..<height where y & 1 != first {
            let up = (y > 0 ? y - 1 : y + 1) * width, down = (y + 1 < height ? y + 1 : y - 1) * width
            for x in 0..<width { out.pixels[y * width + x] = UInt8((Int(pixels[up + x]) + Int(pixels[down + x]) + 1) / 2) }
        }
        return out
    }
}

/// The original's pictures, to tell which of them is on screen.
@MainActor final class OriginalFilm {
    private var planes: [Plane] = []
    private(set) var rate = 25.0

    init?(_ path: String) {
        guard let reader = FilmReader(path, raw: true) else { return nil }
        var times: [Double] = []
        while let frame = reader.next() { planes.append(Plane(frame.image, every: 8)); times.append(frame.pts.seconds) }
        guard let first = times.first, let last = times.last, planes.count > 2 else { return nil }
        rate = Double(planes.count - 1) / (last - first)
    }

    /// The picture that's most like `image`, of those within half a second of `time`.
    func number(of image: CVPixelBuffer, near time: Double) -> Int? {
        let plane = Plane(image, every: 8), middle = Int(time * rate), reach = Int(rate / 2)
        return (middle - reach...middle + reach).filter(planes.indices.contains).max { plane.likeness(to: planes[$0]) < plane.likeness(to: planes[$1]) }
    }
}

enum HalvesTest {
    /// TUNNEL_SNAPSHOT_HALVES=<folder>, for What's New's picture of it (scripts/make-player-clips.sh): the film's
    /// pictures as they were stored (stored-0000.png on) and as Tunnel shows them (made-0000.png on).
    static func draw(_ film: String, to folder: URL) -> String {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let context = CIContext()
        var counts: [String] = []
        for (name, raw) in [("stored", true), ("made", false)] {
            guard let reader = FilmReader(film, raw: raw) else { return "the film didn't open" }
            var count = 0
            while let frame = reader.next() {
                let file = folder.appending(path: String(format: "%@-%04d.png", name, count))
                try? context.writePNGRepresentation(of: CIImage(cvPixelBuffer: frame.image), to: file, format: .RGBA8,
                                                    colorSpace: CGColorSpace(name: CGColorSpace.sRGB)!)
                count += 1
            }
            counts.append("\(count) \(name)")
        }
        return "drew " + counts.joined(separator: ", ")
    }

    /// Runs off the main thread; calls back on it with what it found and whether that's good.
    static func run(_ film: String, original: String, done: @escaping @MainActor ([(String, Bool)]) -> Void) {
        DispatchQueue.global(qos: .userInitiated).async {
            let results = compare(film, original)
            DispatchQueue.main.async { MainActor.assumeIsolated { done(results) } }
        }
    }

    private struct Scores {
        var values: [Double] = []
        var mean: Double { values.isEmpty ? 0 : values.reduce(0, +) / Double(values.count) }
        /// All but the worst twentieth are at least this good.
        var low: Double { values.isEmpty ? 0 : values.sorted()[values.count / 20] }
        var text: String { String(format: "%.1f dB (worst %.1f)", mean, values.min() ?? 0) }
    }

    private static func compare(_ film: String, _ original: String) -> [(String, Bool)] {
        guard let made = FilmReader(film, raw: false), let stored = FilmReader(film, raw: true), let reference = FilmReader(original, raw: true)
        else { return [("the films opened", false)] }
        var originals: [(time: Double, plane: Plane)] = []
        var start: Double?
        while let frame = reference.next() {
            let time = frame.pts.seconds
            start = start ?? time
            originals.append((time - start!, Plane(frame.image)))
        }
        guard originals.count > 2 else { return [("the original's pictures", false)] }
        let interval = originals[1].time - originals[0].time

        /// Against the original of its moment. A film spread over TV's halves may be a picture early or late.
        func score(_ plane: Plane, at time: Double, loose: Bool) -> Double {
            let nearest = Int((time / interval).rounded())
            return ((loose ? nearest - 1 : nearest)...(loose ? nearest + 1 : nearest))
                .filter(originals.indices.contains).map { plane.likeness(to: originals[$0].plane) }.max() ?? 0
        }

        var pictures: [(time: Double, length: Double)] = []
        var ours = Scores(), woven = Scores(), simple = Scores(), still = Scores(), simpleStill = Scores()
        start = nil
        var spent = 0.0
        var lengths = 0.0
        while true {
            let began = CACurrentMediaTime()
            guard let frame = made.next() else { break }
            spent += CACurrentMediaTime() - began
            start = start ?? frame.pts.seconds
            let time = frame.pts.seconds - start!
            let loose = frame.duration.seconds < interval * 0.9 || interval > 0.025
            pictures.append((time, frame.duration.seconds))
            lengths += frame.duration.seconds
            let plane = Plane(frame.image)
            ours.values.append(score(plane, at: time, loose: loose))
            still.values.append(plane.likeness(to: originals[0].plane, captionOnly: true))
            print(String(format: "picture %d at %.3f for %.3f: %.1f dB", pictures.count - 1, time, frame.duration.seconds, ours.values.last ?? 0))
        }
        start = nil
        while let frame = stored.next() {
            start = start ?? frame.pts.seconds
            let time = frame.pts.seconds - start!, plane = Plane(frame.image), half = frame.duration.seconds / 2
            let first = frame.fields == UInt8(TN_FIELDS_BOTTOM_FIRST) ? 1 : 0
            for n in 0..<2 {
                let loose = interval > 0.025
                woven.values.append(score(plane, at: time + Double(n) * half, loose: loose))
                let filled = plane.filled(first: n == 0 ? first : 1 - first)
                simple.values.append(score(filled, at: time + Double(n) * half, loose: loose))
                simpleStill.values.append(filled.likeness(to: originals[0].plane, captionOnly: true))
            }
        }
        let gaps = zip(pictures, pictures.dropFirst()).filter { abs($0.time + $0.length - $1.time) > 0.002 }.count
        let isFilm = interval > 0.025
        return [
            ("\(pictures.count) pictures over \(String(format: "%.2f", lengths)) s, \(gaps) gaps or overlaps between them; \(made.whole?.report ?? "none in halves")",
             gaps == 0 && !pictures.isEmpty),
            ("like the original: \(ours.text); both halves together \(woven.text); lines filled in \(simple.text)",
             isFilm ? ours.mean > max(simple.mean + 5, woven.mean - 0.1) && ours.low > 34 : ours.mean > max(simple.mean, woven.mean + 10) && ours.low > simple.low - 1),
            ("its still caption: \(still.text); lines filled in \(simpleStill.text)", still.mean > simpleStill.mean + 6),
            (String(format: "%.1f ms a picture, with decoding", spent * 1000 / Double(max(pictures.count, 1))), true),
        ]
    }
}
