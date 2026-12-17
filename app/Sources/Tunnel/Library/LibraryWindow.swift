// The library window (design round 1, D25): a sidebar with Home, Films, Shows
// and the drives (each with its free space, or "Not connected"); Home with
// Continue Watching and Recently Added; the films; the shows, each with its
// seasons and episodes. With nothing added yet, the first-run screen. Anything
// on a drive that's away stays, and says which drive to connect.
import AppKit
import SwiftUI
import UniformTypeIdentifiers

@MainActor
final class LibraryWindowController: NSWindowController {
    let model: LibraryModel

    init(model: LibraryModel) {
        self.model = model
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1180, height: 760),
                              styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                              backing: .buffered, defer: false)
        window.title = "Tunnel"
        window.titlebarAppearsTransparent = true
        window.appearance = NSAppearance(named: .darkAqua)
        window.minSize = NSSize(width: 860, height: 560)
        window.isReleasedWhenClosed = false
        let host = NSHostingController(rootView: LibraryView(model: model))
        host.sizingOptions = [] // the window keeps its size, and SwiftUI fills it
        window.contentViewController = host
        window.setContentSize(NSSize(width: 1180, height: 760))
        window.center()
        window.setFrameAutosaveName("LibraryWindow") // where the viewer last left it, once they've moved it
        super.init(window: window)
    }

    required init?(coder: NSCoder) { fatalError("not used") }
}

struct LibraryView: View {
    @Bindable var model: LibraryModel

    var body: some View {
        Group {
            if model.isEmpty {
                FirstRunView(model: model)
            } else {
                NavigationSplitView {
                    LibrarySidebar(model: model)
                } detail: {
                    LibraryDetail(model: model)
                }
                .searchable(text: $model.searchText, placement: .sidebar, prompt: "Films and shows")
            }
        }
        .frame(minWidth: 860, minHeight: 560)
        .onDrop(of: [.fileURL], isTargeted: nil) { providers in
            Task { @MainActor in model.drop(await fileURLs(providers)) }
            return true
        }
        .sheet(item: $model.away) { item in AwayView(model: model, item: item) }
        .alert(item: $model.message) { message in
            Alert(title: Text(message.title), message: Text(message.detail), dismissButton: .default(Text("OK")))
        }
    }
}

private func fileURLs(_ providers: [NSItemProvider]) async -> [URL] {
    var urls: [URL] = []
    for provider in providers {
        if let url = try? await provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier) as? Data,
           let fileURL = URL(dataRepresentation: url, relativeTo: nil) {
            urls.append(fileURL)
        }
    }
    return urls
}

// MARK: - Sidebar

private struct LibrarySidebar: View {
    @Bindable var model: LibraryModel

    var body: some View {
        List(selection: $model.section) {
            Section("Library") {
                Label("Home", systemImage: "house").tag(LibraryModel.Section.home)
                Label("Films", systemImage: "film").badge(model.films.count).tag(LibraryModel.Section.films)
                Label("Shows", systemImage: "tv").badge(model.shows.count).tag(LibraryModel.Section.shows)
            }
            let external = model.drives.filter { !$0.isThisMac && !$0.folders.isEmpty }
            if !external.isEmpty {
                Section("Drives") {
                    ForEach(external) { drive in
                        Label {
                            VStack(alignment: .leading, spacing: 1) {
                                Text(drive.name)
                                Text(drive.connected ? drive.free.map { "\(sizeText($0)) free" } ?? "Connected" : "Not connected")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                        } icon: {
                            Image(systemName: drive.connected ? "externaldrive.fill" : "externaldrive.badge.xmark")
                        }
                        .tag(LibraryModel.Section.drive(drive.id))
                        .contextMenu { DriveMenu(model: model, drive: drive) }
                    }
                }
            }
            if let mac = model.drives.first(where: { $0.isThisMac && !$0.folders.isEmpty }) {
                Section("On this Mac") {
                    ForEach(mac.folders) { folder in
                        Label(folder.name, systemImage: "folder")
                            .tag(LibraryModel.Section.folder(folder.id))
                            .contextMenu { FolderMenu(model: model, folder: folder) }
                    }
                }
            }
        }
        .safeAreaInset(edge: .bottom) {
            VStack(alignment: .leading, spacing: 8) {
                if let activity = model.activity {
                    HStack(spacing: 8) { ProgressView().controlSize(.small); Text(activity).font(.callout).foregroundStyle(.secondary) }
                }
                Button { model.chooseFolders() } label: { Label("Add a folder or drive", systemImage: "plus") }
                    .buttonStyle(.borderless)
            }
            .padding(14)
        }
        .navigationSplitViewColumnWidth(min: 210, ideal: 230)
    }
}

/// A drive's right-click menu in the sidebar.
private struct DriveMenu: View {
    let model: LibraryModel
    let drive: DriveSummary

