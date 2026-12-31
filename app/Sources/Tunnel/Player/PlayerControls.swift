// Everything over the picture (decision D26). The film comes first: nothing
// at the top, and on movement one floating bar of Liquid Glass with the title
// above it, which fades after three seconds. Around it: carrying on where you
// left off, the pause screen, the end of the film, a pulse when you skip or
// change the volume, and messages such as a drive that went away.
//
// Clicks: the controls zone (title and bar) takes every click on it, used or
// not, so only a click on the picture itself pauses the film.
import SwiftUI
import Translation

struct PlayerOverlay: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Bindable var model: PlayerModel
    @Environment(\.overlayPreview) private var preview
    @Environment(\.glassRendering) private var rendering

    var body: some View {
        let ended = model.ended || preview.endScreen
        let paused = (model.showPauseScreen || preview.pauseScreen) && !ended
        let controls = model.controlsVisible && !ended && !paused && !preview.controlsHidden
        ZStack {
            if (model.onTV || preview.onTV) && !ended { TVPage(model: model, story: preview.story).transition(.opacity) }
            Shade(visible: controls || model.notice != nil)
            if let facts = preview.opening ?? model.openingFacts { OpeningCard(facts: facts, shown: preview.opening != nil || model.showsOpeningCard) }
            if paused { PauseScreen(model: model, story: preview.story).transition(.opacity) }
            if let notice = model.notice { NoticeCard(notice: notice).transition(.moving(.opacity.combined(with: .scale(scale: 0.96)), reduced: reduceMotion)) }
            if (model.loading || preview.loading) && !ended {
                LoadingLight(still: rendering == .drawn).transition(.opacity)
            }
            PulseView(pulse: preview.pulse ?? model.pulse,
                      raised: model.cornerShowing || preview.skip != nil || preview.upNext != nil)
            GlassBarControls(model: model, active: controls)
                .opacity(controls ? 1 : 0)
            // Above the bar's solid zone, so a click on these buttons reaches them.
            if !ended && !paused { CornerCard(model: model) }
            if ended { EndScreen(model: model).transition(.opacity) }
        }
        .animation(.easeOut(duration: 0.3), value: controls)
        .animation(.easeInOut(duration: 0.5), value: paused)
        .animation(.easeInOut(duration: 0.35), value: ended)
        .animation(.easeInOut(duration: 0.5), value: model.onTV)
        .animation(.easeOut(duration: 0.25), value: model.notice)
        .animation(.easeInOut(duration: 0.4), value: model.loading)
        .environment(\.colorScheme, .dark)
        // Make Subtitles asks for languages to translate with here: macOS asks the
        // viewer, then downloads them from Apple once.
        .translationTask(model.languageRequest) { session in
            Trace.note("subtitles: asking macOS for languages (it can ask the viewer: \(session.canRequestDownloads), Tunnel in front: \(NSApp.isActive))")
            do {
                try await session.prepareTranslation()
                Trace.note("subtitles: macOS answered; ready: \(await session.isReady)")
                model.languagesGot(nil)
            } catch {
                Trace.note("subtitles: macOS didn't get the languages: \(error)")
                model.languagesGot(error)
            }
        }
    }
}

/// While the picture is on its way: Tunnel's mark in the middle, its light
/// breathing (still in the self-test's pictures).
private struct LoadingLight: View {
    let still: Bool

    var body: some View {
        TunnelMark(motion: still ? .still : .breathe)
            .frame(width: 84, height: 84)
            .background { // a soft darkness, so the mark reads on a bright picture too
                Circle()
                    .fill(RadialGradient(colors: [.black.opacity(0.55), .black.opacity(0)], center: .center, startRadius: 10, endRadius: 90))
                    .frame(width: 180, height: 180)
            }
            .allowsHitTesting(false)
            .accessibilityElement()
            .accessibilityLabel("Loading")
    }
}

/// Soft darkness behind the window buttons and the controls, only while they show.
private struct Shade: View {
    let visible: Bool

