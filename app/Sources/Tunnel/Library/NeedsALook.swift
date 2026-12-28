// "Needs a Look" (decision D102): the films and shows nobody online clearly knew by their names, on one page, each
// with Tunnel's best guess. One click says yes, for a whole show at once; another looks it up by hand; a third
// leaves it as it is. What's answered stays on the page until the viewer leaves it, so a slip is taken back at once.
import SwiftUI

/// One film or show Tunnel couldn't place, with all its files here.
struct Unplaced: Identifiable, Equatable {
    /// What it's looked up as (`TMDB.Lookup.key`): one answer is for all its files.
    let id: String
    let entries: [LibraryEntry]
    let guesses: [TMDB.Candidate]

    var entry: LibraryEntry { entries[0] }
    var isShow: Bool { entry.episode != nil }
    /// What its files call it.
    var name: String { entry.lookup.title }

    /// Those with a guess first, then by name.
    static func comesFirst(_ a: Unplaced, _ b: Unplaced) -> Bool {
        if a.guesses.isEmpty != b.guesses.isEmpty { return b.guesses.isEmpty }
        let order = a.name.localizedStandardCompare(b.name)
        return order == .orderedSame ? a.id < b.id : order == .orderedAscending
    }

    /// Those of a library, from its entries.
    static func all(in entries: [LibraryEntry]) -> [Unplaced] {
        Dictionary(grouping: entries.filter(\.needsALook)) { $0.lookup.key }.map { key, items in
            let items = items.sorted { a, b in
                if let a = a.episode, let b = b.episode { return a.place < b.place }
                return (a.connected ? 0 : 1, a.id) < (b.connected ? 0 : 1, b.id)
            }
            return Unplaced(id: key, entries: items, guesses: items[0].guesses ?? [])
        }
        .sorted(by: comesFirst)
    }

    /// What the viewer said about it since they opened the page.
    struct Answer: Equatable {
        enum Kind: Equatable { case asking, failed, placed(String), left }
        let item: Unplaced
        var kind: Kind
    }
}

extension TMDB.Candidate {
    /// "Se7en (1995)".
    var titled: String { year.map { "\(title) (\($0))" } ?? title }
}

struct NeedsALookView: View {
    @Bindable var model: LibraryModel
    @State private var width: CGFloat = 900

    var body: some View {
        let rows = model.lookRows
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Needs a Look").font(.pageTitle).accessibilityAddTraits(.isHeader)
                    if !rows.isEmpty {
                        Text(model.needsALook.isEmpty ? "That’s all of them." : "Tunnel couldn’t tell what these are by their names. Say yes to its guess, or show it the right one.")
                            .font(.title3).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                }
                .id(pageTop)
                if rows.isEmpty { nothing }
                LazyVStack(spacing: 14) {
                    ForEach(rows) { item in LookRow(model: model, item: item, width: width) }
                }
                if !rows.isEmpty { foot }
            }
            .padding([.horizontal, .bottom], ShelfSize.margin)
            .padding(.top, 14)
            .frame(maxWidth: 1180, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollEdgeEffectStyle(.soft, for: .top)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .arrives()
        .keyboardPage(model) { rows.map { stops($0) } + [together.map { [$0.stop] } ?? []] }
    }

    private func stops(_ item: Unplaced) -> [Stop] {
        switch model.answers[item.id]?.kind {
        case .asking: []
        case .placed, .left: [Stop(id: "look-undo-\(item.id)", row: item.id) { model.takeBack([item]) }]
        case nil, .failed:
            [item.guesses.first.map { guess in Stop(id: "look-yes-\(item.id)", row: item.id) { model.sayYes(item, to: guess) } },
             Stop(id: "look-other-\(item.id)", row: item.id) { model.fixing = item.entry },
             Stop(id: "look-leave-\(item.id)", row: item.id) { model.leave([item]) }].compactMap { $0 }
        }
    }