    var body: some View {
        Button("Look Through Again") { model.lookAgain(drive) }.disabled(!drive.connected)
        Button("Show in Finder") { model.showInFinder(drive) }.disabled(!drive.connected)
        Button("Add Another Folder from “\(drive.name)”…") { model.chooseFolders(startingAt: drive.url) }.disabled(!drive.connected)
        if drive.folders.count == 1, let folder = drive.folders.first, !folder.path.isEmpty {
            Button("Change Folder…") { model.chooseNewPlace(for: folder) }
        }
        if drive.folders.count > 1 {
            Menu("Remove a Folder") {
                ForEach(drive.folders) { folder in Button("\(folder.name)…") { model.askToRemove(folder) } }
            }
        }
        Divider()
        Button("Remove “\(drive.name)” from Library…") { model.askToRemove(drive) }
    }
}

/// A folder's right-click menu in the sidebar.
private struct FolderMenu: View {
    let model: LibraryModel
    let folder: FolderSummary

    var body: some View {
        Button("Look Through Again") { model.lookAgain(folder) }.disabled(folder.url == nil)
        Button("Show in Finder") { model.showInFinder(folder) }.disabled(folder.url == nil)
        Button("Change Folder…") { model.chooseNewPlace(for: folder) }
        Divider()
        Button("Remove “\(folder.name)” from Library…") { model.askToRemove(folder) }
    }
}

/// A film's or an episode's right-click menu.
private struct EntryMenu: View {
    let model: LibraryModel
    let entry: LibraryEntry
    var inContinueWatching = false

    var body: some View {
        let started = model.progress(entry) != nil
        Button(started ? "Resume" : "Play") { model.play(entry, start: started ? .resume : .usual) }
        if started { Button("Play from the Start") { model.play(entry, start: .beginning) } }
        Divider()
        Button("Show in Finder") { model.showInFinder(entry) }.disabled(!entry.connected || entry.missing)
        if inContinueWatching { Button("Remove from Continue Watching") { model.forgetPlace(entry) } }
        Button("Remove from Library") { model.hide([entry]) }
    }
}

/// A show's right-click menu.
private struct ShowMenu: View {
    let model: LibraryModel
    let show: LibraryShow

    var body: some View {
        if let next = show.episodes.first(where: { model.progress($0) != nil }) ?? show.episodes.first {
            let started = model.progress(next) != nil
            Button(next.episode.map { "\(started ? "Resume" : "Play") S\($0.season) · E\($0.episode)" } ?? "Play") {
                model.play(next, start: started ? .resume : .usual)
            }
            Divider()
            Button("Show in Finder") { model.showInFinder(next) }.disabled(!next.connected || next.missing)
        }
        Button("Remove “\(show.name)” from Library") { model.hide(show.episodes) }
    }
}

// MARK: - Detail

private struct LibraryDetail: View {
    @Bindable var model: LibraryModel

    var body: some View {
        NavigationStack(path: $model.pages) {
            Group {
                if !model.searchText.trimmingCharacters(in: .whitespaces).isEmpty {
                    EntryGrid(model: model, title: "“\(model.searchText)”", entries: model.searchResults)
                } else {
                switch model.section ?? .home {
                case .home: HomeView(model: model)
                case .films: EntryGrid(model: model, title: "Films", entries: model.films)
                case .shows: ShowsGrid(model: model)
                case .drive(let id):
                    EntryGrid(model: model, title: model.drives.first { $0.id == id }?.name ?? "Drive", entries: model.cards(for: model.entries(on: id)))
                case .folder(let id):
                    EntryGrid(model: model, title: model.folder(id)?.name ?? "Folder", entries: model.cards(for: model.entries(inFolder: id)))
                }
                }
            }
            .navigationDestination(for: LibraryModel.Page.self) { page in
                switch page {
                case .show(let name): if let show = model.show(named: name) { ShowView(model: model, show: show) }
                case .film(let id): if let film = model.entry(id) { FilmView(model: model, entry: film) }
                }
            }
        }
        .background(Color(red: 9 / 255, green: 9 / 255, blue: 11 / 255))
    }
}

private struct HomeView: View {
    @Bindable var model: LibraryModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 34) {
                // Something that can play now: what the viewer was watching, else the newest arrival.
                if let carryOn = model.continueWatching.first(where: \.connected) {
                    Hero(model: model, entry: carryOn, label: "Continue watching")
                } else if let newest = model.recentlyAdded.first(where: { $0.connected && !$0.missing }) {
                    Hero(model: model, entry: newest, label: "Recently added")
                }
                if !model.continueWatching.isEmpty {
                    Shelf(model: model, title: "Continue Watching", entries: model.continueWatching)
                }
                PosterShelf(model: model, title: "Recently Added", entries: model.recentlyAdded)
            }
            .padding(32)
        }
    }
}

