// The parts both player looks are built from: Liquid Glass, buttons whose
// icons move, the volume slider, the timeline with its preview picture, and
// the audio and subtitles menu.
import AppKit
import SwiftUI

extension Color {
    /// Lamp, Tunnel's one accent: progress, and the main button on a screen.
    static let lamp = Color(red: 1, green: 181 / 255, blue: 74 / 255)
}

/// The two looks the viewer can switch between (View › Player Look).
enum PlayerLook: String, CaseIterable {
    case clean, glassBar
    var name: String { self == .clean ? "Clean" : "Glass Bar" }
}

// MARK: - Glass

/// Real Liquid Glass on screen; a drawn stand-in when the self-test draws the
/// controls into a picture, which can't show the real thing.
enum GlassRendering { case live, drawn }

/// What the self-test wants drawn that a viewer would cause with the pointer.
struct OverlayPreview {
    var look: PlayerLook?
    var hover = false
    var scrubFraction: Double?
    var volumeOpen = false
    var pauseScreen = false
    var endScreen = false
    var pulse: Pulse?
    var resumeFrom: Double?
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

private struct TunnelGlass<S: Shape>: ViewModifier {
    @Environment(\.glassRendering) private var rendering
    let kind: GlassKind
    let interactive: Bool
    let tint: Color?
    let shape: S
    let enabled: Bool

    func body(content: Content) -> some View {
        switch rendering {
        case .live:
            content.glassEffect(enabled ? glass : .identity, in: shape)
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
        return glass.interactive(interactive)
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

/// Where the overlay's controls are, so clicks anywhere else reach the picture.
final class HitRegions { var rects: [CGRect] = [] }

struct HitRegionKey: PreferenceKey {
    static let defaultValue: [CGRect] = []
    static func reduce(value: inout [CGRect], nextValue: () -> [CGRect]) { value += nextValue() }
}

extension View {
    /// Marks this view as something to click while `active`.
    func clickable(_ active: Bool) -> some View {
        background {
            GeometryReader { proxy in
                Color.clear.preference(key: HitRegionKey.self, value: active ? [proxy.frame(in: .named("overlay"))] : [])
            }
        }
    }
}

/// The SwiftUI overlay over the picture: takes a click only where a control is.
final class OverlayHostingView<Content: View>: NSHostingView<Content> {
    var regions = HitRegions()

    /// Clicking a control never takes the keyboard from the picture, so Space
    /// and the arrow keys keep working.
    override var acceptsFirstResponder: Bool { false }

    override func hitTest(_ point: NSPoint) -> NSView? {
        let local = convert(point, from: superview)
        let p = isFlipped ? local : NSPoint(x: local.x, y: bounds.height - local.y)
        return regions.rects.contains { $0.contains(p) } ? super.hitTest(point) : nil
    }
}

// MARK: - Buttons

/// Shrinks a little while pressed.
struct PressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.86 : 1)
            .animation(.spring(response: 0.22, dampingFraction: 0.6), value: configuration.isPressed)
    }
}

enum Spin { case clockwise, counterClockwise }

/// A bold white icon. Over the film a glass circle rises under the pointer;
/// inside the glass bar a soft highlight does instead. Icons morph when they
/// change (play into pause) and can spin when pressed (the skip arrows).
struct ControlButton: View {
    let symbol: String
    let label: String
    var size: CGFloat = 23
    var diameter: CGFloat = 50
    var onGlass = false
    var variableValue: Double?
    var spin: Spin?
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
                .contentShape(Circle())
        }
        .buttonStyle(PressStyle())
        .foregroundStyle(.white)
        .shadow(color: .black.opacity(onGlass ? 0 : 0.6), radius: 9, y: 1)
        .background { if onGlass { Circle().fill(.white.opacity(hot ? 0.16 : 0)) } }
        .tunnelGlass(.clear, interactive: true, in: Circle(), enabled: !onGlass && hot)
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.16), value: hot)
        .help(label)
        .accessibilityLabel(label)
    }

    private var hot: Bool { hovering || preview.hover }

    @ViewBuilder private var icon: some View {
        let image = Image(systemName: symbol, variableValue: variableValue)
            .contentTransition(.symbolEffect(.replace.magic(fallback: .replace)))
        switch spin {
        case .clockwise?: image.symbolEffect(.rotate.clockwise.byLayer, options: .speed(2.5), value: presses)
        case .counterClockwise?: image.symbolEffect(.rotate.counterClockwise.byLayer, options: .speed(2.5), value: presses)
        case nil: image
        }
    }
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
            .tunnelGlass(.regular, interactive: true, tint: prominent ? .lamp : nil, in: Capsule())
            .scaleEffect(configuration.isPressed ? 0.95 : 1)
            .animation(.spring(response: 0.22, dampingFraction: 0.65), value: configuration.isPressed)
    }
}

// MARK: - Volume

/// The speaker, and a level slider that slides out of it under the pointer.
struct VolumeControl: View {
    @Bindable var model: PlayerModel
    var onGlass = false
    @State private var open = false
    @Environment(\.overlayPreview) private var preview

    var body: some View {
        let showing = open || preview.volumeOpen
        HStack(spacing: 0) {
            ControlButton(symbol: model.muted ? "speaker.slash.fill" : "speaker.wave.3.fill",
                          label: model.muted ? "Turn sound on" : "Mute", onGlass: onGlass || showing,
                          variableValue: model.muted ? nil : Double(model.volume)) {
                model.setMuted(!model.muted)
            }
            if showing {
                LevelSlider(value: Double(model.muted ? 0 : model.volume)) { model.setVolume(Float($0)) }
                    .frame(width: 96)
                    .padding(.trailing, 14)
                    .transition(.move(edge: .leading).combined(with: .opacity))
            }
        }
        .tunnelGlass(.clear, in: Capsule(), enabled: showing && !onGlass)
        .onHover { hovering in withAnimation(.spring(response: 0.32, dampingFraction: 0.86)) { open = hovering } }
    }
}

