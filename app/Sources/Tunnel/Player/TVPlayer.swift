// A film on a TV (AirPlay, D129). macOS hands a TV the address of a stream, and only what plays in Apple's own
// player can go that way; so while a film is on a TV, Apple's player holds it and Tunnel's own waits, paused, in
// the window. PlayerModel asks whichever of the two has the film for the time, and sends play, pause and jumps
// there, so Skip Intro, Up Next, the media keys and the remembered place are the same in both.
//
// macOS's own list of TVs opens from its own button (nothing looks for TVs before that click). It doesn't say
// what was chosen: only once something plays does the player say whether that's on a TV. So the film's stream is
// got ready while the list is open, and plays without a sound for a few seconds after it, until it's known.
import AVKit
import CTunnel
import Observation
import SwiftUI

@MainActor @Observable
final class TVPlayer {
    /// The film is on a TV, playing or paused.
    private(set) var isOn = false
    private(set) var isPlaying = false
    /// The TV hasn't got what it needs yet.
    private(set) var isWaiting = false
    /// macOS's list of TVs is open.
    private(set) var isChoosing = false
    /// The subtitles chosen can't be sent with this film.
    private(set) var leavesOutWords = false
    /// Apple's player: a new one after each TV, so the last TV isn't still chosen.
    private(set) var player = AVPlayer()

    @ObservationIgnored weak var model: PlayerModel?
    /// Opens macOS's list, for the keyboard and the menu bar (set by the button).
    @ObservationIgnored var showList: (() -> Void)?
    /// The self-tests' TV: this Mac, without a sound, told apart by nothing but this.
    @ObservationIgnored static var pretends = false
    /// Opening macOS's list looks for TVs on the home network: no test copy does, wherever it clicks, unless told to.
    static let mayLook = ProcessInfo.processInfo.environment["TUNNEL_SELFTEST"] == nil || ProcessInfo.processInfo.environment["TUNNEL_TV_LIST"] == "real"

    @ObservationIgnored private var stream: TVStream?
    @ObservationIgnored private var server: TVServer?
    @ObservationIgnored private var sent: TVStream.Choice?
    @ObservationIgnored private var most: Int? // lines, once the network turned out slow
    @ObservationIgnored private var loads = 0
    @ObservationIgnored private var seeks = 0
    @ObservationIgnored private var headed: Double? // where a jump goes, until it's there
    @ObservationIgnored private var beginsThere = false // a stream that isn't open yet, and begins at `headed`
    @ObservationIgnored private var atEnd = false
    @ObservationIgnored private var watching: NSKeyValueObservation?
    @ObservationIgnored private var ending: (any NSObjectProtocol)?
    @ObservationIgnored private var givesUp: Date?
    @ObservationIgnored private var chosenAt = Date.distantPast
    @ObservationIgnored private var onSince = Date.distantPast
    @ObservationIgnored private var goneSince: Date? // not on the TV any more, or for a moment
    @ObservationIgnored private var gonePlace = 0.0
    @ObservationIgnored private var takenAt = Date.distantPast
    @ObservationIgnored private var takenPlace = 0.0
    @ObservationIgnored private var hasMoved = false
    @ObservationIgnored private var stalledSince: Date?
    @ObservationIgnored private var stalls: [Date] = []
    @ObservationIgnored private var awake: (any NSObjectProtocol)?
    @ObservationIgnored private var toldAt = Date.distantPast // the last play or pause from here
    @ObservationIgnored private var restsSince: Date?
    @ObservationIgnored private var change: Task<Void, Never>?

    init() { watch() }

    // MARK: Choosing

    /// macOS's list opens: the film's stream is got ready.
    func menuOpened() {
        isChoosing = true
        guard !isOn else { return }
        Trace.note("TV: the list opened")
        givesUp = nil
        load()
    }

    func menuClosed() {
        isChoosing = false
        chosenAt = Date()
        guard !isOn else { return }
        Trace.note("TV: the list closed")
        givesUp = Date().addingTimeInterval(12) // (a TV that was off needs a while)
        player.play()
    }