    var body: some View {
        VStack(spacing: 0) {
            LinearGradient(colors: [.black.opacity(0.3), .clear], startPoint: .top, endPoint: .bottom)
                .frame(height: 90)
            Spacer(minLength: 0)
            LinearGradient(colors: [.black.opacity(0.5), .clear], startPoint: .bottom, endPoint: .top)
                .frame(height: 230)
        }
        .opacity(visible ? 1 : 0)
        .allowsHitTesting(false)
        // The shade alone reaches up under the window's buttons, so it starts
        // at the very edge instead of leaving a lighter strip there. (Only this
        // decoration: the controls keep their place in the window's layout.)
        .ignoresSafeArea()
    }
}

// MARK: - The glass bar

/// One floating bar of Liquid Glass with everything in a row; the title sits above it.
private struct GlassBarControls: View {
    @Bindable var model: PlayerModel
    let active: Bool
    /// The bar's width. In a small window the timeline comes first: the speed button goes, then
    /// picture in picture's, then the two that skip (the menu bar and the keys still have them all),
    /// and in the smallest the time left, which "Ends at" says too.
    @State private var width: CGFloat = 1040
    @Environment(\.overlayPreview) private var preview

    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 0)
            VStack(alignment: .leading, spacing: 12) {
                ResumeOffer(model: model, active: active)
                HStack(alignment: .lastTextBaseline, spacing: 16) {
                    TitleBlock(model: model).opacity(model.onTV || preview.onTV ? 0 : 1) // (the page over them says it)
                    EndsAtLabel(model: model, showsSpeed: width < WindowButtons.speedNeeds)
                        .opacity(model.cornerShowing || preview.skip != nil || preview.upNext != nil ? 0 : 1) // Skip Intro and Up Next stand there
                }
                HStack(spacing: 4) {
                    PlaybackButtons(model: model, skips: width >= 600)
                    ElapsedLabel(model: model)
                    Scrubber(model: model, bubbleLift: 30)
                        .padding(.horizontal, 10)
                    if width >= 470 { RemainingLabel(model: model) }
                    VolumeControl(model: model, active: active)
                    WindowButtons(model: model, barWidth: width)
                }
                .padding(.horizontal, 10)
                .frame(height: 70)
                .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
                .tunnelGlass(.regular, in: Capsule())
            }
            // The whole zone is solid: a click that lands on no button stops here.
            .background {
                Rectangle().fill(.clear).contentShape(Rectangle()).onTapGesture {}
            }
            .frame(maxWidth: 1040)
            .padding(.horizontal, 28)
            .padding(.bottom, 26)
        }
        .frame(maxWidth: .infinity)
    }
}

