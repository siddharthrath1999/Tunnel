// A film as a stream a TV can fetch (AirPlay, D129): HTTP Live Streaming, made while it's asked for. AirPlay
// hands a TV an address, and the TV fetches the film from it by itself. Tunnel's own way of playing doesn't
// go through AirPlay, and most films aren't in a form a TV can open; so the film is handed over again in
// pieces of a few seconds, with the picture and the sound as they are wherever Apple's formats allow it.
//
// The list of pieces is known at the start (the file's own index says where a picture can begin, or every
// four seconds where pictures are made anyway), so the TV can jump anywhere at once. A piece is made when
// the TV asks for it, and the next one straight after. Reading goes on from one piece to the next; only a
// jump seeks.
//
// It reads the film with a reader of its own. Everything here runs on one queue; `fetch` may come from any.
import CoreMedia
import CTunnel
import Foundation
import QuartzCore

final class TVStream: @unchecked Sendable {
    /// What's sent, as the viewer has it in the player.
    struct Choice: Equatable {
        enum Words: Equatable {
            case none
            /// A track of the film's own.
            case track(Int32)
            /// A subtitle file's text, with its timing.
            case text(String, scale: Double, offset: Double)
            /// A disc's file of subtitles.
            case pictures(String, stream: Int32, scale: Double, offset: Double)
        }
        var audio: Int32?
        var words = Words.none
        var sound = SoundChoice()
        var move = 0.0
        /// At most so many lines, for a home network that isn't quick (nil: all of them).
        var most: Int?
    }

    enum Trouble: Error, Equatable {
        case cannotOpen
        /// Dolby Vision with no ordinary picture underneath, which can't be converted or cut here.
        case dolbyVisionOnly
        /// Neither a picture nor sound that Tunnel can play.
        case nothing
    }

    /// What became of the film, for the report and the tests.
    private(set) var report = ""
    private(set) var pictureIsAsItIs = false
    /// The subtitles chosen are pictures, and this film's own picture can't be made again with them in it.
    private(set) var leavesOutWords = false
    let duration: Double
    /// When each piece begins, in the film's seconds; and the end.
    let starts: [Double]
    /// How much later the stream's clock is than the film's: nothing in it may come before zero.
    static let lead = 1.0

    private let queue = DispatchQueue(label: "app.tunnel.tv", qos: .userInitiated)
    private var demuxer: OpaquePointer?
    private let path: String, choice: Choice
    private let video: TNStreamInfo
    private var sound: TVSound?
    private var pictures: TVPictures?
    private var source: (any FrameSource)?
    private var apple: AppleDecoder?, engine: PictureDecoder?
    private var burnIn: BurnIn?, burned: OpaquePointer? // subtitles drawn into the picture
    private var lines: OpaquePointer?, linesTrack: Int32? // subtitles sent as text
    private let lineScale: Double, lineOffset: Double
    private let track: TVBoxes.Track? // nil for a film Tunnel can only play the sound of
    private let reorder: Int64 // how long before it's shown a picture is decoded, in ticks
    private let usual: Int64 // how long one shows
    private let master: String, list: String, wordsList: String?, header: Data

    // MARK: Opening