    private func watch() {
        watching = player.observe(\.isExternalPlaybackActive) { [weak self] player, _ in
            let active = player.isExternalPlaybackActive
            DispatchQueue.main.async { MainActor.assumeIsolated { if !Self.pretends, self?.player === player { self?.activeChanged(active) } } }
        }
    }

    /// The self-tests' way to choose a TV, or this Mac again.
    func pretend(active: Bool) { activeChanged(active) }

    private func activeChanged(_ active: Bool) {
        Trace.note("TV: \(active ? "the film is on it" : "the film isn't on it any more")")
        guard active else {
            // Nothing is heard from the Mac meanwhile. (For a moment it isn't on the TV either when another stream takes over.)
            if isOn, goneSince == nil { gonePlace = time; player.isMuted = true; goneSince = Date() }
            return
        }
        goneSince = nil
        guard !isOn, let model else { return hear() }
        givesUp = nil
        isOn = true
        onSince = Date()
        isPlaying = model.isPlaying
        let place = model.place
        model.tvBegan()
        began(at: place)
        if abs(player.currentTime().seconds - place) > 1 { seek(to: place) }
        hear()
        run()
    }

    private func began(at place: Double) { (takenAt, takenPlace, hasMoved, stalledSince) = (Date(), place, false, nil) }

    // MARK: The stream

    private struct Made: Sendable { let stream: TVStream, server: TVServer, address: URL }
    private enum NoNetwork: Error { case here }

    /// Makes the film's stream, as the viewer has it now, and hands it to the player at the same place.
    private func load() {
        guard let model else { return }
        loads += 1
        let mine = loads, choice = model.tvChoice(most: most), path = model.url.filmPath, ahead = model.session.drive?.readsAhead == true, reach: TVServer.Reach = Self.pretends ? .here : .home
        Task { [weak self] in
            let made: Result<Made, any Error> = await Task.detached(priority: .userInitiated) {
                do {
                    let stream = try TVStream(path: path, choice: choice, ahead: ahead), server = try TVServer(stream, reach)
                    guard let address = await server.start() else { server.stop(); stream.close(); throw NoNetwork.here }
                    return .success(Made(stream: stream, server: server, address: address))
                } catch { return .failure(error) }
            }.value
            guard let self, mine == loads, self.model != nil else {
                if case .success(let made) = made { made.server.stop(); made.stream.close() }
                return
            }
            switch made {
            case .success(let made): take(made, choice)
            case .failure(let error): cannot(error)
            }
        }
    }

    private func take(_ made: Made, _ choice: TVStream.Choice) {
        guard let model else { return }
        Trace.note("TV: \(made.stream.report)")
        let place = isOn ? time : model.place, old = (server, stream)
        (stream, server, sent, atEnd) = (made.stream, made.server, choice, false)
        leavesOutWords = made.stream.leavesOutWords
        model.tvReads(made.stream)
        let item = AVPlayerItem(url: made.address)
        if let ending { NotificationCenter.default.removeObserver(ending) }
        ending = NotificationCenter.default.addObserver(forName: AVPlayerItem.didPlayToEndTimeNotification, object: item, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.atEnd = true }
        }
        began(at: place)
        player.replaceCurrentItem(with: item)
        seek(to: place)
        if choice.words != .none {
            Task { if let group = try? await item.asset.loadMediaSelectionGroup(for: .legible) { item.select(group.options.first, in: group) } }
        }
        hear()
        if isOn { run() } else if !isChoosing { player.play() }
        old.0?.stop()
        old.1?.close()
    }

