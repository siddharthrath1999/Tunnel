// The parts the player is built from: Liquid Glass, buttons whose icons move,
// the volume control, the timeline with its preview picture, and the audio
// and subtitles menu.
import AppKit
import SwiftUI

extension Color {
    /// Lamp, Tunnel's one accent: progress, and the main button on a screen.
    static let lamp = Color(red: 1, green: 181 / 255, blue: 74 / 255)
}

// MARK: - Glass

/// Real Liquid Glass on screen; a drawn stand-in when the self-test draws the
/// controls into a picture, which can't show the real thing.
enum GlassRendering { case live, drawn }

/// What the self-test wants drawn that a viewer would cause with the pointer.
struct OverlayPreview {
    var hover = false
    var scrubFraction: Double?
    var volumeOpen = false
    var pauseScreen = false
    /// The film as if on a TV.
    var onTV = false
    /// What the pause screen says, in place of what the library knows.
    var story: FilmStory?
    var endScreen = false
    var pulse: Pulse?
    var resumeFrom: Double?
    var loading = false
    var skip: PlayerModel.Skip?
    var upNext: Double?
    /// A subtitle action in the Audio and Subtitles panel, lit as if the pointer were on it.
    var hoveredAction: String?
    var opening: OpeningFacts?
    /// The controls hidden, as when the pointer has been still a while (Up Next still shows).
    var controlsHidden = false
}

private struct GlassRenderingKey: EnvironmentKey { static let defaultValue = GlassRendering.live }
private struct OverlayPreviewKey: EnvironmentKey { static let defaultValue = OverlayPreview() }

extension EnvironmentValues {
    var glassRendering: GlassRendering {
        get { self[GlassRenderingKey.self] }
        set { self[GlassRenderingKey.self] = newValue }
    }
    var overlayPreview: OverlayPreview {
        get { self[OverlayPreviewKey.self] }
        set { self[OverlayPreviewKey.self] = newValue }
    }
}

enum GlassKind { case regular, clear }

extension AnyTransition {
    /// `moving` (a slide or a zoom with a fade), or only the fade when the viewer has asked macOS
    /// to reduce motion.
    static func moving(_ moving: AnyTransition, reduced: Bool) -> AnyTransition { reduced ? .opacity : moving }
}

private struct TunnelGlass<S: Shape>: ViewModifier {
    @Environment(\.glassRendering) private var rendering
    @Environment(\.controlActiveState) private var windowState
    let kind: GlassKind
    let interactive: Bool
    let tint: Color?
    let shape: S
    let enabled: Bool

    func body(content: Content) -> some View {
        switch rendering {
        case .live:
            // macOS greys a glass tint while its window isn't in front. Here a tint means
            // something (Play, a watched tick) and dark words sit on it, so it's painted in then.
            content
                .background {
                    if enabled, let tint, windowState == .inactive { shape.fill(tint.opacity(0.9)) }
                }
                .glassEffect(enabled ? glass : .identity, in: shape)
        case .drawn:
            content.background {
                if enabled {
                    ZStack {
                        shape.fill(.black.opacity(kind == .regular ? 0.42 : 0.2))
                        if let tint { shape.fill(tint.opacity(0.85)) }
                        shape.fill(LinearGradient(colors: [.white.opacity(0.18), .white.opacity(0.03)], startPoint: .top, endPoint: .bottom))
                        shape.stroke(.white.opacity(0.26), lineWidth: 1)
                    }
                }
            }
        }
    }

    private var glass: Glass {
        var glass = kind == .regular ? Glass.regular : Glass.clear
        if let tint { glass = glass.tint(tint) }
        return glass.interactive(interactive && tint == nil) // (macOS lights a tinted one up in a harsh yellow)
    }
}