/// The top of Home: the film or episode to carry on with, large.
private struct Hero: View {
    @Bindable var model: LibraryModel
    let entry: LibraryEntry
    let label: String

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            Backdrop(model: model, entry: entry)
                .frame(height: 300)
                .frame(maxWidth: .infinity)
                .clipped()
                .overlay(LinearGradient(colors: [.black.opacity(0.75), .clear], startPoint: .bottom, endPoint: .center))
            VStack(alignment: .leading, spacing: 8) {
                Text(label.uppercased()).font(.system(size: 12, weight: .semibold)).tracking(1.6).foregroundStyle(.white.opacity(0.7))
                Text(entry.title).font(.system(size: 34, weight: .bold))
                if let line = facts(entry) { Text(line).font(.system(size: 15)).foregroundStyle(.white.opacity(0.8)) }
                let verb = model.progress(entry) == nil ? "Play" : "Resume"
                Button { model.play(entry, start: .resume) } label: {
                    Label(entry.episode.map { "\(verb) S\($0.season) · E\($0.episode)" } ?? verb, systemImage: "play.fill")
                }
                .buttonStyle(PillButtonStyle(prominent: true))
                .padding(.top, 6)
            }
            .foregroundStyle(.white)
            .padding(28)
        }
        .clipShape(RoundedRectangle(cornerRadius: 18))
    }
}

/// A titled row of cards.
private struct Shelf: View {
    @Bindable var model: LibraryModel
    let title: String
    let entries: [LibraryEntry]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title).font(.system(size: 20, weight: .semibold))
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(alignment: .top, spacing: 18) {
                    ForEach(entries) { entry in
                        EntryCard(model: model, entry: entry).frame(width: 240)
                            .contextMenu { EntryMenu(model: model, entry: entry, inContinueWatching: true) }
                    }
                }
            }
        }
    }
}

private struct EntryGrid: View {
    @Bindable var model: LibraryModel
    let title: String
    let entries: [LibraryEntry]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text(title).font(.system(size: 28, weight: .bold))
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 18)], alignment: .leading, spacing: 24) {
                    ForEach(entries) { entry in
                        PosterCard(model: model, entry: entry, subtitle: entry.episode == nil ? nil : model.show(named: entry.title).map(episodeCount))
                    }
                }
            }
            .padding(32)
        }
    }
}

private struct ShowsGrid: View {
    @Bindable var model: LibraryModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text("Shows").font(.system(size: 28, weight: .bold))
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 18)], alignment: .leading, spacing: 24) {
                    ForEach(model.shows) { show in PosterCard(model: model, entry: show.episodes[0], subtitle: count(show)) }
                }
            }
            .padding(32)
        }
    }

    private func count(_ show: LibraryShow) -> String { episodeCount(show) }
}

/// A show: its seasons and episodes, and where they are.
private struct ShowView: View {
    @Bindable var model: LibraryModel
    let show: LibraryShow
    @State private var season: Int?