    /// Opens the film and works out what to send. Takes a moment (longer from a network drive): not on the main thread.
    init(path: String, choice: Choice, ahead: Bool = false) throws {
        (self.path, self.choice) = (path, choice)
        var handle: OpaquePointer?
        let rc = ahead ? tn_demuxer_open_ahead(path, OpenedFilm.firstAhead, OpenedFilm.patience(for: path), &handle) : tn_demuxer_open(path, &handle)
        guard rc == 0, let demuxer = handle else { throw Trouble.cannotOpen }
        var ready = false
        defer { if !ready { tn_demuxer_close(demuxer) } }
        duration = tn_demuxer_duration(demuxer)
        if ahead { Session.readFurtherAhead(demuxer, duration: duration) }
        let streams = (0..<tn_demuxer_stream_count(demuxer)).compactMap { index -> TNStreamInfo? in
            var info = TNStreamInfo()
            return tn_demuxer_stream_info(demuxer, index, &info) == 0 ? info : nil
        }
        let heard = choice.audio.flatMap { index in streams.first { $0.index == index && canPlaySound($0) } }
        var video = streams.first { $0.kind == 1 && ((try? makeVideoFormat($0)) != nil || canDecodePicture($0)) } ?? TNStreamInfo()
        let hasPicture = video.kind == 1
        guard hasPicture || heard != nil, duration > 0 else { throw Trouble.nothing }

        // The subtitles: as text where they are text, else drawn into the picture.
        var drawn = false
        switch choice.words {
        case .track(let index):
            guard let info = streams.first(where: { $0.index == index }) else { break }
            if PlayerModel.isPictures(info) { drawn = true } else { (lines, linesTrack) = (tn_subtitle_lines_new(), index) }
        case .text(let text, _, _):
            lines = tn_subtitle_lines_new()
            tn_subtitle_lines_add_file(lines, text)
        case .pictures: drawn = true
        case .none: break
        }
        (lineScale, lineOffset) = if case .text(_, let scale, let offset) = choice.words { (scale, offset) } else { (1, 0) }

        // The picture: as it is where Apple's players take it and the file says where it can be cut.
        let plain = hasPicture && Self.isPlain(video), dolbyOnly = video.has_dolby_vision && video.dv_bl_signal_compatibility_id == 0
        var cuts: [Double] = []
        if plain, choice.most.map({ Int(video.height) <= $0 }) ?? true, !drawn || dolbyOnly { cuts = Self.pieces(Self.keyframes(demuxer), until: duration) }
        if cuts.isEmpty, dolbyOnly { throw Trouble.dolbyVisionOnly }
        // A moment's reading: the picture's real setup, and the sound's first packet.
        var first = Data()
        _ = tn_demuxer_seek(demuxer, 0)
        var packet = TNPacket(), sawPicture = !hasPicture
        for _ in 0..<4000 where !sawPicture || first.isEmpty && heard != nil {
            guard tn_demuxer_read(demuxer, &packet) == 0 else { break }
            if hasPicture, packet.stream_index == video.index { sawPicture = true; tn_demuxer_stream_info(demuxer, video.index, &video) }
            if packet.stream_index == heard?.index, first.isEmpty, packet.size > 0 { first = Data(bytes: packet.data, count: Int(packet.size)) }
        }
        self.video = video

        let rate = video.frame_rate_num > 0 && video.frame_rate_den > 0 ? Double(video.frame_rate_num) / Double(video.frame_rate_den) : 25
        usual = Int64(Double(TVBoxes.pictureTicks) / min(max(rate, 5), 240))
        let videoFormat: CMVideoFormatDescription?
        if !hasPicture {
            (videoFormat, reorder, starts) = (nil, 0, Self.even(until: duration))
        } else if cuts.isEmpty {
            guard let pictures = TVPictures(video, most: choice.most ?? 2160) else { throw Trouble.nothing }
            self.pictures = pictures
            if (try? makeVideoFormat(video)) != nil {
                apple = AppleDecoder(video)
                source = WholePictures(apple!)
            } else {
                engine = try? PictureDecoder(demuxer, video)
                guard let engine else { throw Trouble.nothing }
                source = WholePictures(engine)
            }
            videoFormat = pictures.format
            reorder = 0
            starts = Self.even(until: duration)
            if drawn {
                switch choice.words {
                case .track(let index): _ = tn_subtitles_open(demuxer, index, &burned)
                case .pictures(let path, let stream, let scale, let offset):
                    let shape = video.sar_num > 0 && video.sar_den > 0 ? Double(video.sar_num) / Double(video.sar_den) : 1
                    if tn_subtitles_open_pictures(path, stream, video.width, video.height, shape, &burned) == 0 { tn_subtitles_set_timing(burned, scale, offset) }
                default: break
                }
                burnIn = burned.map(BurnIn.init)
            }
        } else {
            guard let format = try? makeVideoFormat(video) else { throw Trouble.nothing }
            pictureIsAsItIs = true
            videoFormat = format
            reorder = Int64(min(max(video.reorder, 0), 16)) * usual
            starts = cuts + [max(duration, cuts.last! + 0.5)]
        }
        if let heard { sound = TVSound(demuxer, heard, first: first, choice: choice.sound, move: choice.move) }
        track = videoFormat.map {
            let size = CMVideoFormatDescriptionGetPresentationDimensions($0, usePixelAspectRatio: true, useCleanAperture: false)
            return TVBoxes.Track(id: 1, ticks: TVBoxes.pictureTicks, isPicture: true, entry: TVBoxes.entry(for: $0), width: Int(size.width.rounded()), height: Int(size.height.rounded()))
        }
        guard track != nil || sound != nil else { throw Trouble.nothing }
        header = TVBoxes.header([track, sound?.track].compactMap { $0 })

        (master, list, wordsList) = Self.lists(videoFormat, video, starts, copied: pictureIsAsItIs, rate: rate, sound: sound?.name, words: lines != nil)
        leavesOutWords = drawn && burnIn == nil
        report = "picture \(pictureIsAsItIs ? "as it is" : pictures?.words ?? "none"), sound \(sound?.words ?? "none"), subtitles \(lines != nil ? "as text" : burnIn != nil ? "drawn into the picture" : drawn ? "not sent" : "none")"
        self.demuxer = demuxer
        ready = true
    }