extension View {
    /// Liquid Glass in `shape`: clear over the film for small things, regular
    /// for bars and panels. Turned off, it leaves no trace.
    func tunnelGlass(_ kind: GlassKind = .regular, interactive: Bool = false, tint: Color? = nil,
                     in shape: some Shape = Capsule(), enabled: Bool = true) -> some View {
        modifier(TunnelGlass(kind: kind, interactive: interactive, tint: tint, shape: shape, enabled: enabled))
    }
}

// MARK: - Where clicks belong

/// The SwiftUI overlay over the picture. It takes a click only where the
/// controls are (decided by `owns`, from the window's geometry), so every
/// other click reaches the picture.
final class OverlayHostingView<Content: View>: NSHostingView<Content> {
    /// Whether a point (top-left coordinates of this view) belongs to the controls right now.
    var owns: (CGPoint) -> Bool = { _ in false }

    /// The same, for a point on the screen.
    func owns(screenPoint: NSPoint) -> Bool {
        guard let window else { return false }
        let local = convert(window.convertPoint(fromScreen: screenPoint), from: nil)
        return owns(isFlipped ? local : NSPoint(x: local.x, y: bounds.height - local.y))
    }

    /// Clicking a control never takes the keyboard from the picture, so Space
    /// and the arrow keys keep working.
    override var acceptsFirstResponder: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func hitTest(_ point: NSPoint) -> NSView? {
        let local = convert(point, from: superview)
        guard owns(isFlipped ? local : NSPoint(x: local.x, y: bounds.height - local.y)) else { return nil }
        return super.hitTest(point) ?? self
    }
}

// MARK: - Buttons

/// Shrinks a little while pressed.
struct PressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.86 : 1)
            .animation(.spring(response: 0.22, dampingFraction: 0.6), value: configuration.isPressed)
            // The icon shrinks while pressed, but the area that takes the click keeps its full size,
            // so a click near the rim isn't lost when the button shrinks under the pointer.
            .contentShape(Rectangle())
    }
}

enum Spin { case clockwise, counterClockwise }

/// A bold white icon on the glass bar: a soft light circle under the
/// pointer, a little press. Icons morph when they change (play into pause)
/// and the skip arrows spin when pressed.
struct ControlButton: View {
    let symbol: String
    let label: String
    var size: CGFloat = 23
    var diameter: CGFloat = 50
    var variableValue: Double?
    var spin: Spin?
    /// Shown instead of the icon, in Lamp ("1.5×").
    var words: String?
    let action: () -> Void
    @State private var hovering = false
    @State private var presses = 0
    @Environment(\.overlayPreview) private var preview

    var body: some View {
        Button {
            presses += 1
            action()
        } label: {
            icon
                .font(.system(size: size, weight: .semibold))
                .symbolRenderingMode(.hierarchical)
                .frame(width: diameter, height: diameter)
                .background(Circle().fill(.white.opacity(hovering || preview.hover ? 0.16 : 0)))
                .contentShape(Circle())
        }
        .buttonStyle(PressStyle())
        .foregroundStyle(.white)
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.16), value: hovering)
        .help(label)
        .accessibilityLabel(label)
        .accessibilityValue(words ?? "")
    }

    @ViewBuilder private var icon: some View {
        if let words {
            Text(words).font(.system(size: 16, weight: .bold).monospacedDigit()).foregroundStyle(Color.lamp).fixedSize()
        } else {
            symbolIcon
        }
    }

    @ViewBuilder private var symbolIcon: some View {
        let image = Image(systemName: symbol, variableValue: variableValue)
            .contentTransition(.symbolEffect(.replace.magic(fallback: .replace)))
        switch spin {
        case .clockwise?: image.symbolEffect(.rotate.clockwise.byLayer, options: .speed(2.5), value: presses)
        case .counterClockwise?: image.symbolEffect(.rotate.counterClockwise.byLayer, options: .speed(2.5), value: presses)
        case nil: image
        }
    }
}

/// For self-tests: every button as under the pointer, and how many were since.
@MainActor enum ButtonLight {
    static var all = false
    static var count = 0
}