    var body: some View {
        let current = season ?? show.seasons.first ?? 1
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                let first = show.episodes[0]
                Banner(model: model, entry: first, key: "show-\(show.name)", backdrop: first.showBackdrop, poster: first.showPoster) {
                    Text(show.name).font(.system(size: 34, weight: .bold))
                    Text(([summary] + (first.year.map { [String($0)] } ?? []) + first.genres.prefix(2)).joined(separator: " · "))
                        .font(.system(size: 15)).foregroundStyle(.white.opacity(0.8))
                }
                if let plot = first.showPlot {
                    Text(plot).font(.system(size: 15)).foregroundStyle(.white.opacity(0.85)).frame(maxWidth: 720, alignment: .leading)
                }
                if let next = show.episodes.first(where: { model.progress($0) != nil }) ?? show.episodes.first {
                    let started = model.progress(next) != nil
                    Button { model.play(next, start: started ? .resume : .usual) } label: {
                        Label(next.episode.map { "\(started ? "Resume" : "Play") S\($0.season) · E\($0.episode)" } ?? "Play", systemImage: "play.fill")
                    }
                    .buttonStyle(PillButtonStyle(prominent: true))
                }
                if show.seasons.count > 1 {
                    Picker("Season", selection: Binding(get: { current }, set: { season = $0 })) {
                        ForEach(show.seasons, id: \.self) { Text("Season \($0)").tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .frame(maxWidth: 420)
                }
                VStack(spacing: 10) {
                    ForEach(show.episodes.filter { $0.episode?.season == current }) { episode in
                        EpisodeRow(model: model, entry: episode)
                    }
                }
                Text(whereItIs).font(.system(size: 13)).foregroundStyle(.secondary)
            }
            .padding(32)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var summary: String {
        let seasons = show.seasons.count, episodes = show.episodes.count
        return (seasons > 1 ? "\(seasons) seasons · " : "") + "\(episodes) episode\(episodes == 1 ? "" : "s")"
    }

    private var whereItIs: String {
        let drives = Array(Set(show.episodes.map(\.drive))).sorted()
        return "On " + drives.map { "“\($0)”" }.joined(separator: " and ")
    }
}

private struct EpisodeRow: View {
    let model: LibraryModel
    let entry: LibraryEntry
    @State private var hovering = false

    var body: some View {
        Button { model.play(entry) } label: {
            HStack(spacing: 16) {
                CardPicture(model: model, entry: entry)
                    .frame(width: 176, height: 99)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                    .overlay(alignment: .bottom) { ProgressLine(value: model.progress(entry)) }
                VStack(alignment: .leading, spacing: 4) {
                    Text(entry.detail ?? entry.title).font(.system(size: 15, weight: .semibold))
                    Text(facts(entry, short: true) ?? "").font(.system(size: 13)).foregroundStyle(.secondary)
                    if !entry.connected { NotConnected(drive: entry.drive) }
                }
                Spacer(minLength: 0)
            }
            .padding(6)
            .background(RoundedRectangle(cornerRadius: 12).fill(.white.opacity(hovering ? 0.07 : 0)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.15), value: hovering)
        .contextMenu { EntryMenu(model: model, entry: entry) }
    }
}

/// A film or episode: its picture, title and a line of facts (Continue Watching: a click carries on).
private struct EntryCard: View {
    let model: LibraryModel
    let entry: LibraryEntry
    @State private var hovering = false

    var body: some View {
        Button { model.play(entry, start: .resume) } label: {
            VStack(alignment: .leading, spacing: 8) {
                CardPicture(model: model, entry: entry)
                    .aspectRatio(16 / 9, contentMode: .fit)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                    .overlay(alignment: .bottom) { ProgressLine(value: model.progress(entry)) }
                    .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(.white.opacity(hovering ? 0.5 : 0), lineWidth: 1.5))
                    .scaleEffect(hovering ? 1.03 : 1)
                Text(entry.title).font(.system(size: 15, weight: .semibold)).lineLimit(1)
                Text(facts(entry) ?? " ").font(.system(size: 13)).foregroundStyle(.secondary).lineLimit(1)
                if !entry.connected { NotConnected(drive: entry.drive) }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.18), value: hovering)
        .accessibilityLabel(entry.connected ? entry.title : "\(entry.title), on “\(entry.drive)”, not connected")
    }
}

/// A row of posters.
private struct PosterShelf: View {
    @Bindable var model: LibraryModel
    let title: String
    let entries: [LibraryEntry]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title).font(.system(size: 20, weight: .semibold))
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(alignment: .top, spacing: 18) {
                    ForEach(entries) { entry in PosterCard(model: model, entry: entry).frame(width: 160) }
                }
            }
        }
    }
}

/// A film's or a show's poster (2:3): the viewer's own artwork, else a frame from the film
/// with its title over it. A film opens its page; a show, its seasons.
private struct PosterCard: View {
    let model: LibraryModel
    let entry: LibraryEntry
    var subtitle: String?
    /// The poster, and which poster it is (a show's card can come to stand for another episode).
    @State private var art: NSImage?
    @State private var artFor: String?
    @State private var hovering = false

    init(model: LibraryModel, entry: LibraryEntry, subtitle: String? = nil) {
        self.model = model
        self.entry = entry
        self.subtitle = subtitle
        let wanted = Self.wanted(entry)
        _art = State(initialValue: model.pictures.cachedArt(wanted.key, from: wanted.source))
        _artFor = State(initialValue: wanted.id)
    }

