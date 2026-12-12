// Everything over the picture. The film comes first: controls appear when
// the pointer moves and fade after three seconds. Two looks share the same
// parts (OverlayParts.swift): Clean, Netflix's layout with glass only under
// the pointer, and Glass Bar, one floating bar of Liquid Glass like Apple's
// own player. Around them: carrying on where you left off, the pause screen,
// the end of the film, a pulse when you skip or change the volume, and
// messages such as a drive that went away.
import SwiftUI

struct PlayerOverlay: View {
    @Bindable var model: PlayerModel
    let regions: HitRegions
    @Environment(\.overlayPreview) private var preview

    var body: some View {
        let look = preview.look ?? model.look
        let ended = model.ended || preview.endScreen
        let paused = (model.showPauseScreen || preview.pauseScreen) && !ended
        let controls = model.controlsVisible && !ended && !paused
        ZStack {
            Shade(look: look, visible: controls || model.notice != nil)
            if paused { PauseScreen(model: model).transition(.opacity) }
            if let notice = model.notice { NoticeCard(notice: notice).transition(.opacity.combined(with: .scale(scale: 0.96))) }
            PulseView(pulse: preview.pulse ?? model.pulse)
            Group {
                switch look {
                case .clean: CleanControls(model: model, active: controls)
                case .glassBar: GlassBarControls(model: model, active: controls)
                }
            }
            .opacity(controls ? 1 : 0)
            .offset(y: controls ? 0 : 12)
            if ended { EndScreen(model: model).transition(.opacity) }
        }
        .coordinateSpace(.named("overlay"))
        .onPreferenceChange(HitRegionKey.self) { regions.rects = $0 }
        .animation(.spring(response: 0.38, dampingFraction: 0.86), value: controls)
        .animation(.easeInOut(duration: 0.5), value: paused)
        .animation(.easeInOut(duration: 0.35), value: ended)
        .animation(.easeOut(duration: 0.25), value: model.notice)
        .environment(\.colorScheme, .dark)
    }
}

/// Soft darkness at the top (for the window's buttons) and bottom (for the controls).
private struct Shade: View {
    let look: PlayerLook
    let visible: Bool

    var body: some View {
        VStack(spacing: 0) {
            LinearGradient(colors: [.black.opacity(0.38), .clear], startPoint: .top, endPoint: .bottom)
                .frame(height: 120)
            Spacer(minLength: 0)
            LinearGradient(stops: look == .clean
                           ? [.init(color: .black.opacity(0.66), location: 0), .init(color: .black.opacity(0.3), location: 0.5), .init(color: .clear, location: 1)]
                           : [.init(color: .black.opacity(0.5), location: 0), .init(color: .clear, location: 1)],
                           startPoint: .bottom, endPoint: .top)
                .frame(height: look == .clean ? 260 : 230)
        }
        .opacity(visible ? 1 : 0)
        .allowsHitTesting(false)
    }
}

// MARK: - Clean

/// Netflix's layout: the timeline and the time left; under it playback on the
/// left, the title in the middle, tracks and the window on the right.
private struct CleanControls: View {
    @Bindable var model: PlayerModel
    let active: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Spacer(minLength: 0)
            ResumeOffer(model: model, active: active)
            HStack(spacing: 18) {
                Scrubber(model: model)
                TimeLabel(seconds: model.duration - (model.scrubbing ?? model.seekTarget ?? model.time), rollsWith: model.seekTarget)
                    .frame(minWidth: 62, alignment: .trailing)
                    .shadow(color: .black.opacity(0.5), radius: 6)
            }
            .clickable(active)
            ZStack {
                HStack(spacing: 6) {
                    PlaybackButtons(model: model, onGlass: false)
                    VolumeControl(model: model)
                    Spacer(minLength: 0)
                    WindowButtons(model: model, onGlass: false)
                }
                TitleLine(model: model)
                    .padding(.horizontal, 300)
                    .allowsHitTesting(false)
            }
            .clickable(active)
        }
        .padding(.horizontal, 40)
        .padding(.bottom, 22)
        .onHover { model.hoveringControls = $0 }
    }
}

// MARK: - Glass Bar

/// One floating bar of Liquid Glass with everything in a row; the title sits above it.
private struct GlassBarControls: View {
    @Bindable var model: PlayerModel
    let active: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Spacer(minLength: 0)
            ResumeOffer(model: model, active: active)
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
            .allowsHitTesting(false)
            HStack(spacing: 4) {
                PlaybackButtons(model: model, onGlass: true)
                TimeLabel(seconds: model.scrubbing ?? model.seekTarget ?? model.time, rollsWith: model.seekTarget)
                    .frame(minWidth: 62, alignment: .trailing)
                Scrubber(model: model, bubbleLift: 30)
                    .padding(.horizontal, 10)
                TimeLabel(seconds: model.duration - (model.scrubbing ?? model.seekTarget ?? model.time), prefix: "−", rollsWith: model.seekTarget)
                    .frame(minWidth: 68, alignment: .leading)
                VolumeControl(model: model, onGlass: true)
                WindowButtons(model: model, onGlass: true)
            }
            .padding(.horizontal, 10)
            .frame(height: 70)
            .tunnelGlass(.regular, in: Capsule())
            .clickable(active)
        }
        .frame(maxWidth: 1040)
        .padding(.horizontal, 28)
        .padding(.bottom, 26)
        .frame(maxWidth: .infinity)
        .onHover { model.hoveringControls = $0 }
    }
}

// MARK: - Shared rows

private struct PlaybackButtons: View {
    @Bindable var model: PlayerModel
    let onGlass: Bool

