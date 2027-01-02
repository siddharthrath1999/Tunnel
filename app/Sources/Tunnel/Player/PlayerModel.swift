// What the player window shows and does: the playing session, its time and
// tracks, and when the controls show. The SwiftUI controls read this; the
// window controller wires it to the video view.
import AppKit
import AVFoundation
import CTunnel
import Observation
import Translation

/// A track in the audio or subtitles menu.
struct Track: Identifiable, Equatable {
    let id: Int32 // stream index
    let name: String
    let detail: String
    var enabled = true
}

/// A brief sign of what a key or button just did.
struct Pulse: Equatable {
    enum Kind: Equatable {
        case skip(Double)
        case volume(Float, muted: Bool)
        /// An intro or recap skipped by itself ("Intro skipped").
        case skipped(String)
        case speed(Double)
        /// One picture on or back, and its time.
        case frame(Double, forward: Bool)
        /// The chapter gone to, by its name.
        case chapter(String, forward: Bool)
        /// "What did they say?", or that there's nothing to show for it.
        case sayAgain(String)
        /// The sound earlier or later, by so many seconds.
        case lipSync(Double)
    }
    let kind: Kind
}

/// The current session and preview reader, readable from Disk Arbitration's
/// queue, which must close the file before it lets a drive go.
final class SessionBox: @unchecked Sendable {
    private let lock = NSLock()
    private var current: Session?
    private var reader: Thumbnails?
    private var finder: CreditsFinder?
    private var ear: Listening?
    private var toTV: TVStream?
    var tvStream: TVStream? {
        get { lock.lock(); defer { lock.unlock() }; return toTV }
        set { lock.lock(); toTV = newValue; lock.unlock() }
    }
    var creditsFinder: CreditsFinder? {
        get { lock.lock(); defer { lock.unlock() }; return finder }
        set { lock.lock(); finder = newValue; lock.unlock() }
    }
    var listening: Listening? {
        get { lock.lock(); defer { lock.unlock() }; return ear }
        set { lock.lock(); ear = newValue; lock.unlock() }
    }
    var session: Session? {
        get { lock.lock(); defer { lock.unlock() }; return current }
        set { lock.lock(); current = newValue; lock.unlock() }
    }
    var thumbnails: Thumbnails? {
        get { lock.lock(); defer { lock.unlock() }; return reader }
        set { lock.lock(); reader = newValue; lock.unlock() }
    }
}

/// Where a film starts: as the viewer's setting says (carry on where they stopped, or not), carrying
/// on whatever the setting (Resume, Continue Watching), or from the very beginning.
enum PlayStart: Sendable { case usual, resume, beginning }

@MainActor @Observable
final class PlayerModel {
    let url: URL
    let title: String
    /// The title of a film or show whose details the library found, or the viewer matched, and a film's year.
    static var chosenTitle: ((URL) -> (title: String, year: String?)?)?
    /// "S1 · E2  Low Tide" for an episode, the year for a film, or nil.
    let detail: String?
    private(set) var session: Session
    let duration: Double
    /// Where the film is. Views read `shownTime` instead, or they'd be drawn again at every tick.
    @ObservationIgnored private(set) var time: Double = 0 { didSet { showTime() } }
    /// The same for the views, but it stands still while the film plays with the controls hidden:
    /// drawing hidden controls ten times a second took half of Tunnel's processor time (D70).
    private(set) var shownTime: Double = 0
    /// The film's chapters, each with a name; none when it has fewer than two.
    var chapters: [Chapter] = []
    private(set) var isPlaying = false
    private(set) var ended = false
    private(set) var controlsVisible = true
    var hoveringControls = false { didSet { if hoveringControls != oldValue { Trace.note("pointer \(hoveringControls ? "over" : "off") the controls") }; touch() } }
    var menuOpen = false {
        didSet {
            if menuOpen != oldValue {
                Trace.note("audio and subtitles menu \(menuOpen ? "opened" : "closed")")
                menuCursor = menuOpen ? menuStart() : nil
                if !menuOpen { panelClosed = ProcessInfo.processInfo.systemUptime }
                session.soundMayChange(menuOpen)
            }
            touch()
        }
    }
    /// The speed panel is open.
    var speedOpen = false {
        didSet {
            if !speedOpen, oldValue { panelClosed = ProcessInfo.processInfo.systemUptime }
            touch()
        }
    }
    /// One of the bar's panels is open: the controls stay, whatever the pointer does.
    private var panelOpen: Bool { menuOpen || speedOpen }
    /// When a panel last closed, by the clock events carry.
    @ObservationIgnored private var panelClosed: TimeInterval = 0