    /// Which poster the card shows: its key in the caches folder, where it comes from, and both together.
    private static func wanted(_ entry: LibraryEntry) -> (key: String, source: URL?, id: String) {
        let isShow = entry.episode != nil
        let key = isShow ? "show-\(entry.title)-poster" : "\(entry.id)-poster"
        let source = isShow ? entry.showPoster : entry.poster
        return (key, source, key + "|" + (source?.path ?? ""))
    }

    var body: some View {
        let isShow = entry.episode != nil
        NavigationLink(value: isShow ? LibraryModel.Page.show(entry.title) : .film(entry.id)) { card(isShow: isShow) }
            .buttonStyle(.plain)
            .contextMenu {
                if isShow, let show = model.show(named: entry.title) { ShowMenu(model: model, show: show) }
                else if !isShow { EntryMenu(model: model, entry: entry) }
            }
            .accessibilityLabel(entry.connected ? entry.title : "\(entry.title), on “\(entry.drive)”, not connected")
    }

    private func card(isShow: Bool) -> some View {
        let wanted = Self.wanted(entry)
        let poster = artFor == wanted.id ? art : nil
        return VStack(alignment: .leading, spacing: 8) {
            // A 2:3 box sized by the grid; the picture fills it and is cut to it, whatever its own shape.
            Color(white: 0.12)
                .aspectRatio(2 / 3, contentMode: .fit)
                .overlay {
                    if let poster {
                        Image(nsImage: poster).resizable().aspectRatio(contentMode: .fill)
                    } else {
                        CardPicture(model: model, entry: entry)
                    }
                }
                // Without the viewer's own poster: the title over a shade, both held to the box.
                .overlay {
                    if poster == nil {
                        LinearGradient(colors: [.black.opacity(0.85), .clear], startPoint: .bottom, endPoint: .center)
                    }
                }
                .overlay(alignment: .bottomLeading) {
                    if poster == nil {
                        Text(entry.title).font(.system(size: 17, weight: .bold)).foregroundStyle(.white).lineLimit(3).padding(12)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 10))
                .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(.white.opacity(hovering ? 0.5 : 0), lineWidth: 1.5))
                .scaleEffect(hovering ? 1.04 : 1)
                .opacity(entry.connected && !entry.missing ? 1 : 0.5)
                .task(id: wanted.id) {
                    guard artFor != wanted.id || art == nil else { return }
                    let image = await model.pictures.art(wanted.key, from: wanted.source, longestSide: 720)
                    art = image
                    artFor = wanted.id
                }
            Text(entry.title).font(.system(size: 14, weight: .semibold)).lineLimit(1)
            Text(subtitle ?? (isShow ? "Show" : facts(entry) ?? " ")).font(.system(size: 12)).foregroundStyle(.secondary).lineLimit(1)
            if !entry.connected { NotConnected(drive: entry.drive) }
        }
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.18), value: hovering)
    }
}

/// The top of a film or show page: the viewer's own backdrop (else a frame), their poster, and the words.
private struct Banner<Words: View>: View {
    let model: LibraryModel
    let entry: LibraryEntry
    let key: String
    let backdrop: URL?
    let poster: URL?
    @ViewBuilder let words: () -> Words
    @State private var posterArt: NSImage?

    init(model: LibraryModel, entry: LibraryEntry, key: String, backdrop: URL?, poster: URL?, @ViewBuilder words: @escaping () -> Words) {
        self.model = model
        self.entry = entry
        self.key = key
        self.backdrop = backdrop
        self.poster = poster
        self.words = words
        _posterArt = State(initialValue: model.pictures.cachedArt(key + "-poster", from: poster))
    }

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            Backdrop(model: model, entry: entry, key: key, source: backdrop)
                .frame(height: 340)
                .frame(maxWidth: .infinity)
                .clipped()
                .overlay(LinearGradient(colors: [.black.opacity(0.85), .black.opacity(0.1)], startPoint: .bottom, endPoint: .top))
            HStack(alignment: .bottom, spacing: 22) {
                if let posterArt {
                    Image(nsImage: posterArt).resizable().aspectRatio(2 / 3, contentMode: .fill)
                        .frame(width: 140, height: 210).clipShape(RoundedRectangle(cornerRadius: 10))
                        .shadow(color: .black.opacity(0.5), radius: 12)
                }
                VStack(alignment: .leading, spacing: 8) { words() }.foregroundStyle(.white)
            }
            .padding(26)
        }
        .clipShape(RoundedRectangle(cornerRadius: 18))
        .task(id: key + (poster?.path ?? "")) {
            posterArt = await model.pictures.art(key + "-poster", from: poster, longestSide: 720)
        }
    }
}

