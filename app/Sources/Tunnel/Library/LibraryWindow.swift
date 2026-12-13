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
                    }
                }
            }
            if let mac = model.drives.first(where: { $0.isThisMac && !$0.folders.isEmpty }) {
                Section("On this Mac") {
                    Label(mac.folders.joined(separator: ", "), systemImage: "folder").tag(LibraryModel.Section.drive(mac.id))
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

// MARK: - Detail

private struct LibraryDetail: View {
    @Bindable var model: LibraryModel

    var body: some View {
        NavigationStack {
            Group {
                if !model.searchText.trimmingCharacters(in: .whitespaces).isEmpty {
                    EntryGrid(model: model, title: "“\(model.searchText)”", entries: model.searchResults)
                } else {
                switch model.section ?? .home {
                case .home: HomeView(model: model)
                case .films: EntryGrid(model: model, title: "Films", entries: model.films)
                case .shows: ShowsGrid(model: model)
                case .drive(let id): EntryGrid(model: model, title: model.drives.first { $0.id == id }?.name ?? "Drive", entries: model.entries(on: id))
                }
                }
            }
            .navigationDestination(for: String.self) { name in
                if let show = model.shows.first(where: { $0.name == name }) { ShowView(model: model, show: show) }
            }
            .navigationDestination(for: Int64.self) { id in
                if let film = model.entries.first(where: { $0.id == id }) { FilmView(model: model, entry: film) }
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
            CardPicture(model: model, entry: entry)
                .frame(height: 300)
                .overlay(LinearGradient(colors: [.black.opacity(0.75), .clear], startPoint: .bottom, endPoint: .center))
            VStack(alignment: .leading, spacing: 8) {
                Text(label.uppercased()).font(.system(size: 12, weight: .semibold)).tracking(1.6).foregroundStyle(.white.opacity(0.7))
                Text(entry.title).font(.system(size: 34, weight: .bold))
                if let line = facts(entry) { Text(line).font(.system(size: 15)).foregroundStyle(.white.opacity(0.8)) }
                Button { model.play(entry) } label: { Label(entry.episode.map { "Play S\($0.season) · E\($0.episode)" } ?? "Play", systemImage: "play.fill") }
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
                    ForEach(entries) { entry in EntryCard(model: model, entry: entry).frame(width: 240) }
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
                    ForEach(entries) { entry in PosterCard(model: model, entry: entry) }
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

    private func count(_ show: LibraryShow) -> String {
        let seasons = show.seasons.count, episodes = show.episodes.count
        return (seasons > 1 ? "\(seasons) seasons · " : "") + "\(episodes) episode\(episodes == 1 ? "" : "s")"
    }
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
                    Button { model.play(next) } label: {
                        Label(next.episode.map { "Play S\($0.season) · E\($0.episode)" } ?? "Play", systemImage: "play.fill")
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
    @Bindable var model: LibraryModel
    let entry: LibraryEntry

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
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// A film or episode: its picture, title and a line of facts.
private struct EntryCard: View {
    @Bindable var model: LibraryModel
    let entry: LibraryEntry

    var body: some View {
        Button { model.play(entry) } label: {
            VStack(alignment: .leading, spacing: 8) {
                CardPicture(model: model, entry: entry)
                    .aspectRatio(16 / 9, contentMode: .fit)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                    .overlay(alignment: .bottom) { ProgressLine(value: model.progress(entry)) }
                Text(entry.title).font(.system(size: 15, weight: .semibold)).lineLimit(1)
                Text(facts(entry) ?? " ").font(.system(size: 13)).foregroundStyle(.secondary).lineLimit(1)
                if !entry.connected { NotConnected(drive: entry.drive) }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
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
    @Bindable var model: LibraryModel
    let entry: LibraryEntry
    var subtitle: String?

    var body: some View {
        let isShow = entry.episode != nil
        let key = isShow ? "show-\(entry.title)-poster" : "\(entry.id)-poster"
        Group {
            if isShow { NavigationLink(value: entry.title) { card(key: key, isShow: isShow) } }
            else { NavigationLink(value: entry.id) { card(key: key, isShow: isShow) } }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(entry.connected ? entry.title : "\(entry.title), on “\(entry.drive)”, not connected")
    }

    private func card(key: String, isShow: Bool) -> some View {
            VStack(alignment: .leading, spacing: 8) {
                // A 2:3 box sized by the grid; the picture fills it and is cut to it, whatever its own shape.
                Color(white: 0.12)
                    .aspectRatio(2 / 3, contentMode: .fit)
                    .overlay {
                        if let art = model.pictures.art[key] {
                            Image(nsImage: art).resizable().aspectRatio(contentMode: .fill)
                        } else {
                            CardPicture(model: model, entry: entry)
                        }
                    }
                    // Without the viewer's own poster: the title over a shade, both held to the box.
                    .overlay {
                        if model.pictures.art[key] == nil {
                            LinearGradient(colors: [.black.opacity(0.85), .clear], startPoint: .bottom, endPoint: .center)
                        }
                    }
                    .overlay(alignment: .bottomLeading) {
                        if model.pictures.art[key] == nil {
                            Text(entry.title).font(.system(size: 17, weight: .bold)).foregroundStyle(.white).lineLimit(3).padding(12)
                        }
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                .opacity(entry.connected && !entry.missing ? 1 : 0.5)
                .task(id: key + ((isShow ? entry.showPoster : entry.poster)?.path ?? "")) {
                    model.pictures.loadArt(key, from: isShow ? entry.showPoster : entry.poster, longestSide: 720)
                }
                Text(entry.title).font(.system(size: 14, weight: .semibold)).lineLimit(1)
                Text(subtitle ?? (isShow ? "Show" : facts(entry) ?? " ")).font(.system(size: 12)).foregroundStyle(.secondary).lineLimit(1)
                if !entry.connected { NotConnected(drive: entry.drive) }
            }
            .contentShape(Rectangle())
    }
}

/// The top of a film or show page: the viewer's own backdrop (else a frame), their poster, and the words.
private struct Banner<Words: View>: View {
    @Bindable var model: LibraryModel
    let entry: LibraryEntry
    let key: String
    let backdrop: URL?
    let poster: URL?
    @ViewBuilder let words: () -> Words

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            Group {
                if let art = model.pictures.art[key + "-backdrop"] {
                    Image(nsImage: art).resizable().aspectRatio(contentMode: .fill)
                } else {
                    CardPicture(model: model, entry: entry)
                }
            }
            .frame(height: 340)
            .frame(maxWidth: .infinity)
            .clipped()
            .overlay(LinearGradient(colors: [.black.opacity(0.85), .black.opacity(0.1)], startPoint: .bottom, endPoint: .top))
            HStack(alignment: .bottom, spacing: 22) {
                if let art = model.pictures.art[key + "-poster"] {
                    Image(nsImage: art).resizable().aspectRatio(2 / 3, contentMode: .fill)
                        .frame(width: 140, height: 210).clipShape(RoundedRectangle(cornerRadius: 10))
                        .shadow(color: .black.opacity(0.5), radius: 12)
                }
                VStack(alignment: .leading, spacing: 8) { words() }.foregroundStyle(.white)
            }
            .padding(26)
        }
        .clipShape(RoundedRectangle(cornerRadius: 18))
        .task(id: key + (backdrop?.path ?? "") + (poster?.path ?? "")) {
            model.pictures.loadArt(key + "-backdrop", from: backdrop, longestSide: 1800)
            model.pictures.loadArt(key + "-poster", from: poster, longestSide: 720)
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
                        Button { model.play(entry) } label: { Label("Resume", systemImage: "play.fill") }
                            .buttonStyle(PillButtonStyle(prominent: true))
                        Text(left(duration * (1 - progress))).font(.system(size: 14)).foregroundStyle(.secondary)
                        Button { model.play(entry, fromStart: true) } label: { Label("Play from the start", systemImage: "arrow.counterclockwise") }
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
    @Bindable var model: LibraryModel
    let entry: LibraryEntry

    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(white: 0.16), Color(white: 0.08)], startPoint: .top, endPoint: .bottom)
            if let image = model.pictures.images[entry.id] {
                Image(nsImage: image).resizable().aspectRatio(contentMode: .fill)
            } else {
                Image(systemName: entry.episode == nil ? "film" : "tv").font(.system(size: 26)).foregroundStyle(.white.opacity(0.25))
            }
        }
        .opacity(entry.connected && !entry.missing ? 1 : 0.45)
        .clipped()
        .task(id: entry.id) { model.pictures.load(entry) }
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
                        Toggle("Fetch posters and details from TMDB", isOn: $model.tmdbOn).toggleStyle(.switch).fixedSize()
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

/// TMDB's logo and notice, as its terms ask, wherever its posters and details can appear.
struct TMDBCredit: View {
    var body: some View {
        HStack(spacing: 8) {
            if let url = Bundle.main.url(forResource: "TMDB", withExtension: "svg"), let logo = NSImage(contentsOf: url) {
                Image(nsImage: logo).resizable().scaledToFit().frame(height: 11)
            }
            Text(TMDB.notice).font(.system(size: 11)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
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