private struct TitleBlock: View {
    @Bindable var model: PlayerModel

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(model.title)
                .font(.system(size: 27, weight: .bold))
            if let detail = model.detail {
                Text(detail).font(.system(size: 16, weight: .medium)).foregroundStyle(.white.opacity(0.75))
            }
        }
        .lineLimit(1)
        .foregroundStyle(.white)
        .shadow(color: .black.opacity(0.55), radius: 8)
        .padding(.leading, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// "Ends at 10:42 pm" over the bar's right end: when the film ends if it plays on from here.
private struct EndsAtLabel: View {
    @Bindable var model: PlayerModel
    /// The bar has no room for the speed, so it's said here.
    let showsSpeed: Bool

    var body: some View {
        if model.duration > 0 {
            // A paused film's end moves on with the clock, so it's worked out again every few seconds.
            TimelineView(.periodic(from: .now, by: 5)) { _ in
                Text((showsSpeed && model.speed != 1 ? speedText(model.speed) + "  ·  " : "") + endsAtText(remaining: (model.duration - (model.scrubbing ?? model.seekTarget ?? model.shownTime)) / model.speed))
                    .font(.system(size: 15, weight: .medium).monospacedDigit())
                    .foregroundStyle(.white.opacity(0.8))
                    .lineLimit(1)
                    .fixedSize()
                    .shadow(color: .black.opacity(0.55), radius: 8)
                    .padding(.trailing, 14)
            }
        }
    }
}

/// The time so far. Its own view, so the second-by-second change redraws only this.
private struct ElapsedLabel: View {
    @Bindable var model: PlayerModel

    var body: some View {
        TimeLabel(seconds: model.scrubbing ?? model.seekTarget ?? model.shownTime, rollsWith: model.seekTarget)
            .frame(minWidth: 62, alignment: .trailing)
            .animation(nil, value: model.controlsVisible) // (the time caught up as they came: no movement)
    }
}

/// The time left.
private struct RemainingLabel: View {
    @Bindable var model: PlayerModel

    var body: some View {
        TimeLabel(seconds: model.duration - (model.scrubbing ?? model.seekTarget ?? model.shownTime), prefix: "−", rollsWith: model.seekTarget)
            .frame(minWidth: 68, alignment: .leading)
            .animation(nil, value: model.controlsVisible)
    }
}

private struct PlaybackButtons: View {
    @Bindable var model: PlayerModel
    let skips: Bool

    var body: some View {
        ControlButton(symbol: model.isPlaying ? "pause.fill" : "play.fill", label: model.isPlaying ? "Pause" : "Play",
                      size: 30, diameter: 58) { model.togglePlay(from: "the play button") }
        if skips {
            let seconds = Int(model.skipSeconds)
            ControlButton(symbol: "gobackward.\(seconds)", label: "Back \(seconds) seconds", size: 26, diameter: 52, spin: .counterClockwise) {
                model.skip(-model.skipSeconds)
            }
            ControlButton(symbol: "goforward.\(seconds)", label: "Forward \(seconds) seconds", size: 26, diameter: 52, spin: .clockwise) {
                model.skip(model.skipSeconds)
            }
        }
    }
}

private struct WindowButtons: View {
    @Bindable var model: PlayerModel
    let barWidth: CGFloat
    /// The narrowest bar with room for a speed other than normal; the button alone needs more.
    static let speedNeeds: CGFloat = 640
    @Environment(\.overlayPreview) private var preview

    var body: some View {
        let onTV = model.onTV || preview.onTV // (what a TV doesn't do isn't there)
        if !onTV, barWidth >= 874 || model.speed != 1 && barWidth >= Self.speedNeeds || model.speedOpen {
            ControlButton(symbol: "gauge.with.dots.needle.67percent", label: "Speed",
                          words: model.speed == 1 ? nil : speedText(model.speed)) { model.speedOpen.toggle() }
                .popover(isPresented: $model.speedOpen, arrowEdge: .top) { SpeedMenu(model: model) }
        }
        ControlButton(symbol: "captions.bubble.fill", label: "Audio and subtitles") { model.menuOpen.toggle() }
            .popover(isPresented: $model.menuOpen, arrowEdge: .top) { TrackMenu(model: model) }
        // (Always there, if too small to see: the key and the menu bar open its list.)
        TVButton(model: model)
            .frame(width: barWidth >= 760 || onTV ? 50 : 1, height: 50).clipped().opacity(barWidth >= 760 || onTV ? 1 : 0)
        if !onTV, barWidth >= 700 || model.pictureInPictureActive {
            ControlButton(symbol: model.pictureInPictureActive ? "pip.exit" : "pip.enter", label: "Picture in picture") {
                model.togglePictureInPicture()
            }
        }
        ControlButton(symbol: model.isFullScreen ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right",
                      label: model.isFullScreen ? "Exit full screen" : "Full screen") { model.toggleFullScreen() }
    }
}

// MARK: - Screens

/// "Carrying on from 1:12:03", with a way back to the beginning.
private struct ResumeOffer: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Bindable var model: PlayerModel
    let active: Bool
    @Environment(\.overlayPreview) private var preview

    var body: some View {
        if let from = preview.resumeFrom ?? model.resumedFrom {
            HStack(spacing: 12) {
                Image(systemName: "clock.arrow.circlepath").font(.system(size: 16, weight: .semibold))
                Text("Carrying on from \(timeText(from))").font(.system(size: 15, weight: .medium))
                Button("Start Over") { model.startOver() }
                    .buttonStyle(PillButtonStyle(prominent: true, small: true))
            }
            .foregroundStyle(.white)
            .padding(.leading, 16)
            .padding(.trailing, 6)
            .padding(.vertical, 6)
            .tunnelGlass(.regular, in: Capsule())
            .transition(.moving(.move(edge: .bottom).combined(with: .opacity), reduced: reduceMotion))
        }
    }
}