/// A wide picture for the top of Home or a page: the viewer's own backdrop (or TMDB's), else a frame from the film.
private struct Backdrop: View {
    let model: LibraryModel
    let entry: LibraryEntry
    let key: String
    let source: URL?
    @State private var art: NSImage?
    @State private var artFor: String?

    /// For Home: a film's own backdrop, or an episode's show's.
    init(model: LibraryModel, entry: LibraryEntry) {
        let isEpisode = entry.episode != nil
        self.init(model: model, entry: entry, key: isEpisode ? "show-\(entry.title)" : "\(entry.id)",
                  source: isEpisode ? entry.showBackdrop : entry.backdrop)
    }

    init(model: LibraryModel, entry: LibraryEntry, key: String, source: URL?) {
        self.model = model
        self.entry = entry
        self.key = key
        self.source = source
        _art = State(initialValue: model.pictures.cachedArt(key + "-backdrop", from: source))
        _artFor = State(initialValue: key + "|" + (source?.path ?? ""))
    }

    var body: some View {
        let wanted = key + "|" + (source?.path ?? "")
        Group {
            if let art, artFor == wanted {
                Image(nsImage: art).resizable().aspectRatio(contentMode: .fill)
            } else {
                CardPicture(model: model, entry: entry)
            }
        }
        .task(id: wanted) {
            guard artFor != wanted || art == nil else { return }
            let image = await model.pictures.art(key + "-backdrop", from: source, longestSide: 1800)
            art = image
            artFor = wanted
        }
    }
}

/// A film (design round 1's film page): its picture, facts and story, Resume or Play, and where it is.
private struct FilmView: View {
    @Bindable var model: LibraryModel
    let entry: LibraryEntry

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                Banner(model: model, entry: entry, key: "\(entry.id)", backdrop: entry.backdrop, poster: entry.poster) {
                    Text(entry.title).font(.system(size: 34, weight: .bold))
                    Text(filmFacts).font(.system(size: 15)).foregroundStyle(.white.opacity(0.8))
                    if let quality = quality(entry) {
                        Text(quality).font(.system(size: 12, weight: .semibold))
                            .padding(.horizontal, 8).padding(.vertical, 3)
                            .overlay(RoundedRectangle(cornerRadius: 5).stroke(.white.opacity(0.6)))
                    }
                }
                if let plot = entry.plot {
                    Text(plot).font(.system(size: 16)).foregroundStyle(.white.opacity(0.88)).frame(maxWidth: 720, alignment: .leading)
                }
                HStack(spacing: 12) {
                    if let progress = model.progress(entry), let duration = entry.duration {
                        Button { model.play(entry, start: .resume) } label: { Label("Resume", systemImage: "play.fill") }
                            .buttonStyle(PillButtonStyle(prominent: true))
                        Text(left(duration * (1 - progress))).font(.system(size: 14)).foregroundStyle(.secondary)
                        Button { model.play(entry, start: .beginning) } label: { Label("Play from the start", systemImage: "arrow.counterclockwise") }
                            .buttonStyle(PillButtonStyle())
                    } else {
                        Button { model.play(entry) } label: { Label("Play", systemImage: "play.fill") }
                            .buttonStyle(PillButtonStyle(prominent: true))
                    }
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text("On “\(entry.drive)” · \((entry.path as NSString).deletingLastPathComponent)")
                        .font(.system(size: 13)).foregroundStyle(.secondary)
                    if !entry.connected { NotConnected(drive: entry.drive) }
                }
            }
            .padding(32)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    /// "2024 · 2 h 12 min · Drama · 12A".
    private var filmFacts: String {
        var parts: [String] = []
        if let year = entry.year { parts.append(String(year)) }
        if let duration = entry.duration, duration > 0 { parts.append(length(duration)) }
        parts += entry.genres.prefix(2)
        if let certification = entry.certification { parts.append(certification) }
        return parts.joined(separator: " · ")
    }
}

/// "2 seasons · 14 episodes", or "4 episodes".
private func episodeCount(_ show: LibraryShow) -> String {
    let seasons = show.seasons.count, episodes = show.episodes.count
    return (seasons > 1 ? "\(seasons) seasons · " : "") + "\(episodes) episode\(episodes == 1 ? "" : "s")"
}