    private var nothing: some View {
        VStack(spacing: 14) {
            Image(systemName: "checkmark.circle").font(.system(size: 44, weight: .light)).foregroundStyle(Color.lamp)
            Text("Everything is in its place").font(.title2.weight(.semibold))
            Text("When Tunnel can’t tell what a film or show is, it waits for you here.").font(.body).foregroundStyle(.secondary)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 90)
        .accessibilityElement(children: .combine)
    }

    /// What can be done with all that's left at once: leave it (home videos have no posters), or take that back.
    private var together: (words: String, help: String, stop: Stop)? {
        let left = model.leftTogether, open = model.needsALook.filter { model.answers[$0.id] == nil }
        if left.count > 1 { return ("Take That Back", "Puts those \(left.count) on the list again", Stop(id: "look-all") { model.takeBack(left) }) }
        guard open.count > 1 else { return nil }
        return ("Leave the Other \(open.count) as They Are", "They keep their names and a picture of their own, and Tunnel won’t look them up again", Stop(id: "look-all") { model.leave(open) })
    }

    private var foot: some View {
        VStack(alignment: .leading, spacing: 18) {
            if let together {
                Button(together.words) { together.stop.act() }
                    .buttonStyle(PillButtonStyle(small: true)).ring("look-all", in: Capsule()).id("look-all").help(together.help)
            }
            TMDBCredit(withBackups: false)
        }
        .padding(.top, 6)
    }
}

/// One title: the guess and its poster, what its files are, and the three answers.
private struct LookRow: View {
    let model: LibraryModel
    let item: Unplaced
    let width: CGFloat