    /// Whether the press of the mouse made at `press` closes a panel, which is then all it does. (macOS has
    /// mostly closed it already, for the same press, by the time the picture hears of it.)
    func closesPanel(press: TimeInterval) -> Bool {
        guard panelOpen else { return panelClosed >= press }
        (menuOpen, speedOpen) = (false, false)
        return true
    }
    /// How fast the film plays: 1 is as it was made. Every film starts at that; the next episode
    /// keeps the last one's.
    private(set) var speed: Double = 1
    static let speeds: [Double] = [0.5, 0.75, 1, 1.25, 1.5, 2]
    /// How far the sound is moved, for lips and voices that don't match (LipSync.swift).
    var lipSync = LipSync()
    /// Playing on a TV (TVPlayer.swift).
    private(set) var tv = TVPlayer()
    var onTV: Bool { tv.isOn }
    /// The speed to go back to here: a TV plays a film as it was made.
    @ObservationIgnored private var speedHere = 1.0
    /// Going frame by frame: the picture stays clear until the film plays again.
    @ObservationIgnored private var stepping = false
    @ObservationIgnored private var lastStep = Date.distantPast
    /// Where the keyboard is in the Audio and Subtitles panel (PlayerModel+Menu.swift); nil while it's closed.
    var menuCursor: MenuSpot?
    /// Where the viewer is dragging the playhead, until they let go.
    var scrubbing: Double?
    /// Where a seek is headed until the session gets there. The clock still
    /// reads the old place meanwhile, so the time on screen shows this instead.
    private(set) var seekTarget: Double?
    private(set) var muted = false
    private(set) var volume: Float = ViewerMemory.volume
    private(set) var audioTracks: [Track] = []
    var subtitleTracks: [Track] = []
    /// Subtitle files for this film: beside it, added, or made on this Mac.
    var subtitleFiles: [SubtitleFile] = []
    /// What Tunnel is doing with subtitles (lining them up, making them), and how far along.
    var subtitleWork: SubtitleWork?
    @ObservationIgnored var subtitleTask: Task<Void, Never>?
    @ObservationIgnored var subtitleCancel: SubtitleCancel?
    /// Two languages Make Subtitles needs macOS to download before it can translate; the
    /// window's translation task asks for them, and macOS asks the viewer.
    var languageRequest: TranslationSession.Configuration?
    @ObservationIgnored var languagesWanted: CheckedContinuation<Void, Error>?
    /// The last sync's fit, for the self-test.
    @ObservationIgnored var lastSync: SubtitleSync.Fit?
    private(set) var selectedAudio: Int32?
    private(set) var selectedSubtitle: Int32?
    private(set) var notice: PlaybackNotice? { didSet { noticeShownAt = Date() } }
    @ObservationIgnored private var noticeShownAt = Date()
    /// The film's picture can't be shown: said for as long as the window would be black without
    /// a word, coming back after any other message.
    @ObservationIgnored private var pictureNotice: PlaybackNotice?
    private(set) var pictureInPictureActive = false
    private(set) var isFullScreen = false
    /// Where the film carried on from when it opened part-watched, while
    /// "Start Over" is still on offer.
    private(set) var resumedFrom: Double?
    /// What a key or button just did, shown for a moment.
    private(set) var pulse: Pulse?
    /// What was said, being heard again with subtitles (WhatDidTheySay.swift).
    var saidAgain: SaidAgain?
    @ObservationIgnored var sayAgainTask: Task<Void, Never>?
    /// The time under the pointer on the timeline, and the picture there.
    private(set) var previewTime: Double?
    private(set) var previewImage: CGImage?
    /// After a while paused and untouched: what's on, over a dimmed picture (PauseScreen.swift).
    private(set) var showPauseScreen = false
    /// What the library knows about the film, for that screen.
    var story: FilmStory?
    /// "4K · Dolby Vision", for that screen too.
    var quality: String? { box.session?.quality?.text }
    /// The age rating and a few facts, once as the film starts (OpeningCard.swift). An episode that
    /// follows another in the same window has none: its card was the first one's.
    var opening = Opening.done
    var openingFacts: OpeningFacts?
    /// When the window last went into full screen or out of it.
    @ObservationIgnored private(set) var fullScreenChanged = Date.distantPast
    /// The picture has been on its way for over half a second (opening, or a
    /// seek on a slow drive): the mark's light breathes in the middle meanwhile.
    /// Quicker waits show nothing, so skipping never flashes it.
    private(set) var loading = false
    @ObservationIgnored private var waitingSince: Date?
    /// The volume level is popped up above the speaker.
    var volumeOpen = false { didSet { touch() } }
    /// Where the recap, intro and credits are (decision D20), from whoever knows best.
    private(set) var markers: Markers?
    /// What the file's chapters say of them, what listening found and what looking at the last pictures did.
    @ObservationIgnored private var chaptersSay: Markers?
    @ObservationIgnored private var heard: IntroFinder.Found? { didSet { placeMarkers() } }
    @ObservationIgnored private var looked: CreditsFinder.Found? { didSet { placeMarkers() } }
    private func placeMarkers() {
        var all = Markers.merging(chaptersSay, heard)
        if let looked { all = Markers.adding(looked, to: all) }
        all = Markers.filling(all, from: listSays, looked: looked != nil)
        if all != markers { markers = all }
    }
    /// What IntroDB's list says of this film or episode, if the viewer wants it (IntroList).
    @ObservationIgnored private var listSays: IntroList.Times? { didSet { if listSays != oldValue { placeMarkers() } } }
    /// IMDb's number for the film or the show, from the library or the file's own name.
    @ObservationIgnored var imdb: String? { didSet { lookInList(); noticeGap() } }
    @ObservationIgnored private var listObserver: NSObjectProtocol?

    /// Looks this film or episode up in the list, on this Mac: nobody is asked about it.
    private func lookInList() {
        guard Preferences.shared.introList == true, let imdb, duration > 0 else { return listSays = nil }
        let number = EpisodeNumber.parse(url), duration = self.duration
        Task { [weak self] in
            let times = await Task.detached(priority: .userInitiated) { IntroList.times(of: imdb, season: number?.season, episode: number?.episode)?.fitting(duration) }.value
            guard let self, self.imdb == imdb, Preferences.shared.introList == true else { return }
            func said(_ range: ClosedRange<Double>?) -> String { range.map { String(format: "%.1f–%.1f s", $0.lowerBound, $0.upperBound) } ?? "none" }
            Trace.note("IntroDB's list: recap \(said(times?.recap)), intro \(said(times?.intro)), credits \(said(times?.credits)), \(times?.scenes.count ?? 0) scenes")
            listSays = times
        }
    }

    /// An episode whose intro nobody could find: the list may know it, so its show's page asks about it once.
    private func noticeGap() {
        guard let imdb, listened, markers?.intro == nil, Preferences.shared.introList == nil, EpisodeNumber.parse(url) != nil else { return }
        IntroList.shared.noticedGap(imdb)
    }
    /// How long it took until the intro was heard, for the self-test.
    @ObservationIgnored private(set) var heardFirst: Double?
    /// The episode after this one in the same folder, for Up Next.
    let nextEpisode: URL?
    /// Listening for the intro and credits in the background (IntroFinder).
    private(set) var listening = false
    /// That's done, or can't be: from far away, only the film being watched is read.
    @ObservationIgnored private var listened = false { didSet { noticeGap() } }
    /// How far Up Next's countdown has run (0 to 1), while it shows.
    private(set) var upNextProgress: Double?
    @ObservationIgnored private var upNextDismissed = false
    @ObservationIgnored private var upNextElapsed: Double = 0
    @ObservationIgnored private var lastTick = Date()

    /// Skip Intro and Up Next share one fixed spot: above the bar, ending where the bar ends
    /// (the bar is at most 1040 pt wide, with 28 pt margins).
    static func cornerTrailing(in width: CGFloat) -> CGFloat { max(28, (width - 1040) / 2) }
    static let cornerBottom: CGFloat = 124
    /// Up Next counts down this long from the credits (Settings), then plays the next episode.
    static var upNextCountdown: Double { Preferences.shared.upNextCountdown }
    /// How far a skip goes (Settings): the arrow keys, J and L, the buttons and the media keys.
    var skipSeconds: Double { Preferences.shared.skipSeconds }
    /// The part of the window that spot's buttons can take (top-left coordinates): while one
    /// shows, a click there belongs to the buttons, never to the picture, controls up or not.
    static func cornerArea(in size: CGSize) -> CGRect {
        CGRect(x: size.width - cornerTrailing(in: size.width) - 460, y: size.height - cornerBottom - 120, width: 460, height: 128)
    }

    /// How far up the title over the bar reaches, in points: subtitles keep above it while the controls show.
    static let controlsTop: CGFloat = 168

    /// How tall the controls' strip along the bottom of the window is, in
    /// points. While the controls show, every click in it belongs to them and
    /// never to the picture: plain geometry, whatever the mouse or the event path.
    var controlsBandHeight: CGFloat {
        var height: CGFloat = 190                     // the bar, the title and their margins
        if resumedFrom != nil { height += 64 }        // "Carrying on from…" above the title
        if volumeOpen { height = max(height, 300) }   // the volume level above the bar
        return height
    }

    /// The video's shape, for sizing the window.
    let videoSize: CGSize?