/// "4K", "1080p" or "720p", from the picture's size.
private func quality(_ entry: LibraryEntry) -> String? {
    guard let streams = entry.streams, let match = streams.range(of: #"video (\d+)x(\d+)"#, options: .regularExpression) else { return nil }
    let size = streams[match].dropFirst(6).split(separator: "x").compactMap { Int($0) }
    guard size.count == 2 else { return nil }
    if size[0] >= 3800 || size[1] >= 2100 { return "4K" }
    if size[0] >= 1900 || size[1] >= 1000 { return "1080p" }
    if size[0] >= 1200 || size[1] >= 700 { return "720p" }
    return nil
}

private func length(_ seconds: Double) -> String {
    let minutes = Int((seconds / 60).rounded())
    return minutes >= 60 ? "\(minutes / 60) h \(minutes % 60) min" : "\(max(1, minutes)) min"
}

private func left(_ seconds: Double) -> String { length(seconds) + " left" }

/// The film's own picture, or a quiet stand-in until it's made (or while its drive is away).
private struct CardPicture: View {
    let model: LibraryModel
    let entry: LibraryEntry
    /// The picture, and which film it's from (a show's card can come to stand for another episode).
    @State private var image: NSImage?
    @State private var imageFor: Int64?

    init(model: LibraryModel, entry: LibraryEntry) {
        self.model = model
        self.entry = entry
        _image = State(initialValue: model.pictures.cachedFrame(entry.id))
        _imageFor = State(initialValue: entry.id)
    }

    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(white: 0.16), Color(white: 0.08)], startPoint: .top, endPoint: .bottom)
            if let image, imageFor == entry.id {
                Image(nsImage: image).resizable().aspectRatio(contentMode: .fill)
            } else {
                Image(systemName: entry.episode == nil ? "film" : "tv").font(.system(size: 26)).foregroundStyle(.white.opacity(0.25))
            }
        }
        .opacity(entry.connected && !entry.missing ? 1 : 0.45)
        .clipped()
        .task(id: "\(entry.id)-\(entry.connected)") {
            guard imageFor != entry.id || image == nil else { return }
            let made = await model.pictures.frame(for: entry)
            image = made
            imageFor = entry.id
        }
    }
}

private struct ProgressLine: View {
    let value: Double?

    var body: some View {
        if let value {
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Rectangle().fill(.white.opacity(0.25))
                    Rectangle().fill(Color.lamp).frame(width: proxy.size.width * value)
                }
            }
            .frame(height: 4)
        }
    }
}

private struct NotConnected: View {
    let drive: String

    var body: some View {
        Label("“\(drive)” not connected", systemImage: "externaldrive.badge.xmark")
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(.secondary)
            .lineLimit(1)
    }
}

/// "2026 · 1 h 48 min", or "S1 · E3  Low Tide · 52 min" for an episode.
private func facts(_ entry: LibraryEntry, short: Bool = false) -> String? {
    var parts: [String] = []
    if !short, let detail = entry.detail { parts.append(detail) }
    if let duration = entry.duration, duration > 0 {
        let minutes = Int((duration / 60).rounded())
        parts.append(minutes >= 60 ? "\(minutes / 60) h \(minutes % 60) min" : "\(max(1, minutes)) min")
    }
    if entry.missing { parts.append("missing") }
    return parts.isEmpty ? nil : parts.joined(separator: " · ")
}

// MARK: - First run

/// Nothing added yet (design round 1's first run): where are your films and shows?
private struct FirstRunView: View {
    @Bindable var model: LibraryModel