/// How the buttons on Tunnel's pages answer (D138): under the pointer a button brightens, glows a little and grows very
/// slightly, and it gives like a spring when it's pressed. All of its shape takes the click, its icon, its words and
/// what's between them, and keeps its size while the button shrinks under the pointer.
struct Answers<S: Shape>: ViewModifier {
    let shape: S
    let pressed: Bool
    /// Glass of this colour; nil for plain glass.
    var tint: Color?
    /// Its background, where it isn't glass.
    var plain: Color?
    @State private var isOver = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.overlayPreview) private var preview

    func body(content: Content) -> some View {
        let lit = (isOver || preview.hover || ButtonLight.all) && isEnabled
        content
            .background { // (under the words, which stay as they are)
                if let plain { shape.fill(plain) }
                shape.fill(.white.opacity(pressed ? 0.05 : lit ? (tint ?? plain == nil ? 0.15 : 0.16) : 0))
            }
            .tunnelGlass(.regular, interactive: true, tint: tint, in: shape, enabled: plain == nil)
            .shadow(color: (tint ?? .white).opacity(lit && !pressed ? 0.3 : 0), radius: 13)
            .scaleEffect(reduceMotion ? 1 : pressed ? 0.94 : lit ? 1.04 : 1)
            .animation(.spring(response: 0.26, dampingFraction: 0.58), value: pressed)
            .animation(.spring(response: 0.3, dampingFraction: 0.8), value: lit)
            .onChange(of: isOver) { _, now in if now { ButtonLight.count += 1 } }
            .contentShape(shape)
            .hovers($isOver)
    }
}

/// A round glass button: the tick, the bookmark, Start Over and More Info on a card.
struct RoundButtonStyle: ButtonStyle {
    var tint: Color?

    func makeBody(configuration: Configuration) -> some View {
        configuration.label.modifier(Answers(shape: Circle(), pressed: configuration.isPressed, tint: tint))
    }
}

/// One of a few words to choose from, like a show's seasons: its background says which one is chosen, and lights up
/// under the pointer.
struct ChoiceButtonStyle: ButtonStyle {
    let chosen: Bool

    private struct Face: View {
        let configuration: Configuration
        let chosen: Bool
        @State private var isOver = false
        @Environment(\.accessibilityReduceMotion) private var reduceMotion

        var body: some View {
            configuration.label
                .foregroundStyle(.white.opacity(chosen || isOver ? 1 : 0.66))
                .padding(.horizontal, 14).padding(.vertical, 7)
                .background(Capsule().fill(.white.opacity(chosen ? (isOver ? 0.22 : 0.16) : isOver ? 0.09 : 0)))
                .scaleEffect(configuration.isPressed && !reduceMotion ? 0.95 : 1)
                .animation(.spring(response: 0.26, dampingFraction: 0.6), value: configuration.isPressed)
                .animation(.easeOut(duration: 0.16), value: isOver)
                .contentShape(Capsule())
                .hovers($isOver)
        }
    }

    func makeBody(configuration: Configuration) -> some View { Face(configuration: configuration, chosen: chosen) }
}

/// A capsule button with words: the warm main action, or plain glass.
struct PillButtonStyle: ButtonStyle {
    var prominent = false
    var small = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: small ? 14 : 16, weight: .semibold))
            .foregroundStyle(prominent ? Color.black.opacity(0.85) : .white)
            .padding(.horizontal, small ? 15 : 22)
            .padding(.vertical, small ? 8 : 11)
            .modifier(Answers(shape: Capsule(), pressed: configuration.isPressed, tint: prominent ? .lamp : nil))
    }
}

// MARK: - Volume

