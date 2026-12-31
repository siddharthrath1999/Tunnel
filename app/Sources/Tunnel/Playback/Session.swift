// One playback session: the engine reads packets, Apple's renderers play them
// under one synchronizer (the master clock). Everything below runs on `queue`.
// Proven in the prototypes (prototypes/p1-player); the app's player window
// drives it through PlayerModel.
import AVFoundation
import CoreMedia
import CTunnel
import Foundation
import QuartzCore

func log(_ text: String) {
    let stamp = String(format: "%8.3f", CACurrentMediaTime().truncatingRemainder(dividingBy: 10_000))
    print("[\(stamp)] \(text)")
}

/// A message for the viewer from the playback session.
struct PlaybackNotice: Equatable {
    let title: String
    let message: String
    let detail: String?
    /// The SF Symbol shown above the words.
    var symbol = "externaldrive.badge.xmark"
    /// A passing message clears itself; a drive message stays until the drive is back.
    var clearsItself = false
    /// How long a passing message stays, in seconds.
    var lasts: Double = 4
}

/// Which subtitle track to show: the file's own choice (a forced, then a
/// default track; otherwise none), none, a stream index, or a subtitle file's
/// text (with its track id, and how it was lined up with the speech).
enum SubtitleChoice {
    case auto, off
    case stream(Int32)
    case file(id: Int32, content: SubtitleContent, scale: Double, offset: Double)
}

/// What a subtitle file holds: text, or pictures from a disc (.sup, or .idx with its .sub), of
/// which this is one language.
enum SubtitleContent {
    case text(String)
    case pictures(path: String, stream: Int32)
}

/// When pictures are shown, in order, around where the film is: for going frame by frame.
struct FrameTimes {
    private var times: [CMTime] = [] // sorted
    /// Enough for the few seconds read ahead and those since the last full picture.
    private static let most = 4_000

    mutating func removeAll() { times.removeAll(keepingCapacity: true) }

    mutating func add(_ time: CMTime) {
        guard time.isValid else { return }
        let at = index(after: time)
        if at > 0, times[at - 1] == time { return }
        times.insert(time, at: at)
        if times.count > Self.most { times.removeFirst(times.count - Self.most) }
    }

    /// Adds a picture whose length is known for certain: no other is shown before it's over.
    mutating func add(_ time: CMTime, lasting length: CMTime) {
        add(time)
        guard time.isValid, length.isValid else { return }
        let end = time + length - CMTime(value: 1, timescale: 1_000)
        let first = index(after: time)
        while first < times.count, times[first] < end { times.remove(at: first) }
    }

    /// How many are at or before `time`.
    private func index(after time: CMTime) -> Int {
        var low = 0, high = times.count
        while low < high {
            let middle = (low + high) / 2
            if times[middle] <= time { low = middle + 1 } else { high = middle }
        }
        return low
    }

    /// The picture on screen at `time`: the last to start by then (a hair early still counts).
    func showing(at time: CMTime) -> CMTime? {
        let at = index(after: time + CMTime(value: 1, timescale: 10_000))
        return at > 0 ? times[at - 1] : nil
    }

    func after(_ time: CMTime) -> CMTime? {
        let at = index(after: time + CMTime(value: 1, timescale: 10_000))
        return at < times.count ? times[at] : nil
    }

    func before(_ picture: CMTime) -> CMTime? {
        let at = index(after: picture)
        return at > 1 ? times[at - 2] : nil
    }

    func count(after time: CMTime) -> Int { times.count - index(after: time) }
}

/// Everything mutable in a session is touched only on its serial `queue`.
final class Session: @unchecked Sendable {
    let displayLayer = AVSampleBufferDisplayLayer()
    let audioRenderer = AVSampleBufferAudioRenderer()
    let synchronizer = AVSampleBufferRenderSynchronizer()
    var videoRenderer: AVSampleBufferVideoRenderer { displayLayer.sampleBufferRenderer }

    let duration: Double
    /// The file's chapter markers, for Skip Intro and Up Next.
    let chapters: [Chapter]
    /// The picture's stream, as the file began (nil: there's none Tunnel can show).
    private(set) var video: TNStreamInfo?
    /// The file has a picture, but it can't be shown ("VP9", say).
    private(set) var pictureProblem: String?
    private(set) var audio: TNStreamInfo?
    /// Every audio and subtitle stream in the file, for the track menu.
    private(set) var audioTracks: [TNStreamInfo] = []
    private(set) var subtitleTracks: [TNStreamInfo] = []
    private(set) var notes: [String] = []

    private let queue = DispatchQueue(label: "app.tunnel.p1.session", qos: .userInteractive)
    private var demuxer: OpaquePointer? // nil while its drive is away
    let path: String
    /// Where the file is now: `path`, or where it turned up when its drive came back renamed.
    private var currentPath: String
    /// The drive the file is on (nil on the startup disk), and where playback
    /// stopped while that drive is away.
    private(set) var drive: Drive?
    private var away: (time: Double, playing: Bool)?
    /// Something the viewer should see, such as a drive that went away (nil
    /// clears it). Called on the session's queue.
    var onNotice: ((PlaybackNotice?) -> Void)?
    /// The picture's setup as it is now: a stream can change it partway (a TV recording's
    /// size, say), and the engine marks the first packet that needs the new one.
    private var videoFormat: CMVideoFormatDescription?
    /// The engine's decoder, for a picture Apple can't decode on this Mac (then `videoFormat` is nil).
    private var pictures: PictureDecoder?
    /// Apple's decoder, at work here rather than behind the screen, for every H.264 and HEVC film
    /// (D80): given them compressed, the screen's own part passes over whole groups of the pictures
    /// that are stored out of order, and counts none of them as lost.
    private var apple: AppleDecoder?
    /// The finished pictures of whichever of the two there is. Without one (Dolby Vision
    /// profile 5, and AV1 where the Mac's chip decodes it), pictures go to the screen compressed.
    private var decoded: WholePictures?
    /// (A decoder that goes away again at once isn't started over and over.)
    private var decoderLostAt = -CFTimeInterval.infinity
    private var wrapper = FrameWrapper()
    private var videoNow: TNStreamInfo?
    private var audioFormat: CMAudioFormatDescription?
    /// For audio Apple can't decode from this container: the engine's decoder,
    /// the layout its PCM went out with, and where the next block starts.
    private var audioDecoder: OpaquePointer? // TNAudioDecoder
    private var pcmLayout: (channels: Int32, rate: Int32, mask: UInt64)?
    private var nextAudioTime: CMTime = .invalid
    /// Decoded PCM waiting to become one sample buffer: TrueHD comes in
    /// 1/1200 s frames, far too small to hand to Apple one by one.
    private var batch = Data()
    private var batchStart: CMTime = .invalid
    private var batchFrames = 0
    private let batchTarget = 1_024
    private(set) var audioPath: String?
    /// The file has sound, but none of it can be played yet ("MP3", say).
    private(set) var soundProblem: String?
    /// For tests: each sound sample buffer's start and length as it's handed over, and
    /// (.invalid, .invalid) at every seek. Called on `queue`.
    var traceAudio: ((CMTime, CMTime, CMSampleBuffer?) -> Void)?
    private var reportedAtmos = false
    /// Apple renders this sound's Dolby Atmos (while nothing is done with it: SoundStage.swift).
    private(set) var playsAtmos = false
    /// Dolby Digital Plus is described again from its first packet's headers.
    private var describedEAC3 = false
    private var pendingVideo: [CMSampleBuffer] = []
    private var pendingAudio: [CMSampleBuffer] = []
    /// How many packets may wait for one renderer while the other gets none. More when the sound is moved: the one
    /// that's ahead waits for so long.
    private let maxPending = 240
    private var mostVideo: Int {
        guard soundMove != 0 else { return maxPending }
        let rate = video.map { $0.frame_rate_num > 0 && $0.frame_rate_den > 0 ? Double($0.frame_rate_num) / Double($0.frame_rate_den) : 60 } ?? 60
        return maxPending + Int(abs(soundMove) * min(max(rate, 24), 240))
    }
    private var mostAudio: Int { maxPending + Int(abs(soundMove) * Double(max(audio?.sample_rate ?? 0, 48_000)) / 512) }
    private var endOfFile = false { didSet { if endOfFile != oldValue { tellInHand() } } }
    private var requestingVideo = false
    private var requestingAudio = false, soundWaits = false
    private var seekTarget: CMTime?
    private var firstVideoTime: CMTime?
    private(set) var enqueuedVideo = 0
    private(set) var enqueuedAudio = 0
    private var reportedSampleError = false

    let dolbyVisionMode: DolbyVisionMode
    private(set) var dolbyVision: String?

    private(set) var subtitle: TNStreamInfo?
    /// The subtitle file showing, if one is (its track id).
    private(set) var subtitleFile: Int32?
    /// The subtitles being drawn (TNSubtitles). Changed on `queue`, drawn on the main thread.
    private var subtitles: OpaquePointer? {
        get { trackLock.withLock { track } }
        set {
            let new = trackLock.withLock { defer { track = newValue }; return newValue != track }
            if let newValue, new { subtitleLook.apply(to: newValue) }
        }
    }
    private let trackLock = NSLock()
    private var track: OpaquePointer? // guarded by `trackLock`
    /// How plain subtitles look; styled ones keep their makers' look.
    var subtitleLook: SubtitleLook {
        get { trackLock.withLock { look } }
        set {
            let new = trackLock.withLock { defer { look = newValue }; return newValue != look }
            guard new, let subtitles else { return }
            newValue.apply(to: subtitles)
            subtitlesChanged()
        }
    }
    private var look = SubtitleLook.standard // guarded by `trackLock`
    private(set) var subtitleRedraws = 0
    /// Set while picture in picture needs captions burned into decoded frames.
    private var burnIn: BurnIn?

    /// On macOS 27 samples go through the synchronizer's receivers (`Receivers`);
    /// on macOS 26, or with `legacyFeeding`, through the older callbacks.
    let usesReceivers: Bool
    private var receivers: AnyObject?
    /// Bumped by every seek, so samples read for an earlier run are never shown.
    private var run = 0
    /// The next compressed picture is the first after a jump.
    private var firstSinceJump = false
    /// The picture's own: a step forward hands its pictures over again, and leaves the sound be.
    private var videoRun = 0

