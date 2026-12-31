// The pause screen (D85): after a while paused and untouched, the picture dims and says what's on. The
// title as its own posters write it, a line of facts, the story and who's in it, as far as the library
// knows them; a film it doesn't know has its name and the time. A small window shows less, never smaller
// than can be read.
import SwiftUI

/// What the library knows about the film that's open, for the pause screen.
struct FilmStory: Equatable {
    var title: String
    /// An episode's number and name: "S1 · E2  Low Tide".
    var episode: String?
    /// "2024", "Science Fiction, Adventure", "PG-13": those there are.
    var facts: [String] = []
    var plot: String?
    /// The first few of the cast.
    var cast: [Credit] = []
    /// The title's own artwork and the photos, read from disk once the film is open.
    var lettering: NSImage?
    var photos: [String: NSImage] = [:]

    static let mostPeople = 5

    init(title: String, episode: String? = nil, facts: [String] = [], plot: String? = nil, cast: [Credit] = []) {
        (self.title, self.episode, self.facts, self.plot, self.cast) = (title, episode, facts, plot, cast)
    }

    init(_ entry: LibraryEntry) {
        let isEpisode = entry.episode != nil
        self.init(title: entry.title, episode: isEpisode ? entry.detail : nil,
                  facts: [entry.year.map(String.init), entry.genres.isEmpty ? nil : entry.genres.prefix(2).joined(separator: ", "),
                          OpeningFacts.rating(entry.certification)].compactMap { $0 },
                  plot: entry.plot ?? entry.showPlot,
                  cast: Array(entry.info.cast.prefix(Self.mostPeople)))
    }

    /// Its pictures, read off the main thread.
    @MainActor mutating func readPictures(of entry: LibraryEntry, from pictures: CardPictures) async {
        lettering = await pictures.logo(entry.artKey, from: entry.info.logo)
        for person in cast { photos[person.id] = await pictures.art("person-" + person.id, from: person.picture, longestSide: 280) }
    }
}

/// While a film is on a TV, the window says so the way the pause screen says what's on, with its controls below.
struct TVPage: View {
    let model: PlayerModel
    var story: FilmStory?

    var body: some View {
        ZStack {
            Color.black.opacity(0.55).ignoresSafeArea()
                .contentShape(Rectangle())
                .onTapGesture(count: 2) { model.toggleFullScreen() }
            PauseScreen(model: model, story: story, onTV: true)
        }
    }
}

struct PauseScreen: View {
    @Bindable var model: PlayerModel
    /// Set to draw one in a picture (the self-test's).
    var story: FilmStory?
    /// It's on a TV: where it plays instead of the time, which the controls under it say.
    var onTV = false
    @State private var shown = false

    var body: some View {
        let story = story ?? model.story ?? FilmStory(title: model.title, episode: model.detail)
        GeometryReader { window in
            // Sized to the window: a big screen is watched from further away.
            let size = min(1.5, max(0.62, min(window.size.width / 1280, window.size.height / 720)))
            let roomy = window.size.height >= 420
            ZStack(alignment: .leading) {
                LinearGradient(stops: [.init(color: .black.opacity(0.88), location: 0), .init(color: .black.opacity(0.74), location: 0.42),
                                       .init(color: .black.opacity(0.34), location: 0.78), .init(color: .black.opacity(0.26), location: 1)],
                               startPoint: .leading, endPoint: .trailing)
                    .padding(.top, -window.safeAreaInsets.top) // up to the window's very edge, under its title bar
                VStack(alignment: .leading, spacing: 0) {
                    words(story, size: size, roomy: roomy)
                    if roomy, !onTV, !story.cast.isEmpty { Cast(story: story, size: size).padding(.top, 30 * size).modifier(Arrives(shown: shown, order: 3)) }
                }
                .foregroundStyle(.white)
                .padding(.leading, max(30, window.size.width * 0.056))
                .padding(.trailing, 30)
                .padding(.bottom, onTV ? min(150, window.size.height * 0.32) : 0) // (clear of the controls)
            }
            .frame(width: window.size.width, height: window.size.height)
        }
        .allowsHitTesting(onTV)
        .onAppear { shown = true }
    }

