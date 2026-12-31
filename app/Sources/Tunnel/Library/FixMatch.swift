// "Fix the Match…" (decision D63): when a film or show got the wrong poster and story, the viewer
// looks up the right one and clicks it. The choice stays for good; "Match Automatically" takes it
// back, and "Use No Match" leaves the film as its file has it.
import SwiftUI

/// On a film's or a show's page, beneath where it is: quiet, as it's rarely needed.
struct FixMatchButton: View {
    let model: LibraryModel
    let entry: LibraryEntry

    var body: some View {
        if model.tmdbAvailable {
            Button("Fix the Match…") { model.fixing = entry }
                .buttonStyle(QuietWords())
                .help("Wrong poster or story? Choose the right \(entry.episode == nil ? "film" : "show").")
        }
    }
}

/// A few quiet words that can be clicked, for what's rarely needed: grey, and white under the pointer. (macOS's own
/// `.link` is bright blue, the only blue there would be in Tunnel.)
struct QuietWords: ButtonStyle {
    private struct Words: View {
        let configuration: Configuration
        @State private var isOver = false

        var body: some View {
            configuration.label.foregroundStyle(.white.opacity(configuration.isPressed ? 0.5 : isOver ? 1 : 0.68))
                .contentShape(.rect)
                .onHover { isOver = $0 }
        }
    }

    func makeBody(configuration: Configuration) -> some View { Words(configuration: configuration) }
}

struct FixMatchView: View {
    @Bindable var model: LibraryModel
    let entry: LibraryEntry
    @State private var text: String
    @State private var results: [TMDB.Candidate] = []
    @State private var searching = false
    /// Nothing was found, or TMDB couldn't be reached.
    @State private var note: String?
    /// The choice being put in place: its number, 0 for none, -1 for automatic.
    @State private var choosing: Int?
    @FocusState private var typing: Bool

    init(model: LibraryModel, entry: LibraryEntry) {
        self.model = model
        self.entry = entry
        _text = State(initialValue: entry.lookup.title)
    }