    /// Something about what's sent may have changed (a track, subtitles, the sound): sent again if so.
    func choiceMayHaveChanged() {
        guard isOn else { return }
        change?.cancel()
        change = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(400)) // (keys come several at a time)
            guard !Task.isCancelled, let self, isOn, let model, model.tvChoice(most: most) != sent else { return }
            load()
        }
    }

    /// Up Next: the next episode goes on on the same TV.
    func move(to next: PlayerModel) {
        player.pause()
        loads += 1
        (model, headed, atEnd, isPlaying, sent) = (next, nil, false, true, nil)
    }

    func nextStarted(at place: Double) {
        headed = place
        load()
    }

    // MARK: Playing

    var time: Double {
        if atEnd { return model?.duration ?? 0 }
        let now = headed ?? player.currentTime().seconds
        return now.isFinite ? max(0, now) : takenPlace
    }

    func setPlaying(_ on: Bool) {
        isPlaying = on
        run()
    }

    private func run() {
        toldAt = Date()
        if isPlaying { player.play() } else { player.pause() }
    }

    /// The Mac doesn't go to sleep by itself while it sends a film, nor in a pause of half an hour.
    private func stayAwake() {
        restsSince = isPlaying ? nil : restsSince ?? Date()
        let stays = restsSince.map { Date().timeIntervalSince($0) < 1800 } ?? true
        if stays, awake == nil {
            awake = ProcessInfo.processInfo.beginActivity(options: [.idleSystemSleepDisabled, .userInitiated], reason: "Sending a film to a TV")
        } else if !stays, let awake {
            ProcessInfo.processInfo.endActivity(awake)
            self.awake = nil
        }
    }

    /// Somebody pressed pause or play on the TV's own remote control.
    private func followRemote() {
        guard hasMoved, headed == nil, !atEnd, Date().timeIntervalSince(toldAt) > 1 else { return }
        if isPlaying, player.timeControlStatus == .paused { isPlaying = false } else if !isPlaying, player.timeControlStatus == .playing { isPlaying = true }
    }

    func seek(to seconds: Double, done: @escaping @MainActor () -> Void = {}) {
        (atEnd, headed) = (false, seconds)
        seeks += 1
        let mine = seeks, at = CMTime(seconds: seconds, preferredTimescale: TVBoxes.pictureTicks)
        guard let item = player.currentItem, item.status == .readyToPlay else {
            // (One that isn't open yet begins there.)
            beginsThere = true
            player.currentItem?.seek(to: at, toleranceBefore: .zero, toleranceAfter: .zero, completionHandler: nil)
            return done()
        }
        beginsThere = false
        item.seek(to: at, toleranceBefore: .zero, toleranceAfter: .zero) { [weak self] _ in
            DispatchQueue.main.async { MainActor.assumeIsolated {
                if let self, mine == self.seeks { self.headed = nil }
                done()
            } }
        }
    }

    /// The volume and whether it's muted, as the player's window has them. Silent while it isn't known where it's heard.
    func hear() {
        guard let model else { return }
        player.volume = model.volume
        player.isMuted = !isOn || goneSince != nil || model.muted || Self.pretends
    }

    // MARK: As time goes by

    func tick() {
        guard isOn else {
            if let givesUp, !isChoosing, Date() > givesUp { Trace.note("TV: none was chosen"); tearDown() }
            return
        }
        if stream?.isClosed == true { return end(.fileWent) }
        stayAwake()
        let now = Date()
        if let goneSince {
            // The viewer chose this Mac again (or another TV: then it's on that in a moment), or the TV went away.
            let chose = isChoosing || chosenAt > onSince && goneSince.timeIntervalSince(chosenAt) < 8
            if now.timeIntervalSince(goneSince) > (chose ? 1.2 : now.timeIntervalSince(takenAt) < 8 ? 8 : 2.5) { end(chose ? .chosen : .went) }
            return
        }
        guard let item = player.currentItem else { return }
        if item.status == .failed { return end(.failed(item.error)) }
        if beginsThere, item.status == .readyToPlay { (beginsThere, headed) = (false, nil) }
        let here = player.currentTime().seconds
        if !hasMoved, here.isFinite, headed == nil, abs(here - takenPlace) > 0.5 { hasMoved = true }
        followRemote()
        isWaiting = item.status != .readyToPlay || headed != nil || (isPlaying && player.timeControlStatus == .waitingToPlayAtSpecifiedRate)
        if isPlaying, !hasMoved, now.timeIntervalSince(takenAt) > 25 { return end((server?.askedByOthers ?? 1) == 0 ? .unreachable : .failed(nil)) }
        // Stops again and again: the network can't bring it as it is.
        if isWaiting, isPlaying, hasMoved, headed == nil { if stalledSince == nil { stalledSince = now } } else {
            if let since = stalledSince, now.timeIntervalSince(since) > 1.5 { stalls = stalls.filter { now.timeIntervalSince($0) < 180 } + [now] }
            stalledSince = nil
        }
        if stalls.count >= 3 { stalls = []; sendLess() }
    }

    /// Sends the film smaller: 1080 lines, then 720.
    private func sendLess() {
        guard let video = model?.session.video else { return }
        let lines = min(most ?? .max, Int(video.height), Int(video.width) * 9 / 16)
        guard let fewer = [1080, 720].first(where: { $0 < lines - 60 }) else { return }
        Trace.note("TV: stopped three times: sending \(fewer) lines")
        most = fewer
        model?.post(PlaybackNotice(title: "Playing in \(fewer)p on the TV", message: "The film kept stopping on its way there, so Tunnel sends it smaller now.", detail: nil, symbol: "tv", clearsItself: true, lasts: 7))
        load()
    }

    // MARK: Coming back

    private enum End { case chosen, went, fileWent, unreachable, failed((any Error)?) }

    /// "Play on This Mac": the film carries on in the window.
    func comeBack() { if isOn { end(.chosen) } }

    private func end(_ why: End) {
        Trace.note("TV: over (\(why))")
        let place = goneSince == nil ? time : gonePlace
        var playing = false, notice: PlaybackNotice?
        func say(_ title: String, _ message: String, _ detail: String? = nil) { notice = PlaybackNotice(title: title, message: message, detail: detail, symbol: "tv.slash", clearsItself: true, lasts: detail == nil ? 7 : 14) }
        switch why {
        case .chosen: playing = isPlaying
        case .fileWent: break // (the player says what became of the drive)
        case .went: say("The TV stopped playing", "The film is paused here, where it was on the TV.")
        case .unreachable:
            say("The TV couldn’t reach this Mac", "If macOS asked whether Tunnel may accept incoming connections, choose Allow and try again.", "Both also have to be on the same home network.")
        case .failed(let error):
            Trace.note("TV: \(error.map { "\($0)" } ?? "nothing came")")
            say("The TV couldn’t play this film", "It carries on here.")
        }
        tearDown()
        model?.tvEnded(at: place, playing: playing, notice: notice)
    }

    /// A stream couldn't be made. With the film on the TV already, that one goes on.
    private func cannot(_ error: any Error) {
        Trace.note("TV: can't be sent: \(error)")
        if isOn, stream != nil, player.currentItem != nil, sent != nil { most = sent?.most; return }
        let onTV = isOn, place = time
        let why = switch error {
        case NoNetwork.here: "This Mac isn’t on a network. It and the TV have to be on the same one."
        case TVStream.Trouble.dolbyVisionOnly: "Its Dolby Vision is of a kind that only Apple’s player on a file made for it can send."
        default: "Tunnel can’t send its picture or sound to a TV."
        }
        let notice = PlaybackNotice(title: "This film can’t play on a TV", message: why, detail: nil, symbol: "tv.slash", clearsItself: true, lasts: 7)
        tearDown()
        if onTV { model?.tvEnded(at: place, playing: false, notice: notice) } else { model?.post(notice) }
    }

    /// The window closes.
    func stop() { tearDown() }

    private func tearDown() {
        change?.cancel()
        loads += 1
        player.pause()
        player.replaceCurrentItem(with: nil)
        player = AVPlayer()
        watch()
        if let ending { NotificationCenter.default.removeObserver(ending) }
        server?.stop()
        stream?.close()
        model?.tvReads(nil)
        if let awake { ProcessInfo.processInfo.endActivity(awake) }
        (stream, server, sent, ending, awake, givesUp, goneSince, headed, most) = (nil, nil, nil, nil, nil, nil, nil, nil, nil)
        (isOn, isPlaying, isWaiting, leavesOutWords, atEnd, stalls, restsSince) = (false, false, false, false, false, [], nil)
    }

    /// For the self-tests: what's on its way, and to whom.
    var saying: String { "\(stream?.report ?? "nothing"), \(player.isMuted ? "muted" : "heard"), \(player.currentItem.map { "\($0.status.rawValue)" } ?? "no item")" }
    var asked: Int { stream?.asked ?? 0 }
    func letGoForTest() { stream?.close() }
}