    /// `audio` picks an audio stream by index, and `audioPick` from those there are (default: one in
    /// `audioLanguage` when the film has it, else the file's default, else the first).
    /// `opened`: the file, opened already (a film on a network drive).
    init(path: String, opened: OpenedFilm? = nil, dolbyVision mode: DolbyVisionMode = .auto, audio audioChoice: Int32? = nil,
         audioPick: (([TNStreamInfo]) -> Int32?)? = nil, audioLanguage: String? = nil, subtitles choice: SubtitleChoice = .auto, legacyFeeding: Bool = false) throws {
        dolbyVisionMode = mode
        let environment = ProcessInfo.processInfo.environment // a self-test can ask for macOS 26's way
        let callbacks = legacyFeeding || (environment["TUNNEL_SELFTEST"] != nil && environment["TUNNEL_FEED"] == "callbacks")
        if #available(macOS 27, *), !callbacks { usesReceivers = true } else { usesReceivers = false }
        guard tn_stream_info_size() == MemoryLayout<TNStreamInfo>.size else {
            fatalError("tunnel.h and tunnel-capi disagree on TNStreamInfo's layout")
        }
        // Only a file (or a link to one): a pipe named like a film would never answer, and
        // Tunnel would wait for it forever.
        guard opened != nil || Library.isFile(URL(fileURLWithPath: path)) else { throw PlayerError.open(-0x4144_4E49) } // AVERROR_INVALIDDATA
        let drive = Drive(path: path)
        var handle = opened?.take()
        let rc = handle != nil ? 0 : Self.open(path, on: drive, &handle)
        guard rc == 0, let handle else { throw PlayerError.open(rc) }
        demuxer = handle
        self.path = path
        currentPath = path
        self.drive = drive
        duration = tn_demuxer_duration(handle)
        bytesPerSecond = Self.readFurtherAhead(handle, duration: duration)
        chapters = (0..<tn_demuxer_chapter_count(handle)).compactMap { index in
            var chapter = TNChapter()
            guard tn_demuxer_chapter(handle, index, &chapter) == 0 else { return nil }
            let title = cString(chapter.title)
            return Chapter(start: chapter.start, end: chapter.end, title: title.isEmpty ? nil : title)
        }
        for index in 0..<tn_demuxer_stream_count(handle) {
            var info = TNStreamInfo()
            guard tn_demuxer_stream_info(handle, index, &info) == 0 else { continue }
            do {
                if info.kind == 1, video == nil { // TN_KIND_VIDEO
                    do {
                        do {
                            videoFormat = try makeVideoFormat(info, dolbyVision: mode)
                        } catch where canDecodePicture(info) {
                            pictures = try PictureDecoder(handle, info)
                        }
                    } catch {
                        pictureProblem = pictureProblem ?? pictureName(cString(info.codec_name))
                        throw error
                    }
                    pictureProblem = nil
                    video = info
                    videoNow = info
                    dolbyVision = dolbyVisionSummary(info, mode)
                } else if info.kind == 2 { // TN_KIND_AUDIO
                    audioTracks.append(info)
                } else if info.kind == 3 { // TN_KIND_SUBTITLE
                    subtitleTracks.append(info)
                }
            } catch {
                notes.append("stream \(index): \(error)")
            }
        }
        // The chosen audio stream first, then the others if it can't be played.
        let inLanguage = audioLanguage.flatMap { language in
            let spoken = audioTracks.filter { PlayerModel.languageCode(cString($0.language)) == language && canPlaySound($0) }
            return spoken.first { !$0.isDescribed && !$0.isCommentary } ?? spoken.first
        }
        let picked = audioChoice ?? audioPick?(audioTracks)
        let preferred = audioTracks.first { $0.index == picked } ?? inLanguage
            ?? audioTracks.first(where: \.is_default) ?? audioTracks.first
        let ordered = (preferred.map { [$0] } ?? []) + audioTracks.filter { $0.index != preferred?.index }
        for info in ordered where audio == nil {
            do {
                if needsDecoding(info) {
                    var decoder: OpaquePointer?
                    let rc = tn_audio_decoder_open(handle, info.index, &decoder)
                    guard rc == 0, let decoder else { throw PlayerError.open(rc) }
                    audioDecoder = decoder
                    let mask = info.channel_mask != 0 ? info.channel_mask : defaultChannelMask(Int(info.channels))
                    audioFormat = try makePCMFormat(channels: info.channels, sampleRate: info.sample_rate, mask: mask)
                    pcmLayout = (info.channels, info.sample_rate, mask)
                    audioPath = "decoded by Tunnel to \(layoutName(mask, Int(info.channels))) PCM"
                } else {
                    let format = try makeAudioFormat(info)
                    audioFormat = format
                    audioPath = "passed to Apple" + (info.channels > 2 ? " as \(layoutName(info.channel_mask, Int(info.channels)))" : "")
                    if let asbd = CMAudioFormatDescriptionGetStreamBasicDescription(format)?.pointee {
                        audioPath! += " (\(fourCCText(asbd.mFormatID)), \(Int(asbd.mSampleRate)) Hz, \(asbd.mFramesPerPacket) per packet)"
                    }
                }
                audio = info
            } catch {
                notes.append("audio stream \(info.index): \(error)")
                if let decoder = audioDecoder { tn_audio_decoder_close(decoder) }
                audioDecoder = nil
            }
        }
        if audio == nil, !audioTracks.isEmpty {
            soundProblem = Set(audioTracks.map { soundName(cString($0.codec_name)) }).sorted().joined(separator: ", ")
        }
        guard video != nil || audio != nil else {
            tn_demuxer_close(handle)
            throw PlayerError.unplayable([pictureProblem, soundProblem].compactMap { $0 })
        }
        let chosen: TNStreamInfo? = switch choice {
        case .off, .file: nil
        case .auto: subtitleTracks.first(where: \.is_forced) ?? subtitleTracks.first(where: \.is_default)
        case .stream(let index): subtitleTracks.first { $0.index == index }
        }
        if case .file(let id, let content, let scale, let offset) = choice {
            if let track = openSubtitles(content) {
                tn_subtitles_set_timing(track, scale, offset)
                subtitles = track
                subtitleFile = id
            } else {
                notes.append("subtitles: the file had no lines Tunnel could read")
            }
        }
        if let chosen {
            var track: OpaquePointer?
            let rc = tn_subtitles_open(handle, chosen.index, &track)
            if rc == 0, let track {
                subtitles = track
                subtitle = chosen
            } else {
                notes.append("subtitles: stream \(chosen.index) (\(cString(chosen.codec_name))) isn't supported yet")
            }
        }
        audioRenderer.audioTimePitchAlgorithm = .timeDomain // made for voices, at any speed
        chooseDecoder()
        displayLayer.videoGravity = .resizeAspect
        displayLayer.preventsDisplaySleepDuringVideoPlayback = true
    }

    /// Picks the subtitle track before playback starts: nothing has been read
    /// yet, so no lines are missed. (Switching later opens a new session.)
    func chooseSubtitles(_ index: Int32?) {
        queue.sync {
            guard index != subtitle?.index else { return }
            if let subtitles { tn_subtitles_close(subtitles) }
            subtitles = nil
            subtitle = nil
            guard let index, let demuxer, let chosen = subtitleTracks.first(where: { $0.index == index }) else { return }
            var track: OpaquePointer?
            if tn_subtitles_open(demuxer, chosen.index, &track) == 0, let track {
                subtitles = track
                subtitle = chosen
            }
        }
    }

    /// A subtitle file's lines, ready to draw over this film's picture.
    private func openSubtitles(_ content: SubtitleContent) -> OpaquePointer? {
        var track: OpaquePointer?
        let rc = switch content {
        case .text(let text): tn_subtitles_open_text(text, &track)
        case .pictures(let path, let stream):
            tn_subtitles_open_pictures(path, stream, video?.width ?? 0, video?.height ?? 0,
                                       video.map { $0.sar_num > 0 && $0.sar_den > 0 ? Double($0.sar_num) / Double($0.sar_den) : 1 } ?? 1, &track)
        }
        return rc == 0 ? track : nil
    }

    // MARK: Subtitles for a moment ("What did they say?")

    /// The viewer's own subtitles, or none, while others show for a moment. They're still fed
    /// their lines, so they carry on where the film is. On `queue`, like the rest here.
    private var setAside: (track: OpaquePointer?, info: TNStreamInfo?, file: Int32?)?
    /// Shown for a moment and done with. The main thread may be drawing one: they're closed with the film.
    private var finishedWith: [OpaquePointer] = []

    /// Shows other subtitles in place of the viewer's, until `endMoment`. A track of the film's own
    /// gets its lines from where the film is read next: seek right after this.
    func showForAMoment(_ choice: SubtitleChoice) {
        queue.async { [self] in
            guard let demuxer else { return }
            var opened: OpaquePointer?, info: TNStreamInfo?, file: Int32?
            switch choice {
            case .stream(let index):
                guard let wanted = subtitleTracks.first(where: { $0.index == index }), tn_subtitles_open(demuxer, index, &opened) == 0 else { return }
                info = wanted
            case .file(let id, let content, let scale, let offset):
                opened = openSubtitles(content)
                if let opened { tn_subtitles_set_timing(opened, scale, offset) }
                file = id
            case .off, .auto: return
            }
            guard let opened else { return }
            if setAside == nil { setAside = (subtitles, subtitle, subtitleFile) } else if let subtitles { finishedWith.append(subtitles) }
            show(opened, info, file)
        }
    }

    /// The viewer's own subtitles again, or none.
    func endMoment() {
        queue.async { [self] in
            guard let own = setAside else { return }
            if let subtitles { finishedWith.append(subtitles) }
            setAside = nil
            show(own.track, own.info, own.file)
            if own.info != nil { catchUpSubtitles(at: currentTime) }
        }
    }

    private func show(_ track: OpaquePointer?, _ info: TNStreamInfo?, _ file: Int32?) {
        if let track, let video, let size = subtitleFrameSize {
            tn_subtitles_set_size(track, size.width, size.height, video.width, video.height)
        }
        (subtitle, subtitleFile) = (info, file)
        subtitles = track
        trackLock.withLock { freshTrack = true }
        subtitlesChanged()
    }
    /// The picture's size on screen, for a track that comes later.
    private var subtitleFrameSize: (width: Int32, height: Int32)? {
        get { trackLock.withLock { frameSize } }
        set { trackLock.withLock { frameSize = newValue } }
    }
    private var frameSize: (width: Int32, height: Int32)? // guarded by `trackLock`, like the next
    /// Another track has just taken over: what's on screen is the last one's.
    private var freshTrack = false
    /// Whether a line is on screen now (main thread).
    private(set) var lineOnScreen = false

    /// Whether there are subtitles to draw: the film's own or a file's.
    var hasSubtitles: Bool { subtitles != nil }

    /// Counts what can change the subtitles without the film moving on: lines read, their timing
    /// and their look. A film paused, or jumped in while paused, shows them too.
    var subtitleChanges: Int { seekLock.lock(); defer { seekLock.unlock() }; return changesToSubtitles }
    private var changesToSubtitles = 0 // guarded by `seekLock`
    private func subtitlesChanged() { seekLock.lock(); changesToSubtitles += 1; seekLock.unlock() }

    /// Shows a subtitle file instead, before playback starts (like `chooseSubtitles`).
    func chooseSubtitleFile(id: Int32, content: SubtitleContent, scale: Double, offset: Double) -> Bool {
        queue.sync {
            guard let track = openSubtitles(content) else { return false }
            if let subtitles { tn_subtitles_close(subtitles) }
            tn_subtitles_set_timing(track, scale, offset)
            subtitles = track
            subtitle = nil
            subtitleFile = id
            return true
        }
    }

    /// The showing subtitles' lines, start and end in their own time (seconds).
    func subtitleCueTimes() -> [(Double, Double)] {
        queue.sync {
            guard let subtitles else { return [] }
            let count = Int(tn_subtitles_cue_count(subtitles))
            guard count > 0 else { return [] }
            var flat = [Double](repeating: 0, count: count * 2)
            let written = tn_subtitles_cue_times(subtitles, &flat, count)
            return (0..<written).map { (flat[2 * $0], flat[2 * $0 + 1]) }
        }
    }

    /// Whether a subtitle line is on screen at `seconds` (for the self-test).
    func subtitlesShowing(at seconds: Double) -> Bool {
        queue.sync {
            guard let subtitles else { return false }
            var out = TNSubtitleImage()
            return tn_subtitles_render(subtitles, Int64(seconds * 1000), &out) == 1
        }
    }

    /// For the self-test: how big the subtitles at `seconds` are drawn, in pixels (nil when none show).
    func subtitleSize(at seconds: Double) -> CGSize? {
        queue.sync {
            guard let subtitles else { return nil }
            subtitleLook.apply(to: subtitles) // a fresh drawing, not the one kept
            var out = TNSubtitleImage()
            guard tn_subtitles_render(subtitles, Int64(seconds * 1000), &out) == 1 else { return nil }
            return CGSize(width: Int(out.width), height: Int(out.height))
        }
    }

    /// Shows the subtitles at time × scale + offset: a sync to the speech, straight away.
    func setSubtitleTiming(scale: Double, offset: Double) {
        queue.sync {
            guard let subtitles else { return }
            tn_subtitles_set_timing(subtitles, scale, offset)
            subtitlesChanged()
        }
    }

    deinit {
        if let failureObserver { NotificationCenter.default.removeObserver(failureObserver) }
        soundObservers.forEach { NotificationCenter.default.removeObserver($0) }
        if let catchUpReader { tn_demuxer_close(catchUpReader) }
        if let subtitles { tn_subtitles_close(subtitles) }
        if let own = setAside?.track { tn_subtitles_close(own) }
        for track in finishedWith { tn_subtitles_close(track) }
        if let audioDecoder { tn_audio_decoder_close(audioDecoder) }
        if let demuxer { tn_demuxer_close(demuxer) }
        driveTimer?.cancel()
        NetworkReading.film(self, open: false, behind: false)
    }

    var currentTime: Double { synchronizer.currentTime().seconds }
    /// Whether the film is playing. Apple's clock isn't asked: it stops for a moment while a seek
    /// repositions (the play button would flicker on every skip), and says 0 for a moment after its
    /// speed changes (a skip just then would leave the film paused).
    var isPlaying: Bool { seekLock.lock(); defer { seekLock.unlock() }; return clockRuns }
    private var clockRuns = false // guarded by `seekLock`, changed on `queue`

    /// Starts or stops the clock, at `time` or where it is. Runs on `queue`.
    private func runClock(_ runs: Bool, at time: CMTime? = nil) {
        seekLock.lock(); clockRuns = runs; seekLock.unlock()
        if let time {
            synchronizer.setRate(runs && clockMayRun ? speed : 0, time: time)
        } else {
            synchronizer.rate = runs && clockMayRun ? speed : 0
        }
    }

    /// After a jump the clock waits for the first picture from there: on a busy drive it set off
    /// without it, and all that should have shown meanwhile was passed over. On `queue`.
    private var landing = false
    private var clockMayRun: Bool { !holding && !landing }
    private func waitForPicture() {
        landing = video != nil
        let mine = videoRun
        // (A picture that's damaged there doesn't keep the sound waiting for good.)
        queue.asyncAfter(deadline: .now() + 3) { [weak self] in if let self, mine == videoRun { land() } }
    }
    private func land() {
        guard landing else { return }
        landing = false
        if isPlaying, !holding { synchronizer.rate = speed }
    }
    /// The first video frame's time: where the timeline starts.
    var startTime: CMTime { firstVideoTime ?? .zero }
    /// Whether there's a picture to show (always, for a file with no video):
    /// false while the film's first frame is still on its way.
    var isShowingPicture: Bool { video == nil || displayLayer.isReadyForDisplay }
    /// Apple's decoder keeps failing and no picture has ever come: this kind of H.264 or HEVC
    /// is one it doesn't know, or the file's picture is damaged from end to end.
    var pictureNeverCame: Bool {
        guard video != nil, !displayLayer.isReadyForDisplay else { return false }
        let limit = videoRenderer.status == .failed ? 1 : 10
        return failedPictures >= limit
    }
    /// Pictures Apple couldn't decode, since the film opened.
    var failedPictures: Int { seekLock.lock(); defer { seekLock.unlock() }; return failures }
    private var failures = 0 // guarded by `seekLock`
    func pictureFailed() { seekLock.lock(); failures += 1; seekLock.unlock() }
    private var failureObserver: NSObjectProtocol?
    private var soundObservers: [NSObjectProtocol] = []

