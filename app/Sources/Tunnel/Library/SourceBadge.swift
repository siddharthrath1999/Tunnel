// Where a film is, when it isn't on this Mac (D89): a small amber icon on its poster, with the drive's or
// the service's name once the poster opens and on its page. Plain icons of macOS's own, never a company's logo.
import SwiftUI

struct FilmSource: Equatable {
    let kind: SourceKind
    let name: String

    var symbol: String {
        switch kind {
        case .thisMac: "internaldrive.fill"
        case .drive: "externaldrive.fill"
        case .network: "externaldrive.fill.badge.wifi"
        case .cloud: CloudDrive.symbol(name) + ".fill"
        case .server: "server.rack"
        }
    }

    /// "On “Films 2026”", "In Google Drive".
    var words: String { kind == .cloud ? "In \(name)" : kind == .server ? "On the server “\(name)”" : "On “\(name)”" }
}

extension LibraryEntry {
    /// nil for a film on this Mac.
    var source: FilmSource? {
        if kind != .thisMac { return FilmSource(kind: kind, name: drive) }
        return isAway ? FilmSource(kind: .cloud, name: "iCloud Drive") : nil // (macOS can keep Documents there)
    }
}

extension LibraryShow {
    /// Where all its episodes are; nil when some are elsewhere.
    var source: FilmSource? { episodes[0].source.flatMap { here in episodes.allSatisfy { $0.source == here } ? here : nil } }
}

extension LibraryModel {
    /// For a card: a film's, or that of the show an episode's card stands for.
    func source(of entry: LibraryEntry, isShow: Bool) -> FilmSource? {
        isShow ? show(named: entry.title)?.source : entry.source
    }
}

extension EnvironmentValues {
    /// Off on a drive's own page, where every film would say the same.
    @Entry var showsSources = true
}

/// The icon in a corner of a poster or picture; `named` when there's room for the name.
struct SourceBadge: View {
    let source: FilmSource?
    var named = false
    @Environment(\.showsSources) private var shows

    var body: some View {
        if let source, named || (shows && Preferences.shared.sourceIcons) {
            HStack(spacing: 5) {
                Image(systemName: source.symbol).font(.system(size: 10, weight: .semibold)).foregroundStyle(Color.lamp)
                if named {
                    Text(source.name).font(.caption.weight(.semibold)).foregroundStyle(.white.opacity(0.92)).lineLimit(1).truncationMode(.middle)
                        .frame(maxWidth: 190).fixedSize(horizontal: true, vertical: false)
                }
            }
            .padding(.horizontal, named ? 9 : 0)
            .frame(minWidth: 24)
            .frame(height: 24)
            .background(Capsule().fill(.black.opacity(0.58)))
            .overlay(Capsule().strokeBorder(.white.opacity(0.14), lineWidth: 0.5))
            .padding(8)
            .accessibilityHidden(true) // the card says it
        }
    }
}

/// The same on a page, in the line of facts.
struct SourceText: View {
    let source: FilmSource

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: source.symbol).font(.system(size: 13)).foregroundStyle(Color.lamp)
            Text(source.name).lineLimit(1)
        }
        .help(source.words)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(source.words)
    }
}