/// A slim level: white for what's set, thicker under the pointer.
struct LevelSlider: View {
    let value: Double
    let onChange: (Double) -> Void
    @State private var hovering = false

    var body: some View {
        GeometryReader { proxy in
            let width = max(1, proxy.size.width)
            ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(0.28))
                Capsule().fill(.white).frame(width: max(5, width * min(1, max(0, value))))
            }
            .frame(height: hovering ? 7 : 5)
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { onChange(min(1, max(0, $0.location.x / width))) })
            .onHover { hovering = $0 }
            .animation(.easeOut(duration: 0.15), value: hovering)
        }
        .frame(height: 26)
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
    @Bindable var model: PlayerModel
    /// How far above the timeline the preview floats (more inside the glass bar, to clear it).
    var bubbleLift: CGFloat = 8
    @State private var hoverX: CGFloat?
    @Environment(\.overlayPreview) private var preview

    var body: some View {
        GeometryReader { proxy in
            let width = max(1, proxy.size.width)
            let shown = model.scrubbing ?? model.seekTarget ?? model.time
            let fraction = model.duration > 0 ? min(1, max(0, shown / model.duration)) : 0
            let pointer = hoverX ?? preview.scrubFraction.map { CGFloat($0) * width }
            let active = pointer != nil || model.scrubbing != nil
            let thick: CGFloat = active ? 10 : 6
            ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(0.3)).frame(height: thick)
                if let pointer {
                    Capsule().fill(.white.opacity(0.42)).frame(width: min(width, max(0, pointer)), height: thick)
                }
                Capsule().fill(Color.lamp)
                    .frame(width: max(thick, width * fraction), height: thick)
                    .shadow(color: Color.lamp.opacity(active ? 0.6 : 0.35), radius: active ? 9 : 5)
                Circle().fill(.white)
                    .frame(width: 18, height: 18)
                    .shadow(color: .black.opacity(0.35), radius: 3)
                    .scaleEffect(active ? 1 : 0.3)
                    .opacity(active ? 1 : 0)
                    .offset(x: width * fraction - 9)
            }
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
                    let size = PreviewBubble.size(picture: model.previewImage != nil)
                    PreviewBubble(model: model, time: Double(min(1, max(0, pointer / width))) * model.duration)
                        .offset(x: min(max(0, pointer - size.width / 2), width - size.width),
                                y: -size.height - bubbleLift)
                        .allowsHitTesting(false)
                        .transition(.opacity.combined(with: .scale(scale: 0.92, anchor: .bottom)))
                }
            }
            .animation(.spring(response: 0.26, dampingFraction: 0.82), value: active)
            .accessibilityElement()
            .accessibilityLabel("Playback position")
            .accessibilityValue("\(timeText(shown)) of \(timeText(model.duration))")
            .accessibilityAdjustableAction { direction in model.skip(direction == .increment ? 10 : -10) }
        }
        .frame(height: 28)
    }
}

/// The picture and time under the pointer, floating over the timeline in
/// glass; just the time for films without preview pictures.
struct PreviewBubble: View {
    @Bindable var model: PlayerModel
    let time: Double

    static func size(picture: Bool) -> CGSize { picture ? CGSize(width: 212, height: 150) : CGSize(width: 86, height: 34) }

    var body: some View {
        let picture = model.previewImage
        let size = Self.size(picture: picture != nil)
        VStack(spacing: 6) {
            if let picture {
                Image(decorative: picture, scale: 1)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(width: 200, height: 112)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
            }
            Text(timeText(time))
                .font(.system(size: 13, weight: .semibold).monospacedDigit())
                .foregroundStyle(.white)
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

// MARK: - Audio and subtitles

/// Audio and subtitles side by side: the choice marked in Lamp, what each
/// track is underneath its name.
struct TrackMenu: View {
    @Bindable var model: PlayerModel

    var body: some View {
        HStack(alignment: .top, spacing: 22) {
            column("Audio") {
                if model.audioTracks.isEmpty {
                    Text("No sound in this film").font(.system(size: 13)).foregroundStyle(.secondary).padding(.horizontal, 10)
                }
                ForEach(model.audioTracks) { track in
                    TrackRow(name: track.name, detail: track.detail, selected: model.selectedAudio == track.id,
                             enabled: track.enabled) { model.selectAudio(track.id) }
                }
            }
            Rectangle().fill(.white.opacity(0.12)).frame(width: 1).padding(.vertical, 4)
            column("Subtitles") {
                TrackRow(name: "Off", detail: nil, selected: model.selectedSubtitle == nil, enabled: true) {
                    model.selectSubtitle(nil)
                }
                ForEach(model.subtitleTracks) { track in
                    TrackRow(name: track.name, detail: track.detail, selected: model.selectedSubtitle == track.id,
                             enabled: track.enabled) { model.selectSubtitle(track.id) }
                }
            }
        }
        .padding(18)
        .environment(\.colorScheme, .dark)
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
}

private struct TrackRow: View {
    let name: String
    let detail: String?
    let selected: Bool
    let enabled: Bool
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
            .background(RoundedRectangle(cornerRadius: 9).fill(.white.opacity(hovering && enabled ? 0.1 : 0)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.45)
        .onHover { hovering = $0 }
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