    var body: some View {
        let kind = model.answers[item.id]?.kind
        HStack(alignment: .top, spacing: 20) {
            poster(kind).frame(width: 100, height: 150).clipShape(RoundedRectangle(cornerRadius: 10))
                .shadow(color: .black.opacity(0.35), radius: 8, y: 3)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 5) {
                Text(files).font(.callout).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle).help(item.entry.path)
                headline(kind).font(.title3.weight(.semibold)).lineLimit(2)
                Text(story(kind)).font(.body).foregroundStyle(.white.opacity(0.72)).lineLimit(2)
                Spacer(minLength: 8)
                answers(kind)
            }
            .frame(maxWidth: .infinity, minHeight: 150, alignment: .leading)
            if width > 880 { // a picture from the film itself tells at a glance
                CardPicture(model: model, entry: item.entry).frame(width: 232, height: 130.5).clipShape(RoundedRectangle(cornerRadius: 10)).accessibilityHidden(true)
            }
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 18).fill(.white.opacity(0.055)))
        .animation(.easeOut(duration: 0.25), value: kind)
    }

    private var guess: TMDB.Candidate? { item.guesses.first }

    @ViewBuilder private func poster(_ kind: Unplaced.Answer.Kind?) -> some View {
        if kind.map({ $0 != .asking && $0 != .failed }) == true, let entry = model.entry(item.entry.id) {
            PosterFace(model: model, entry: entry, reads: true)
        } else {
            GuessPoster(path: guess?.posterPath, symbol: guess == nil ? "questionmark" : item.isShow ? "tv" : "film")
        }
    }

    /// "Seven (1995).mkv · On “Films 2026”", or "“Planet Erth” · 11 episodes · In Google Drive".
    private var files: String {
        let count = item.entries.count
        let what = item.isShow ? "“\(item.name)” · \(count) episode\(count == 1 ? "" : "s")"
            : count == 1 ? item.entry.url.lastPathComponent : "“\(item.name)” · \(count) files"
        return what + " · " + FilmSource(kind: item.entry.kind, name: item.entry.drive).words
    }

    private func headline(_ kind: Unplaced.Answer.Kind?) -> Text {
        switch kind {
        case .placed(let title): Text(title)
        case .left: Text(item.name)
        default: Text(guess.map { "Is it \($0.titled)?" } ?? "“\(item.name)”")
        }
    }

    private func story(_ kind: Unplaced.Answer.Kind?) -> String {
        switch kind {
        case .left: "It keeps its own name and picture."
        case .placed: model.entry(item.entry.id).flatMap { item.isShow ? $0.showPlot : $0.plot } ?? ""
        default: guess.map(\.overview) ?? "Tunnel has no good guess. Look it up under another name, or leave it as it is."
        }
    }

    @ViewBuilder private func answers(_ kind: Unplaced.Answer.Kind?) -> some View {
        switch kind {
        case .asking:
            HStack(spacing: 10) { ProgressView().controlSize(.small); Text("One moment…").foregroundStyle(.secondary) }.frame(height: 34)
        case .placed, .left:
            HStack(spacing: 12) {
                Label(kind == .left ? "Left as it is" : "In its place", systemImage: "checkmark.circle.fill").symbolRenderingMode(.monochrome)
                    .foregroundStyle(kind == .left ? AnyShapeStyle(.secondary) : AnyShapeStyle(Color.lamp)).font(.body.weight(.semibold))
                Button("Undo") { model.takeBack([item]) }
                    .buttonStyle(PillButtonStyle(small: true)).ring("look-undo-\(item.id)", in: Capsule()).accessibilityLabel("Undo, \(item.name)")
            }
        case nil, .failed:
            VStack(alignment: .leading, spacing: 8) {
                if kind == .failed { Text("TMDB can’t be reached. Is this Mac online?").font(.callout).foregroundStyle(Color.lamp) }
                ViewThatFits(in: .horizontal) { buttons(short: false); buttons(short: true) }
            }
        }
    }

    private func buttons(short: Bool) -> some View {
        HStack(spacing: 10) {
            if let guess {
                Button { model.sayYes(item, to: guess) } label: {
                    HStack(spacing: 7) {
                        Image(systemName: "checkmark").fontWeight(.bold).foregroundStyle(Color.lamp)
                        Text(short ? "Yes" : item.isShow && item.entries.count > 1 ? "Yes, All \(item.entries.count) Episodes" : "Yes, That’s It")
                    }
                }
                .buttonStyle(PillButtonStyle(small: true)).ring("look-yes-\(item.id)", in: Capsule())
                .accessibilityLabel("Yes, \(item.name) is \(guess.titled)")
            }
            Button(guess == nil ? "Look It Up…" : short ? "Other…" : "Something Else…") { model.fixing = item.entry }
                .buttonStyle(PillButtonStyle(small: true)).ring("look-other-\(item.id)", in: Capsule())
                .accessibilityLabel("Look up \(item.name)")
            Button("Leave It") { model.leave([item]) }
                .buttonStyle(PillButtonStyle(small: true)).ring("look-leave-\(item.id)", in: Capsule())
                .help("Keeps its own name and a picture from it")
                .accessibilityLabel("Leave \(item.name) as it is")
        }
        .fixedSize()
    }
}

/// A guess's poster, straight from TMDB: it's only kept once the viewer says yes.
private struct GuessPoster: View {
    let path: String?
    let symbol: String
    @State private var poster: NSImage?
    private static let seen = NSCache<NSString, NSImage>()

    init(path: String?, symbol: String) {
        (self.path, self.symbol) = (path, symbol)
        _poster = State(initialValue: path.flatMap { Self.seen.object(forKey: $0 as NSString) })
    }

    var body: some View {
        LinearGradient(colors: [Color(white: 0.2), Color(white: 0.12)], startPoint: .top, endPoint: .bottom)
            .overlay {
                if let poster { Image(nsImage: poster).resizable().aspectRatio(contentMode: .fill).transition(.opacity) } else {
                    Image(systemName: symbol).font(.system(size: 30, weight: .light)).foregroundStyle(.white.opacity(0.3))
                }
            }
            .clipped()
            .task(id: path) {
                guard poster == nil, let path, let data = try? await TMDB.image(path, width: "w342"), let image = NSImage(data: data) else { return }
                Self.seen.setObject(image, forKey: path as NSString)
                withAnimation(.easeOut(duration: 0.25)) { poster = image }
            }
    }
}