/// The speaker. Under the pointer a level pops up above it in glass, like
/// Netflix's, so nothing in the bar moves. Moving from the speaker up to the
/// level keeps it open; it closes a moment after the pointer leaves both.
struct VolumeControl: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Bindable var model: PlayerModel
    let active: Bool
    @State private var overButton = false
    @State private var overLevel = false
    @State private var closing: DispatchWorkItem?
    @Environment(\.overlayPreview) private var preview

    var body: some View {
        let showing = model.volumeOpen || preview.volumeOpen
        ControlButton(symbol: model.muted ? "speaker.slash.fill" : "speaker.wave.3.fill",
                      label: model.muted ? "Turn sound on" : "Mute",
                      variableValue: model.muted ? nil : Double(model.volume)) {
            model.setMuted(!model.muted)
        }
        .onHover { overButton = $0; update() }
        .overlay(alignment: .bottom) {
            if showing {
                VerticalLevel(value: Double(model.muted ? 0 : model.volume)) { model.setVolume(Float($0)) }
                    .frame(width: 44, height: 150)
                    .tunnelGlass(.regular, in: Capsule())
                    .onHover { overLevel = $0; update() }
                    .padding(.bottom, 72) // a clear gap above the bar (the bar's top is 60 pt above this button's bottom)
                    .transition(.moving(.opacity.combined(with: .scale(scale: 0.9, anchor: .bottom)), reduced: reduceMotion))
            }
        }
        .animation(.spring(response: 0.28, dampingFraction: 0.85), value: showing)
        // The bar faded under a pointer that rested here (D138).
        .onChange(of: active) { _, now in if !now { (overButton, overLevel) = (false, false); closing?.cancel() } }
    }

    private func update() {
        closing?.cancel()
        if overButton || overLevel {
            if !model.volumeOpen { model.volumeOpen = true }
        } else {
            let close = DispatchWorkItem { model.volumeOpen = false }
            closing = close
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6, execute: close)
        }
    }
}

/// A slim upright level: white for what's set, wider under the pointer.
struct VerticalLevel: View {
    let value: Double
    let onChange: (Double) -> Void
    @State private var hovering = false

    var body: some View {
        GeometryReader { proxy in
            let height = max(1, proxy.size.height - 36)
            let level = min(1, max(0, value))
            ZStack(alignment: .bottom) {
                Capsule().fill(.white.opacity(0.28))
                Capsule().fill(.white).frame(height: max(6, height * level))
            }
            .frame(width: hovering ? 8 : 6, height: height)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { drag in
                let fromTop = drag.location.y - 18
                onChange(min(1, max(0, 1 - fromTop / height)))
            })
            .onHover { hovering = $0 }
            .animation(.easeOut(duration: 0.15), value: hovering)
        }
        .accessibilityElement()
        .accessibilityLabel("Volume")
        .accessibilityValue("\(Int((value * 100).rounded())) percent")
        .accessibilityAdjustableAction { direction in onChange(min(1, max(0, value + (direction == .increment ? 0.1 : -0.1)))) }
    }
}

// MARK: - Timeline