extension PlayerModel {
    /// The film as the viewer has it, for a TV. (Not what's set for the Mac's speakers: a TV has its own.)
    func tvChoice(most: Int?) -> TVStream.Choice {
        var choice = TVStream.Choice(audio: session.audio?.index, sound: Self.soundChoice, move: lipSync.film, most: most)
        switch subtitleChoice(selectedSubtitle) {
        case .stream(let id): choice.words = .track(id)
        case .file(_, .text(let text), let scale, let offset): choice.words = .text(text, scale: scale, offset: offset)
        case .file(_, .pictures(let path, let stream), let scale, let offset): choice.words = .pictures(path, stream: stream, scale: scale, offset: offset)
        case .auto, .off: break
        }
        return choice
    }

    /// Where the film is, or is headed.
    var place: Double { seekTarget ?? time }

    /// "Play on a TV…": opens macOS's list of them.
    func chooseTV() {
        touch()
        tv.showList?()
    }
}

// MARK: - What's seen

/// The TV button in the bar: Tunnel's own icon, with macOS's button over it, which draws nothing and opens the list.
struct TVButton: View {
    let model: PlayerModel
    @State private var hovering = false
    @Environment(\.overlayPreview) private var preview
    @Environment(\.glassRendering) private var rendering

    var body: some View {
        let isOn = model.tv.isOn || preview.onTV
        Image(systemName: "airplay.video")
            .font(.system(size: 22, weight: .semibold))
            .foregroundStyle(isOn ? Color.lamp : .white)
            .frame(width: 50, height: 50)
            .background(Circle().fill(.white.opacity(hovering ? 0.16 : 0)))
            .overlay { if rendering != .drawn { TVList(tv: model.tv, player: model.tv.player) } } // (macOS's button can't be drawn into a picture)
            .onHover { hovering = $0 }
            .animation(.easeOut(duration: 0.16), value: hovering)
            .help("Play on a TV")
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Play on a TV")
            .accessibilityValue(isOn ? "On" : "")
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { model.chooseTV() }
    }
}