    @ObservationIgnored var onSessionChange: ((Session) -> Void)?
    @ObservationIgnored var onControlsChange: ((Bool) -> Void)?
    @ObservationIgnored var onPictureInPictureChange: ((Bool) -> Void)?
    @ObservationIgnored var onToggleFullScreen: (() -> Void)?
    @ObservationIgnored var onCloseRequest: (() -> Void)?
    @ObservationIgnored var onPlayNext: ((URL) -> Void)?

    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var lastActivity = Date()
    @ObservationIgnored private var lastSaved = Date.distantPast
    @ObservationIgnored private var seekGeneration = 0
    /// What the viewer just asked for (play or pause), trusted over the clock for a moment.
    @ObservationIgnored private var playIntent: (playing: Bool, until: Date)?
    @ObservationIgnored private var pulseShownAt = Date.distantPast
    @ObservationIgnored private var resumeOfferUntil = Date.distantPast
    @ObservationIgnored private var thumbnails: Thumbnails?
    @ObservationIgnored private var creditsFinder: CreditsFinder?
    /// What looking for the credits came to, for the self-test; nil until it has.
    @ObservationIgnored private(set) var lookedForCredits: String?
    /// TMDB says there's a scene during or after this film's credits (from the library).
    @ObservationIgnored var sceneAfterCredits = false
    @ObservationIgnored private var pictureInPicture: PictureInPicture? { didSet { oldValue?.close() } }
    @ObservationIgnored private var driveWatcher: DriveWatcher?
    @ObservationIgnored private let box = SessionBox()
    /// Intros and recaps already skipped by themselves (by where they end): one the viewer goes
    /// back into stays, as they want to see it.
    @ObservationIgnored private var autoSkipped = Set<Double>()
    @ObservationIgnored private var preferencesObserver: NSObjectProtocol?
    @ObservationIgnored private var lateSubtitlesObserver: NSObjectProtocol?
    @ObservationIgnored private var speakersObserver: NSObjectProtocol?