    deinit { shut() }

    /// Lets go of the film: its drive is leaving, or the TV has finished. `waiting`: until it has, for so many
    /// seconds at most (a drive that has gone quiet can hold it up).
    func close(waiting: Double = 0) {
        lock.lock()
        closed = true
        let left = asking
        asking = []
        lock.unlock()
        for ask in left { ask.done(nil) }
        let work = DispatchWorkItem { [self] in shut() }
        queue.async(execute: work)
        if waiting > 0 { _ = work.wait(timeout: .now() + waiting) }
    }

    var isClosed: Bool { lock.withLock { closed } }

    private func shut() {
        sound = nil
        (source, apple, engine, burnIn, pictures) = (nil, nil, nil, nil, nil)
        if let burned { tn_subtitles_close(burned) }
        if let lines { tn_subtitle_lines_free(lines) }
        if let demuxer { tn_demuxer_close(demuxer) }
        (burned, lines, demuxer) = (nil, nil, nil)
    }

    /// Pictures Apple's players open from MP4: H.264 and HEVC of the usual kinds, whole.
    static func isPlain(_ info: TNStreamInfo) -> Bool {
        guard !info.interlaced, info.width <= 4096, info.height <= 2304, info.extradata_size > 0, (try? makeVideoFormat(info)) != nil else { return false }
        // (What the picture's own setup says: some files name no profile.)
        let setup = UnsafeBufferPointer(start: info.extradata, count: Int(info.extradata_size))
        return switch info.codec {
        case fourCC("avc1"): setup.count > 3 && [66, 77, 100].contains(setup[1]) && info.bit_depth <= 8
        case fourCC("hvc1"): setup.count > 18 && [1, 2].contains(setup[1] & 31) && setup[16] & 3 == 1 && setup[17] & 7 <= 2 && setup[18] & 7 <= 2 // (4:2:0, up to 10 bits)
        default: false
        }
    }

    private static func keyframes(_ demuxer: OpaquePointer) -> [Double] {
        let count = tn_demuxer_keyframes(demuxer, nil, 0)
        guard count > 0 else { return [] }
        var times = [Double](repeating: 0, count: Int(count))
        _ = tn_demuxer_keyframes(demuxer, &times, count)
        return times
    }

    /// The shortest piece where the film is cut, the longest there may be, and how long those made here are.
    private static let shortest = 4.0, longest = 40.0
    static let made = 4.0