/// Skip Intro (or Skip Recap, or Skip Credits) and Up Next, in their one fixed spot: bottom right, above the
/// bar. The window lets that spot's buttons take clicks even while the controls are hidden.
private struct CornerCard: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Bindable var model: PlayerModel
    @Environment(\.overlayPreview) private var preview

    var body: some View {
        let upNext = preview.upNext ?? model.upNextProgress
        let skip = preview.skip ?? model.shownSkip
        VStack(alignment: .trailing, spacing: 0) {
            Spacer(minLength: 0)
            if let upNext {
                UpNextCard(model: model, next: model.nextEpisodeName ?? "S1 · E4  The Keeper’s Daughter", progress: upNext)
                    .transition(.moving(.move(edge: .trailing).combined(with: .opacity), reduced: reduceMotion))
            } else if let skip {
                VStack(alignment: .trailing, spacing: 10) {
                    if let note = skip.note {
                        Text(note)
                            .font(.system(size: 15))
                            .foregroundStyle(.white.opacity(0.78))
                            .lineLimit(1)
                            .shadow(color: .black.opacity(0.6), radius: 6)
                    }
                    Button { model.takeSkip() } label: { Text(skip.label).frame(minWidth: 96) }
                        .buttonStyle(PillButtonStyle())
                }
                    .background { if skip.note != nil { CornerShade() } }
                    .transition(.moving(.opacity.combined(with: .scale(scale: 0.9, anchor: .trailing)), reduced: reduceMotion))
            }
        }
        // The bar's width and margins, so the card ends where the bar ends (PlayerModel.cornerTrailing).
        .frame(maxWidth: 1040, alignment: .trailing)
        .padding(.horizontal, 28)
        .frame(maxWidth: .infinity)
        .padding(.bottom, PlayerModel.cornerBottom)
        .animation(.spring(response: 0.4, dampingFraction: 0.85), value: upNext != nil)
        .animation(.spring(response: 0.4, dampingFraction: 0.85), value: skip)
    }
}

/// A soft darkness behind words that show over rolling credits, so the names under them don't run into them.
private struct CornerShade: View {
    var body: some View {
        RoundedRectangle(cornerRadius: 30)
            .fill(.black.opacity(0.5))
            .padding(.horizontal, -36)
            .padding(.vertical, -18)
            .blur(radius: 24)
            .allowsHitTesting(false)
    }
}

/// "Next: S1 · E2  Low Tide", then Watch credits and Next episode, whose fill counts down.
/// The buttons keep fixed widths, so nothing shifts while the countdown runs.
private struct UpNextCard: View {
    @Bindable var model: PlayerModel
    let next: String
    let progress: Double