    var body: some View {
        ScrollView {
            VStack(spacing: 26) {
                TunnelMark(motion: .draw).frame(width: 96, height: 96)
                VStack(spacing: 10) {
                    Text("Welcome to Tunnel").font(.system(size: 34, weight: .bold))
                    Text("Show Tunnel where your films and shows are. It builds your library from them and never moves or changes a file.")
                        .font(.system(size: 16)).foregroundStyle(.white.opacity(0.75)).multilineTextAlignment(.center).frame(maxWidth: 520)
                }
                HStack(spacing: 16) {
                    Choice(title: "Add a folder", detail: "A folder on this Mac, such as Movies.", symbol: "folder") {
                        model.chooseFolders(startingAt: FileManager.default.urls(for: .moviesDirectory, in: .userDomainMask).first)
                    }
                    Choice(title: "Add a drive", detail: "An external drive. Tunnel remembers it, even when it’s unplugged.", symbol: "externaldrive") {
                        model.chooseFolders(startingAt: URL(fileURLWithPath: "/Volumes"))
                    }
                }
                let drives = model.drivesConnectedNow
                if !drives.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Drives connected now").font(.system(size: 13, weight: .semibold)).foregroundStyle(.secondary)
                        ForEach(drives, id: \.uuid) { drive in
                            HStack {
                                Image(systemName: "externaldrive")
                                Text(drive.name)
                                Spacer()
                                Button("Add") { model.addFolders([drive.url]) }.buttonStyle(PillButtonStyle(small: true))
                            }
                        }
                    }
                    .frame(maxWidth: 520)
                }
                if let activity = model.activity {
                    HStack(spacing: 8) { ProgressView().controlSize(.small); Text(activity).foregroundStyle(.secondary) }
                }
                VStack(spacing: 10) {
                    Text("Private by design").font(.system(size: 13, weight: .semibold))
                    Text("Tunnel works without the internet and never tracks you. It only goes online for what you switch on here.")
                        .font(.system(size: 13)).foregroundStyle(.secondary).multilineTextAlignment(.center).frame(maxWidth: 520)
                    if model.tmdbAvailable {
                        Toggle("Fetch posters and details online", isOn: $model.tmdbOn).toggleStyle(.switch).fixedSize()
                        TMDBCredit()
                    }
                }
                Text("Just want to watch something? Drop a file onto this window to play it now.")
                    .font(.system(size: 13)).foregroundStyle(.secondary)
            }
            .padding(48)
            .frame(maxWidth: .infinity)
        }
        .foregroundStyle(.white)
        .background(
            RadialGradient(colors: [Color(red: 0.2, green: 0.14, blue: 0.07), Color(red: 9 / 255, green: 9 / 255, blue: 11 / 255)],
                           center: .top, startRadius: 0, endRadius: 520)
        )
    }
}

/// A film or episode whose drive is away (design round 1): which drive to connect, and
/// "Play when it's connected", which plays it as soon as the drive is back.
private struct AwayView: View {
    @Bindable var model: LibraryModel
    let item: AwayItem

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 14) {
                Image(systemName: "externaldrive.badge.xmark").font(.system(size: 30)).foregroundStyle(Color.lamp)
                VStack(alignment: .leading, spacing: 6) {
                    Text(item.headline).font(.system(size: 19, weight: .semibold)).fixedSize(horizontal: false, vertical: true)
                    if !item.facts.isEmpty { Text(item.facts).font(.system(size: 13)).foregroundStyle(.secondary) }
                }
            }
            Text("Your place, artwork and history stay here while the drive is away.")
                .font(.system(size: 14)).foregroundStyle(.secondary)
            HStack {
                Spacer()
                Button("Not now") { model.away = nil }.keyboardShortcut(.cancelAction)
                Button("Play when it’s connected") { model.playWhenConnected(item.entry) }
                    .keyboardShortcut(.defaultAction).buttonStyle(.borderedProminent).tint(Color.lamp)
            }
            .padding(.top, 6)
        }
        .padding(26)
        .frame(width: 520)
    }
}

/// TMDB's logo and notice, as its terms ask, and TVmaze's and AniList's credits, wherever
/// their posters and details can appear.
struct TMDBCredit: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                if let url = Bundle.main.url(forResource: "TMDB", withExtension: "svg"), let logo = NSImage(contentsOf: url) {
                    Image(nsImage: logo).resizable().scaledToFit().frame(height: 11)
                }
                Text(TMDB.notice).font(.system(size: 11)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Text(LocalizedStringKey(TVmaze.credit + " " + AniList.credit)).font(.system(size: 11)).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: 520)
    }
}

private struct Choice: View {
    let title: String
    let detail: String
    let symbol: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 8) {
                Image(systemName: symbol).font(.system(size: 26)).foregroundStyle(Color.lamp)
                Text(title).font(.system(size: 17, weight: .semibold))
                Text(detail).font(.system(size: 13)).foregroundStyle(.white.opacity(0.7)).fixedSize(horizontal: false, vertical: true)
            }
            .frame(width: 230, height: 100, alignment: .topLeading) // both cards the same, side by side
            .padding(20)
            .background(RoundedRectangle(cornerRadius: 16).fill(Color.white.opacity(0.06)))
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(Color.white.opacity(0.12)))
            .contentShape(RoundedRectangle(cornerRadius: 16))
        }
        .buttonStyle(.plain)
    }
}