    /// Where the pieces begin: whole pictures at least four seconds apart. None when the film can't be cut well.
    static func pieces(_ keyframes: [Double], until end: Double) -> [Double] {
        var starts: [Double] = []
        for time in keyframes where time < end - 0.5 || starts.isEmpty {
            guard let last = starts.last else { starts.append(time); continue }
            if time - last >= shortest, end - time >= 1 || time - last > 10 { starts.append(time) }
        }
        // (Whatever comes before the first is in the first piece, whose clock begins with the film's.)
        guard let first = starts.first, first < 5 else { return [] }
        starts[0] = 0
        guard zip(starts, starts.dropFirst() + [end]).allSatisfy({ $1 - $0 <= longest }) else { return [] }
        return starts
    }

    /// A piece every four seconds.
    private static func even(until end: Double) -> [Double] { Array(stride(from: 0, to: max(made, end - 1), by: made)) + [end] }

    /// The lists the TV reads first: what the stream holds, and its pieces.
    private static func lists(_ format: CMVideoFormatDescription?, _ video: TNStreamInfo, _ starts: [Double], copied: Bool, rate: Double, sound: String?, words: Bool) -> (String, String, String?) {
        let range = switch video.color_transfer { case 16: "PQ"; case 18: "HLG"; default: "SDR" }
        var name = format.map { TVBoxes.name(of: $0) ?? "hvc1.2.4.L153.B0" }, more: String?, shown = range
        if copied, video.has_dolby_vision, video.dv_config_box != 0 {
            let level = String(format: "%02d", video.dv_level)
            switch video.dv_bl_signal_compatibility_id {
            case 0: (name, shown) = ("dvh1.\(String(format: "%02d", video.dv_profile)).\(level)", "PQ")
            case 1, 6: more = "dvh1.08.\(level)/db1p"
            case 2: more = "dvh1.08.\(level)/db2g"
            case 4: more = "dvh1.08.\(level)/db4h"
            default: break
            }
        }
        var line = "#EXT-X-STREAM-INF:BANDWIDTH=\(format == nil ? 1_000_000 : copied ? 80_000_000 : 40_000_000),CODECS=\"\([name, sound].compactMap { $0 }.joined(separator: ","))\""
        if let format {
            let size = CMVideoFormatDescriptionGetPresentationDimensions(format, usePixelAspectRatio: true, useCleanAperture: false)
            line += ",RESOLUTION=\(Int(size.width.rounded()))x\(Int(size.height.rounded())),VIDEO-RANGE=\(shown)"
        }
        if rate >= 10, rate <= 120 { line += String(format: ",FRAME-RATE=%.3f", rate * (!copied && video.interlaced && rate <= 60 ? 2 : 1)) }
        if let more { line += ",SUPPLEMENTAL-CODECS=\"\(more)\"" }
        if words { line += ",SUBTITLES=\"words\"" }
        let head = "#EXTM3U\n#EXT-X-VERSION:7\n"
        let master = head + "#EXT-X-INDEPENDENT-SEGMENTS\n"
            + (words ? "#EXT-X-MEDIA:TYPE=SUBTITLES,GROUP-ID=\"words\",NAME=\"Subtitles\",LANGUAGE=\"en\",DEFAULT=YES,AUTOSELECT=YES,FORCED=NO,URI=\"words.m3u8\"\n" : "") + line + "\nfilm.m3u8\n"
        let lengths = zip(starts, starts.dropFirst()).map { $1 - $0 }
        let list = head + "#EXT-X-TARGETDURATION:\(Int((lengths.max() ?? 4).rounded(.up)))\n#EXT-X-PLAYLIST-TYPE:VOD\n#EXT-X-MEDIA-SEQUENCE:0\n"
        func pieces(_ letter: String, _ ending: String) -> String {
            lengths.enumerated().map { String(format: "#EXTINF:%.6f,\n", $1) + "\(letter)\($0).\(ending)\n" }.joined() + "#EXT-X-ENDLIST\n"
        }
        return (master, list + "#EXT-X-MAP:URI=\"start.mp4\"\n" + pieces("p", "m4s"), words ? list + pieces("w", "vtt") : nil)
    }