/// macOS's own button for choosing a TV.
private struct TVList: NSViewRepresentable {
    let tv: TVPlayer
    let player: AVPlayer

    @MainActor final class Ear: NSObject, @MainActor AVRoutePickerViewDelegate {
        var tv: TVPlayer
        init(_ tv: TVPlayer) { self.tv = tv }
        func routePickerViewWillBeginPresentingRoutes(_ view: AVRoutePickerView) { tv.menuOpened() }
        func routePickerViewDidEndPresentingRoutes(_ view: AVRoutePickerView) { tv.menuClosed() }
    }

    /// In a test copy: takes the click, and opens nothing.
    private final class Still: AVRoutePickerView {
        override func hitTest(_ point: NSPoint) -> NSView? { frame.contains(point) ? self : nil }
        override func mouseDown(with event: NSEvent) {}
    }

    func makeCoordinator() -> Ear { Ear(tv) }

    func makeNSView(context: Context) -> AVRoutePickerView {
        let view = TVPlayer.mayLook ? AVRoutePickerView() : Still()
        view.isRoutePickerButtonBordered = false
        for state in [AVRoutePickerView.ButtonState.normal, .normalHighlighted, .active, .activeHighlighted] { view.setRoutePickerButtonColor(.clear, for: state) }
        view.delegate = context.coordinator
        update(view, context.coordinator)
        return view
    }

    func updateNSView(_ view: AVRoutePickerView, context: Context) { update(view, context.coordinator) }

    private func update(_ view: AVRoutePickerView, _ ear: Ear) {
        ear.tv = tv
        if view.player !== player { view.player = player }
        tv.showList = { [weak view] in if TVPlayer.mayLook { _ = view?.accessibilityPerformPress() } }
    }
}