    /// `opened`: a film on a network drive or in the cloud, opened already (`NetworkOpening`).
    init(url: URL, opened: OpenedFilm? = nil) throws {
        self.url = url
        let session = try Session(path: url.filmPath, opened: opened, audioPick: { PlayerModel.keptSound(for: url, in: $0) }, audioLanguage: Preferences.shared.audioLanguage)
        let files = SubtitleFiles.find(for: url)
        subtitleFiles = files
        let keptSync = ViewerMemory.lipSync(for: url)
        lipSync = keptSync
        switch PlayerModel.startingSubtitles(for: url, tracks: session.subtitleTracks, files: files, audio: session.audio) {
        case .off: session.chooseSubtitles(nil)
        case .track(let index): session.chooseSubtitles(index)
        case .file(let id):
            session.chooseSubtitles(nil)
            if let file = files.first(where: { $0.id == id }), let content = SubtitleFiles.content(of: file) {
                let timing = PlayerModel.timing(of: file, among: files, keptSync)
                _ = session.chooseSubtitleFile(id: file.id, content: content, scale: timing.scale, offset: timing.offset)
            }
        }
        self.session = session
        duration = session.duration
        let named = PlayerModel.titles(for: url)
        let found = Self.chosenTitle?(url)
        (title, detail) = (found?.title ?? named.0, found?.year ?? named.1)
        nextEpisode = Episodes.next(after: url)
        chaptersSay = Markers.from(chapters: session.chapters, duration: session.duration)
        if SelfTest.withoutChapters { chaptersSay = nil }
        markers = chaptersSay
        chapters = Chapter.forViewing(session.chapters, duration: session.duration)
        if let v = session.video, v.width > 0, v.height > 0 {
            let sar = v.sar_num > 0 && v.sar_den > 0 ? Double(v.sar_num) / Double(v.sar_den) : 1
            videoSize = CGSize(width: Double(v.width) * sar, height: Double(v.height))
        } else {
            videoSize = nil
        }
        tv.model = self
        adopt(session)
        if let problem = session.pictureProblem {
            pictureCantShow(PlayerModel.pictureNotice(problem, sound: session.audio != nil))
        } else if let problem = session.soundProblem {
            notice = PlaybackNotice(
                title: "This film’s sound can’t play yet",
                message: "Tunnel doesn’t play \(problem) sound yet. The picture carries on without it.",
                detail: nil, symbol: "speaker.slash", clearsItself: true, lasts: 8)
        }
        // A change in Settings reaches the film playing now.
        preferencesObserver = NotificationCenter.default.addObserver(forName: Preferences.changed, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.preferencesChanged() }
        }
        listObserver = NotificationCenter.default.addObserver(forName: IntroList.changed, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.lookInList() }
        }
        Speakers.watch()
        speakersObserver = NotificationCenter.default.addObserver(forName: Speakers.changed, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.speakersChanged() }
        }
        if !url.isFileURL { // big subtitle files from beside a film on a server come in while it plays
            lateSubtitlesObserver = NotificationCenter.default.addObserver(forName: ServerFiles.cameLate, object: nil, queue: .main) { [weak self] news in
                let film = news.object as? URL
                MainActor.assumeIsolated { if let self, film == self.url { self.findLateSubtitles() } }
            }
        }
        let box = self.box
        if session.drive != nil {
            driveWatcher = DriveWatcher(
                mounted: { volume in box.session?.driveMounted(volume) },
                unmounting: { volume in
                    // (A network drive that has gone quiet could keep the eject waiting for them.)
                    let waits = NetworkDrive.holding(volume.path) == nil
                    box.thumbnails?.letGo(now: waits)
                    box.creditsFinder?.stop(now: waits)
                    box.listening?.stop(now: waits)
                    box.tvStream?.close(waiting: waits ? 10 : 1)
                    box.session?.driveUnmounting(volume)
                })
        }
    }

    /// Where to start (set before `start()`).
    @ObservationIgnored var startChoice: PlayStart = .usual

    /// Starts playing: from where the viewer left off, if they did and want that.
    func start() {
        let carryOn = startChoice == .resume || (startChoice == .usual && Preferences.shared.resume)
        if carryOn, let point = ViewerMemory.resumePoint(for: url, duration: duration) {
            resumedFrom = point
            resumeOfferUntil = Date().addingTimeInterval(10)
            time = point
            session.start(at: point, playing: !onTV)
        } else {
            session.start(playing: !onTV)
        }
        if onTV { tv.nextStarted(at: time) }
        timer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        NowPlaying.shared.show(self)
        listenForIntroAndCredits()
    }

    func stop() {
        for observer in [preferencesObserver, lateSubtitlesObserver, speakersObserver, listObserver] { if let observer { NotificationCenter.default.removeObserver(observer) } }
        (preferencesObserver, lateSubtitlesObserver, speakersObserver, listObserver) = (nil, nil, nil, nil)
        cancelSubtitleWork()
        rememberPlace()
        timer?.invalidate()
        timer = nil
        WirelessSpeakers.shared.film(self, needs: false)
        tv.stop()
        session.close()
        NowPlaying.shared.clear(self)
        creditsFinder?.stop()
        box.listening?.stop()
        box.listening = nil
        box.session = nil
        box.thumbnails = nil
        box.creditsFinder = nil
        box.tvStream = nil
        driveWatcher = nil
        pictureInPicture = nil
    }

    /// This window came to the front: its film is the one the media keys control.
    func becameFront() { NowPlaying.shared.show(self) }

    private func preferencesChanged() {
        session.subtitleLook = Preferences.shared.subtitleLook
        session.setSound(Self.soundChoice)
        tv.choiceMayHaveChanged()
    }

    // MARK: On a TV

    /// The film has gone over to a TV: here it waits, paused, under a page that says so.
    func tvBegan() {
        if pictureInPictureActive { pictureInPicture?.toggle() }
        endSaidAgain("the film is on a TV")
        speedHere = speed
        if speed != 1 { speed = 1; session.setSpeed(1) }
        session.setPlaying(false)
        opening = .done
        (playIntent, speedOpen, showPauseScreen, stepping) = (nil, false, false, false)
        if notice?.clearsItself == true { notice = pictureNotice }
        touch()
        NowPlaying.shared.update(self)
    }

    /// And it's back, where it was on the TV.
    func tvEnded(at place: Double, playing: Bool, notice: PlaybackNotice?) {
        session.elsewhere = nil
        if speedHere != 1 { setSpeed(speedHere) }
        if !ended { seek(to: place) }
        if playing, !ended { session.setPlaying(true) }
        isPlaying = playing && !ended
        playIntent = (isPlaying, Date().addingTimeInterval(0.6))
        if let notice { post(notice) }
        rememberPlace()
        touch()
        NowPlaying.shared.update(self)
    }

    /// The file the TV's stream reads has to be let go of before its drive is.
    func tvReads(_ stream: TVStream?) { box.tvStream = stream }

    /// Up Next on a TV: `next` takes it over.
    func handTV(to next: PlayerModel) {
        guard onTV else { return }
        (next.tv, next.speedHere) = (tv, speedHere)
        tv.move(to: next)
        tv = TVPlayer()
        tv.model = self
        box.tvStream = nil
    }

    // MARK: Playing

    /// Plays or pauses, wherever the film is.
    private func run(_ playing: Bool) { if onTV { tv.setPlaying(playing) } else { session.setPlaying(playing) } }

    func togglePlay(from source: String = "other") {
        Trace.note("togglePlay from \(source): was \(isPlaying ? "playing" : "paused")")
        if ended {
            ended = false
            seek(to: 0)
            run(true)
            isPlaying = true
        } else {
            if onTV { tv.setPlaying(!isPlaying) } else { session.togglePause() }
            isPlaying.toggle()
            if !isPlaying { rememberPlace() }
        }
        playIntent = (isPlaying, Date().addingTimeInterval(0.6))
        NowPlaying.shared.update(self)
        touch()
    }

    /// Skips from where the viewer sees the playhead, so quick presses add up
    /// (and so does the "+30 s" pulse).
    func skip(_ seconds: Double) {
        let from = scrubbing ?? seekTarget ?? time
        Trace.note(String(format: "skip %+.0f s from %.1f s", seconds, from))
        if case .skip(let total)? = pulse?.kind, Date().timeIntervalSince(pulseShownAt) < 0.9, (total < 0) == (seconds < 0) {
            showPulse(.skip(total + seconds))
        } else {
            showPulse(.skip(seconds))
        }
        seek(to: from + seconds)
    }

    func showPulse(_ kind: Pulse.Kind) {
        pulse = Pulse(kind: kind)
        pulseShownAt = Date()
    }

    func seek(to seconds: Double) {
        let target = min(max(0, seconds), max(0, duration - 1))
        ended = false
        time = target
        seekTarget = target
        seekGeneration += 1
        let generation = seekGeneration
        let there: @MainActor () -> Void = { [weak self] in
            guard let self, self.seekGeneration == generation else { return }
            self.seekTarget = nil
            NowPlaying.shared.update(self)
        }
        if onTV { tv.seek(to: target, done: there) } else { session.seek(to: target) { DispatchQueue.main.async { MainActor.assumeIsolated(there) } } }
        touch()
    }

    /// From the very beginning, instead of where the viewer left off.
    func startOver() {
        resumedFrom = nil
        seek(to: 0)
    }

    func dismissResume() { resumedFrom = nil }

    /// Sets the volume; `pulse` shows the level for a moment (for keys, which have no slider to look at).
    func setVolume(_ value: Float, pulse: Bool = false) {
        volume = min(1, max(0, value))
        session.audioRenderer.volume = volume
        tv.hear()
        ViewerMemory.volume = volume
        if muted, volume > 0 { setMuted(false) }
        if pulse { showPulse(.volume(volume, muted: muted)) }
        touch()
    }

    func setMuted(_ on: Bool, pulse: Bool = false) {
        muted = on
        session.audioRenderer.isMuted = on
        tv.hear()
        if pulse { showPulse(.volume(volume, muted: on)) }
        touch()
    }

    /// Sets the speed; `pulse` shows it for a moment (for keys and the menu bar).
    func setSpeed(_ value: Double, pulse: Bool = false) {
        guard !onTV else { return speedHere = value } // (for when it's back)
        speed = value
        session.setSpeed(value)
        if pulse { showPulse(.speed(value)) }
        NowPlaying.shared.update(self)
        touch()
    }

    /// The next speed up or down, as far as they go.
    func changeSpeed(faster: Bool, pulse: Bool = false) {
        let next = faster ? Self.speeds.first { $0 > speed } : Self.speeds.last { $0 < speed }
        setSpeed(next ?? speed, pulse: pulse)
    }

    /// Pauses, and moves one picture on or back. The controls stay as they are, so they never come
    /// up over the picture being looked at. `held`: the key repeats, no faster than pictures come.
    func stepFrame(forward: Bool, held: Bool = false) {
        guard session.video != nil, pictureNotice == nil, !onTV, !(ended && forward) else { return }
        if held, Date().timeIntervalSince(lastStep) < (forward ? 0.04 : 0.12) { return }
        lastStep = Date()
        lastActivity = Date()
        stepping = true
        ended = false
        showPauseScreen = false
        isPlaying = false
        playIntent = (false, Date().addingTimeInterval(0.6))
        session.step(forward: forward) { [weak self] time in
            guard let self, let time else { return }
            self.time = min(max(0, time), duration)
            showPulse(.frame(time, forward: forward))
            NowPlaying.shared.update(self)
        }
    }

    /// The pointer is over the timeline at `seconds` (nil: it left): fetch the picture there.
    func hoverTimeline(at seconds: Double?) {
        previewTime = seconds
        guard let seconds, session.video != nil else { return }
        if thumbnails == nil {
            thumbnails = Thumbnails(path: url.filmPath)
            box.thumbnails = thumbnails
        }
        thumbnails?.picture(at: seconds) { [weak self] image in
            guard let self, self.previewTime != nil, let image else { return }
            self.previewImage = image
        }
    }

    /// The end screen's Close.
    func requestClose() { onCloseRequest?() }

    /// D20's third layer: when the chapters don't say where an episode's intro and credits are,
    /// its sound is compared with its neighbours' in the background, and what's found shows up
    /// as soon as it arrives (the Skip Intro button, the timeline, Up Next at the credits).
    private func listenForIntroAndCredits() {
        // (What a cloud folder or a link brings in is the film being watched, never another episode or its last minutes.)
        guard session.drive?.isFromAfar != true else { listened = true; return }
        guard EpisodeNumber.parse(url) != nil, markers?.intro == nil || markers?.credits == nil else { return lookForCredits() }
        let started = Date(), box = self.box
        listening = true
        Trace.note("listening for the intro and credits")
        let ear = Listening(url: url) { box.session?.isShort ?? false }
        box.listening = ear
        @Sendable func tell(_ found: IntroFinder.Found?, _ isAll: Bool) {
            DispatchQueue.main.async { [weak self] in
                MainActor.assumeIsolated {
                    guard let self, self.timer != nil else { return }
                    self.heard = found ?? self.heard
                    Trace.note(String(format: "listening %@ %.1f s: intro %@, credits %@", isAll ? "done in" : "after", Date().timeIntervalSince(started),
                                      found?.intro.map { String(format: "%.1f–%.1f s", $0.lowerBound, $0.upperBound) } ?? "none",
                                      found?.credits.map { String(format: "from %.1f s", $0) } ?? "none"))
                    if !isAll, self.heardFirst == nil, found?.intro != nil { self.heardFirst = Date().timeIntervalSince(started) }
                    guard isAll else { return }
                    self.listening = false
                    self.listened = true
                    self.lookForCredits()
                }
            }
        }
        ear.start(inOpening: time < min(duration * 0.25, 600), next: nextEpisode) { tell($0, false) } done: { tell($0, true) }
    }

    /// For Skip Credits: with no next episode to go to, the film's last pictures are looked at in
    /// the background, for where the credits start (unless that's known) and the scenes after them.
    private func lookForCredits() {
        guard timer != nil, nextEpisode == nil, session.video != nil, session.pictureProblem == nil, creditsFinder == nil else { return }
        let finder = CreditsFinder(url: url), started = Date(), duration = self.duration
        let known = markers?.unsure.contains(.credits) == true ? nil : markers?.credits
        creditsFinder = finder
        box.creditsFinder = finder
        IntroFinder.queue.async { [weak self] in
            let found = finder.find(duration: duration, known: known)
            finder.stop()
            DispatchQueue.main.async { [weak self] in
                MainActor.assumeIsolated {
                    guard let self else { return }
                    if let found { self.looked = found }
                    let scenes = (found?.scenes ?? []).map { String(format: "%.1f–%.1f s", $0.lowerBound, $0.upperBound) }
                    let words = String(format: "looked for the credits in %.1f s: %@, scenes %@", Date().timeIntervalSince(started),
                                       self.markers?.credits.map { String(format: "from %.1f s", $0) } ?? "none",
                                       scenes.isEmpty ? "none" : scenes.joined(separator: ", "))
                    Trace.note(words)
                    self.lookedForCredits = words
                }
            }
        }
    }

    // MARK: Skip Intro, Skip Credits and Up Next (decisions D20 and D56)

    /// What the button in the corner does now.
    struct Skip: Equatable {
        var label: String
        /// Where it goes: nil ends the film.
        var end: Double?
        /// A line above the button.
        var note: String?
        /// Only IntroDB's list says so: the viewer decides, always.
        var unsure = false
    }

    /// The recap, the intro or (with no next episode) the credits the playhead is in, while there's
    /// still some of it to skip.
    var skippable: Skip? {
        guard let markers, !ended, !showPauseScreen, scrubbing == nil else { return nil }
        let position = seekTarget ?? time
        if let recap = markers.recap, recap.contains(position), position < recap.upperBound - 1.5 {
            return Skip(label: "Skip Recap", end: recap.upperBound, unsure: markers.unsure.contains(.recap))
        }
        if let intro = markers.intro, intro.contains(position), position < intro.upperBound - 1.5 {
            return Skip(label: "Skip Intro", end: intro.upperBound, unsure: markers.unsure.contains(.intro))
        }
        return creditsSkip(at: position, markers)
    }

    /// Skip Credits: to the next scene, if one is still to come, or out of the film. It shows for a
    /// while when the credits start, then only with the controls: they can run for ten minutes.
    private func creditsSkip(at position: Double, _ markers: Markers) -> Skip? {
        guard nextEpisode == nil, let credits = markers.credits, position >= credits, position < duration - 5,
              !markers.scenes.contains(where: { $0.contains(position) }) else { return nil }
        let began = max(credits, markers.scenes.last { $0.upperBound <= position }?.upperBound ?? 0)
        guard controlsVisible || position < began + Self.creditsOffer * speed else { return nil }
        if let scene = markers.scenes.first(where: { $0.lowerBound > position }) {
            guard position < scene.lowerBound - 1.5 else { return nil }
            return Skip(label: "Skip to Scene", end: scene.lowerBound, note: "There’s one more scene to come")
        }
        // TMDB knows of a scene, but Tunnel hasn't seen where it is: the viewer decides.
        let warning = sceneAfterCredits && markers.scenes.isEmpty
        return Skip(label: "Skip Credits", end: nil, note: warning ? "Stay on: there’s one more scene to come" : nil)
    }

    /// How long Skip Credits stays up by itself, in seconds.
    private static let creditsOffer = 12.0

    /// Skip Intro, Skip Credits or Up Next is showing in its corner.
    var cornerShowing: Bool { upNextProgress != nil || shownSkip != nil }
    /// `skippable`, as the corner shows it: it changes only when the button does.
    private(set) var shownSkip: Skip?

    /// "S1 · E2  Low Tide" for the next episode.
    var nextEpisodeName: String? {
        nextEpisode.map { let (show, detail) = PlayerModel.titles(for: $0); return detail ?? show }
    }

    /// "Skip intros and recaps automatically" (Settings): each one once, as it starts playing.
    private func autoSkip() {
        guard Preferences.shared.skipIntros, isPlaying, seekTarget == nil, let skip = skippable, !skip.unsure, let end = skip.end,
              markers?.credits.map({ time < $0 }) ?? true, !autoSkipped.contains(end) else { return }
        autoSkipped.insert(end)
        Trace.note(String(format: "%@ by itself: to %.1f s", skip.label, end))
        seek(to: end)
        showPulse(.skipped(skip.label == "Skip Recap" ? "Recap skipped" : "Intro skipped"))
    }

    /// The button in the corner: past the intro or the recap, on to the scene after the credits,
    /// or out of the film, which is watched.
    func takeSkip() {
        guard let skip = skippable else { return }
        if let end = skip.end {
            Trace.note(String(format: "%@: to %.1f s", skip.label, end))
            seek(to: end)
        } else {
            Trace.note("\(skip.label): the film is over")
            ViewerMemory.finish(url)
            requestClose()
        }
    }

    /// "Watch credits": the episode plays to its very end, so nothing after the credits is cut.
    func dismissUpNext() {
        Trace.note("Up Next put away: watching the credits")
        upNextDismissed = true
        upNextProgress = nil
        touch()
    }

    func playNext(from source: String) {
        guard let next = nextEpisode else { return }
        Trace.note("Up Next: \(next.lastPathComponent), from \(source)")
        upNextDismissed = true
        upNextProgress = nil
        onPlayNext?(next)
    }

    /// From the credits (or the last ten seconds, when the file doesn't say where they
    /// start) a card counts down to the next episode while the episode plays. Seeking back
    /// before the credits puts it away and brings it back when they come round again.
    private func updateUpNext() {
        let now = Date()
        let elapsed = now.timeIntervalSince(lastTick)
        lastTick = now
        guard nextEpisode != nil, duration > 0, !ended else { if upNextProgress != nil { upNextProgress = nil }; return }
        let start = markers?.credits ?? max(0, duration - Self.upNextCountdown)
        let position = scrubbing ?? seekTarget ?? time
        if position < start - 1 { upNextDismissed = false }
        guard position >= start, !upNextDismissed else { if upNextProgress != nil { upNextProgress = nil }; return }
        if upNextProgress == nil {
            upNextElapsed = 0
            Trace.note(String(format: "Up Next shown at %.1f s", position))
        }
        if isPlaying, scrubbing == nil { upNextElapsed += elapsed }
        // Where only IntroDB's list says the credits start, the card shows, but it counts down at the very end.
        let counting = markers?.unsure.contains(.credits) == true ? max(start, duration - Self.upNextCountdown) : start
        guard Preferences.shared.playNextEpisode, position >= counting else { // the card waits for a click
            upNextElapsed = 0
            if upNextProgress != 0 { upNextProgress = 0 }
            return
        }
        let length = min(Self.upNextCountdown, max(1, (duration - counting) / speed))
        upNextProgress = min(1, upNextElapsed / length)
        if upNextElapsed >= length { playNext(from: "the countdown") }
    }

    // MARK: Tracks

    func selectAudio(_ id: Int32) {
        guard id != selectedAudio else { return }
        if let info = session.audioTracks.first(where: { $0.index == id }) { ViewerMemory.rememberTracks(for: url) { $0.sound = KeptTrack(info) } }
        replaceSession(audio: id, subtitle: selectedSubtitle)
    }

    func selectSubtitle(_ id: Int32?) {
        endSaidAgain("subtitles chosen")
        guard id != selectedSubtitle else { return }
        rememberSubtitleChoice(id)
        replaceSession(audio: selectedAudio, subtitle: id)
    }

    /// Shows a subtitle track again from its source (after a file changed).
    func reloadSubtitles(_ id: Int32) {
        replaceSession(audio: selectedAudio, subtitle: id)
    }

    private func pictureCantShow(_ notice: PlaybackNotice) {
        pictureNotice = notice
        self.notice = notice
    }

    /// What to say when a film's picture can't be shown. `oneOfAKind`: Tunnel plays this format,
    /// but not the way this film has it.
    static func pictureNotice(_ format: String, sound: Bool, oneOfAKind: Bool = false) -> PlaybackNotice {
        let why = if oneOfAKind {
            "Its \(format) picture is damaged, or of a kind this Mac can’t show."
        } else if format == "AV1" {
            "It’s in AV1, which Tunnel plays only on Macs with an M3 chip or later for now."
        } else {
            "It’s in \(format), which Tunnel doesn’t play yet."
        }
        return PlaybackNotice(title: "This film’s picture can’t play\(oneOfAKind ? "" : " yet")", message: why,
                              detail: sound ? "The sound plays on without it." : nil, symbol: "eye.slash")
    }

    /// Shows a passing message over the film.
    func post(_ notice: PlaybackNotice) {
        self.notice = notice
        touch()
    }

    /// What a track id asks the session to show.
    func subtitleChoice(_ id: Int32?) -> SubtitleChoice {
        guard let id else { return .off }
        guard let file = subtitleFiles.first(where: { $0.id == id }) else { return .stream(id) }
        guard let content = SubtitleFiles.content(of: file) else { return .off }
        let timing = timing(of: file)
        return .file(id: id, content: content, scale: timing.scale, offset: timing.offset)
    }

    /// C: subtitles off, or back on with the track the viewer would want.
    func toggleSubtitles() {
        if selectedSubtitle != nil {
            selectSubtitle(nil)
        } else if let track = PlayerModel.subtitleToTurnOn(in: session.subtitleTracks, audio: session.audio) {
            selectSubtitle(track.index)
        } else if let file = PlayerModel.preferredFile(subtitleFiles) ?? subtitleFiles.first {
            selectSubtitle(file.id)
        }
    }

    /// Switching tracks opens the file again at the same moment: simple and
    /// robust; a later version can switch inside one session.
    private func replaceSession(audio: Int32?, subtitle: Int32?) {
        guard session.drive?.readsAhead == true else { return replaceSession(audio: audio, subtitle: subtitle, opened: nil) }
        NetworkOpening.open(url, quietly: true) { [weak self] result in
            guard let self, box.session != nil else { return } // closed meanwhile
            replaceSession(audio: audio, subtitle: subtitle, opened: result)
        }
    }

    private func replaceSession(audio: Int32?, subtitle: Int32?, opened: Result<OpenedFilm, any Error>?) {
        let at = scrubbing ?? seekTarget ?? (onTV ? time : session.currentTime)
        let playing = !onTV && session.isPlaying
        do {
            let next = try Session(path: url.filmPath, opened: opened?.get(), audio: audio, audioLanguage: Preferences.shared.audioLanguage, subtitles: subtitleChoice(subtitle))
            session.close()
            endSaidAgain("another session")
            session = next
            adopt(next)
            onSessionChange?(next)
            next.start(at: at, playing: playing)
            tv.choiceMayHaveChanged()
            if notice?.clearsItself == true { notice = pictureNotice }
        } catch {
            notice = PlaybackNotice(title: "That track can’t be played", message: (error as? PlayerError)?.forViewer ?? "\(error)", detail: nil,
                                    symbol: "exclamationmark.triangle", clearsItself: true)
        }
        touch()
    }

    private func adopt(_ session: Session) {
        box.session = session
        session.subtitleLook = Preferences.shared.subtitleLook
        if Self.soundChoice.isOn { session.setSound(Self.soundChoice) }
        if lipSync.total != 0 { session.moveSound(by: lipSync.total) }
        if menuOpen { session.soundMayChange(true) }
        session.audioRenderer.volume = volume
        session.audioRenderer.isMuted = muted
        session.setSpeed(speed)
        session.onNotice = { [weak self] notice in
            DispatchQueue.main.async { self?.notice = notice ?? self?.pictureNotice }
        }
        audioTracks = session.audioTracks.map {
            Track(id: $0.index, name: PlayerModel.name(of: $0), detail: PlayerModel.audioDetail($0), enabled: canPlaySound($0))
        }
        subtitleTracks = session.subtitleTracks.map {
            Track(id: $0.index, name: PlayerModel.name(of: $0), detail: PlayerModel.subtitleDetail($0), enabled: PlayerModel.canDraw($0))
        } + subtitleFiles.map { Track(id: $0.id, name: $0.name, detail: $0.detail) }
        selectedAudio = session.audio?.index
        selectedSubtitle = session.subtitle?.index ?? session.subtitleFile
        let pip = PictureInPicture(session: session)
        pip.onChange = { [weak self] active in
            guard let self else { return }
            self.pictureInPictureActive = active
            self.onPictureInPictureChange?(active)
            self.session.setBurnIn(active) { _ in }
        }
        pictureInPicture = pip
    }

    // MARK: Window

    func togglePictureInPicture() { if !onTV { pictureInPicture?.toggle() } }
    func toggleFullScreen() { onToggleFullScreen?() }
    func setFullScreen(_ on: Bool) {
        isFullScreen = on
        fullScreenChanged = Date()
    }

    /// The self-test's moving pictures for the website draw a film frame by frame, faster or
    /// slower than it plays: the time on screen goes with each frame instead of the clock.
    func showTimeForPictures(_ seconds: Double) {
        time = min(max(0, seconds), duration)
        shownTime = time
    }

    /// The pointer moved, or the viewer did something: show the controls.
    func touch() {
        lastActivity = Date()
        if showPauseScreen { showPauseScreen = false }
        if !controlsVisible { setControls(true) }
    }

    /// The pointer left the window: hide the controls now if the film is playing.
    func pointerLeft() {
        if isPlaying, !onTV, !tv.isChoosing, !panelOpen, scrubbing == nil { setControls(false, "pointer left the window") }
    }

    func hideControlsForTest() { setControls(false, "the self-test") }

    private func setControls(_ visible: Bool, _ reason: String = "pointer moved or a key") {
        if visible != controlsVisible { Trace.note("controls \(visible ? "shown" : "hidden"): \(reason)") }
        controlsVisible = visible
        showTime()
        onControlsChange?(visible)
    }

    /// Brings what the views show up to date with the clock, where somebody can see (or hear) it.
    private func showTime() {
        let skip = skippable
        if skip != shownSkip { shownSkip = skip }
        guard controlsVisible || !isPlaying || ended || NSWorkspace.shared.isVoiceOverEnabled else { return }
        if shownTime != time { shownTime = time }
    }

    private var lastLook = 0.0
    func tickForTest() { tick() }
    private func tick() {
        tv.tick()
        let now = onTV ? tv.time : session.currentTime, itPlays = onTV ? tv.isPlaying : session.isPlaying
        if onTV { session.elsewhere = now }
        if scrubbing == nil, seekTarget == nil { time = min(max(0, now), duration) }
        let wasPlaying = isPlaying
        if let intent = playIntent, Date() < intent.until {
            if isPlaying != intent.playing { isPlaying = intent.playing }
        } else {
            playIntent = nil
            if isPlaying != itPlays { isPlaying = itPlays }
        }
        // (Not while a jump is on its way: played again right after its end, it was over again before it had begun.)
        if isPlaying, seekTarget == nil, duration > 0, now >= duration - 0.2 {
            run(false)
            isPlaying = false
            ended = true
            ViewerMemory.remember(duration, duration: duration, for: url) // finished: nothing to resume
            setControls(true, "film ended")
        }
        // The end of an episode plays the next one, unless the viewer chose to watch the credits.
        if ended, nextEpisode != nil, !upNextDismissed, Preferences.shared.playNextEpisode { playNext(from: "the end of the episode"); return }
        updateUpNext()
        autoSkip()
        updateSaidAgain()
        if isPlaying { stepping = false }
        if isPlaying, !onTV, ProcessInfo.processInfo.systemUptime - lastLook > 0.9 {
            lastLook = ProcessInfo.processInfo.systemUptime
            session.wakeFeeders()
        }
        if isPlaying != wasPlaying { NowPlaying.shared.update(self) }
        if isPlaying, Date().timeIntervalSince(lastSaved) > 10 { rememberPlace() }
        if let notice, notice.clearsItself, Date().timeIntervalSince(noticeShownAt) > notice.lasts { self.notice = pictureNotice }
        if pictureNotice == nil, session.pictureNeverCame, let v = session.video {
            pictureCantShow(PlayerModel.pictureNotice(pictureName(cString(v.codec_name)), sound: session.audio != nil, oneOfAKind: true))
        }
        updateOpeningCard()
        if resumedFrom != nil, Date() > resumeOfferUntil { resumedFrom = nil } // the offer has passed
        if pulse != nil, Date().timeIntervalSince(pulseShownAt) > 0.9 { pulse = nil }
        let waiting = onTV ? !ended && notice == nil && tv.isWaiting : !ended && notice == nil && !pictureInPictureActive
            && (seekTarget != nil || !session.isShowingPicture || (isPlaying && session.isWaitingForDrive))
        if !waiting { waitingSince = nil } else if waitingSince == nil { waitingSince = Date() }
        let showLoading = waitingSince.map { Date().timeIntervalSince($0) > 0.5 } ?? false
        if showLoading != loading {
            loading = showLoading
            Trace.note(showLoading ? "loading light on: waiting for the picture" : "loading light off")
        }
        let idle = Date().timeIntervalSince(lastActivity)
        let pauseScreen = !isPlaying && !onTV && !tv.isChoosing && !stepping && !ended && idle > 6 && !panelOpen && scrubbing == nil && notice == nil
        if pauseScreen != showPauseScreen {
            showPauseScreen = pauseScreen
            if pauseScreen { setControls(false, "pause screen") }
        }
        // Not while macOS asks the viewer for translation languages: hiding the controls
        // (and the pointer) closes its question.
        // (A pointer that only rests on them doesn't keep them: it's still there after a click on Play, and they stayed
        // for good, D138. One that holds something does.)
        if controlsVisible, isPlaying || stepping, !onTV, !tv.isChoosing, !panelOpen, scrubbing == nil, resumedFrom == nil, languageRequest == nil, idle > 3,
           SelfTest.ownsPointer || NSEvent.pressedMouseButtons == 0 {
            if volumeOpen { volumeOpen = false }
            setControls(false, "3 s without movement")
        }
        keepSpeakersAwake(idle: idle)
    }

    /// Bluetooth headphones sleep a few seconds after the sound stops, and miss the start of what comes next (D138). So
    /// they're kept awake through a pause, for a while after the viewer last did something, and until the film's own
    /// sound is back.
    private func keepSpeakersAwake(idle: TimeInterval) {
        let now = Date(), hasSound = session.audio != nil && !onTV && !muted
        if !isPlaying, idle < WirelessSpeakers.patience { awakeUntil = now.addingTimeInterval(4) }
        WirelessSpeakers.shared.film(self, needs: hasSound && now < awakeUntil)
    }
    @ObservationIgnored private var awakeUntil = Date.distantPast

    private func rememberPlace() {
        guard !ended else { return }
        lastSaved = Date()
        let place = seekTarget ?? time
        // In the credits (with no scene still to come), the film has been watched.
        if nextEpisode == nil, let markers, let credits = markers.credits, !markers.unsure.contains(.credits), place >= credits, credits > duration * 0.5,
           !markers.scenes.contains(where: { $0.upperBound > place }) {
            ViewerMemory.finish(url)
        } else {
            ViewerMemory.remember(place, duration: duration, for: url)
        }
    }

    // MARK: Words

    /// "Show Name" and "S1 · E2  Episode Title", or "Film Name" and its year, from a file's
    /// name and folders (MediaName reads the messy ones: release tags, anime numbering, editions).
    nonisolated static func titles(for url: URL) -> (String, String?) { MediaName.parse(url.titled).titles }

    /// Dots and underscores become spaces; release tags (1080p, x265, WEB-DL...) are cut off.
    nonisolated static func clean(_ text: String) -> String { MediaName.clean(text) }

    /// Matroska's older three-letter codes, for the languages that have two.
    nonisolated static let bibliographic = ["fre": "fr", "ger": "de", "chi": "zh", "dut": "nl", "gre": "el", "per": "fa", "cze": "cs",
                                "rum": "ro", "slo": "sk", "arm": "hy", "ice": "is", "mac": "mk", "may": "ms", "bur": "my",
                                "geo": "ka", "alb": "sq", "wel": "cy", "baq": "eu", "tib": "bo"]

    /// A two-letter language code ("en") from a file's tag ("eng", "fre", "en"), or nil if it has none.
    nonisolated static func languageCode(_ tag: String) -> String? {
        let code = tag.lowercased()
        guard !code.isEmpty, !["und", "mul", "zxx", "mis"].contains(code) else { return nil }
        if let two = bibliographic[code] { return two }
        if code.count == 2 { return code }
        return Locale.LanguageCode(code).identifier(.alpha2) ?? code
    }

    /// The viewer's own language, from the Mac's settings.
    static var viewerLanguage: String {
        if SelfTest.enabled, let language = viewerLanguageForTests { return language }
        return Locale.preferredLanguages.first.flatMap { Locale(identifier: $0).language.languageCode?.identifier(.alpha2) } ?? "en"
    }

    /// The self-test's stand-in for the viewer's language.
    static var viewerLanguageForTests: String?

    /// A language's name as the Mac shows it: "French".
    static func languageName(_ code: String) -> String {
        Locale.current.localizedString(forLanguageCode: code)?.capitalized ?? code
    }

    /// Subtitles the engine can read as plain text, to translate them.
    static func canReadLines(_ info: TNStreamInfo) -> Bool {
        ["ass", "ssa", "subrip", "webvtt", "mov_text", "text"].contains(cString(info.codec_name))
    }

    static func isSDH(_ info: TNStreamInfo) -> Bool { info.isForDeaf }

    /// Subtitles Tunnel can draw: the engine knows their kind (teletext and closed captions it doesn't).
    static func canDraw(_ info: TNStreamInfo) -> Bool { info.codec != 0 }

    /// Subtitles kept as pictures, as on a disc: no text to read, and one size.
    nonisolated static func isPictures(_ info: TNStreamInfo) -> Bool {
        ["hdmv_pgs_subtitle", "dvd_subtitle", "dvb_subtitle", "xsub"].contains(cString(info.codec_name))
    }

    /// Which subtitles a film starts with. Forced lines (the odd line in another
    /// language) always show. Then the viewer's habit, then the file's own
    /// choice, then subtitles in the viewer's language when the sound is in
    /// another; otherwise none.
    static func preferredSubtitle(in tracks: [TNStreamInfo], audio: TNStreamInfo?, habit: String?) -> Int32? {
        let usable = tracks.filter(canDraw)
        let spoken = audio.flatMap { languageCode(cString($0.language)) }
        let viewer = viewerLanguage
        if let forced = usable.first(where: {
            $0.is_forced && [spoken ?? viewer, viewer].contains(languageCode(cString($0.language)) ?? spoken ?? viewer)
        }) {
            return forced.index
        }
        switch habit {
        case "off"?: return nil
        case let language?: if let track = best(usable, language) { return track.index }
        case nil: break
        }
        if let marked = usable.first(where: { $0.is_default && !$0.is_forced }) { return marked.index }
        if let spoken, spoken != viewer, let track = best(usable, viewer) { return track.index }
        return nil
    }

    /// The track C turns on: the viewer's language habit, the file's choice,
    /// their own language, then the first that can be drawn.
    static func subtitleToTurnOn(in tracks: [TNStreamInfo], audio: TNStreamInfo?) -> TNStreamInfo? {
        let usable = tracks.filter { canDraw($0) && !$0.is_forced }
        if let language = ViewerMemory.subtitleLanguage, language != "off", let track = best(usable, language) { return track }
        return usable.first(where: \.is_default) ?? best(usable, viewerLanguage) ?? usable.first
    }

    /// The best track in `language`: plain or SDH as the viewer last chose, and text (sharp at any
    /// size) before a disc's pictures.
    static func best(_ tracks: [TNStreamInfo], _ language: String) -> TNStreamInfo? {
        let inLanguage = tracks.filter { !$0.is_forced && languageCode(cString($0.language)) == language }
        // (Signs and songs alone, or a commentary's, only when there's nothing fuller.)
        let full = inLanguage.filter { KeptTrack($0).isFull }
        let matching = full.isEmpty ? inLanguage : full
        let asked = matching.filter { isSDH($0) == ViewerMemory.subtitleSDH }
        return asked.first { !isPictures($0) } ?? asked.first ?? matching.first
    }

    static func name(of info: TNStreamInfo) -> String {
        let code = cString(info.language).lowercased()
        let title = cString(info.title)
        var language: String?
        if !code.isEmpty, code != "und" {
            language = Locale.current.localizedString(forLanguageCode: bibliographic[code] ?? code)?.capitalized
        }
        switch (language, title.isEmpty) {
        case (let language?, true): return language
        case (let language?, false): return title.localizedCaseInsensitiveContains(language) ? title : "\(language) · \(title)"
        case (nil, false): return title
        case (nil, true): return "Track \(info.index)"
        }
    }

    static func audioDetail(_ info: TNStreamInfo) -> String {
        let channels: String = switch info.channels {
        case 1: "Mono"
        case 2: "Stereo"
        case 6: "5.1"
        case 7: "6.1"
        case 8: "7.1"
        default: "\(info.channels) channels"
        }
        // (What the file marks but its name leaves out.)
        let mark = info.isDescribed && !TrackMarks.isDescribed(cString(info.title).lowercased()) ? "Audio description · "
            : info.isCommentary && !TrackMarks.isCommentary(cString(info.title).lowercased()) ? "Commentary · " : ""
        let detail = "\(mark)\(soundName(cString(info.codec_name))) · \(channels)"
        return canPlaySound(info) ? detail : detail + " · can’t play yet"
    }

    static func subtitleDetail(_ info: TNStreamInfo) -> String {
        var parts: [String] = []
        switch cString(info.codec_name) {
        case "ass", "ssa": parts.append("Styled")
        case "hdmv_pgs_subtitle": parts.append("From the Blu-ray")
        case "dvd_subtitle": parts.append("From the DVD")
        case "dvb_subtitle": parts.append("From the broadcast")
        case "xsub": parts.append("Pictures")
        default: if !canDraw(info) { parts.append("Can’t show yet") }
        }
        if info.isForDeaf, !TrackMarks.isForDeaf(cString(info.title).lowercased()) { parts.append("SDH") }
        if info.is_forced { parts.append("Forced") }
        return parts.joined(separator: " · ")
    }
}

/// "1.5×", as numbers are written where the viewer lives.
func speedText(_ speed: Double) -> String { speed.formatted(.number.precision(.fractionLength(0...2))) + "×" }

/// "41:05.208": the time of one picture.
func frameTimeText(_ seconds: Double) -> String {
    let thousandths = Int((max(0, seconds) * 1000).rounded())
    return timeText(Double(thousandths / 1000)) + String(format: ".%03d", thousandths % 1000)
}

/// "Ends at 10:42 pm": when a film ends if it plays on from now, in the Mac's own clock style.
func endsAtText(remaining: Double, now: Date = .now) -> String {
    "Ends at " + now.addingTimeInterval(max(0, remaining)).formatted(date: .omitted, time: .shortened)
}

/// "1:02:13" or "41:05".
func timeText(_ seconds: Double) -> String {
    let s = max(0, Int(seconds.rounded())), h = s / 3600, m = s / 60 % 60, r = s % 60
    return h > 0 ? String(format: "%d:%02d:%02d", h, m, r) : String(format: "%d:%02d", m, r)
}