    // MARK: Answering

    struct Answer { let data: Data, kind: String }
    private struct Ask { let id: Int, piece: Int, words: Bool, done: (Answer?) -> Void }
    private struct Piece { let film: Data, words: Data? }
    private let lock = NSLock()
    private var asking: [Ask] = [], last = 0, closed = false // guarded by `lock`, like the next
    private var made: [Int: Piece] = [:], order: [Int] = [], busy = false
    private(set) var asked = 0
    /// How long the last few pieces took to make, against how long they play: over 1 and the TV has to wait.
    private(set) var pace = 0.0

    /// The start's name, for the server.
    static let start = "master.m3u8"

    /// Something the TV asked for: `done` gets it once it's there, or nil. The number is for `forget`.
    func fetch(_ name: String, done: @escaping (Answer?) -> Void) -> Int {
        lock.lock()
        last += 1
        asked += 1
        let id = last, isClosed = closed
        func now(_ data: Data?, _ kind: String) -> Int { lock.unlock(); done(data.map { Answer(data: $0, kind: kind) }); return id }
        if isClosed { return now(nil, "") }
        switch name {
        case "master.m3u8": return now(Data(master.utf8), "application/vnd.apple.mpegurl")
        case "film.m3u8": return now(Data(list.utf8), "application/vnd.apple.mpegurl")
        case "words.m3u8": return now(wordsList.map { Data($0.utf8) }, "application/vnd.apple.mpegurl")
        case "start.mp4": return now(header, "video/mp4")
        default: break
        }
        guard let first = name.first, first == "p" || first == "w", let number = Int(name.dropFirst().prefix { $0.isNumber }), number >= 0, number < starts.count - 1 else { return now(nil, "") }
        if let piece = made[number] {
            touch(number)
            wake()
            return now(first == "p" ? piece.film : piece.words, first == "p" ? "video/mp4" : "text/vtt")
        }
        asking.append(Ask(id: id, piece: number, words: first == "w", done: done))
        wake()
        lock.unlock()
        return id
    }

    /// The TV isn't waiting for it any more: it jumped, or went away.
    func forget(_ id: Int) { lock.withLock { asking.removeAll { $0.id == id } } }

    /// (With `lock` held.)
    private func touch(_ piece: Int) { order.removeAll { $0 == piece }; order.append(piece) }

    /// (With `lock` held.) Has the queue look what's wanted.
    private func wake() {
        guard !busy, !closed else { return }
        busy = true
        queue.async { [weak self] in self?.work() }
    }

    /// The piece to make next: the one that follows on when it's wanted, else what was asked for last; and
    /// with nobody waiting, the one after the last.
    private func nextWanted() -> Int? {
        lock.withLock {
            if closed { busy = false; return nil }
            if let place, asking.contains(where: { $0.piece == place }) { return place }
            if let ask = asking.last { return asking.filter { $0.piece <= ask.piece && $0.piece > ask.piece - 3 }.map(\.piece).min() }
            if let place, place < starts.count - 1, made[place] == nil, order.last == place - 1 { return place }
            busy = false
            return nil
        }
    }

    private func isWanted(_ piece: Int) -> Bool { lock.withLock { !closed && (asking.isEmpty || asking.contains { $0.piece == piece }) } }

    private func work() {
        while let number = nextWanted() {
            let began = CACurrentMediaTime()
            let piece = make(number)
            if let piece { pace = pace * 0.5 + 0.5 * (CACurrentMediaTime() - began) / max(0.5, starts[number + 1] - starts[number]); _ = piece }
            lock.lock()
            var answered: [Ask] = []
            if let piece {
                made[number] = piece
                touch(number)
                // A few stay: the TV asks for some again after a short jump back.
                while order.count > 4, made.values.reduce(0, { $0 + $1.film.count }) > 160_000_000 || order.count > 40 { made[order.removeFirst()] = nil }
                answered = asking.filter { $0.piece == number }
                asking.removeAll { $0.piece == number }
            } else if gaveUp {
                answered = asking.filter { $0.piece == number }
                asking.removeAll { $0.piece == number }
            }
            lock.unlock()
            for ask in answered { ask.done(piece.flatMap { piece in ask.words ? piece.words.map { Answer(data: $0, kind: "text/vtt") } : Answer(data: piece.film, kind: "video/mp4") }) }
        }
    }