    /// For the self-test: takes the picture away, as when a frame is still on
    /// its way. The next seek brings it back.
    func removePictureForTest() {
        queue.async { [self] in videoRenderer.flush(removingDisplayedImage: true, completionHandler: nil) }
    }

    func setPlaying(_ playing: Bool) {
        queue.async { [self] in
            runClock(playing, at: pausedAt ?? synchronizer.currentTime())
            if playing { pausedAt = nil }
        }
    }

    /// Where the film is while it plays on a TV (nil: it's here), for when its drive goes away. Set from any thread.
    var elsewhere: Double? {
        get { seekLock.withLock { onTVAt } }
        set { seekLock.withLock { onTVAt = newValue } }
    }
    private var onTVAt: Double? // guarded by `seekLock`

    /// How fast the film plays: 1 is as it was made. Voices keep their pitch at any speed.
    private var speed: Float = 1 // on `queue`
    func setSpeed(_ value: Double) {
        queue.async { [self] in
            speed = Float(value)
            if isPlaying, clockMayRun { synchronizer.rate = speed }
        }
    }

    // MARK: Playback control

    /// Starts playback, from the beginning or from `seconds` (used when a new
    /// session replaces the old one to switch tracks), playing or paused.
    func start(at seconds: Double? = nil, playing: Bool = true) {
        queue.async { [self] in
            if drive?.readsAhead == true { watchNetworkDrive() }
            waitForPicture()
            if #available(macOS 27, *), usesReceivers {
                synchronizer.delaysRateChangeUntilHasSufficientMediaData = true
                let r = Receivers(synchronizer: synchronizer,
                                  video: video != nil ? videoRenderer : nil,
                                  audio: audio != nil ? audioRenderer : nil)
                receivers = r
                r.start(session: self, run: run, videoRun: videoRun)
            } else {
                failureObserver = NotificationCenter.default.addObserver(
                    forName: AVSampleBufferVideoRenderer.didFailToDecodeNotification, object: videoRenderer, queue: nil
                ) { [weak self] note in
                    self?.pictureFailed()
                    self?.queue.async { self?.reportOnce("video decode: \(note.userInfo?.values.first.map { "\($0)" } ?? "failed")") }
                }
                for (name, isGone) in [(Notification.Name.AVSampleBufferAudioRendererWasFlushedAutomatically, true),
                                       (.AVSampleBufferAudioRendererOutputConfigurationDidChange, false)] {
                    soundObservers.append(NotificationCenter.default.addObserver(forName: name, object: audioRenderer, queue: nil) { [weak self] _ in
                        self?.refillSound(isGone: isGone)
                    })
                }
                if video != nil { synchronizer.addRenderer(videoRenderer) }
                if audio != nil { synchronizer.addRenderer(audioRenderer) }
                requestData()
            }
            if let seconds { reposition(to: seconds) }
            // Give both renderers a moment to fill before the clock starts.
            queue.asyncAfter(deadline: .now() + 0.25) { [self] in
                let from = seconds.map { CMTime(seconds: max(0, min($0, duration - 0.5)), preferredTimescale: 90_000) }
                runClock(playing, at: from ?? firstVideoTime ?? .zero)
                pausedAt = nil
            }
        }
    }

    func togglePause() {
        queue.async { [self] in
            if isPlaying {
                runClock(false)
            } else {
                runClock(true, at: pausedAt ?? synchronizer.currentTime())
                pausedAt = nil
            }
        }
    }

    /// The film's window is closing, or another session takes over. A renderer that waits for the
    /// clock would keep a paused film, and all that's been read of it, for good.
    func close() {
        queue.async { [self] in
            runClock(false)
            run += 1
            videoRun += 1
            if #available(macOS 27, *), let r = receivers as? Receivers { r.flush() }
            driveTimer?.cancel()
            NetworkReading.film(self, open: false, behind: false)
        }
    }

    /// Seeks to `seconds`, then calls `completion` on the session's queue. Quick
    /// presses queue up: only the newest seek still waiting actually runs.
    func seek(to seconds: Double, completion: (() -> Void)? = nil) {
        seekLock.lock(); latestSeek += 1; let mine = latestSeek; seekLock.unlock()
        queue.async { [self] in
            seekLock.lock(); let newest = mine == latestSeek; seekLock.unlock()
            if newest {
                frameTimes.removeAll()
                reposition(to: seconds)
            }
            completion?()
        }
    }
    private let seekLock = NSLock()
    private var latestSeek = 0

    /// Restarts reading and both renderers at `seconds`. Runs on `queue`. `earlier`: the subtitle
    /// lines that began before it, when they've been read already.
    private func reposition(to seconds: Double, earlier: [EarlierLine]? = nil) {
        reposition(to: CMTime(seconds: max(0, min(seconds, duration - 0.5)), preferredTimescale: 90_000), earlier: earlier)
    }

    /// `lead`: how much earlier to look for the full picture to start from.
    private func reposition(to target: CMTime, lead: Double = 0, earlier: [EarlierLine]? = nil) {
        let playing = isPlaying
        synchronizer.rate = 0
        hold(false) // (what the last place waited for no longer matters)
        run += 1
        videoRun += 1
        handedOver.removeAll()
        clockSteps = 0
        firstSinceJump = true
        if #available(macOS 27, *), let r = receivers as? Receivers {
            r.flush()
        } else {
            if video != nil { videoRenderer.flush() }
            if audio != nil { audioRenderer.flush() }
        }
        if let audioDecoder { tn_audio_decoder_flush(audioDecoder) }
        nextAudioTime = .invalid
        traceAudio?(.invalid, .invalid, nil)
        restartSound()
        batch.removeAll(keepingCapacity: true)
        batchFrames = 0
        pendingVideo.removeAll()
        pendingAudio.removeAll()
        decoded?.flush()
        if let demuxer {
            // (Sound that comes later begins earlier in the file. For a moment of it no jump is made to take
            // longer: from a full picture on, the sound may set in that moment late.)
            let rc = tn_demuxer_seek(demuxer, max(0, target.seconds - max(lead, soundMove > 0.25 ? soundMove : 0)))
            if rc < 0 { log("seek failed: \(engineErrorText(rc))") }
            readAgain = rc < 0 && buffered()?.gave_up == true
        }
        handedOverTo = (target.seconds, target.seconds)
        (jumpedTo, starved) = (target.seconds, (false, false))
        if readAgain { waitForDrive() } // (the clock waits from the start)
        endOfFile = demuxer == nil
        seekTarget = target
        beginSound()
        keepFrom = lead > 0 && decoded != nil ? target - Self.kept : nil
        pausedAt = playing ? nil : target
        // (Before the first picture is handed over: by the old clock it could be too late already,
        // and the ones after it would show instead.)
        synchronizer.setRate(0, time: target)
        waitForPicture()
        if let subtitles, subtitle != nil { tn_subtitles_jumped(subtitles) }
        if let own = setAside?.track, setAside?.info != nil { tn_subtitles_jumped(own) }
        if let earlier {
            add(earlier)
        } else if lead == 0 || abs(target.seconds - caughtUpAt) > Self.catchUpWindow / 2 { // (a step has them already)
            catchUpSubtitles(at: target.seconds)
        }
        if #available(macOS 27, *), let r = receivers as? Receivers {
            // (On a network drive the first packets say whether the place is read ahead: if not, the
            // clock mustn't start.)
            if buffered() != nil, !endOfFile, pendingVideo.isEmpty, pendingAudio.isEmpty { readPacket() }
            r.start(session: self, run: run, videoRun: videoRun)
        } else {
            requestData()
            if video != nil { feed(video: true) }
            if audio != nil { feed(video: false) }
        }
        synchronizer.setRate(playing && clockMayRun ? speed : 0, time: target)
    }

    // MARK: Frame by frame

    /// When the pictures around the clock are shown, as they were read.
    private var frameTimes = FrameTimes()

    /// Steps asked for and not taken yet: on is more than 0, back less (guarded by `seekLock`).
    private var stepsWaiting = 0
    /// Where the film stands while it's paused, exactly.
    private var pausedAt: CMTime?

    /// Pauses, and shows the next picture (or the one before), exactly. Calls back on the main
    /// thread with the new time, or nil when there's none that way. Quick presses add up: those
    /// that come while one is being taken are taken together after it.
    func step(forward: Bool, completion: @escaping @MainActor (Double?) -> Void) {
        seekLock.lock(); stepsWaiting += forward ? 1 : -1; seekLock.unlock()
        queue.async { [self] in
            seekLock.lock(); let steps = stepsWaiting; stepsWaiting = 0; seekLock.unlock()
            guard steps != 0 else { return }
            let moved = steps > 0 ? stepOn(steps) : stepBack(-steps)
            DispatchQueue.main.async { MainActor.assumeIsolated { completion(moved) } }
        }
    }

    /// Runs on `queue`.
    private func stepOn(_ steps: Int) -> Double? {
        guard video != nil, demuxer != nil else { return nil }
        if isPlaying { runClock(false) }
        var now = pausedAt ?? synchronizer.currentTime()
        readAhead(of: now, pictures: steps + 1)
        // Paused as a picture was about to change, the next one is on screen already.
        if pausedAt == nil, let next = frameTimes.after(now), (next - now).seconds < 0.02 { now = next }
        // The next pictures are ready already: only the clock moves.
        var moved = false
        for _ in 0..<steps {
            guard let next = frameTimes.after(now) else { break }
            now = next
            moved = true
        }
        guard moved else { return nil }
        pausedAt = now
        if decoded != nil {
            handOverAgain(from: now)
        } else {
            synchronizer.setRate(0, time: now)
            clockSteps += steps
            if clockSteps > 1 {
                reposition(to: now, lead: Self.stepLead)
                return now.seconds
            }
            // The next one is nearly always decoded already. To be sure, and to have the one after
            // it ready too, the film is read from here again once the key rests.
            let mine = videoRun
            queue.asyncAfter(deadline: .now() + 0.1) { [self] in
                if mine == videoRun, pausedAt == now { reposition(to: now, lead: Self.stepLead) }
            }
        }
        return now.seconds
    }

    /// Pictures stepped on since the last jump, for those Apple decodes. While the clock stands
    /// still it decodes only a few ahead (just one in some films), and shows none after them.
    private var clockSteps = 0

    /// The pictures handed to Apple's renderer already decoded, from the one on screen on. While
    /// the film is paused, a few from before it too, so that the next steps back needn't decode
    /// everything since the last full picture again, one step after the other.
    private var handedOver: [CMSampleBuffer] = []
    /// After a step: pictures from here on are kept, though only those from `seekTarget` on show.
    private var keepFrom: CMTime?
    private static let kept = CMTime(value: 1, timescale: 4)

    /// Notes a picture as handed over (or passed over on the way to the one asked for).
    private func keep(_ sample: CMSampleBuffer) {
        handedOver.append(sample)
        // (By time, not by number: how many the renderer takes ahead of the clock varies.)
        let now = pausedAt ?? synchronizer.currentTime()
        let size = sample.imageBuffer.map(CVPixelBufferGetDataSize) ?? 0
        let earlier = pausedAt == nil ? 0 : min(12, 120_000_000 / max(1, size))
        let over = handedOver.prefix { Self.isOver($0, at: now) }.count
        if over > earlier { handedOver.removeFirst(over - earlier) }
    }

    /// Whether a picture just decoded comes before the one asked for: it's kept, not shown.
    private func isEarly(_ sample: CMSampleBuffer) -> Bool {
        guard keepFrom != nil, let seekTarget, Self.isOver(sample, at: seekTarget) else { return false }
        keep(sample)
        return true
    }

    private static func isOver(_ sample: CMSampleBuffer, at time: CMTime) -> Bool {
        let from = sample.presentationTimeStamp, length = sample.duration
        return from.isValid && (length.isValid ? from + length <= time : from < time)
    }

    /// Pictures that are decoded already, Apple's renderer takes only a few ahead of the clock, and
    /// asks for more only while it runs. So for a step, those from `time` on are handed over anew.
    /// The clock moves to `time` in between: moved before, the screen could show the next picture
    /// just before the renderer drops it, and the renderer then takes the same one for an old one
    /// and shows the one after it.
    private func handOverAgain(from time: CMTime) {
        let all = handedOver + pendingVideo
        handedOver = all.filter { Self.isOver($0, at: time) }
        pendingVideo = all.filter { !Self.isOver($0, at: time) }
        videoRun += 1
        if #available(macOS 27, *), let r = receivers as? Receivers {
            r.restartVideo(session: self, run: videoRun, at: time)
        } else {
            videoRenderer.flush()
            synchronizer.setRate(0, time: time)
            requestData()
            feed(video: true)
        }
    }

    /// Reads until the times of so many pictures after `now` are known. (Compressed ones aren't
    /// stored in the order they're shown, so a few more are read to be sure which is next.)
    private func readAhead(of now: CMTime, pictures wanted: Int) {
        let deadline = CACurrentMediaTime() + 1
        guard decoded != nil else {
            while !endOfFile, !readAgain, frameTimes.count(after: now) < wanted + Self.reorder, videoWaiting < mostVideo { readPacket() }
            return
        }
        while frameTimes.count(after: now) < wanted, CACurrentMediaTime() < deadline, let decoded {
            switch decoded.next(after: keepFrom ?? seekTarget, until: deadline) {
            case .frame(let frame): if let sample = makeSample(frame), !isEarly(sample) { pendingVideo.append(sample) }
            case .later: return
            case .wantsPackets:
                guard !endOfFile, !readAgain else { return }
                readPacket()
            }
        }
    }

    /// Runs on `queue`.
    private func stepBack(_ steps: Int) -> Double? {
        guard let video, demuxer != nil else { return nil }
        if isPlaying { runClock(false) }
        let now = pausedAt ?? synchronizer.currentTime()
        func earlier() -> CMTime? {
            guard var picture = frameTimes.showing(at: now) else { return nil }
            for _ in 0..<steps {
                guard let previous = frameTimes.before(picture) else { return nil }
                picture = previous
            }
            return picture
        }
        if let target = earlier() {
            if decoded != nil, handedOver.contains(where: { abs(($0.presentationTimeStamp - target).seconds) < 0.0001 }) {
                pausedAt = target
                handOverAgain(from: target)
            } else {
                reposition(to: target, lead: Self.stepLead)
            }
            return target.seconds
        }
        let stored = 1 / (video.frame_rate_num > 0 && video.frame_rate_den > 0 ? Double(video.frame_rate_num) / Double(video.frame_rate_den) : 25)
        let length = decoded?.comesInHalves == true ? stored / 2 : stored
        readFrameTimes(until: now, from: now.seconds - (Double(steps) + 0.5) * stored)
        if let target = earlier() {
            reposition(to: target, lead: Self.stepLead)
            return target.seconds
        }
        // The film's first pictures; or the file doesn't say when its pictures are shown (Xvid in
        // AVI), and it goes by their length, to a little after the start of the one wanted.
        let shown = ((now - startTime).seconds / length + 0.01).rounded(.down)
        let picture = max(0, shown - Double(steps))
        reposition(to: startTime + CMTime(seconds: picture == 0 ? 0 : (picture + 0.25) * length, preferredTimescale: 90_000), lead: Self.stepLead)
        return shown <= 0 ? nil : pausedAt?.seconds
    }

    /// Some files find a full picture by when it's decoded, which is a little before it's shown: a
    /// step to the picture just before one would land on it instead, or start too late to decode it.
    private static let stepLead = 0.4

    /// Later pictures to know of before taking the nearest for the next: more than any film
    /// stores out of order.
    private static let reorder = 17

    /// Notes when the pictures before `end` are shown, from a full picture at or before `start`,
    /// without decoding them. (Reading has to start again somewhere after this.)
    private func readFrameTimes(until end: CMTime, from start: Double) {
        guard let demuxer, let info = video, tn_demuxer_seek(demuxer, max(0, start)) >= 0 else { return }
        frameTimes.removeAll()
        var packet = TNPacket()
        var past = 0
        while past < Self.reorder, tn_demuxer_read(demuxer, &packet) == 0 { // (pictures aren't stored in the order they're shown)
            guard packet.stream_index == info.index else { continue }
            let pts = streamTime(packet.pts, info)
            guard pts.isValid else { return frameTimes.removeAll() } // some are missing: none are to be trusted
            frameTimes.add(pts)
            // (If it turns out to be whole, showing it takes the second one off again.)
            if decoded?.comesInHalves == true, packet.duration > 0 { frameTimes.add(pts + CMTimeMultiplyByRatio(streamTime(packet.duration, info), multiplier: 1, divisor: 2)) }
            if pts > end { past += 1 }
        }
    }

    // MARK: The line already on screen after a seek (#4)

    /// Reading restarts at the keyframe before a seek's target, so a subtitle line that began a
    /// little earlier and is still on screen there would be missed until the next one. A second
    /// reader, for the subtitle track alone, reads the seconds before the target off to the side
    /// and hands those lines over; lines it hands over twice are kept once. It's opened at the
    /// first seek and kept for the next, and touched only on its own queue.
    ///
    /// Most MKV files list where their lines are, and then only those places are read. Otherwise
    /// it reads all of those seconds. In a heavy film they are a hundred megabytes, and it reads
    /// them at low priority: on a slow drive the picture would wait for them otherwise. In a
    /// lighter one it doesn't, because macOS holds low-priority reading back while anything else
    /// reads the drive, and the line came too late.
    private var catchUpReader: OpaquePointer? // TNDemuxer
    private let catchUpQueue = DispatchQueue(label: "app.tunnel.subtitle-catch-up", qos: .utility)
    private var caughtUpAt = -Double.infinity
    /// The newest catch-up: an older one still reading stops (guarded by `seekLock`).
    private var catchUpRun = 0
    /// How far back a line still on screen can have begun: longer than nearly every line lasts.
    static let catchUpWindow = 10.0
    /// The most those seconds may weigh to be read at normal priority: half a second's reading
    /// from a drive on USB 2.
    private static let lightCatchUp = 20_000_000.0

    /// One subtitle packet and its bytes, which the reader's own copy doesn't outlive.
    private typealias EarlierLine = (bytes: [UInt8], packet: TNPacket)

    private func add(_ lines: [EarlierLine]) {
        guard let subtitles else { return }
        for var line in lines {
            line.bytes.withUnsafeBufferPointer { buffer in
                line.packet.data = buffer.baseAddress
                line.packet.size = Int32(buffer.count)
                tn_subtitles_add_earlier_packet(subtitles, &line.packet)
            }
        }
        subtitlesChanged()
    }

    private func lineShows(at seconds: Double) -> Bool {
        guard let subtitles else { return false }
        var out = TNSubtitleImage()
        return tn_subtitles_render(subtitles, Int64(seconds * 1000), &out) == 1
    }

    /// Runs on `queue`, once reading has moved to `target`.
    private func catchUpSubtitles(at target: Double) {
        seekLock.lock(); catchUpRun += 1; let mine = catchUpRun; seekLock.unlock()
        caughtUpAt = target
        guard let info = subtitle, subtitles != nil, target > 0 else { return }
        let path = currentPath, clocks = [video, audio].compactMap { $0 }, asked = CACurrentMediaTime()
        let onNetwork = drive?.readsAhead == true // (its size is known, and asking could take a while)
        let size = onNetwork ? bytesPerSecond * duration : (try? FileManager.default.attributesOfItem(atPath: path)[.size] as? Double) ?? .infinity
        let light = duration > 0 && size / duration * Self.catchUpWindow < Self.lightCatchUp
        let begin = max(0, target - Self.catchUpWindow)
        catchUpQueue.async(qos: .userInitiated, flags: .enforceQoS) { [weak self] in
            guard let self else { return }
            if catchUpReader == nil {
                var handle: OpaquePointer?
                guard tn_demuxer_open(path, &handle) == 0, let handle else { return }
                guard tn_demuxer_read_only(handle, info.index) == 0 else { return tn_demuxer_close(handle) }
                catchUpReader = handle
            }
            guard let reader = catchUpReader, isCatchingUp(mine) else { return }
            if tn_demuxer_seek_listed(reader, info.index, begin - 0.001, target) == 0 {
                Trace.note("the film lists its subtitle lines")
                return readEarlierLines(of: info, clocks: clocks, upTo: target, run: mine, asked: asked)
            }
            catchUpQueue.async(qos: light ? .userInitiated : .utility, flags: .enforceQoS) { [weak self] in
                guard let self, let reader = catchUpReader, isCatchingUp(mine), tn_demuxer_seek(reader, begin) >= 0 else { return }
                readEarlierLines(of: info, clocks: clocks, upTo: target, run: mine, asked: asked)
            }
        }
    }

    private func isCatchingUp(_ run: Int) -> Bool { seekLock.lock(); defer { seekLock.unlock() }; return run == catchUpRun }

    /// Reads on from where the reader is, and hands over the lines that began by `target`. Runs on
    /// `catchUpQueue`.
    private func readEarlierLines(of info: TNStreamInfo, clocks: [TNStreamInfo], upTo target: Double, run: Int, asked: Double) {
        var lines: [EarlierLine] = []
        var packet = TNPacket()
        while isCatchingUp(run), lines.count < 400, tn_demuxer_read(catchUpReader, &packet) == 0 {
            if packet.stream_index == info.index {
                let start = streamTime(packet.pts, info).seconds
                if start.isFinite, start > target { break }
                let bytes = packet.data.map { Array(UnsafeBufferPointer(start: $0, count: Int(max(0, packet.size)))) } ?? []
                lines.append((bytes, packet))
            } else if let other = clocks.first(where: { $0.index == packet.stream_index }) {
                // The picture's keyframes say how far reading has got: past the target, every
                // line that began before it has gone by.
                let reached = streamTime(packet.pts, other).seconds
                if reached.isFinite, reached > target + 2 { break }
            }
        }
        Trace.note(String(format: "earlier subtitle lines: %d read for %.1f s, in %.2f s", lines.count, target, CACurrentMediaTime() - asked))
        guard !lines.isEmpty, isCatchingUp(run) else { return }
        queue.async { [weak self] in
            guard let self, isCatchingUp(run), subtitle?.index == info.index else { return }
            // In picture in picture the frames made ready so far were drawn without a line
            // that comes now: make them again.
            let bare = burnIn != nil && !lineShows(at: currentTime)
            add(lines)
            if bare, lineShows(at: currentTime) { reposition(to: currentTime, earlier: lines) }
        }
    }

    /// Lets go of the file (its drive is going away). Runs on `queue`.
    private func closeCatchUpReader() {
        seekLock.lock(); catchUpRun += 1; seekLock.unlock()
        let close = { [self] in
            if let catchUpReader { tn_demuxer_close(catchUpReader) }
            catchUpReader = nil
        }
        // (On a network drive it may be waiting for an answer that never comes.)
        if drive?.readsAhead == true { catchUpQueue.async(execute: close) } else { catchUpQueue.sync(execute: close) }
    }

    // MARK: Picture in picture

    /// Whether this file's captions can be drawn into its frames: not for
    /// Dolby Vision, whose frames carry metadata drawing would contradict.
    var canBurnIn: Bool {
        video != nil && subtitles != nil && (pictures != nil || !(video?.has_dolby_vision == true && dolbyVisionMode != .off))
    }

    /// Picture in picture shows only the video layer: while it's on, decode the
    /// video here and draw the captions into each frame (true), or go back to
    /// handing Apple compressed frames (false). Calls back on the main thread
    /// with whether captions are now burned in.
    func setBurnIn(_ on: Bool, completion: @escaping (Bool) -> Void) {
        queue.async { [self] in
            let wanted = on && canBurnIn
            if wanted != (burnIn != nil) {
                burnIn = nil
                if wanted, let subtitles { burnIn = BurnIn(subtitles: subtitles) }
                apple = nil
                decoded = nil
                chooseDecoder()
                reposition(to: currentTime)
            }
            let active = burnIn != nil
            DispatchQueue.main.async { completion(active) }
        }
    }

    /// Starts the decoder the film's pictures need here.
    private func chooseDecoder() {
        guard decoded == nil, let videoNow else { return }
        let storedInOrder = videoNow.codec == fourCC("av01")
        // (Dolby Vision's own colours, profile 5, come out too bright from pictures decoded here.
        // Never write Dolby's notes onto a picture by hand to mend that: one of the wrong kind
        // brings down macOS's window server, and every open app with it.)
        let dolbysOwnColours = videoNow.has_dolby_vision && videoNow.dv_bl_signal_compatibility_id == 0
        if pictures == nil, videoFormat != nil, burnIn != nil || !(storedInOrder || dolbysOwnColours), !Self.handsOverCompressed {
            apple = AppleDecoder(videoNow)
        }
        if let decoder: any FrameSource = pictures ?? apple { decoded = WholePictures(decoder) }
    }

    /// For comparing in a test: the way films were shown up to 1.4.1.
    private static let handsOverCompressed: Bool = {
        let environment = ProcessInfo.processInfo.environment
        return environment["TUNNEL_SELFTEST"] != nil && environment["TUNNEL_PICTURES"] == "compressed"
    }()

    func seek(by delta: Double) { seek(to: currentTime + delta) }

    // MARK: Feeding the renderers

    /// For the macOS 27 receivers' tasks: the next sample for one renderer.
    func nextSample(video isVideo: Bool, run wanted: Int) async -> NextSample {
        withMacOS(video: isVideo, nil)
        return await withCheckedContinuation { continuation in
            queue.async { [self] in
                guard wanted == (isVideo ? videoRun : run) else { return continuation.resume(returning: .finished) }
                if let sample = nextSample(video: isVideo) {
                    withMacOS(video: isVideo, CACurrentMediaTime())
                    continuation.resume(returning: .sample(sample))
                } else if isVideo ? videoIsOver : soundIsOver {
                    if isVideo { land() }
                    continuation.resume(returning: .finished)
                } else {
                    continuation.resume(returning: .notYet)
                }
            }
        }
    }

    /// Since when each receiver's feeder has been handing macOS a sample. Nil: it isn't.
    private var atMacOS: (video: CFTimeInterval?, audio: CFTimeInterval?) // guarded by `seekLock`
    private func withMacOS(video isVideo: Bool, _ since: CFTimeInterval?) {
        seekLock.lock(); defer { seekLock.unlock() }
        if isVideo { atMacOS.video = since } else { atMacOS.audio = since }
    }
    /// Once in hundreds of films macOS 27 never wakes a feeder that waits until its renderer wants more: the
    /// picture stood still, and ten seconds later, with no room to read on, the sound was gone too. So the
    /// player looks about once a second, and starts it again where it is.
    func wakeFeeders() {
        guard usesReceivers else { return }
        queue.async { [self] in
            guard let video = [true, false].first(where: isStuck) else { return }
            Trace.note("macOS never asked for more \(video ? "pictures" : "sound"): starting again at \(clockText(place))")
            log("the \(video ? "picture" : "sound")'s feeder is stuck: starting again")
            reposition(to: currentTime)
        }
    }
    /// macOS has kept the feeder for over a second, though all it was handed has been used up and there's
    /// more. (A film that's too much for the Mac is late as well, but then macOS doesn't keep it.) On `queue`.
    private func isStuck(video isVideo: Bool) -> Bool {
        seekLock.lock(); let since = isVideo ? atMacOS.video : atMacOS.audio; seekLock.unlock()
        guard isPlaying, clockMayRun, let since, CACurrentMediaTime() - since > 1 else { return false }
        let handed = isVideo ? handedOverTo.video : handedOverTo.audio
        return handed < synchronizer.currentTime().seconds - 0.1 && (!endOfFile || (isVideo ? videoWaiting : pendingAudio.count) > 0)
            && (isVideo ? videoRenderer.status : audioRenderer.status) != .failed
    }

    /// For the self-test: a feeder that macOS never wakes.
    func loseFeederForTest(video: Bool) {
        if #available(macOS 27, *), let r = receivers as? Receivers { r.loseFeederForTest(video: video) }
    }

    /// For a step on macOS 27: the renderer has dropped its pictures, so the clock can move. False
    /// when another step or a jump has come since.
    func stepClock(to time: CMTime, run wanted: Int) async -> Bool {
        await withCheckedContinuation { continuation in
            queue.async { [self] in
                if wanted == videoRun { synchronizer.setRate(0, time: time) }
                continuation.resume(returning: wanted == videoRun)
            }
        }
    }

    /// A receiver has taken a sample.
    func counted(video isVideo: Bool, run counted: Int) {
        withMacOS(video: isVideo, nil)
        queue.async { [self] in
            if isVideo { enqueuedVideo += 1 } else { enqueuedAudio += 1 }
            if isVideo, counted == videoRun { land() }
        }
    }

    /// Starts reading and both renderers again from the current time (after Apple asks for a flush).
    func restartHere() {
        queue.async { [self] in reposition(to: currentTime) }
    }

    /// macOS lets go of the sound it has (`isGone`) when it's to come out of other speakers, and sometimes when
    /// the speed changes; or it says that the speakers work differently now, and that it would rather be given the
    /// sound again. It gets it once more from where the film is, and the picture plays on. `run`: the one the
    /// renderer was being fed for; it has its sound again already if there has been another since.
    func refillSound(run asked: Int? = nil, isGone: Bool) {
        queue.async { [self] in
            // (While another app has the speakers another way, macOS could go on asking.)
            guard audio != nil, demuxer != nil, asked ?? run == run, handedUntil != nil, isGone || CACurrentMediaTime() > lastRefill + 1 else { return }
            lastRefill = CACurrentMediaTime()
            refills += 1
            takeSoundUp(from: nil)
        }
    }
    private var lastRefill = -CFTimeInterval.infinity
    /// For tests: how often that was.
    private(set) var refills = 0

    /// For tests: what macOS has had to say while it was being fed (on macOS 27).
    var receiverProblems: [String] {
        if #available(macOS 27, *), let r = receivers as? Receivers { r.report.problems } else { [] }
    }

    /// For tests: macOS has let go of the sound, and says so.
    func loseSoundForTest() {
        queue.async { [self] in
            if usesReceivers { return refillSound(isGone: true) }
            audioRenderer.flush()
            NotificationCenter.default.post(name: .AVSampleBufferAudioRendererWasFlushedAutomatically, object: audioRenderer)
        }
    }

    // MARK: Drives that come and go (prototype 6)

    /// Pauses where playback is, closes the file and names the drive to connect.
    /// Runs on `queue`.
    private func lostDrive(ejected: Bool) {
        guard away == nil, let handle = demuxer else { return }
        let time = elsewhere ?? place
        away = (time, isPlaying)
        runClock(false)
        tn_demuxer_close(handle)
        demuxer = nil
        closeCatchUpReader()
        endOfFile = true
        pendingVideo.removeAll()
        pendingAudio.removeAll()
        decoded?.flush()
        batch.removeAll(keepingCapacity: true)
        batchFrames = 0
        restartSound()
        hold(false)
        NetworkReading.film(self, open: false, behind: false)
        let name = drive?.name ?? "the drive"
        if let cloud = drive?.cloud { return cloudClosed(cloud, at: time) }
        log("drive '\(name)' was \(ejected ? "ejected" : "disconnected") at \(clockText(time)); connect '\(name)' to keep watching")
        let link = drive?.network?.link
        let next = drive?.network == nil ? "Plug the drive back in and it carries on from there."
            : link != nil && !ejected ? "Tunnel keeps trying to connect to it, and carries on from there."
            : "Connect to it again and it carries on from there."
        onNotice?(PlaybackNotice(
            title: "“\(name)” was \(ejected ? "ejected" : "disconnected")",
            message: "Stopped at \(clockText(time)). \(next)",
            detail: ejected ? "Ejected it on purpose? Nothing is lost: your place is saved." : nil))
        if let link, !ejected { reconnect(to: link, name: name, after: 2) }
    }

    /// The cloud service's app was closed, and its files went with it: the film carries on once they're back.
    private func cloudClosed(_ cloud: CloudDrive, at time: Double) {
        log("\(cloud.name) was closed at \(clockText(time))")
        onNotice?(PlaybackNotice(title: "\(cloud.name) was closed",
                                 message: "Stopped at \(clockText(time)). Open \(cloud.name) again and it carries on from there.",
                                 detail: nil, symbol: cloud.symbol))
        lookForCloud(cloud)
    }

    private func lookForCloud(_ cloud: CloudDrive) {
        queue.asyncAfter(deadline: .now() + 2) { [weak self] in
            guard let self, away != nil else { return }
            if cloud.isHere { driveMounted(drive?.volumeURL ?? cloud.url) }
            lookForCloud(cloud)
        }
    }

    /// Connects to the film's network drive again, quietly, every ten seconds until it's back.
    private func reconnect(to link: String, name: String, after seconds: Double) {
        queue.asyncAfter(deadline: .now() + seconds) { [weak self] in
            guard let self, away != nil else { return }
            NetworkConnection.connect(to: link, name: name, quietly: true) { [weak self] problem in
                guard let self else { return }
                queue.async { [self] in
                    // (macOS says when it's connected; but not if it had been all along.)
                    if problem == nil, let back = NetworkDrive.all().first(where: { $0.address == self.drive?.uuid }) { self.driveMounted(back.url) }
                    self.reconnect(to: link, name: name, after: 10)
                }
            }
        }
    }

    /// Disk Arbitration is about to unmount the drive at `volume`: if it holds
    /// this file, let go of it now so the eject goes through.
    func driveUnmounting(_ volume: URL) {
        let work = DispatchWorkItem { [self] in
            guard let drive, drive.isSameDrive(as: volume) else { return }
            lostDrive(ejected: true)
        }
        queue.async(execute: work)
        // (A network drive that has gone quiet can hold the queue up: the eject won't wait for it.)
        if NetworkDrive.holding(volume.path) != nil { _ = work.wait(timeout: .now() + 1) } else { work.wait() }
    }

    /// A drive was mounted (or renamed): if it's this file's drive coming back,
    /// reopen the file and carry on from where playback stopped.
    func driveMounted(_ volume: URL) {
        queue.async { [self] in
            guard let drive, drive.isSameDrive(as: volume) else { return }
            guard let away else {
                if let renamed = Drive(path: volume.appendingPathComponent(drive.relativePath).path), renamed.name != drive.name {
                    log("drive '\(drive.name)' is now called '\(renamed.name)'")
                    self.drive = renamed
                }
                return
            }
            guard let newPath = drive.locate(onVolume: volume) else {
                log("drive '\(drive.name)' is back, but '\(drive.relativePath)' isn't on it any more")
                return
            }
            var handle: OpaquePointer?
            let rc = Self.open(newPath, on: drive, &handle)
            guard rc == 0, let handle else {
                log("drive '\(drive.name)' is back, but the file won't open: \(engineErrorText(rc))")
                return
            }
            demuxer = handle
            Self.readFurtherAhead(handle, duration: duration)
            refreshVideoFormat() // reading starts with the file's first setup again
            self.drive = Drive(path: newPath) ?? drive
            currentPath = newPath
            self.away = nil
            let name = self.drive?.name ?? drive.name
            log("drive '\(name)' is back\(name == drive.name ? "" : " (it was '\(drive.name)')"); carrying on from \(clockText(away.time))")
            onNotice?(nil)
            reposition(to: away.time)
            if away.playing {
                runClock(true, at: synchronizer.currentTime())
                pausedAt = nil
            }
        }
    }

    // MARK: Films on a network drive (D69)

    /// Opens a film's file. On a network drive the engine reads it well ahead, on a thread of its
    /// own, so that a pause in the Wi-Fi isn't a pause in the film.
    static func open(_ path: String, on drive: Drive?, _ handle: inout OpaquePointer?) -> Int32 {
        drive?.readsAhead == true ? tn_demuxer_open_ahead(path, OpenedFilm.firstAhead, OpenedFilm.patience(for: path), &handle) : tn_demuxer_open(path, &handle)
    }

    /// Once the film's length is known: reads about 40 seconds of it ahead, in 64 to 256 MB. Gives
    /// how much of the file a second of the film takes (0 for one that isn't read ahead).
    @discardableResult static func readFurtherAhead(_ demuxer: OpaquePointer, duration: Double) -> Double {
        var there = TNBuffered()
        guard tn_demuxer_buffered(demuxer, &there) == 0 else { return 0 }
        let rate = duration > 0 ? Double(there.file_size) / duration : 2_000_000
        tn_demuxer_set_ahead(demuxer, Int64(min(max(rate * 40, 64_000_000), 256_000_000)))
        return rate
    }

    private var bytesPerSecond = 0.0
    private var driveTimer: DispatchSourceTimer?
    /// The clock waits while the drive catches up; to the viewer the film is still playing. Set on
    /// `queue`, read anywhere (guarded by `seekLock`).
    private var holding = false
    var isWaitingForDrive: Bool { seekLock.withLock { holding } }
    /// The last reads gave up: reading starts again where the film is, once the drive answers.
    private var readAgain = false
    /// A renderer asked for more, and its next samples aren't read ahead yet.
    private var starved = (video: false, audio: false)
    /// How far the renderers have been given the film, in seconds.
    private var handedOverTo = (video: 0.0, audio: 0.0) { didSet { tellInHand() } }
    /// The same for whoever else reads from the film's drive (`isShort`): until when, or endless once it's all read;
    /// and how many seconds ahead of the clock that is when all is well. (Apple's renderers take one to three seconds
    /// of sound, but only a quarter of a second of pictures, and fewer of those Tunnel decodes.)
    private let inHandLock = NSLock()
    private var inHand = (until: 0.0, usual: 0.3)
    private func tellInHand() {
        let until = endOfFile ? .infinity : min(video == nil ? .infinity : handedOverTo.video, audio == nil ? .infinity : handedOverTo.audio)
        let ahead = until - currentTime
        inHandLock.withLock { inHand = (until, ahead.isFinite ? min(max(ahead, inHand.usual * 0.9995), 0.6) : inHand.usual) }
    }
    /// The film has less than half of what it usually has in hand: its own reading comes first now. May be asked
    /// from anywhere.
    var isShort: Bool {
        let (until, usual) = inHandLock.withLock { inHand }
        return until - currentTime < usual / 2
    }
    /// Where the film jumped to, until something from there has been handed over.
    private var jumpedTo: Double?
    /// Where the film is, or is going: the clock may still be on its way there.
    private var place: Double { jumpedTo ?? currentTime }
    /// When the film has run dry lately: the oftener, the more is read before it goes on.
    private var ranDry: [CFTimeInterval] = []
    /// While waiting: since when, and how much was there then.
    private var waiting: (since: CFTimeInterval, from: Int64) = (0, 0)
    /// How much is there, and since when it hasn't grown.
    private var arrived: (bytes: Int64, at: CFTimeInterval) = (0, 0)
    private var toldNotAnswering = false

    private func buffered() -> TNBuffered? {
        guard let demuxer, drive?.readsAhead == true else { return nil }
        var there = TNBuffered()
        return tn_demuxer_buffered(demuxer, &there) == 0 ? there : nil
    }

    /// Whether the next packets are here, so that reading them doesn't wait for the drive.
    private var isReadAhead: Bool {
        guard !readAgain else { return false }
        // (After a jump the engine is still at the old place until something is read.)
        guard jumpedTo == nil, let there = buffered() else { return true }
        return there.to_the_end || there.bytes >= 1_000_000
    }

    private func hold(_ on: Bool) { seekLock.withLock { holding = on } }

    /// The clock stops where the film is until enough of it is there (`checkNetworkDrive`).
    private func waitForDrive() {
        guard !holding else { return }
        let now = CACurrentMediaTime()
        hold(true)
        synchronizer.setRate(0, time: CMTime(seconds: place, preferredTimescale: 90_000))
        // (A jump to where nothing is read ahead yet doesn't mean the network is too slow.)
        if jumpedTo == nil { ranDry = ranDry.filter { now - $0 < 120 } + [now] }
        let there = buffered()?.bytes ?? 0
        (arrived, waiting) = ((there, now), (now, there))
        Trace.note("network drive: \(jumpedTo == nil ? "ran dry" : "waits") at \(clockText(place)), \(there / 1000) KB there")
    }

    private func watchNetworkDrive() {
        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .now(), repeating: 0.1, leeway: .milliseconds(20))
        timer.setEventHandler { [weak self] in self?.checkNetworkDrive() }
        timer.resume()
        driveTimer = timer
    }

    /// Ten times a second: holds the clock when the film has run dry, and lets it go on by itself
    /// when enough of it is there again.
    private func checkNetworkDrive() {
        guard let there = buffered() else { return }
        let now = CACurrentMediaTime(), time = place
        NetworkReading.film(self, open: true, behind: !there.to_the_end && there.bytes < Int64(bytesPerSecond * 15))
        guard holding else {
            // (A track that has been silent for a while isn't waited for.)
            func isDry(_ starved: Bool, _ until: Double) -> Bool { starved && time > until - 0.15 && time < until + 5 }
            if readAgain || isDry(starved.video, handedOverTo.video) || isDry(starved.audio, handedOverTo.audio) {
                waitForDrive()
            } else if toldNotAnswering { // the viewer went to a place that is there
                toldNotAnswering = false
                onNotice?(nil)
            }
            return
        }
        if there.failing, let drive, !drive.isConnected { return lostDrive(ejected: false) }
        if there.bytes != arrived.bytes {
            arrived = (there.bytes, now)
            if toldNotAnswering { toldNotAnswering = false; onNotice?(nil) }
        }
        // After a jump a moment's film is enough, if it comes in quicker than it plays; if not, also
        // what leads up to the place from the last full picture.
        let quick = Double(there.bytes - waiting.from) > (now - waiting.since) * bytesPerSecond * 2
        let seconds = jumpedTo != nil ? (quick ? 1.5 : 5) : min(20, 3 * pow(2, Double(ranDry.count - 1)))
        guard there.to_the_end || there.bytes >= 1_000_000 + Int64(min(bytesPerSecond * seconds, 47_000_000)) else {
            if !toldNotAnswering, now - arrived.at > 10 {
                toldNotAnswering = true
                let cloud = drive?.cloud?.name, web = drive?.isWeb == true
                let check = cloud.map { "Check that \($0) is open, and that this Mac is online." }
                    ?? (web ? "Check that this Mac is online. A link that has run out has to be opened anew." : "Check that the drive is switched on, and the network it’s on.")
                onNotice?(PlaybackNotice(title: (cloud ?? (web ? drive?.name : nil)).map { "\($0) isn’t answering" } ?? "“\(drive?.name ?? "The drive")” isn’t answering",
                                         message: "The film carries on by itself when it does. " + check,
                                         detail: nil, symbol: drive?.isFromAfar == true ? "wifi.exclamationmark" : "externaldrive.badge.exclamationmark"))
            }
            return
        }
        hold(false)
        Trace.note("network drive: going on at \(clockText(time)) after \(String(format: "%.1f", now - waiting.since)) s")
        if readAgain {
            reposition(to: time)
        } else {
            if isPlaying, !landing { synchronizer.rate = speed }
            if !usesReceivers { requestData(); feed(video: true); feed(video: false) }
        }
    }

    private func requestData() {
        if video != nil, !requestingVideo {
            requestingVideo = true
            videoRenderer.requestMediaDataWhenReady(on: queue) { [weak self] in self?.feed(video: true) }
        }
        if audio != nil, !requestingAudio {
            requestingAudio = true
            audioRenderer.requestMediaDataWhenReady(on: queue) { [weak self] in self?.feed(video: false) }
        }
    }

    private func feed(video isVideo: Bool) {
        if !isVideo, soundIsAhead { return feedSoundLater() }
        let renderer: AVQueuedSampleBufferRendering = isVideo ? videoRenderer : audioRenderer
        // (After a change there are seconds of sound to shape: a little at a time, so pictures and
        // whatever else is asked for needn't wait.)
        let turn = !isVideo && stage != nil ? CACurrentMediaTime() + 0.01 : .infinity
        while renderer.isReadyForMoreMediaData {
            if CACurrentMediaTime() > turn { queue.async { [weak self] in self?.feed(video: false) }; return }
            guard let sample = nextSample(video: isVideo) else { break }
            renderer.enqueue(sample)
            if isVideo { enqueuedVideo += 1; land() } else { enqueuedAudio += 1 }
        }
        if isVideo, videoIsOver { land() }
        if isVideo ? videoIsOver : soundIsOver {
            renderer.stopRequestingMediaData()
            if isVideo { requestingVideo = false } else { requestingAudio = false }
        }
        // Reading for one renderer may have queued packets for the other.
        if isVideo, audio != nil, !pendingAudio.isEmpty, audioRenderer.isReadyForMoreMediaData {
            queue.async { [weak self] in self?.feed(video: false) }
        } else if !isVideo, video != nil, videoWaiting > 0, videoRenderer.isReadyForMoreMediaData {
            queue.async { [weak self] in self?.feed(video: true) }
        }
    }

    /// The renderer would take more sound than it's to have (`soundIsAhead`), and would go on asking: it's left
    /// alone for a moment.
    private func feedSoundLater() {
        audioRenderer.stopRequestingMediaData()
        requestingAudio = false
        guard !soundWaits else { return }
        soundWaits = true
        queue.asyncAfter(deadline: .now() + 0.02) { [weak self] in
            self?.soundWaits = false
            self?.requestData()
        }
    }

    /// Packets and frames read for the picture and not yet handed over.
    private var videoWaiting: Int { pendingVideo.count + (decoded?.waiting ?? 0) }
    /// Every frame has been handed over (or the drive is away).
    private var videoIsOver: Bool {
        endOfFile && pendingVideo.isEmpty && (demuxer == nil || decoded?.isOver ?? true)
    }

    /// The next sample for one renderer. Nil when there's none for now.
    private func nextSample(video isVideo: Bool) -> CMSampleBuffer? {
        if !isVideo, soundIsAhead || !soundIsAsWanted() { return nil }
        guard let read = readSample(video: isVideo) else { return nil }
        let sample = isVideo ? read : moved(read)
        if isVideo, decoded != nil {
            keep(sample)
        }
        let until = (sample.presentationTimeStamp + (sample.duration.isValid ? sample.duration : .zero)).seconds
        if until.isFinite, isVideo { handedOverTo.video = max(handedOverTo.video, until) }
        if until.isFinite, !isVideo { handedOverTo.audio = max(handedOverTo.audio, until) }
        if !isVideo {
            handedUntil = sample.presentationTimeStamp + (sample.duration.isValid ? sample.duration : .zero)
            traceAudio?(sample.presentationTimeStamp, sample.duration, sample)
        }
        if drive?.readsAhead == true {
            if isVideo { starved.video = false } else { starved.audio = false }
            jumpedTo = nil
        }
        return sample
    }

    /// Reads as far as it takes for one renderer's next sample; what's read for the other one
    /// waits its turn.
    private func readSample(video isVideo: Bool) -> CMSampleBuffer? {
        // After a jump there may be many frames to decode and pass over: that's done a little at a
        // time, so the sound and the next jump get theirs in between.
        let deadline = CACurrentMediaTime() + 0.03
        while true {
            if isVideo {
                if !pendingVideo.isEmpty { return pendingVideo.removeFirst() }
                if let decoded {
                    let failed = decoded.failures
                    let next = decoded.next(after: keepFrom ?? seekTarget, until: deadline)
                    for _ in failed..<decoded.failures { pictureFailed() }
                    if apple?.wasLost() == true, CACurrentMediaTime() - decoderLostAt > 5 {
                        decoderLostAt = CACurrentMediaTime()
                        Trace.note("Apple's decoder was taken away: starting again at \(clockText(place))")
                        restartHere()
                        return nil
                    }
                    switch next {
                    case .frame(let frame):
                        if let sample = makeSample(frame), !isEarly(sample) { return sample }
                        continue
                    case .later: return nil
                    case .wantsPackets: break
                    }
                }
            } else if let sound = nextSound() {
                return sound
            }
            guard !endOfFile, videoWaiting < mostVideo, pendingAudio.count < mostAudio else { return nil }
            guard isReadAhead else {
                if isVideo { starved.video = true } else { starved.audio = true }
                return nil
            }
            readPacket()
        }
    }

    /// Reads one packet and puts what it holds in line. Runs on `queue`.
    private func readPacket() {
        guard let demuxer else { return }
        var packet = TNPacket()
        let rc = tn_demuxer_read(demuxer, &packet)
        if rc < 0, let drive, !drive.isConnected { return lostDrive(ejected: false) }
        if rc != 0, buffered()?.gave_up == true {
            readAgain = true // not the end of the film: the drive didn't answer
            waitForDrive()
        } else if rc != 0 {
            endOfFile = true
            if rc < 0 { log("read error: \(engineErrorText(rc))") }
            if let last = flushBatch() { pendingAudio.append(last) }
            decoded?.finish()
        } else if let info = video, packet.stream_index == info.index {
            if let pictures { return pictures.send(from: demuxer) }
            guard let sample = makeVideoSample(packet, info) else { return }
            if let apple { apple.send(sample, fields: packet.fields) } else { pendingVideo.append(sample) }
        } else if let info = audio, packet.stream_index == info.index {
            if let audioDecoder {
                pendingAudio.append(contentsOf: decodeAudio(audioDecoder, info))
            } else if let sample = makeAudioSample(packet, info) {
                pendingAudio.append(sample)
            }
            if soundBegins == nil, seekTarget == nil, soundMove >= 0 { soundBegins = pendingAudio.first?.presentationTimeStamp.seconds }
        } else if let info = subtitle, packet.stream_index == info.index, let subtitles {
            tn_subtitles_add_packet(subtitles, &packet)
            subtitlesChanged()
        } else if let own = setAside?.track, packet.stream_index == setAside?.info?.index {
            tn_subtitles_add_packet(own, &packet)
        }
    }

    /// A frame decoded here, for Apple's renderer. Runs on `queue`.
    private func makeSample(_ frame: DecodedFrame) -> CMSampleBuffer? {
        if firstVideoTime == nil, frame.pts.isValid { firstVideoTime = frame.pts }
        frameTimes.add(frame.pts, lasting: frame.duration)
        let sample = burnIn != nil ? burnIn!.finished(frame.image, pts: frame.pts, duration: frame.duration)
            : wrapper.sample(frame.image, pts: frame.pts, duration: frame.duration)
        if sample == nil { reportOnce("video sample from a decoded frame") }
        return sample
    }

    /// Describes the picture again from the engine's word on it now. Runs on `queue`.
    private func refreshVideoFormat() {
        guard pictures == nil, let demuxer, let index = video?.index else { return }
        var info = TNStreamInfo()
        guard tn_demuxer_stream_info(demuxer, index, &info) == 0 else { return }
        do {
            videoFormat = try makeVideoFormat(info, dolbyVision: dolbyVisionMode)
        } catch {
            return reportOnce("video: \(error)")
        }
        if let now = videoNow, (now.width, now.height) != (info.width, info.height) {
            log("video: now \(info.width)x\(info.height) (was \(now.width)x\(now.height))")
        }
        videoNow = info
        chooseDecoder()
    }

    private func makeVideoSample(_ packet: TNPacket, _ info: TNStreamInfo) -> CMSampleBuffer? {
        if packet.new_setup { refreshVideoFormat() }
        guard let format = videoFormat, packet.size > 0, let bytes = packet.data,
              let block = makeBlockBuffer(bytes, Int(packet.size)) else { return nil }
        let pts = streamTime(packet.pts, info)
        var timing = CMSampleTimingInfo(
            duration: packet.duration > 0 ? streamTime(packet.duration, info) : .invalid,
            presentationTimeStamp: pts,
            decodeTimeStamp: streamTime(packet.dts, info))
        var size = Int(packet.size)
        var sample: CMSampleBuffer?
        let status = CMSampleBufferCreateReady(
            allocator: kCFAllocatorDefault, dataBuffer: block, formatDescription: format,
            sampleCount: 1, sampleTimingEntryCount: 1, sampleTimingArray: &timing,
            sampleSizeEntryCount: 1, sampleSizeArray: &size, sampleBufferOut: &sample)
        guard status == noErr, let sample else { reportOnce("video sample: \(status)"); return nil }
        if firstVideoTime == nil, pts.isValid { firstVideoTime = pts }
        if apple != nil {
            if !packet.keyframe { setSampleFlags(sample, [kCMSampleAttachmentKey_NotSync]) }
            return sample
        }
        frameTimes.add(pts)
        if firstSinceJump {
            // A flush leaves the pictures decoded last in the decoder, and in films whose full
            // pictures don't clear it themselves (many broadcasts and discs) the new ones could be
            // built on those: half of one picture and half of another.
            firstSinceJump = false
            CMSetAttachment(sample, key: kCMSampleBufferAttachmentKey_ResetDecoderBeforeDecoding, value: kCFBooleanTrue,
                            attachmentMode: kCMAttachmentMode_ShouldNotPropagate)
        }

        // Frames decoded only to reach a seek target are never shown. The one on screen as the
        // jump lands is, however long it lasts.
        let end = timing.duration.isValid ? pts + timing.duration : pts
        let hide = seekTarget.map { pts.isValid && pts < $0 && end <= $0 } ?? false
        setSampleFlags(sample, (packet.keyframe ? [] : [kCMSampleAttachmentKey_NotSync]) + (hide ? [kCMSampleAttachmentKey_DoNotDisplay] : []))
        return sample
    }

    private func setSampleFlags(_ sample: CMSampleBuffer, _ flags: [CFString]) {
        guard !flags.isEmpty, let attachments = CMSampleBufferGetSampleAttachmentsArray(sample, createIfNecessary: true),
              CFArrayGetCount(attachments) > 0 else { return }
        let dict = unsafeBitCast(CFArrayGetValueAtIndex(attachments, 0), to: CFMutableDictionary.self)
        for flag in flags { setFlag(dict, flag) }
    }

    private func makeAudioSample(_ packet: TNPacket, _ info: TNStreamInfo) -> CMSampleBuffer? {
        if info.codec == fourCC("ec-3"), !describedEAC3, packet.size > 0, let bytes = packet.data {
            describedEAC3 = true
            describeEAC3(bytes, Int(packet.size), info)
        }
        guard let format = audioFormat, packet.size > 0, let bytes = packet.data,
              let asbd = CMAudioFormatDescriptionGetStreamBasicDescription(format)?.pointee,
              asbd.mSampleRate > 0, asbd.mFramesPerPacket > 0 else { return nil }
        let fileTime = streamTime(packet.pts, info)
        let rate = Int32(asbd.mSampleRate.rounded())
        let frames = Int64(asbd.mFramesPerPacket)
        if let soundFrom, fileTime.isValid, fileTime.seconds + Double(frames) / Double(rate) < soundFrom { return nil }
        let pts = exactAudioTime(fileTime, frames: frames, rate: rate)
        guard let block = makeBlockBuffer(bytes, Int(packet.size)) else { return nil }
        var description = AudioStreamPacketDescription(
            mStartOffset: 0, mVariableFramesInPacket: 0, mDataByteSize: UInt32(packet.size))
        var sample: CMSampleBuffer?
        let status = CMAudioSampleBufferCreateReadyWithPacketDescriptions(
            allocator: kCFAllocatorDefault, dataBuffer: block, formatDescription: format,
            sampleCount: 1, presentationTimeStamp: pts, packetDescriptions: &description,
            sampleBufferOut: &sample)
        guard status == noErr, let sample else { reportOnce("audio sample: \(status)"); return nil }
        return sample
    }

    /// Apple's renderer plays each piece of sound exactly at its stamp, but files
    /// round their times (Matroska to the millisecond). Stamping every packet with
    /// the file's time would leave a sliver of silence or a cut between almost
    /// every pair, heard as buzzing and crackle. So Tunnel counts its own exact
    /// clock in samples, and follows the file's time again only when it moves
    /// further away than rounding can explain: after a seek or a real gap.
    private func exactAudioTime(_ fileTime: CMTime, frames: Int64, rate: Int32) -> CMTime {
        let resyncLimit = 0.015
        var stamp = fileTime.isValid ? fileTime.convertScale(rate, method: .roundHalfAwayFromZero) : nextAudioTime
        if nextAudioTime.isValid, nextAudioTime.timescale == rate,
           !fileTime.isValid || abs((fileTime - nextAudioTime).seconds) <= resyncLimit {
            stamp = nextAudioTime
        }
        if !stamp.isValid { stamp = CMTime(value: 0, timescale: rate) }
        nextAudioTime = CMTime(value: stamp.value + frames, timescale: rate)
        return stamp
    }

    /// Tunnel's FFmpeg has no E-AC-3 decoder, so its idea of the layout can be
    /// wrong; the frame headers say exactly, Atmos included. Apple gets a format
    /// with the true channels and a dec3 box built from them as magic cookie.
    private func describeEAC3(_ bytes: UnsafePointer<UInt8>, _ size: Int, _ info: TNStreamInfo) {
        var eac3 = TNEac3Info()
        guard tn_eac3_describe(bytes, Int32(size), &eac3) == 1 else { return }
        let dec3 = withUnsafeBytes(of: eac3.dec3) { Data($0.prefix(Int(eac3.dec3_size))) }
        guard let format = try? makeEAC3Format(sampleRate: eac3.sample_rate, channels: Int32(eac3.channels),
                                               mask: eac3.channel_mask, dec3: dec3) else { return }
        audioFormat = format
        let layout = layoutName(eac3.channel_mask, Int(eac3.channels))
        audioPath = "passed to Apple as Dolby Digital Plus \(layout)" + (eac3.atmos ? " with Dolby Atmos" : "")
        playsAtmos = eac3.atmos
        log("audio: Dolby Digital Plus, \(layout)\(eac3.atmos ? ", Dolby Atmos (joint object coding, complexity \(eac3.atmos_complexity))" : ""); dec3 \(dec3.map { String(format: "%02x", $0) }.joined())")
    }

    /// Sends the packet just read to the engine's decoder and wraps every block
    /// of PCM it returns.
    private func decodeAudio(_ decoder: OpaquePointer, _ info: TNStreamInfo) -> [CMSampleBuffer] {
        guard let demuxer else { return [] }
        let rc = tn_audio_decoder_send(decoder, demuxer)
        if rc < 0 { reportOnce("audio decode: \(engineErrorText(rc))"); return [] }
        var samples: [CMSampleBuffer] = []
        var frame = TNAudioFrame()
        while tn_audio_decoder_receive(decoder, &frame) == 0 {
            samples.append(contentsOf: addToBatch(frame, info))
        }
        if !reportedAtmos, tn_audio_decoder_is_atmos(decoder) == 1 {
            reportedAtmos = true
            log("audio: Dolby Atmos in TrueHD, decoded as its 7.1 bed (only Dolby's own decoder renders the objects)")
        }
        return samples
    }

    /// Adds a decoded frame to the batch. Returns a sample buffer when the batch
    /// reaches about 21 ms (1,024 frames at 48 kHz), or has to end early because
    /// the layout changed or the timestamps jumped.
    private func addToBatch(_ frame: TNAudioFrame, _ info: TNStreamInfo) -> [CMSampleBuffer] {
        guard frame.frames > 0, frame.channels > 0, let samples = frame.samples else { return [] }
        var ready: [CMSampleBuffer] = []
        let fileTime = frame.pts != Int64.min ? streamTime(frame.pts, info) : CMTime.invalid
        // The decoder has the final word on the layout; describe the PCM again if it differs.
        let layoutChanged = pcmLayout.map { $0 != (frame.channels, frame.sample_rate, frame.channel_mask) } ?? true
        let expected = nextAudioTime
        let pts = exactAudioTime(fileTime, frames: Int64(frame.frames), rate: frame.sample_rate)
        let jumped = expected.isValid && pts != expected // a real gap or a seek: start a new block there
        if batchFrames > 0, layoutChanged || jumped, let sample = flushBatch() { ready.append(sample) }
        if layoutChanged {
            guard let format = try? makePCMFormat(
                channels: frame.channels, sampleRate: frame.sample_rate, mask: frame.channel_mask) else { return ready }
            audioFormat = format
            pcmLayout = (frame.channels, frame.sample_rate, frame.channel_mask)
            audioPath = "decoded by Tunnel to \(layoutName(frame.channel_mask, Int(frame.channels))) PCM"
        }
        let duration = CMTime(value: CMTimeValue(frame.frames), timescale: CMTimeScale(frame.sample_rate))
        if let soundFrom, (pts + duration).seconds < soundFrom { return ready }
        if batchFrames == 0 { batchStart = pts }
        batch.append(UnsafeRawPointer(samples).assumingMemoryBound(to: UInt8.self),
                     count: Int(frame.frames) * Int(frame.channels) * MemoryLayout<Float>.size)
        batchFrames += Int(frame.frames)
        if batchFrames >= batchTarget, let sample = flushBatch() { ready.append(sample) }
        return ready
    }

    /// The batch as one sample buffer, which empties it.
    private func flushBatch() -> CMSampleBuffer? {
        defer {
            batch.removeAll(keepingCapacity: true)
            batchFrames = 0
        }
        guard batchFrames > 0, let format = audioFormat,
              let block = batch.withUnsafeBytes({ makeBlockBuffer($0.baseAddress!.assumingMemoryBound(to: UInt8.self), $0.count) })
        else { return nil }
        var sample: CMSampleBuffer?
        let status = CMAudioSampleBufferCreateReadyWithPacketDescriptions(
            allocator: kCFAllocatorDefault, dataBuffer: block, formatDescription: format,
            sampleCount: CMItemCount(batchFrames), presentationTimeStamp: batchStart, packetDescriptions: nil,
            sampleBufferOut: &sample)
        guard status == noErr, let sample else { reportOnce("PCM sample: \(status)"); return nil }
        return sample
    }

    // MARK: Dialogue Boost and Night Mode (D120, SoundStage.swift), Lip Sync (D121)

    /// How much later than in the file the sound is heard, in seconds (less than 0: earlier), and how much
    /// the viewer wants it to be. Everything here is in the file's own time, up to where a piece is handed
    /// to Apple's renderer: that gets it with its time moved.
    private(set) var soundMove = 0.0 // (on `queue`)
    private var wantedMove = 0.0
    /// Where in the film the sound was changed last, and when that was.
    private var changedAt: CMTime?, lastChange = -CFTimeInterval.infinity
    /// Until when the viewer may well change it again.
    private var soonUntil = -CFTimeInterval.infinity
    /// Where the film's sound begins, when it was read from there.
    private var soundBegins: Double?

    /// A time moved, in whole samples: what followed on without a gap still does.
    private static func move(_ time: CMTime, by seconds: Double) -> CMTime {
        time.isValid ? CMTime(value: time.value + CMTimeValue((seconds * Double(time.timescale)).rounded()), timescale: time.timescale) : time
    }

    /// A piece of sound with the time it's heard at.
    private func moved(_ sample: CMSampleBuffer) -> CMSampleBuffer {
        guard soundMove != 0 else { return sample }
        var count = 0
        CMSampleBufferGetSampleTimingInfoArray(sample, entryCount: 0, arrayToFill: nil, entriesNeededOut: &count)
        var timing = Array(repeating: CMSampleTimingInfo.invalid, count: count)
        guard count > 0, CMSampleBufferGetSampleTimingInfoArray(sample, entryCount: count, arrayToFill: &timing, entriesNeededOut: nil) == noErr else { return sample }
        for i in timing.indices {
            timing[i].presentationTimeStamp = Self.move(timing[i].presentationTimeStamp, by: soundMove)
            timing[i].decodeTimeStamp = Self.move(timing[i].decodeTimeStamp, by: soundMove)
        }
        guard let copy = try? CMSampleBuffer(copying: sample, withNewTiming: timing) else { reportOnce("moved sound"); return sample }
        return copy
    }

    /// Where the sound begins to matter, in the file's time: what's over by then came before a jump, or would
    /// be heard before the film begins. Worked out as reading starts there, and left alone after that.
    private var soundFrom: Double?
    private func beginSound() { soundFrom = (seekTarget ?? (soundMove < 0 ? startTime : nil)).map { $0.seconds - soundMove } }

    /// Moves the sound: so many seconds later than the file has it, or earlier (less than 0).
    func moveSound(by seconds: Double) {
        queue.async { [self] in
            wantedMove = seconds
            changeSound()
        }
    }

    /// What's done with the sound, what the viewer wants done (they differ for a moment while it
    /// changes), and what does it (nil: nothing, and Apple gets the film's own).
    private var sound = SoundChoice(), wantedSound = SoundChoice()
    private var stage: SoundStage?
    /// The film's own sound of the last moments: a change needs what came just before it, and for
    /// one that comes later the same is heard again.
    private var keptSound: [CMSampleBuffer] = []
    /// Shaped, and waiting for the renderer.
    private var shapedSound: [CMSampleBuffer] = []
    /// Up to where in the film the renderer has its sound. Nil: it has none since the last jump.
    private var handedUntil: CMTime?
    private static let soundQueue = DispatchQueue(label: "app.tunnel.sound", qos: .userInitiated)
    /// For tests: how the last change went ("from 12.40 s, 0.45 s ahead"), and whether anything is
    /// done with the sound just now.
    private(set) var soundReport = ""
    var soundIsShaped: Bool { queue.sync { stage != nil } }

    /// Dialogue Boost and Night Mode as the viewer wants them. In a film that's playing, the change is
    /// heard half a second later, or two while Apple still decodes the sound; neither the picture nor the sound stops for it.
    func setSound(_ choice: SoundChoice) {
        Self.soundQueue.async { [self] in
            if choice.dialogue != .off { _ = VoiceIsolator.loaded }
            queue.async { [self] in
                wantedSound = choice
                changeSound()
            }
        }
    }

    /// The viewer may change the sound any moment (the panel is open), or may not any more: see `soundIsAhead`.
    func soundMayChange(_ on: Bool) {
        if on { Speakers.watch() }
        queue.async { [self] in soonUntil = on ? .infinity : CACurrentMediaTime() + 10 }
    }

    /// The renderer has all the sound it needs for now. It would take one to three seconds of it, and what it
    /// has been given is heard as it was given; but it uses it up only as long ahead as the speakers are late,
    /// and a moment. So while the viewer changes the sound it gets half a second to spare and no more (or
    /// nearly one of what it decodes itself), and a change is soon heard.
    ///
    /// (Asking for the sound back, with `flush(fromSourceTime:)`, would be quicker still. But macOS 27.2 then
    /// reads the first piece it keeps after putting it back in its queue, where the thread that plays it may
    /// have used it up and freed it by then: a crash, once in a thousand changes or so.)
    private var soundIsAhead: Bool {
        guard soonUntil > CACurrentMediaTime(), isPlaying, clockMayRun else { return false }
        return soundInHand > (stage == nil && audioDecoder == nil ? 0.9 : 0.5)
    }

    /// How long the sound the renderer has lasts, beyond what the speakers' delay takes; in seconds of the viewer's.
    private var soundInHand: Double {
        guard let end = handedUntil else { return 0 }
        return (end.seconds - synchronizer.currentTime().seconds) / max(1, Double(speed)) - Speakers.delay
    }

    /// Makes the sound as it's wanted. Runs on `queue`.
    private func changeSound() {
        guard wantedSound != sound || wantedMove != soundMove else { return }
        guard audio != nil, handedUntil != nil || !keptSound.isEmpty else { // nothing has been made of it yet
            (sound, soundMove) = (wantedSound, wantedMove)
            beginSound()
            stage = sound.isOn ? SoundStage(sound) : nil
            return
        }
        // While the clock stands still nothing is heard, so all of it can go. Else it changes from the next piece on.
        guard isPlaying, clockMayRun, handedUntil != nil else { return takeSoundUp(from: nil) }
        Speakers.watch()
        soonUntil = max(soonUntil, CACurrentMediaTime() + 30)
    }

    /// Before the next piece goes to the renderer: a change that's wanted begins with it. (A button held down
    /// moves the sound many times a second: it's heard about three times in one, each after the last has faded
    /// in, and never while there's too little in hand: making it takes a moment.) False: the film goes back for
    /// it, or it has to wait for the drive.
    private func soundIsAsWanted() -> Bool {
        guard wantedSound != sound || wantedMove != soundMove, let cut = handedUntil,
              CACurrentMediaTime() > lastChange + 0.3, changedAt.map({ cut.seconds >= $0.seconds + SoundStage.fade }) ?? true,
              soundInHand > 0.35 || CACurrentMediaTime() > lastChange + 2 else { return true } // (or a track with long silences never would)
        // (The sound that leaves is faded out, so a little more of it has to be here.)
        func here() -> Double { (pendingAudio.last ?? keptSound.last).map { ($0.presentationTimeStamp + $0.duration).seconds } ?? -.infinity }
        while here() < cut.seconds - soundMove + 0.12, !endOfFile, videoWaiting < mostVideo, pendingAudio.count < mostAudio {
            guard isReadAhead else { return false }
            readPacket()
        }
        let before = run
        takeSoundUp(from: cut)
        return run == before
    }

    /// Goes on with the sound as it's wanted now, from `cut` on, the end of what the renderer has (nil: it all
    /// goes, and starts again where the film is: the film's own if that's what it was). Runs on `queue`.
    private func takeSoundUp(from place: CMTime?) {
        let now = pausedAt ?? (landing ? seekTarget : nil) ?? synchronizer.currentTime()
        let cut = place ?? now, own = Self.move(cut, by: -wantedMove) // (the same moment in the file's sound)
        let all = keptSound + pendingAudio
        func first(from seconds: Double) -> Int { all.firstIndex { ($0.presentationTimeStamp + $0.duration).seconds > seconds } ?? all.count }
        lastChange = CACurrentMediaTime()
        if wantedMove > soundMove, let start = all.first?.presentationTimeStamp.seconds, start > own.seconds + 0.02, start > (soundBegins ?? -1) + 0.02 {
            // Moved back to what's no longer here: read again, from the picture on screen.
            soundReport = "with the picture"
            return reposition(to: now)
        }
        var leaving: SoundStage.Opening?
        if place != nil, soundMove != wantedMove {
            let was = Self.move(cut, by: -soundMove)
            let old = SoundStage(sound, cut: was, stays: .infinity, after: stage)
            leaving = old.opening(of: all[first(from: was.seconds - (sound.isOn ? 1 : 0.2))...])
            stage = old
        }
        let staysOwn = stage == nil && !wantedSound.isOn && wantedMove == soundMove
        let from = first(from: own.seconds - (staysOwn ? 0 : 1))
        keptSound = Array(all[..<from])
        shapedSound.removeAll()
        pendingAudio = Array(all[from...])
        // (Somebody who moves the sound does it more than once, and listens in between.)
        let stays = !playsAtmos ? SoundStage.usualStay : soundMove != wantedMove ? min(6, SoundStage.usualStay) : 0
        stage = staysOwn ? nil : SoundStage(wantedSound, before: sound, cut: own, stays: stays, after: stage, from: leaving)
        (sound, soundMove, changedAt, handedUntil) = (wantedSound, wantedMove, cut, cut)
        soundReport = String(format: "%@ %.2f s, %.2f s ahead", place != nil ? "from" : "anew from", cut.seconds, cut.seconds - now.seconds)
        Trace.note("sound: \(sound.dialogue.rawValue)\(sound.night ? ", night" : "")\(soundMove == 0 ? "" : String(format: ", moved %+.2f s", soundMove)), \(soundReport)")
        traceAudio?(place ?? .invalid, .invalid, nil)
        guard place == nil else { return }
        handedOverTo.audio = cut.seconds
        run += 1
        if #available(macOS 27, *), let r = receivers as? Receivers {
            r.restartSound(session: self, run: run)
        } else {
            audioRenderer.flush()
            requestData()
            feed(video: false)
        }
    }

    /// After a jump, or once the drive has gone: what was read for the sound no longer matters.
    private func restartSound() {
        keptSound.removeAll()
        shapedSound.removeAll()
        (sound, soundMove, handedUntil, changedAt) = (wantedSound, wantedMove, nil, nil)
        stage = sound.isOn ? SoundStage(sound, after: stage) : nil
    }

    /// Every bit of sound has been handed over (or the drive is away).
    private var soundIsOver: Bool {
        endOfFile && pendingAudio.isEmpty && shapedSound.isEmpty && (demuxer == nil || stage?.isFinished ?? true)
    }

    /// The next piece for the renderer from what's been read: the film's own, or shaped. Nil when
    /// more has to be read first.
    private func nextSound() -> CMSampleBuffer? {
        while shapedSound.isEmpty, !pendingAudio.isEmpty {
            let own = pendingAudio.removeFirst()
            keep(sound: own)
            guard let stage else { return own }
            shapedSound = stage.process(own)
            if let left = stage.leftAt { // both are off again: from here on the film's own
                let all = keptSound + pendingAudio
                keptSound = all.filter { $0.presentationTimeStamp < left }
                pendingAudio = all.filter { $0.presentationTimeStamp >= left }
                self.stage = nil
            }
        }
        if shapedSound.isEmpty, endOfFile, demuxer != nil, let stage { shapedSound = stage.finish() }
        return shapedSound.isEmpty ? nil : shapedSound.removeFirst()
    }

    private func keep(sound own: CMSampleBuffer) {
        keptSound.append(own)
        let now = (pausedAt ?? synchronizer.currentTime()).seconds
        // (After a jump the clock can still be at the old place for a moment, far ahead of it all.)
        let over = keptSound.prefix { ($0.presentationTimeStamp + $0.duration).seconds < now - max(soundMove, 0) - 2.5 }.count
        if over > 0, over < keptSound.count { keptSound.removeFirst(over) }
    }

    private func setFlag(_ dict: CFMutableDictionary, _ key: CFString) {
        CFDictionarySetValue(dict, Unmanaged.passUnretained(key).toOpaque(),
                             Unmanaged.passUnretained(kCFBooleanTrue).toOpaque())
    }

    private func reportOnce(_ text: String) {
        if !reportedSampleError { reportedSampleError = true; log("couldn't build \(text)") }
    }

    // MARK: Subtitles (drawn by the engine, shown in a layer above the video)

    /// What the subtitle layer should show: an sRGB image and where it goes,
    /// in pixels from the top left of the video's rectangle; no image when
    /// nothing is on screen.
    struct SubtitleFrame {
        let image: CGImage?
        let rect: CGRect
    }

    /// The video's rectangle on screen, in pixels.
    func setSubtitleFrameSize(width: Int, height: Int) {
        subtitleFrameSize = (Int32(width), Int32(height))
        guard let subtitles, let v = video else { return }
        tn_subtitles_set_size(subtitles, Int32(width), Int32(height), v.width, v.height)
    }

    /// The subtitles at `time`, or nil when the picture hasn't changed.
    func subtitleFrame(at time: CMTime) -> SubtitleFrame? {
        guard let subtitles, time.isValid else { return nil }
        let fresh = trackLock.withLock { defer { freshTrack = false }; return freshTrack }
        var out = TNSubtitleImage()
        let onScreen = tn_subtitles_render(subtitles, Int64(time.seconds * 1000), &out)
        lineOnScreen = onScreen == 1
        guard out.changed || fresh else { return nil }
        subtitleRedraws += 1
        guard onScreen == 1, let image = makeCaptionImage(out) else { return SubtitleFrame(image: nil, rect: .zero) }
        return SubtitleFrame(image: image, rect: CGRect(x: Int(out.x), y: Int(out.y),
                                                        width: Int(out.width), height: Int(out.height)))
    }

    // MARK: Reporting

    /// Picture-in-picture caption numbers, for the test report.
    func burnInReport(_ completion: @escaping (String?) -> Void) {
        queue.async { [self] in
            let text = burnIn.map { "captions burned into \($0.framesWithCaptions) of \($0.frames) frames; \($0.white ?? "white not measured yet")" }
            DispatchQueue.main.async { completion(text) }
        }
    }

    func describe() -> String {
        var lines: [String] = []
        var license = [CChar](repeating: 0, count: 64)
        _ = tn_ffmpeg_license(&license, Int32(license.count))
        lines.append("FFmpeg licence: \(String(cString: license)); duration \(String(format: "%.1f", duration)) s")
        if let v = video {
            var hdr = "transfer \(v.color_transfer), primaries \(v.color_primaries), matrix \(v.color_matrix)"
            if v.has_mastering_display { hdr += String(format: ", mastering %.0f–%.4f nits", v.mastering_max_luminance, v.mastering_min_luminance) }
            if v.has_content_light { hdr += ", MaxCLL \(v.max_cll) MaxFALL \(v.max_fall)" }
            if let dolbyVision { hdr += "\n  \(dolbyVision)" }
            lines.append("video: \(cString(v.codec_name)) \(v.width)x\(v.height) @ \(v.frame_rate_num)/\(v.frame_rate_den), \(pictures != nil ? "decoded by Tunnel" : apple != nil ? "decoded by Apple for Tunnel" : "passed to Apple"), \(hdr)")
            if let halves = decoded?.report { lines.append(halves) }
        }
        if let a = audio {
            lines.append("audio: \(cString(a.codec_name)) \(a.channels) ch @ \(a.sample_rate) Hz, \(audioPath ?? "")")
            let spatial = audioRenderer.allowedAudioSpatializationFormats
            lines.append("spatial audio allowed for: " + (spatial == .monoStereoAndMultichannel ? "mono, stereo and multichannel"
                : spatial == .multichannel ? "multichannel (Apple's default)" : spatial == .monoAndStereo ? "mono and stereo" : "nothing"))
        }
        if let s = subtitle {
            lines.append("subtitles: \(cString(s.codec_name)) (stream \(s.index)), in a layer above the video")
        }
        lines.append("feeding: " + (usesReceivers ? "macOS 27 receivers" : "callbacks (macOS 26 style)"))
        lines.append(contentsOf: notes.map { "note: \($0)" })
        return lines.joined(separator: "\n")
    }

    func status(_ completion: @escaping (String) -> Void) {
        queue.async { [self] in
            func name(_ s: AVQueuedSampleBufferRenderingStatus) -> String {
                switch s {
                case .rendering: return "rendering"
                case .failed: return "FAILED"
                default: return "waiting"
                }
            }
            var parts = [String(format: "clock %.2f s", currentTime), "rate \(synchronizer.rate)"]
            if away != nil { parts.append("waiting for drive '\(drive?.name ?? "?")'") }
            if #available(macOS 27, *), let r = receivers as? Receivers {
                let report = r.report
                parts.append("video \(video == nil ? "-" : report.video)")
                parts.append("audio \(audio == nil ? "-" : report.audio)")
                parts.append("enqueued \(enqueuedVideo)v/\(enqueuedAudio)a")
                if !report.problems.isEmpty { parts.append("problems: \(report.problems.count)") }
            } else {
                parts.append("video \(video == nil ? "-" : name(videoRenderer.status))")
                parts.append("audio \(audio == nil ? "-" : name(audioRenderer.status))")
                parts.append("enqueued \(enqueuedVideo)v/\(enqueuedAudio)a")
                if let error = videoRenderer.error { parts.append("video error: \(error)") }
                if let error = audioRenderer.error { parts.append("audio error: \(error)") }
            }
            parts.append(String(format: "ahead: picture %.2f s, sound %.2f s", handedOverTo.video - currentTime, handedOverTo.audio - currentTime))
            completion(parts.joined(separator: " · "))
        }
    }
}

/// The engine's subtitle pixels (premultiplied BGRA) as an sRGB image: a disc's at the size they
/// were made, to be drawn at `out.width` × `out.height`.
func makeCaptionImage(_ out: TNSubtitleImage) -> CGImage? {
    guard let pixels = out.pixels, out.pixel_width > 0, out.pixel_height > 0,
          let provider = CGDataProvider(data: Data(bytes: pixels, count: Int(out.stride) * Int(out.pixel_height)) as CFData)
    else { return nil }
    return CGImage(
        width: Int(out.pixel_width), height: Int(out.pixel_height), bitsPerComponent: 8, bitsPerPixel: 32,
        bytesPerRow: Int(out.stride), space: CGColorSpace(name: CGColorSpace.sRGB)!,
        bitmapInfo: CGBitmapInfo(rawValue: CGBitmapInfo.byteOrder32Little.rawValue
            | CGImageAlphaInfo.premultipliedFirst.rawValue),
        provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
}
