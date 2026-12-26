// The one quiet line at the foot of the library's sidebar about Tunnel itself (D73): an update that's
// ready, one that's out, what the last one brought, or, once, whether Tunnel may keep itself up to date.
import SwiftUI

struct SidebarNews: View {
    private let news = Updates.shared.news
    private let whatsNew = WhatsNew.shared

    var body: some View {
        Group {
            if let version = news.ready {
                NewsLine(title: "Relaunch to update", detail: version, symbol: "arrow.triangle.2.circlepath",
                         help: "Tunnel \(version) is downloaded and ready") { Updates.shared.relaunch() }
            } else if news.asking {
                UpdateQuestion()
            } else if let version = whatsNew.fresh {
                NewsLine(title: "New in \(version)", symbol: "sparkles", help: "See what this version brought", dismiss: { whatsNew.settled() }) {
                    NSApp.sendAction(#selector(AppDelegate.showWhatsNew(_:)), to: nil, from: nil)
                }
            } else if let version = news.found {
                NewsLine(title: "Tunnel \(version) is out", symbol: "arrow.down.circle",
                         help: "See what’s new, and install it") { Updates.shared.checkForUpdates() }
            }
        }
        .transition(.opacity.combined(with: .move(edge: .bottom)))
        .animation(.easeOut(duration: 0.25), value: news.ready)
        .animation(.easeOut(duration: 0.25), value: news.found)
        .animation(.easeOut(duration: 0.25), value: news.asking)
        .animation(.easeOut(duration: 0.25), value: whatsNew.fresh)
    }
}

/// One line that's a button: a symbol in Tunnel's amber, a few words, and the version at the end.
struct NewsLine: View {
    let title: String
    var detail: String?
    let symbol: String
    let help: String
    /// Waves the line away, for one that's only good to know.
    var dismiss: (() -> Void)?
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        line
            .overlay(alignment: .trailing) {
                if let dismiss {
                    Button(action: dismiss) {
                        Image(systemName: "xmark").font(.system(size: 9, weight: .bold)).foregroundStyle(.secondary)
                            .frame(width: 28, height: 28).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .padding(.trailing, 3)
                    .help("Dismiss")
                    .accessibilityLabel("Dismiss")
                }
            }
    }

    private var line: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: symbol).font(.system(size: 12, weight: .semibold)).foregroundStyle(Color.lamp)
                ViewThatFits(in: .horizontal) { // in a narrow sidebar the version goes, never the words
                    HStack(spacing: 8) {
                        Text(title).fontWeight(.medium)
                        Spacer(minLength: 4)
                        if let detail { Text(detail).foregroundStyle(.secondary).monospacedDigit() }
                    }
                    Text(title).fontWeight(.medium).frame(maxWidth: .infinity, alignment: .leading)
                }
                .lineLimit(1)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(Color.lamp.opacity(hovering ? 0.2 : 0.12), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.15), value: hovering)
        .help(help)
        .accessibilityHint(help)
    }
}

private struct UpdateQuestion: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Keep Tunnel up to date?").fontWeight(.medium)
            Text("New versions download quietly and wait for you to relaunch.")
                .font(.callout).foregroundStyle(.secondary).lineLimit(3) // (a fixedSize here pushes the whole window's content up)
            HStack(spacing: 8) {
                Button("Yes") { Updates.shared.answer(true) }.buttonStyle(SmallButton(prominent: true))
                Button("No Thanks") { Updates.shared.answer(false) }.buttonStyle(SmallButton())
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .accessibilityElement(children: .contain)
    }
}

/// A small button that looks the same whether or not the window is in front (macOS's own prominent
/// one loses its colour there, and its words with it).
private struct SmallButton: ButtonStyle {
    var prominent = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.callout.weight(.medium))
            .foregroundStyle(prominent ? Color.black.opacity(0.85) : .white)
            .padding(.horizontal, 12)
            .padding(.vertical, 4)
            .background(prominent ? Color.lamp : .white.opacity(0.12), in: Capsule())
            .opacity(configuration.isPressed ? 0.7 : 1)
            .contentShape(Capsule())
    }
}
