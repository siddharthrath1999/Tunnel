// Skip Credits (decision D56): where a film's end credits start, when its chapters don't say, and
// where a scene comes after them. Tunnel looks at the film's own pictures: one every few seconds
// from its last part, in the background. Credits are lines of writing, for a while and nearly to the
// end; a scene is a stretch of picture after them. Nothing leaves the Mac.
import CoreGraphics
import CryptoKit
import Darwin
import Foundation
import Vision

final class CreditsFinder: @unchecked Sendable {
    struct Found: Equatable, Sendable, Codable {
        /// Where the credits start: a little late at times, so the film's last moments are never cut.
        var credits: Double?
        /// Scenes between the credits, or after them.
        var scenes: [ClosedRange<Double>] = []
    }

    /// What one picture of the film's last part shows.
    enum Look: Equatable {
        /// Lines of writing, over black or over a picture.
        case credits
        case black, picture
    }

    /// Wide enough to read a page of small names.
    static let width: CGFloat = 1280
    private let url: URL
    private let reader: Thumbnails
    private let lock = NSLock()
    private var stopped = false

    init(url: URL) {
        self.url = url
        reader = Thumbnails(path: url.path, width: Self.width)
    }

    /// The film was closed, or its drive is on its way out: let go of the file. `now`: before returning.
    func stop(now: Bool = false) {
        lock.lock(); stopped = true; lock.unlock()
        reader.letGo(forGood: true, now: now)
    }

    private var isStopped: Bool { lock.lock(); defer { lock.unlock() }; return stopped }

    /// The film's credits and the scenes after them; nil when it was stopped or couldn't be read.
    /// `known`: where its chapters say the credits start. What it finds is kept, so a film is
    /// looked at once. Call it on IntroFinder's queue: its disk reads give way to playback's.
    func find(duration: Double, known: Double?) -> Found? {
        guard duration > 60 else { return nil }
        let kept = IntroFinder.keptFile(for: url, kind: known == nil ? "credits" : "scenes")
        if let data = try? Data(contentsOf: kept), let found = try? PropertyListDecoder().decode(Found.self, from: data) { return found }
        setiopolicy_np(IOPOL_TYPE_DISK, IOPOL_SCOPE_THREAD, IOPOL_THROTTLE)
        defer { setiopolicy_np(IOPOL_TYPE_DISK, IOPOL_SCOPE_THREAD, IOPOL_DEFAULT) }
        guard let found = Self.search(duration: duration, known: known, look: look), !isStopped else { return nil }
        IntroFinder.keep(found, at: kept)
        return found
    }