/// The timeline: Lamp for what's played, a thicker bar and a knob under the
/// pointer, and above it the picture and time at the pointer. Click or drag to move.
struct Scrubber: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Bindable var model: PlayerModel
    /// How far above the timeline the preview floats (enough to clear the glass bar).
    var bubbleLift: CGFloat = 8
    @State private var hoverX: CGFloat?
    @Environment(\.overlayPreview) private var preview

    var body: some View {
        GeometryReader { proxy in
            let width = max(1, proxy.size.width)
            let pointer = hoverX ?? preview.scrubFraction.map { CGFloat($0) * width }
            ScrubberTrack(model: model, pointer: pointer, width: width)
                .frame(width: width, height: proxy.size.height)
                .contentShape(Rectangle())
                .onContinuousHover { phase in
                    switch phase {
                    case .active(let point):
                        hoverX = point.x
                        model.hoverTimeline(at: Double(min(1, max(0, point.x / width))) * model.duration)
                    case .ended:
                        hoverX = nil
                        if model.scrubbing == nil { model.hoverTimeline(at: nil) }
                    }
                }
                .gesture(DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        let time = Double(min(1, max(0, value.location.x / width))) * model.duration
                        model.scrubbing = time
                        hoverX = min(width, max(0, value.location.x))
                        model.hoverTimeline(at: time)
                    }
                    .onEnded { value in
                        model.seek(to: Double(min(1, max(0, value.location.x / width))) * model.duration)
                        model.scrubbing = nil
                    })
                .overlay(alignment: .topLeading) {
                    if let pointer {
                        let time = Double(min(1, max(0, pointer / width))) * model.duration
                        let size = PreviewBubble.size(picture: model.previewImage != nil, chapter: model.chapter(at: time) != nil)
                        PreviewBubble(model: model, time: time)
                            .offset(x: min(max(0, pointer - size.width / 2), width - size.width),
                                    y: -size.height - bubbleLift)
                            .allowsHitTesting(false)
                            .transition(.moving(.opacity.combined(with: .scale(scale: 0.92, anchor: .bottom)), reduced: reduceMotion))
                    }
                }
                .animation(.easeOut(duration: 0.18), value: pointer == nil)
        }
        .frame(height: 28)
        .accessibilityElement()
        .accessibilityLabel("Playback position")
        .accessibilityValue("\(timeText(model.shownTime)) of \(timeText(model.duration))\(model.chapter(at: model.shownTime)?.title.map { ", \($0)" } ?? "")")
        .accessibilityAdjustableAction { direction in model.skip(direction == .increment ? model.skipSeconds : -model.skipSeconds) }
    }
}

/// What the timeline draws: the only part that changes with the clock.
private struct ScrubberTrack: View {
    @Bindable var model: PlayerModel
    let pointer: CGFloat?
    let width: CGFloat

    var body: some View {
        let shown = model.scrubbing ?? model.seekTarget ?? model.shownTime
        let fraction = model.duration > 0 ? min(1, max(0, shown / model.duration)) : 0
        let active = pointer != nil || model.scrubbing != nil
        let thick: CGFloat = active ? 10 : 6
        ZStack(alignment: .leading) {
            ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(0.3)).frame(height: thick)
                // Where the recap, the intro and the credits are: a lighter stretch of the track.
                ForEach(Array(markedStretches.enumerated()), id: \.offset) { _, stretch in
                    Capsule().fill(.white.opacity(0.32))
                        .frame(width: max(thick, width * (stretch.upperBound - stretch.lowerBound) / model.duration), height: thick)
                        .offset(x: width * stretch.lowerBound / model.duration)
                }
                if let pointer {
                    Capsule().fill(.white.opacity(0.42)).frame(width: min(width, max(0, pointer)), height: thick)
                }
                Capsule().fill(Color.lamp)
                    .frame(width: max(thick, width * fraction), height: thick)
                    .shadow(color: Color.lamp.opacity(active ? 0.6 : 0.35), radius: active ? 9 : 5)
            }
            .frame(width: width, alignment: .leading)
            .mask { ChapterGaps(chapters: model.chapters, duration: model.duration).fill(style: FillStyle(eoFill: true)) }
            Circle().fill(.white)
                .frame(width: 18, height: 18)
                .shadow(color: .black.opacity(0.35), radius: 3)
                .scaleEffect(active ? 1 : 0.3)
                .opacity(active ? 1 : 0)
                .offset(x: width * fraction - 9)
        }
        .animation(.easeOut(duration: 0.18), value: active)
        .animation(nil, value: model.controlsVisible) // (it caught up with the clock as the controls came: no movement)
    }

    private var markedStretches: [ClosedRange<Double>] {
        guard let markers = model.markers, model.duration > 0 else { return [] }
        return [markers.recap, markers.intro, markers.credits.map { $0...model.duration }].compactMap { $0 }
    }
}