    // MARK: Making a piece (on `queue`)

    /// The piece reading has got to: what's read next belongs to it. Nil after a jump that was given up.
    private var place: Int?
    private var gaveUp = false
    private var stored: [(piece: Int, sample: TVSample)] = [] // pictures as they are, read so far
    private var cutAt = 0 // the piece the next of them belongs to
    private var dropsPictures = false // until the one the piece begins with
    private var shownTo = -1.0 // how far pictures made here have got, in seconds
    private var lastPicture = Int64.min
    private var beginsNext = -1 // the piece whose first picture was made last
    private var isOver = false
    private var readTo = 0.0 // how far reading has got
    private var target: CMTime?

    private func make(_ piece: Int) -> Piece? {
        gaveUp = false
        guard demuxer != nil else { gaveUp = true; return nil }
        if place != piece { jump(to: piece) }
        var trouble = 0
        while true {
            while !isWhole(piece) {
                guard isWanted(piece) else { place = nil; return nil }
                if step(piece) { continue }
                // The drive or the network gave nothing: again in a moment, for as long as the TV waits.
                trouble += 1
                guard trouble < 40 else { (place, gaveUp) = (nil, true); return nil }
                Thread.sleep(forTimeInterval: 0.5)
                jump(to: piece)
            }
            let whole = cut(piece)
            // (macOS can take the encoder away, as when the Mac sleeps: the piece is made again with another.)
            guard pictures?.hasFailed() == true else { place = piece + 1; return whole }
            trouble += 1
            guard trouble < 40 else { (place, gaveUp) = (nil, true); return nil }
            jump(to: piece)
        }
    }

    private func jump(to piece: Int) {
        guard let demuxer else { return }
        // (Sound that's moved later comes from earlier in the film.)
        let from = max(0, starts[piece] - max(0, choice.move) + (pictureIsAsItIs && choice.move <= 0 ? 0.01 : 0))
        _ = tn_demuxer_seek(demuxer, from)
        stored.removeAll()
        sound?.jump()
        source?.flush()
        pictures?.reset()
        (cutAt, dropsPictures, isOver, shownTo, beginsNext, readTo) = (piece, true, false, -1, piece - 1, 0)
        lastPicture = .min
        target = piece == 0 ? nil : CMTime(seconds: starts[piece], preferredTimescale: 600_000)
        place = piece
    }

    private func isWhole(_ piece: Int) -> Bool {
        if isOver { return true }
        let end = starts[piece + 1], seen = track == nil || (pictureIsAsItIs ? cutAt > piece : shownTo >= end - 0.0005)
        guard seen else { return false }
        return sound.map { $0.reached >= end || readTo > end + 4 + abs(choice.move) } ?? true
    }

    /// One step on: a picture made, or a packet read. False when nothing could be read.
    private func step(_ piece: Int) -> Bool {
        guard let demuxer else { return false }
        if let source {
            switch source.next(after: target, until: CACurrentMediaTime() + 0.2) {
            case .frame(let frame): make(frame); return true
            case .later: return true
            case .wantsPackets:
                if source.isOver { isOver = true; return true }
            }
        }
        var packet = TNPacket()
        let rc = tn_demuxer_read(demuxer, &packet)
        if rc != 0 {
            var there = TNBuffered()
            if tn_demuxer_buffered(demuxer, &there) == 0, there.gave_up { return false }
            sound?.finish()
            if let source { source.finish() } else { isOver = true }
            return true
        }
        if track != nil, packet.stream_index == video.index { take(packet) }
        else if let sound, packet.stream_index == choice.audio { sound.take(packet) }
        if packet.stream_index == linesTrack, let lines { tn_subtitle_lines_add_packet(lines, demuxer, packet.stream_index, &packet) }
        if let burned, case .track(let index) = choice.words, packet.stream_index == index { tn_subtitles_add_packet(burned, &packet) }
        return true
    }