    private var isShow: Bool { entry.episode != nil }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 5) {
                Text("Fix the Match").font(.title2.weight(.semibold))
                Text(isShow ? "Which show is “\(entry.lookup.title)”?" : "Which film is “\(entry.url.lastPathComponent)”?")
                    .font(.body).foregroundStyle(.secondary).lineLimit(2).truncationMode(.middle)
            }
            if model.tmdbOn { search } else { switchOn }
            footer
        }
        .padding(24)
        .frame(width: 600, height: model.tmdbOn ? 600 : 270, alignment: .top)
        .disabled(choosing != nil)
    }

    // MARK: Looking up

    @ViewBuilder private var search: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
            TextField("Title, and the year if you know it", text: $text)
                .textFieldStyle(.plain).font(.title3).focused($typing)
                .accessibilityLabel("Title to look up")
            if searching { ProgressView().controlSize(.small) }
        }
        .padding(.horizontal, 12).padding(.vertical, 9)
        .background(RoundedRectangle(cornerRadius: 10).fill(.white.opacity(0.07)))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(.white.opacity(0.12)))
        .onAppear { typing = true }
        .task(id: text) { await look() }

        ScrollView {
            if let note {
                Text(note).foregroundStyle(.secondary).frame(maxWidth: .infinity).padding(.top, 60).multilineTextAlignment(.center)
            }
            LazyVStack(spacing: 4) {
                ForEach(results) { candidate in
                    CandidateRow(candidate: candidate, isCurrent: entry.match != .none && candidate.id == entry.tmdbID, busy: choosing == candidate.id) {
                        choose(.chosen(candidate.id))
                    }
                }
            }
        }
        .frame(maxHeight: .infinity)
    }

    /// Looks up what's typed, once the typing rests.
    private func look() async {
        let wanted = text.trimmingCharacters(in: .whitespaces)
        if !results.isEmpty || note != nil { try? await Task.sleep(for: .milliseconds(350)) }
        guard !Task.isCancelled else { return }
        guard !wanted.isEmpty else { (results, note, searching) = ([], nil, false); return }
        searching = true
        do {
            let found = try await TMDB.search(isShow ? .tv : .movie, wanted)
            guard !Task.isCancelled else { return }
            // (Nothing under its own name: what Tunnel guessed is a beginning.)
            results = found.isEmpty && wanted == entry.lookup.title ? entry.guesses ?? [] : found
            note = results.isEmpty ? "TMDB knows no \(isShow ? "show" : "film") called “\(wanted)”.\nTry its original title, or fewer words." : nil
        } catch {
            guard !Task.isCancelled else { return }
            (results, note) = ([], "TMDB can’t be reached. Is this Mac online?")
        }
        searching = false
    }

    private func choose(_ match: TMDB.Match) {
        choosing = switch match { case .automatic: -1; case .chosen(let id): id; case .none: 0 }
        Task {
            let done = await model.setMatch(entry, match)
            choosing = nil
            if done { model.fixing = nil } else { (results, note) = ([], "TMDB can’t be reached. Is this Mac online?") }
        }
    }

    // MARK: The rest

    private var switchOn: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Looking things up online is switched off. Switched on, it fills in posters and stories for your whole library, and Tunnel sends only titles and years.")
                .fixedSize(horizontal: false, vertical: true)
            Toggle("Fetch posters and details online", isOn: $model.tmdbOn).toggleStyle(.switch)
        }
        .frame(maxHeight: .infinity, alignment: .top)
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: 14) {
            if hasOwnPoster {
                Text(entry.chosenArt[.poster] != nil ? "The poster you chose stays." : "The poster in this \(isShow ? "show" : "film")’s folder stays, as your own pictures always come first.")
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            TMDBCredit(withBackups: false)
            HStack {
                if entry.match != .automatic {
                    Button("Match Automatically") { choose(.automatic) }.help("Forgets your choice")
                }
                if entry.match != .none {
                    Button("Use No Match") { choose(.none) }.help("Only what the file itself says, and a picture from it")
                }
                Spacer()
                Button("Cancel") { model.fixing = nil }.keyboardShortcut(.cancelAction)
            }
        }
    }

    private var hasOwnPoster: Bool {
        (isShow ? entry.showPoster : entry.poster).map { !$0.path.hasPrefix(TMDB.pictures.path) } ?? false
    }
}

/// One answer: its poster, title, year and how its story begins.
private struct CandidateRow: View {
    let candidate: TMDB.Candidate
    let isCurrent: Bool
    let busy: Bool
    let choose: () -> Void
    @State private var poster: NSImage?
    @State private var hovering = false

    var body: some View {
        Button(action: choose) {
            HStack(alignment: .top, spacing: 14) {
                RoundedRectangle(cornerRadius: 6).fill(.white.opacity(0.08))
                    .overlay {
                        if let poster { Image(nsImage: poster).resizable().aspectRatio(contentMode: .fill) } else {
                            Image(systemName: "film").foregroundStyle(.tertiary)
                        }
                    }
                    .frame(width: 60, height: 90)
                    .clipShape(RoundedRectangle(cornerRadius: 6))
                VStack(alignment: .leading, spacing: 3) {
                    Text(candidate.title).font(.headline).lineLimit(2)
                    Text(candidate.year.map(String.init) ?? "Year unknown").font(.callout).foregroundStyle(.secondary)
                    Text(candidate.overview).font(.callout).foregroundStyle(.secondary).lineLimit(2).padding(.top, 2)
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                Group {
                    if busy { ProgressView().controlSize(.small) } else if isCurrent {
                        Image(systemName: "checkmark").font(.body.weight(.bold)).foregroundStyle(Color.lamp)
                    }
                }
                .frame(width: 22, height: 90)
            }
            .padding(8)
            .background(RoundedRectangle(cornerRadius: 10).fill(.white.opacity(hovering ? 0.09 : 0)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([candidate.title, candidate.year.map(String.init) ?? "year unknown", isCurrent ? "used now" : nil]
            .compactMap { $0 }.joined(separator: ", "))
        .accessibilityHint(candidate.overview)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { choose() }
        .task(id: candidate.posterPath) {
            guard poster == nil, let path = candidate.posterPath, let data = try? await TMDB.image(path, width: "w185") else { return }
            poster = NSImage(data: data)
        }
    }
}