/// The picture, chapter and time under the pointer, floating over the timeline in
/// glass; no picture for films without previews.
struct PreviewBubble: View {
    @Bindable var model: PlayerModel
    let time: Double

    static func size(picture: Bool, chapter: Bool) -> CGSize {
        if picture { return CGSize(width: 212, height: chapter ? 168 : 150) }
        return chapter ? CGSize(width: 180, height: 52) : CGSize(width: 86, height: 34)
    }

    var body: some View {
        let picture = model.previewImage
        let chapter = model.chapter(at: time)
        let size = Self.size(picture: picture != nil, chapter: chapter != nil)
        VStack(spacing: 6) {
            if let picture {
                Image(decorative: picture, scale: 1)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(width: 200, height: 112)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
            }
            VStack(spacing: 1) {
                if let name = chapter?.title {
                    Text(name).font(.system(size: 13, weight: .semibold)).foregroundStyle(.white).lineLimit(1)
                }
                Text(timeText(time))
                    .font(.system(size: 13, weight: chapter == nil ? .semibold : .medium).monospacedDigit())
                    .foregroundStyle(.white.opacity(chapter == nil ? 1 : 0.75))
            }
            .padding(.horizontal, 6)
        }
        .padding(6)
        .frame(width: size.width, height: size.height)
        .tunnelGlass(.regular, in: RoundedRectangle(cornerRadius: picture != nil ? 16 : 17))
    }
}

/// A time that rolls its digits when a skip moves it.
struct TimeLabel: View {
    let seconds: Double
    var prefix = ""
    var rollsWith: Double?

    var body: some View {
        Text(prefix + timeText(seconds))
            .font(.system(size: 14, weight: .semibold).monospacedDigit())
            .foregroundStyle(.white)
            .contentTransition(.numericText())
            .animation(.snappy(duration: 0.3), value: rollsWith)
    }
}

// MARK: - Speed

/// The speeds in a row, the one in use in Lamp. Each applies at once, and ← and → go through them.
struct SpeedMenu: View {
    @Bindable var model: PlayerModel
    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: 4) {
            ForEach(PlayerModel.speeds, id: \.self) { speed in
                SpeedChoice(speed: speed, selected: model.speed == speed) { model.setSpeed(speed) }
            }
        }
        .padding(12)
        .environment(\.colorScheme, .dark)
        .focusable()
        .focusEffectDisabled()
        .focused($focused)
        .onAppear { focused = true }
        .onKeyPress(keys: [.leftArrow, .rightArrow, .return, .space, .escape]) { press in
            switch press.key {
            case .leftArrow: model.changeSpeed(faster: false)
            case .rightArrow: model.changeSpeed(faster: true)
            default: model.speedOpen = false
            }
            return .handled
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Speed")
    }
}

private struct SpeedChoice: View {
    let speed: Double
    let selected: Bool
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Text(speedText(speed))
                .font(.system(size: 14, weight: selected ? .bold : .medium).monospacedDigit())
                .foregroundStyle(selected ? Color.black.opacity(0.85) : .white)
                .frame(width: 56, height: 34)
                .background(Capsule().fill(selected ? Color.lamp : .white.opacity(hovering ? 0.16 : 0.06)))
                .contentShape(Capsule())
        }
        .buttonStyle(PressStyle())
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.14), value: hovering)
        .accessibilityLabel(speed == 1 ? "Normal speed" : "\(speedText(speed)) speed")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

// MARK: - Audio and subtitles

/// Audio and subtitles side by side: the choice marked in Lamp, what each
/// track is underneath its name. Long lists scroll, so the panel fits any screen
/// (the subtitle actions stay below them), and the keyboard works it
/// (PlayerModel+Menu.swift): the row it's on has a Lamp edge.
struct TrackMenu: View {
    @Bindable var model: PlayerModel
    @FocusState private var focused: Bool
    @State private var audioHeight: CGFloat?
    @State private var subtitleHeight: CGFloat?
    @Environment(\.glassRendering) private var rendering
    /// The track lists scroll past this height.
    static let listHeight: CGFloat = 330