    /// The search itself, apart from how a picture is looked at. `look` gives what the full picture
    /// at a time (or just before) shows, and that picture's own time; nil when it can't.
    static func search(duration: Double, known: Double?, look: (Double) -> (look: Look, time: Double)?) -> Found? {
        var seen: [Double: (look: Look, time: Double)] = [:]
        var failures = 0
        func at(_ time: Double) -> (look: Look, time: Double)? {
            if let before = seen[time] { return before }
            guard failures < 8 else { return nil }
            guard let now = look(time) else { failures += 1; return nil }
            seen[time] = now
            return now
        }
        var start = known
        if start == nil {
            // From three fifths of the way in, or the last 25 minutes of a long film, in big steps.
            let from = max(duration * 0.6, duration - 1_500)
            let step = min(max(2, (duration - from) / 75), 20)
            let times = Array(stride(from: from, to: duration, by: step))
            let looks = times.map(at)
            guard failures < 8 else { return nil }
            // The first picture of credits with mostly credits after it, and hardly a scene from there
            // to the end: a card of writing isn't, or a page someone reads. Nor is a film with writing
            // all along, such as a recorded lecture.
            func share(_ look: (Look) -> Bool, of part: Range<Int>) -> Double {
                part.isEmpty ? 0 : Double(part.filter { looks[$0].map { look($0.look) } ?? false }.count) / Double(part.count)
            }
            let window = max(5, Int((20 / step).rounded()))
            guard let first = times.indices.first(where: { i in
                guard looks[i]?.look == .credits, i + 5 <= looks.count else { return false }
                return share({ $0 == .credits }, of: i..<min(looks.count, i + window)) >= 0.7
                    && share({ $0 != .picture }, of: i..<looks.count) >= 0.5
                    && share({ $0 != .credits }, of: 0..<i) >= 0.7
            }), var begin = looks[first]?.time else { return Found() }
            // Then back from there in small steps, to where they begin.
            var time = times[first] - 2, misses = 0
            while time > (first > 0 ? times[first - 1] : from), misses < 2 {
                if let now = at(time), now.look == .credits { begin = min(begin, now.time); misses = 0 } else { misses += 1 }
                time -= 2
            }
            start = begin
        }
        guard let start else { return nil }
        // Scenes: stretches of picture without writing, longer than a studio's logo.
        var scenes: [ClosedRange<Double>] = []
        var scene: (asked: Double, from: Double, to: Double)?
        var before = start // the last picture that wasn't one of a scene
        let step = 6.0
        func close(at end: Double) {
            guard let found = scene else { return }
            scene = nil
            guard found.to - found.from >= 10 else { return }
            // Closer to where it starts, on the early side: a scene is never cut.
            var begin = before
            for time in stride(from: found.asked - 1.5, to: found.asked - step, by: -1.5) {
                guard let now = at(time) else { break }
                if now.look != .picture { begin = max(begin, now.time); break }
            }
            scenes.append(min(begin, found.from)...max(end, found.to))
        }
        for time in stride(from: start + step, to: duration - 1, by: step) {
            guard let now = at(time) else { continue }
            if now.look == .picture {
                scene = (scene?.asked ?? time, scene?.from ?? now.time, time)
            } else {
                close(at: now.time)
                before = now.time
            }
        }
        close(at: duration)
        guard failures < 8 else { return nil }
        return Found(credits: start, scenes: scenes)
    }

    // MARK: One picture

    private func look(at time: Double) -> (look: Look, time: Double)? {
        NetworkReading.giveWay { self.isStopped }
        guard !isStopped, let seen = reader.look(at: time) else { return nil }
        return autoreleasepool { (Self.look(at: seen.picture), seen.time) }
    }

    static func look(at picture: CGImage) -> Look {
        // Of 674 pictures from scenes of six films, none had three lines, and five had two.
        let (dark, lines) = measure(picture)
        if lines >= 3 || (lines == 2 && dark > 0.6) { return .credits }
        return dark > 0.985 ? .black : .picture
    }

    static func measure(_ picture: CGImage) -> (dark: Double, lines: Int) {
        // How much of it is dark, and whether anything in it is bright, on a small grey copy.
        let (width, height) = (64, 36)
        var grey = [UInt8](repeating: 0, count: width * height)
        grey.withUnsafeMutableBytes { bytes in
            guard let context = CGContext(data: bytes.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width,
                                          space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return }
            context.interpolationQuality = .medium
            context.draw(picture, in: CGRect(x: 0, y: 0, width: width, height: height))
        }
        return (Double(grey.filter { $0 < 40 }.count) / Double(grey.count), writing(in: picture))
    }

    /// Lines of writing, leaving out the bottom quarter: subtitles that are part of the picture sit there.
    private static func writing(in picture: CGImage) -> Int {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .fast
        request.usesLanguageCorrection = false
        request.minimumTextHeight = 0.008
        try? VNImageRequestHandler(cgImage: picture).perform([request])
        return (request.results ?? []).filter {
            guard $0.boundingBox.midY > 0.25, $0.boundingBox.height > 0.008, let read = $0.topCandidates(1).first else { return false }
            return read.confidence > 0.25 && read.string.count >= 3
        }.count
    }
}