    @ViewBuilder private func words(_ story: FilmStory, size: CGFloat, roomy: Bool) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 9 * size) {
                Image(systemName: onTV ? "tv" : "pause.fill").font(.system(size: (onTV ? 15 : 12) * size, weight: .bold)).foregroundStyle(Color.lamp)
                Text(onTV ? "ON YOUR TV" : "PAUSED").font(.system(size: max(11, 13 * size), weight: .semibold)).tracking(2.5 * size).foregroundStyle(.white.opacity(0.7))
            }
            .padding(.bottom, 16 * size)
            Group {
                if let art = story.lettering {
                    let shape = art.size.width / max(1, art.size.height)
                    let width = min((30_000 * shape).squareRoot(), 440, 150 * shape) * size // long and tall ones take the same room
                    Image(nsImage: art).resizable().aspectRatio(contentMode: .fit)
                        .frame(width: width, height: width / shape, alignment: .leading)
                        .shadow(color: .black.opacity(0.5), radius: 12, y: 3)
                        .accessibilityLabel(story.title)
                } else {
                    Text(story.title).font(.system(size: 48 * size, weight: .bold)).lineLimit(2).minimumScaleFactor(0.7)
                        .shadow(color: .black.opacity(0.4), radius: 10, y: 2)
                }
            }
            .modifier(Arrives(shown: shown, order: 0))
            Group {
                if let episode = story.episode {
                    Text(episode).font(.system(size: max(14, 20 * size), weight: .semibold)).lineLimit(1).padding(.top, 18 * size)
                }
                let facts = story.facts + [model.quality].compactMap { $0 }
                if !facts.isEmpty {
                    Text(facts.joined(separator: "  ·  ")).font(.system(size: max(13, 16 * size), weight: .medium))
                        .foregroundStyle(.white.opacity(0.78)).lineLimit(1).padding(.top, (story.episode == nil ? 20 : 6) * size)
                }
            }
            .modifier(Arrives(shown: shown, order: 1))
            Group {
                if roomy, let plot = story.plot {
                    Text(plot).font(.system(size: max(13, 17 * size))).lineSpacing(4 * size)
                        .foregroundStyle(.white.opacity(0.9)).lineLimit(onTV ? 3 : 5).padding(.top, 16 * size)
                }
                Group { if onTV { fromHere(size) } else { time } }
                    .font(.system(size: max(13, 15 * size), weight: .medium).monospacedDigit())
                    .foregroundStyle(.white.opacity(0.66))
                    .padding(.top, 16 * size)
            }
            .modifier(Arrives(shown: shown, order: 2))
        }
        .frame(maxWidth: 620 * size, alignment: .leading)
    }

    private var time: some View {
        TimelineView(.periodic(from: .now, by: 5)) { _ in
            Text("\(timeText(model.shownTime)) of \(timeText(model.duration))  ·  \(endsAtText(remaining: (model.duration - model.shownTime) / model.speed))")
        }
    }

    /// On a TV: where the film comes from, and the way back.
    private func fromHere(_ size: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 18 * size) {
            VStack(alignment: .leading, spacing: 4 * size) {
                Text("This Mac sends the film: leave it on, with its lid open.")
                if model.tv.leavesOutWords { Text("These subtitles are pictures, and can’t go with this film.") }
            }
            Button { model.tv.comeBack() } label: { Label("Play on This Mac", systemImage: "macbook") }.buttonStyle(PillButtonStyle())
        }
    }

    /// Who's in it: their photos, names and parts.
    private struct Cast: View {
        let story: FilmStory
        let size: CGFloat

        var body: some View {
            HStack(alignment: .top, spacing: 26 * size) {
                ForEach(story.cast) { person in
                    VStack(spacing: 3 * size) {
                        Circle().fill(LinearGradient(colors: [Color(white: 0.24), Color(white: 0.14)], startPoint: .top, endPoint: .bottom))
                            .overlay {
                                if let photo = story.photos[person.id] {
                                    Color.clear.overlay(alignment: .top) { Image(nsImage: photo).resizable().aspectRatio(contentMode: .fill) }
                                } else {
                                    Text(person.initials).font(.system(size: 21 * size, weight: .medium)).foregroundStyle(.white.opacity(0.5))
                                }
                            }
                            .clipShape(Circle())
                            .overlay(Circle().strokeBorder(.white.opacity(0.16)))
                            .frame(width: 66 * size, height: 66 * size)
                            .padding(.bottom, 6 * size)
                        Text(person.name).font(.system(size: max(11, 13 * size), weight: .semibold))
                        if let role = person.role { Text(role).font(.system(size: max(11, 12.5 * size))).foregroundStyle(.white.opacity(0.62)) }
                    }
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
                    .frame(width: 104 * size)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel([person.name, person.role.map { "as \($0)" }].compactMap { $0 }.joined(separator: " "))
                }
            }
            .padding(.leading, -19 * size) // (the first photo lines up with the words, not its wider name)
        }
    }

    /// Each part rises into place a moment after the one above it, or only fades with Reduce Motion.
    private struct Arrives: ViewModifier {
        let shown: Bool
        let order: Int
        @Environment(\.accessibilityReduceMotion) private var reduceMotion
        @Environment(\.glassRendering) private var rendering

        func body(content: Content) -> some View {
            let there = shown || rendering == .drawn // (a drawn picture has no time to wait)
            content
                .opacity(there ? 1 : 0)
                .offset(y: there || reduceMotion ? 0 : 12)
                .animation(.easeOut(duration: 0.55).delay(0.12 + 0.08 * Double(order)), value: shown)
        }
    }
}