    private func ticks(_ seconds: Double) -> Int64 { Int64(((seconds + Self.lead) * Double(TVBoxes.pictureTicks)).rounded()) }

    private func take(_ packet: TNPacket) {
        guard packet.size > 0, let bytes = packet.data else { return }
        let shown = streamTime(packet.pts, video), decoded = streamTime(packet.dts, video)
        let latest = max(shown.isValid ? shown.seconds : -.infinity, decoded.isValid ? decoded.seconds : -.infinity)
        if latest.isFinite { readTo = max(readTo, decoded.isValid ? decoded.seconds : latest) }
        if let engine, let demuxer { return engine.send(from: demuxer) }
        if let apple {
            if let sample = compressed(packet, shown) { apple.send(sample, fields: packet.fields) }
            return
        }
        // As it is: a whole picture where a piece begins starts that piece.
        if packet.keyframe {
            let next = dropsPictures ? cutAt : cutAt + 1
            if next < starts.count - 1, latest >= starts[next] - 0.02 { (cutAt, dropsPictures) = (next, false) }
        }
        guard !dropsPictures else { return }
        let time = shown.isValid ? ticks(shown.seconds) : max(lastPicture, ticks(starts[cutAt])) + usual
        lastPicture = max(lastPicture, time)
        stored.append((cutAt, TVSample(data: Data(bytes: bytes, count: Int(packet.size)), time: time, length: usual, isWhole: packet.keyframe)))
    }

    private func compressed(_ packet: TNPacket, _ time: CMTime) -> CMSampleBuffer? {
        if packet.new_setup, let demuxer {
            var info = TNStreamInfo()
            if tn_demuxer_stream_info(demuxer, video.index, &info) == 0 { setup = (try? makeVideoFormat(info)) ?? setup }
        }
        if setup == nil { setup = try? makeVideoFormat(video) }
        guard let setup, let block = makeBlockBuffer(packet.data, Int(packet.size)) else { return nil }
        var timing = CMSampleTimingInfo(duration: packet.duration > 0 ? streamTime(packet.duration, video) : .invalid, presentationTimeStamp: time, decodeTimeStamp: streamTime(packet.dts, video))
        var size = Int(packet.size), sample: CMSampleBuffer?
        CMSampleBufferCreateReady(allocator: nil, dataBuffer: block, formatDescription: setup, sampleCount: 1, sampleTimingEntryCount: 1, sampleTimingArray: &timing, sampleSizeEntryCount: 1, sampleSizeArray: &size, sampleBufferOut: &sample)
        return sample
    }
    private var setup: CMVideoFormatDescription?

    /// A decoded picture, for the encoder; the first of a piece stands on its own.
    private func make(_ frame: DecodedFrame) {
        guard frame.pts.isValid, let pictures else { return }
        let seconds = frame.pts.seconds, time = ticks(seconds)
        // (After a jump the first is the one on screen at that moment, which belongs to the piece before.)
        if let target { guard seconds >= target.seconds - 0.0005 else { return } }
        target = nil
        guard time > lastPicture else { return }
        var piece = max(beginsNext, 0)
        while piece < starts.count - 2, seconds >= starts[piece + 1] - 0.0005 { piece += 1 }
        lastPicture = time
        let image = burnIn?.drawn(frame.image, at: frame.pts) ?? frame.image
        pictures.take(image, at: time, begins: piece > beginsNext)
        beginsNext = piece
        shownTo = seconds
    }