    var body: some View {
        VStack(alignment: .trailing, spacing: 10) {
            Text("Next: \(Text(next).fontWeight(.semibold).foregroundStyle(.white))")
                .font(.system(size: 15))
                .foregroundStyle(.white.opacity(0.78))
                .lineLimit(1)
                .frame(maxWidth: 420, alignment: .trailing)
                .shadow(color: .black.opacity(0.6), radius: 6)
            HStack(spacing: 10) {
                Button { model.dismissUpNext() } label: { Text("Watch credits").frame(width: 106) }
                    .buttonStyle(PillButtonStyle())
                Button { model.playNext(from: "the Next episode button") } label: {
                    Label("Next episode", systemImage: "forward.end.fill").lineLimit(1).frame(width: 140)
                }
                .buttonStyle(PillButtonStyle(prominent: true))
                .overlay(alignment: .leading) {
                    GeometryReader { proxy in
                        Rectangle().fill(.black.opacity(0.16)).frame(width: proxy.size.width * progress)
                    }
                    .clipShape(Capsule())
                    .allowsHitTesting(false)
                }
                .accessibilityLabel(Preferences.shared.playNextEpisode
                                    ? "Next episode, starts in \(max(1, Int((1 - progress) * PlayerModel.upNextCountdown + 0.99))) seconds"
                                    : "Next episode")
            }
        }
        .background { CornerShade() }
    }
}

/// The end of the film: watch it again, or close.
private struct EndScreen: View {
    @Bindable var model: PlayerModel

    var body: some View {
        ZStack {
            Color.black.opacity(0.62).ignoresSafeArea() // up to the window's very edge
            VStack(spacing: 10) {
                Text(model.title).font(.system(size: 36, weight: .bold))
                if let detail = model.detail {
                    Text(detail).font(.system(size: 17, weight: .medium)).foregroundStyle(.white.opacity(0.75))
                }
                HStack(spacing: 12) {
                    if model.nextEpisode != nil {
                        Button { model.playNext(from: "the end screen") } label: { Label("Next episode", systemImage: "forward.end.fill") }
                            .buttonStyle(PillButtonStyle(prominent: true))
                    }
                    Button { model.togglePlay(from: "Watch again") } label: { Label("Watch again", systemImage: "arrow.counterclockwise") }
                        .buttonStyle(PillButtonStyle(prominent: model.nextEpisode == nil))
                    Button { model.requestClose() } label: { Label("Close", systemImage: "xmark") }
                        .buttonStyle(PillButtonStyle())
                }
                .padding(.top, 14)
            }
            .foregroundStyle(.white)
        }
    }
}