    var body: some View {
        HStack(alignment: .top, spacing: 22) {
            column("Audio") {
                if model.audioTracks.isEmpty {
                    Text("No sound in this film").font(.system(size: 13)).foregroundStyle(.secondary).padding(.horizontal, 10)
                } else {
                    list(height: $audioHeight, rows: model.audioTracks.count) {
                        ForEach(Array(model.audioTracks.enumerated()), id: \.element.id) { index, track in
                            let spot = MenuSpot(column: .audio, row: index)
                            TrackRow(name: track.name, detail: track.detail, selected: model.selectedAudio == track.id,
                                     enabled: track.enabled, focused: model.menuCursor == spot) { model.selectAudio(track.id) }
                                .id(spot)
                        }
                    }
                    Rectangle().fill(.white.opacity(0.12)).frame(height: 1).padding(.horizontal, 10).padding(.vertical, 6)
                    SoundRows(model: model)
                }
            }
            Rectangle().fill(.white.opacity(0.12)).frame(width: 1).padding(.vertical, 4)
            column("Subtitles") {
                list(height: $subtitleHeight, rows: model.subtitleTracks.count + 1) {
                    TrackRow(name: "Off", detail: nil, selected: model.selectedSubtitle == nil, enabled: true,
                             focused: model.menuCursor == MenuSpot(column: .subtitles, row: 0)) { model.selectSubtitle(nil) }
                        .id(MenuSpot(column: .subtitles, row: 0))
                    ForEach(Array(model.subtitleTracks.enumerated()), id: \.element.id) { index, track in
                        let spot = MenuSpot(column: .subtitles, row: index + 1)
                        TrackRow(name: track.name, detail: track.detail, selected: model.selectedSubtitle == track.id,
                                 enabled: track.enabled, focused: model.menuCursor == spot) { model.selectSubtitle(track.id) }
                            .id(spot)
                    }
                }
                Rectangle().fill(.white.opacity(0.12)).frame(height: 1).padding(.horizontal, 10).padding(.vertical, 6)
                if let work = model.subtitleWork {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(work.title).font(.system(size: 13, weight: .semibold))
                        WorkProgress(progress: work.progress)
                        Button("Stop") { model.cancelSubtitleWork() }.buttonStyle(.plain).font(.system(size: 12)).foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 10).padding(.vertical, 4)
                } else {
                    let first = model.subtitleTracks.count + 1
                    ActionRow(title: "Add a Subtitle File…", symbol: "doc.badge.plus",
                              focused: model.menuCursor == MenuSpot(column: .subtitles, row: first)) { model.chooseSubtitleFile() }
                    ActionRow(title: "Sync to the Speech", symbol: "waveform", enabled: model.selectedSubtitleFile != nil,
                              focused: model.menuCursor == MenuSpot(column: .subtitles, row: first + 1)) { model.syncSubtitles() }
                    ActionRow(title: model.makeSubtitlesTitle, symbol: "captions.bubble", enabled: model.canMakeSubtitles,
                              focused: model.menuCursor == MenuSpot(column: .subtitles, row: first + 2)) { model.makeSubtitles() }
                    ActionRow(title: "Font, Size and Position…", symbol: "textformat.size",
                              focused: model.menuCursor == MenuSpot(column: .subtitles, row: first + 3)) { model.chooseSubtitleLook() }
                }
            }
        }
        .padding(18)
        .environment(\.colorScheme, .dark)
        // The panel takes the keyboard while it's open (the player hands the same keys over too, in
        // case macOS leaves them with the film's window).
        .focusable()
        .focusEffectDisabled()
        .focused($focused)
        .onAppear { focused = true }
        .onKeyPress(keys: [.upArrow, .downArrow, .leftArrow, .rightArrow, .return, .space, .escape]) { press in
            switch press.key {
            case .upArrow: model.menuMove(rows: -1)
            case .downArrow: model.menuMove(rows: 1)
            case .leftArrow: model.menuSideways(-1)
            case .rightArrow: model.menuSideways(1)
            case .escape: model.menuOpen = false
            default: model.menuChoose()
            }
            return .handled
        }
    }

    private func column(_ title: String, @ViewBuilder rows: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 10)
                .padding(.bottom, 6)
            rows()
        }
        .frame(width: 236, alignment: .leading)
    }

    /// Rows that scroll once they're taller than `listHeight`, and follow the keyboard's place.
    @ViewBuilder private func list<Rows: View>(height: Binding<CGFloat?>, rows count: Int, @ViewBuilder rows: () -> Rows) -> some View {
        let full = height.wrappedValue ?? CGFloat(count) * 44 // measured after the first layout
        let content = rows()
        if rendering == .drawn { VStack(alignment: .leading, spacing: 2) { content } } else { // (a picture can't show what scrolls)
        ScrollViewReader { proxy in
            ScrollView(.vertical) {
                VStack(alignment: .leading, spacing: 2) { content }
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height.wrappedValue = $0 }
            }
            .scrollIndicators(full > Self.listHeight ? .automatic : .never)
            .frame(height: min(full, Self.listHeight))
            .onChange(of: model.menuCursor) { _, spot in
                guard let spot else { return }
                withAnimation(.easeOut(duration: 0.15)) { proxy.scrollTo(spot) }
            }
        }
        }
    }
}