    private func cut(_ piece: Int) -> Piece {
        let begin = starts[piece], end = piece + 2 < starts.count ? starts[piece + 1] : .infinity
        var parts: [TVBoxes.Part] = []
        var shown: [TVSample]
        if let pictures {
            // (All it was given is made by now: also the first of the next piece, which waits.)
            stored += pictures.finish().map { sample in (sample.time >= ticks(end.isFinite ? end - 0.0005 : 1e9) ? piece + 1 : piece, sample) }
        }
        shown = stored.filter { $0.piece <= piece }.map(\.sample)
        stored.removeAll { $0.piece <= piece }
        if let track, !shown.isEmpty {
            // Pictures are stored in another order than they're shown in, and few files say when each is decoded:
            // in the order they're shown, a little earlier.
            var decoded = shown.map(\.time).sorted().map { $0 - reorder }
            for i in decoded.indices.dropFirst() where decoded[i] <= decoded[i - 1] { decoded[i] = decoded[i - 1] + 1 }
            // The last shows until the next piece begins, or as long as the one before it did.
            let last = decoded.count - 1, before = last > 0 ? decoded[last] - decoded[last - 1] : usual
            let next = pictures != nil ? stored.map(\.sample.time).min().map { $0 - decoded[last] } : nil
            shown[last].length = max(1, min(next ?? before, usual * 8))
            // A film whose first picture comes late begins with it: players count from there.
            if piece == 0, let first = shown.indices.min(by: { shown[$0].time < shown[$1].time }), shown[first].time > ticks(0) {
                shown[first] = TVSample(data: shown[first].data, time: ticks(0), length: shown[first].length, isWhole: shown[first].isWhole)
                decoded[0] = min(decoded[0], ticks(0) - reorder)
            }
            parts.append(.init(track: track, samples: shown, decoded: decoded))
        }
        if let sound {
            let rate = Double(sound.track.ticks), lead = Int64((Self.lead * rate).rounded())
            let from = piece == 0 ? -.infinity : begin * rate, to = end * rate
            let last = sound.ready.firstIndex { Double($0.time) >= to } ?? sound.ready.count
            var heard = sound.ready[..<last].filter { Double($0.time) >= from - 1 && $0.time + lead >= 0 }.map { TVSample(data: $0.data, time: $0.time + lead, length: $0.length) }
            sound.ready.removeFirst(last)
            // (Times that move back would put sound on top of sound.)
            for i in heard.indices.dropFirst() where heard[i].time <= heard[i - 1].time { heard[i] = TVSample(data: heard[i].data, time: heard[i - 1].time + 1, length: heard[i].length) }
            if !heard.isEmpty { parts.append(.init(track: sound.track, samples: heard, decoded: heard.map(\.time))) }
        }
        return Piece(film: TVBoxes.piece(UInt32(piece + 1), parts), words: lines.map { Self.words($0, from: begin, to: min(end, duration + 60), scale: lineScale, offset: lineOffset) })
    }

    /// The lines that show between two moments, as WebVTT. A line that goes on into the next piece is in both.
    private static func words(_ lines: OpaquePointer, from: Double, to: Double, scale: Double, offset: Double) -> Data {
        func clock(_ seconds: Double) -> String {
            let all = Int((max(0, seconds) * 1000).rounded())
            return String(format: "%02d:%02d:%02d.%03d", all / 3_600_000, all / 60_000 % 60, all / 1000 % 60, all % 1000)
        }
        var out = "WEBVTT\nX-TIMESTAMP-MAP=MPEGTS:\(Int(lead * 90_000)),LOCAL:00:00:00.000\n\n"
        for index in 0..<tn_subtitle_lines_count(lines) {
            var start = 0.0, end = 0.0
            guard let text = tn_subtitle_lines_get(lines, index, &start, &end) else { continue }
            (start, end) = (start * scale + offset, end * scale + offset)
            guard end > from, start < to, end > start, end > 0 else { continue }
            let safe = String(cString: text).replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;").replacingOccurrences(of: ">", with: "&gt;")
                .split(separator: "\n").joined(separator: "\n") // (an empty row would end the line)
            out += "\(clock(start)) --> \(clock(end))\n\(safe)\n\n"
        }
        return Data(out.utf8)
    }
}
