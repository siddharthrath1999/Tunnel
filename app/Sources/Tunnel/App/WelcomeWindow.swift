// Shown when no film is open: drop one here or choose one, or carry on with
// a film left part-way through. The library comes next and will take this
// window's place.
import AppKit
import SwiftUI

/// A film left part-way through, for "Continue watching".
struct RecentFilm: Identifiable {
    let url: URL
    let title: String
    let detail: String?
    let time: Double
    let duration: Double
    var id: URL { url }

    /// The recent films Tunnel remembers a place for, newest first.
    @MainActor static func all() -> [RecentFilm] {
        NSDocumentController.shared.recentDocumentURLs.prefix(12).compactMap { url in
            guard FileManager.default.fileExists(atPath: url.path), let place = ViewerMemory.place(for: url) else { return nil }
            let (title, detail) = PlayerModel.titles(for: url)
            return RecentFilm(url: url, title: title, detail: detail, time: place.time, duration: place.duration)
        }
        .prefix(4).map { $0 }
    }

    /// "1 h 41 min left".
    var left: String {
        let minutes = max(1, Int(((duration - time) / 60).rounded()))
        return minutes >= 60 ? "\(minutes / 60) h \(minutes % 60) min left" : "\(minutes) min left"
    }
}

@MainActor
final class WelcomeWindowController: NSWindowController {
    init(open: @escaping () -> Void, play: @escaping (URL) -> Void, drop: @escaping ([URL]) -> Void) {
        let recent = RecentFilm.all()
        let size = NSSize(width: 580, height: recent.isEmpty ? 440 : 402 + CGFloat(recent.count) * 62)
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: size),
                              styleMask: [.titled, .closable, .miniaturizable, .fullSizeContentView],
                              backing: .buffered, defer: false)
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isMovableByWindowBackground = true
        window.backgroundColor = NSColor(red: 9 / 255, green: 9 / 255, blue: 11 / 255, alpha: 1)
        window.appearance = NSAppearance(named: .darkAqua)
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: WelcomeView(recent: recent, open: open, play: play, drop: drop))
        window.center()
        super.init(window: window)
    }

    required init?(coder: NSCoder) { fatalError("not used") }
}

struct WelcomeView: View {
    let recent: [RecentFilm]
    let open: () -> Void
    let play: (URL) -> Void
    let drop: ([URL]) -> Void
    @State private var targeted = false
    @Environment(\.glassRendering) private var rendering

    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: 14) {
                TunnelMark()
                    .frame(width: 116, height: 84)
                Text("Tunnel")
                    .font(.system(size: 42, weight: .bold))
                    .tracking(-1)
                Text("Drop a film or an episode here, or open one.")
                    .font(.system(size: 15))
                    .foregroundStyle(.white.opacity(0.72))
                Button(action: open) { Label("Open…", systemImage: "play.rectangle.fill") }
                    .buttonStyle(PillButtonStyle(prominent: true))
                    .keyboardShortcut("o")
                    .padding(.top, 6)
            }
            .padding(.top, 54)
            if !recent.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Continue watching")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.6))
                        .padding(.horizontal, 12)
                        .padding(.bottom, 4)
                    ForEach(recent) { film in RecentRow(film: film) { play(film.url) } }
                }
                .padding(12)
                .tunnelGlass(.regular, in: RoundedRectangle(cornerRadius: 22))
                .padding(.horizontal, 30)
                .padding(.top, 30)
            }
            Spacer(minLength: 0)
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            // A warm light behind the mark, as if from the end of the tunnel.
            RadialGradient(colors: [Color.lamp.opacity(0.2), Color.lamp.opacity(0.05), .clear],
                           center: UnitPoint(x: 0.5, y: 0.16), startRadius: 0, endRadius: 360)
        }
        .overlay {
            RoundedRectangle(cornerRadius: 16)
                .strokeBorder(Color.lamp, style: StrokeStyle(lineWidth: 2, dash: [7, 5]))
                .padding(12)
                .opacity(targeted ? 1 : 0)
        }
        .modifier(DropTarget(enabled: rendering == .live, drop: drop, targeted: $targeted))
        .environment(\.colorScheme, .dark)
    }
}

/// Films dropped on the window play. (Left out when the self-test draws the
/// window: drop targets can't be drawn into a picture.)
private struct DropTarget: ViewModifier {
    let enabled: Bool
    let drop: ([URL]) -> Void
    @Binding var targeted: Bool

    func body(content: Content) -> some View {
        if enabled {
            content.dropDestination(for: URL.self) { urls, _ in
                drop(urls)
                return !urls.isEmpty
            } isTargeted: { targeted = $0 }
        } else {
            content
        }
    }
}

/// One film in "Continue watching": its title, how far in, and the time left.
private struct RecentRow: View {
    let film: RecentFilm
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: "play.fill")
                    .font(.system(size: 15, weight: .semibold))
                    .frame(width: 36, height: 36)
                    .background(Circle().fill(.white.opacity(hovering ? 0.22 : 0.1)))
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 8) {
                        Text(film.title).font(.system(size: 15, weight: .semibold)).lineLimit(1)
                        if let detail = film.detail {
                            Text(detail).font(.system(size: 13)).foregroundStyle(.white.opacity(0.6)).lineLimit(1)
                        }
                        Spacer(minLength: 8)
                        Text(film.left).font(.system(size: 13).monospacedDigit()).foregroundStyle(.white.opacity(0.6))
                    }
                    GeometryReader { proxy in
                        ZStack(alignment: .leading) {
                            Capsule().fill(.white.opacity(0.18))
                            Capsule().fill(Color.lamp).frame(width: max(4, proxy.size.width * min(1, film.time / max(1, film.duration))))
                        }
                    }
                    .frame(height: 4)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(RoundedRectangle(cornerRadius: 14).fill(.white.opacity(hovering ? 0.08 : 0)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .accessibilityLabel("\(film.title), \(film.left)")
    }
}

/// The mark: screens nested like a tunnel, leading to a warm light.
struct TunnelMark: View {
    var body: some View {
        GeometryReader { geometry in
            let w = geometry.size.width, h = geometry.size.height
            ZStack {
                ForEach(0..<4) { i in
                    let inset = CGFloat(i) * 0.12
                    RoundedRectangle(cornerRadius: h * (0.23 - CGFloat(i) * 0.04))
                        .strokeBorder(.white.opacity(0.28 + Double(i) * 0.16), lineWidth: 1.6)
                        .frame(width: w * (1 - inset * 2), height: h * (1 - inset * 2.1))
                }
                Circle()
                    .fill(RadialGradient(colors: [Color(red: 1, green: 0.9, blue: 0.7), Color.lamp.opacity(0.9), Color.lamp.opacity(0)],
                                         center: .center, startRadius: 0, endRadius: h * 0.24))
                    .frame(width: h * 0.48, height: h * 0.48)
                RoundedRectangle(cornerRadius: 3)
                    .fill(Color(red: 1, green: 0.83, blue: 0.54))
                    .frame(width: w * 0.15, height: h * 0.13)
            }
            .frame(width: w, height: h)
        }
    }
}