    var body: some View {
        ControlButton(symbol: model.isPlaying ? "pause.fill" : "play.fill", label: model.isPlaying ? "Pause" : "Play",
                      size: 30, diameter: 58, onGlass: onGlass) { model.togglePlay() }
        ControlButton(symbol: "gobackward.10", label: "Back 10 seconds", size: 26, diameter: 52, onGlass: onGlass, spin: .counterClockwise) {
            model.skip(-10)
        }
        ControlButton(symbol: "goforward.10", label: "Forward 10 seconds", size: 26, diameter: 52, onGlass: onGlass, spin: .clockwise) {
            model.skip(10)
        }
    }
}

private struct WindowButtons: View {
    @Bindable var model: PlayerModel
    let onGlass: Bool

    var body: some View {
        ControlButton(symbol: "captions.bubble.fill", label: "Audio and subtitles", onGlass: onGlass) { model.menuOpen.toggle() }
            .popover(isPresented: $model.menuOpen, arrowEdge: .top) { TrackMenu(model: model) }
        ControlButton(symbol: model.pictureInPictureActive ? "pip.exit" : "pip.enter", label: "Picture in picture",
                      onGlass: onGlass) { model.togglePictureInPicture() }
        ControlButton(symbol: model.isFullScreen ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right",
                      label: model.isFullScreen ? "Exit full screen" : "Full screen", onGlass: onGlass) { model.toggleFullScreen() }
    }
}

private struct TitleLine: View {
    @Bindable var model: PlayerModel

    var body: some View {
        HStack(spacing: 9) {
            Text(model.title).font(.system(size: 18, weight: .semibold))
            if let detail = model.detail {
                Text(detail).font(.system(size: 16)).foregroundStyle(.white.opacity(0.72))
            }
        }
        .lineLimit(1)
        .truncationMode(.tail)
        .foregroundStyle(.white)
        .shadow(color: .black.opacity(0.55), radius: 7)
    }
}

// MARK: - Screens

/// "Carrying on from 1:12:03", with a way back to the beginning.
private struct ResumeOffer: View {
    @Bindable var model: PlayerModel
    let active: Bool
    @Environment(\.overlayPreview) private var preview

    var body: some View {
        if let from = preview.resumeFrom ?? model.resumedFrom {
            HStack(spacing: 12) {
                Image(systemName: "clock.arrow.circlepath").font(.system(size: 16, weight: .semibold))
                Text("Carrying on from \(timeText(from))").font(.system(size: 15, weight: .medium))
                Button("Start over") { model.startOver() }
                    .buttonStyle(PillButtonStyle(prominent: true, small: true))
            }
            .foregroundStyle(.white)
            .padding(.leading, 16)
            .padding(.trailing, 6)
            .padding(.vertical, 6)
            .tunnelGlass(.regular, in: Capsule())
            .clickable(active)
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }
}

/// After a while paused and untouched: the title over a dimmed picture.
private struct PauseScreen: View {
    @Bindable var model: PlayerModel

    var body: some View {
        ZStack(alignment: .leading) {
            LinearGradient(colors: [.black.opacity(0.8), .black.opacity(0.45), .black.opacity(0.15)],
                           startPoint: .leading, endPoint: .trailing)
            VStack(alignment: .leading, spacing: 10) {
                Text("PAUSED")
                    .font(.system(size: 13, weight: .semibold))
                    .tracking(2.5)
                    .foregroundStyle(.white.opacity(0.65))
                Text(model.title)
                    .font(.system(size: 48, weight: .bold))
                    .lineLimit(2)
                if let detail = model.detail {
                    Text(detail).font(.system(size: 19, weight: .medium)).foregroundStyle(.white.opacity(0.85))
                }
                Text("\(timeText(model.time)) of \(timeText(model.duration))")
                    .font(.system(size: 15, weight: .medium).monospacedDigit())
                    .foregroundStyle(.white.opacity(0.62))
                    .padding(.top, 4)
            }
            .foregroundStyle(.white)
            .frame(maxWidth: 640, alignment: .leading)
            .padding(.leading, 72)
        }
        .allowsHitTesting(false)
    }
}

/// The end of the film: watch it again, or close.
private struct EndScreen: View {
    @Bindable var model: PlayerModel

    var body: some View {
        ZStack {
            Color.black.opacity(0.62)
            VStack(spacing: 10) {
                Text(model.title).font(.system(size: 36, weight: .bold))
                if let detail = model.detail {
                    Text(detail).font(.system(size: 17, weight: .medium)).foregroundStyle(.white.opacity(0.75))
                }
                HStack(spacing: 12) {
                    Button { model.togglePlay() } label: { Label("Watch again", systemImage: "arrow.counterclockwise") }
                        .buttonStyle(PillButtonStyle(prominent: true))
                    Button { model.requestClose() } label: { Label("Close", systemImage: "xmark") }
                        .buttonStyle(PillButtonStyle())
                }
                .padding(.top, 14)
                .clickable(true)
            }
            .foregroundStyle(.white)
        }
    }
}

/// What a key or button just did, for a moment: "+30 s" on the side it
/// skipped to, or the volume level.
private struct PulseView: View {
    let pulse: Pulse?

    var body: some View {
        GeometryReader { proxy in
            if let pulse {
                content(pulse)
                    .padding(.horizontal, 22)
                    .padding(.vertical, 14)
                    .tunnelGlass(.regular, in: Capsule())
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: alignment(pulse))
                    .padding(.horizontal, proxy.size.width * 0.12)
                    .transition(.scale(scale: 0.8).combined(with: .opacity))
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

    private func alignment(_ pulse: Pulse) -> Alignment {
        switch pulse.kind {
        case .skip(let seconds): seconds < 0 ? .leading : .trailing
        case .volume: .trailing
        }
    }
}

/// A calm message in the middle of the picture, on glass.
private struct NoticeCard: View {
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