/// How far the subtitle work has got, in Lamp. The self-test's pictures draw
/// it themselves, as they can't draw the system's progress bar.
private struct WorkProgress: View {
    let progress: Double
    @Environment(\.glassRendering) private var rendering

    var body: some View {
        switch rendering {
        case .live:
            ProgressView(value: progress).tint(Color.lamp)
        case .drawn:
            Capsule().fill(.white.opacity(0.16))
                .overlay(alignment: .leading) {
                    GeometryReader { space in
                        Capsule().fill(Color.lamp).frame(width: max(6, space.size.width * min(max(progress, 0), 1)))
                    }
                }
                .frame(height: 6)
                .padding(.vertical, 4)
        }
    }
}

/// A subtitle action in the panel: add a file, sync, make.
private struct ActionRow: View {
    let title: String
    let symbol: String
    var enabled = true
    /// The keyboard's place is on this row.
    var focused = false
    let action: () -> Void
    @State private var hovering = false
    @Environment(\.overlayPreview) private var preview

    var body: some View {
        let lit = (hovering || preview.hoveredAction == title) && enabled
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: symbol).font(.system(size: 13, weight: .semibold)).frame(width: 16).foregroundStyle(Color.lamp)
                Text(title).font(.system(size: 13.5))
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 10).padding(.vertical, 6)
            .background(RoundedRectangle(cornerRadius: 9).fill(.white.opacity(lit || focused ? 0.1 : 0)))
            .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(Color.lamp.opacity(focused ? 0.6 : 0), lineWidth: 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.45)
        .onHover { hovering = $0 }
    }
}

private struct TrackRow: View {
    let name: String
    let detail: String?
    let selected: Bool
    let enabled: Bool
    /// The keyboard's place is on this row.
    var focused = false
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(selected ? Color.lamp : .white.opacity(0.35))
                VStack(alignment: .leading, spacing: 2) {
                    Text(name).font(.system(size: 14, weight: selected ? .semibold : .regular))
                    if let detail, !detail.isEmpty {
                        Text(detail).font(.system(size: 12)).foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(RoundedRectangle(cornerRadius: 9).fill(.white.opacity((hovering && enabled) || focused ? 0.1 : 0)))
            .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(Color.lamp.opacity(focused ? 0.6 : 0), lineWidth: 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.45)
        .onHover { hovering = $0 }
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