/// What a key or button just did, for a moment: "+30 s" on the side it
/// skipped to, or the volume level.
private struct PulseView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let pulse: Pulse?
    /// Lifted clear of Skip Intro or Up Next while one shows (small windows put them level).
    var raised = false

    var body: some View {
        GeometryReader { proxy in
            if let pulse {
                content(pulse)
                    .padding(.horizontal, 22)
                    .padding(.vertical, 14)
                    .tunnelGlass(.regular, in: Capsule())
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: alignment(pulse))
                    .padding(.horizontal, proxy.size.width * 0.12)
                    // Centred as always, unless the window is short enough for it to meet the corner's
                    // buttons: then just enough room below keeps its middle 110 pt above their base.
                    .padding(.top, atTheTop(pulse) ? 48 : 0) // clear of the window's buttons
                    .padding(.bottom, raised ? max(0, 2 * (PlayerModel.cornerBottom + 110) - proxy.size.height) : 0)
                    .transition(.moving(.scale(scale: 0.8).combined(with: .opacity), reduced: reduceMotion))
            }
        }
        .animation(.spring(response: 0.3, dampingFraction: 0.75), value: pulse)
        .allowsHitTesting(false)
    }

    @ViewBuilder private func content(_ pulse: Pulse) -> some View {
        switch pulse.kind {
        case .skip(let seconds):
            HStack(spacing: 10) {
                Image(systemName: seconds < 0 ? "gobackward" : "goforward")
                    .font(.system(size: 28, weight: .semibold))
                Text("\(seconds < 0 ? "−" : "+")\(Int(abs(seconds))) s")
                    .font(.system(size: 23, weight: .bold).monospacedDigit())
                    .contentTransition(.numericText(value: seconds))
            }
            .foregroundStyle(.white)
        case .skipped(let words):
            HStack(spacing: 10) {
                Image(systemName: "forward.fill").font(.system(size: 22, weight: .semibold))
                Text(words).font(.system(size: 21, weight: .bold))
            }
            .foregroundStyle(.white)
        case .speed(let speed):
            HStack(spacing: 10) {
                Image(systemName: "gauge.with.dots.needle.67percent").font(.system(size: 24, weight: .semibold))
                Text(speed == 1 ? "Normal speed" : speedText(speed))
                    .font(.system(size: 21, weight: .bold).monospacedDigit())
                    .contentTransition(.numericText(value: speed))
            }
            .foregroundStyle(.white)
        case .chapter(let name, let forward):
            HStack(spacing: 10) {
                Image(systemName: forward ? "forward.end.fill" : "backward.end.fill").font(.system(size: 20, weight: .semibold))
                Text(name).font(.system(size: 21, weight: .bold)).lineLimit(1).frame(maxWidth: 340).fixedSize()
            }
            .foregroundStyle(.white)
        case .sayAgain(let words):
            HStack(spacing: 10) {
                Image(systemName: "quote.bubble.fill").font(.system(size: 22, weight: .semibold))
                Text(words).font(.system(size: 21, weight: .bold))
            }
            .foregroundStyle(.white)
        case .lipSync(let seconds):
            HStack(spacing: 10) {
                Image(systemName: "mouth.fill").font(.system(size: 22, weight: .semibold))
                Text("Sound \(seconds == 0 ? "in time" : LipSync.words(seconds))")
                    .font(.system(size: 21, weight: .bold).monospacedDigit())
                    .contentTransition(.numericText(value: seconds))
            }
            .foregroundStyle(.white)
        case .frame(let time, let forward):
            HStack(spacing: 10) {
                Image(systemName: forward ? "forward.frame.fill" : "backward.frame.fill").font(.system(size: 20, weight: .semibold))
                Text(frameTimeText(time)).font(.system(size: 19, weight: .bold).monospacedDigit())
            }
            .foregroundStyle(.white)
        case .volume(let level, let muted):
            HStack(spacing: 12) {
                Image(systemName: muted ? "speaker.slash.fill" : "speaker.wave.3.fill", variableValue: muted ? nil : Double(level))
                    .font(.system(size: 22, weight: .semibold))
                    .frame(width: 30)
                ZStack(alignment: .leading) {
                    Capsule().fill(.white.opacity(0.25))
                    Capsule().fill(.white).frame(width: max(6, 110 * CGFloat(muted ? 0 : level)))
                }
                .frame(width: 110, height: 6)
            }
            .foregroundStyle(.white)
        }
    }

    private func atTheTop(_ pulse: Pulse) -> Bool { alignment(pulse) == .topTrailing }

    private func alignment(_ pulse: Pulse) -> Alignment {
        switch pulse.kind {
        case .skip(let seconds): seconds < 0 ? .leading : .trailing
        case .chapter(_, let forward): forward ? .trailing : .leading
        case .sayAgain: .leading
        case .frame: .topTrailing // out of the way of the picture being looked at
        case .skipped, .volume, .speed, .lipSync: .trailing
        }
    }
}

/// A calm message in the middle of the picture, on glass.
struct NoticeCard: View {
    let notice: PlaybackNotice

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: notice.symbol)
                .font(.system(size: 40, weight: .regular))
                .symbolRenderingMode(.hierarchical)
            Text(notice.title)
                .font(.system(size: 22, weight: .semibold))
            Text(notice.message)
                .font(.system(size: 15))
                .foregroundStyle(.white.opacity(0.85))
            if let detail = notice.detail {
                Text(detail).font(.system(size: 13)).foregroundStyle(.white.opacity(0.6))
            }
        }
        .multilineTextAlignment(.center)
        .foregroundStyle(.white)
        .frame(maxWidth: 460)
        .padding(.horizontal, 34)
        .padding(.vertical, 28)
        .tunnelGlass(.regular, in: RoundedRectangle(cornerRadius: 28))
        .allowsHitTesting(false)
    }
}
