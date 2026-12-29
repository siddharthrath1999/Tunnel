// The library window (design round 1, D25): a sidebar with Home, Films, Shows
// and the drives (each with its free space, or "Not connected"); Home with
// Continue Watching and Recently Added; the films; the shows, each with its
// seasons and episodes. With nothing added yet, the first-run screen. Anything
// on a drive that's away stays, and says which drive to connect.
import AppKit
import SwiftUI
import UniformTypeIdentifiers

@MainActor
final class LibraryWindowController: NSWindowController, NSWindowDelegate {
    let model: LibraryModel
    /// The least its pages need.
    static let smallest = NSSize(width: 860, height: 560)

    init(model: LibraryModel) {
        self.model = model
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1180, height: 760),
                              styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                              backing: .buffered, defer: false)
        window.title = "Tunnel"
        window.titleVisibility = .hidden // each page has its own title; this one would sit over the pictures
        window.titlebarAppearsTransparent = true
        window.appearance = NSAppearance(named: .darkAqua)
        window.isReleasedWhenClosed = false
        let host = NSHostingController(rootView: LibraryView(model: model))
        host.sizingOptions = [] // the window keeps its size, and SwiftUI fills it
        window.contentViewController = host
        window.setContentSize(NSSize(width: 1180, height: 760))
        window.center()
        if SelfTest.enabled, let size = ProcessInfo.processInfo.environment["TUNNEL_WINDOW"].map(NSSizeFromString), size.width > 0 {
            window.setContentSize(size) // for looking at it in other sizes: TUNNEL_WINDOW="{860, 560}"
        } else {
            window.setFrameAutosaveName("LibraryWindow") // where the viewer last left it, once they've moved it
        }
        super.init(window: window)
        window.delegate = self
        model.live.window = window
        // (See KeyboardBrowsing.swift. The library's window lasts as long as Tunnel does.)
        NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .leftMouseDown, .scrollWheel]) { [weak self] event in
            guard let self else { return event }
            if event.type == .keyDown { return self.pressed(event) ? nil : event }
            if event.type == .scrollWheel { return event.window === self.window && self.scrolled(event) ? nil : event }
            if event.window === self.window {
                self.clicked()
                self.clickedSidebar(event)
            }
            return event
        }
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    /// (Not the window's own `minSize`: its pages set that back to nothing whenever they're laid out.)
    func windowWillResize(_ sender: NSWindow, to size: NSSize) -> NSSize {
        NSSize(width: max(size.width, Self.smallest.width), height: max(size.height, Self.smallest.height))
    }
}

struct LibraryView: View {
    @Bindable var model: LibraryModel
    @FocusState private var searching: Bool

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
                .searchable(text: $model.searchText, placement: .sidebar, prompt: "Films, shows and people")
                .searchFocused($searching)
                .onChange(of: model.keysToSearch) { searching = true }
                .onChange(of: model.keys.focused) { if model.keys.focused { searching = false } }
            }
        }
        // (The window keeps the smallest size: a minimum here would leave out the title bar's height, and
        // cut the foot of the sidebar off.)
        .onDrop(of: [.fileURL], isTargeted: nil) { providers in
            Task { @MainActor in model.drop(await fileURLs(providers)) }
            return true
        }
        .sheet(item: $model.away) { item in AwayView(model: model, item: item) }
        .sheet(item: $model.fixing) { entry in FixMatchView(model: model, entry: entry) }
        .sheet(isPresented: $model.askingForServer) { ConnectView(model: model) }
        .sheet(item: $model.visiting) { visit in ServerView(visit: visit) { model.visiting = nil } }
        .sheet(item: $model.addingService) { service in AddServiceView(model: model, service: service) }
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
        // One line per row, as on every Mac sidebar: rows never wrap or get cut, whatever the width
        // (a drive's free space is in its tooltip; a drive that's away is dimmed, with its own icon).
        let searching = !model.searchText.isEmpty, chosen = searching ? nil : model.section
        // (The list's selection stays on the section while a page is open: whenever it changes, even to nothing,
        // macOS closes every page beside it. A click on the section again goes back to it, see `clickedSidebar`.
        // The page for adding films has no row: nothing is chosen then, or a click on the row before it would do nothing.)
        List(selection: Binding(get: { model.section == .addFilms ? nil : model.section }, set: { if let section = $0, section != model.section { model.choose(section) } })) {
            Section("Library") {
                SidebarRow(name: "Home", symbol: "house", chosen: chosen == .home).tag(LibraryModel.Section.home)
                SidebarRow(name: "Films", symbol: "film", count: model.films.count, chosen: chosen == .films).tag(LibraryModel.Section.films)
                SidebarRow(name: "Shows", symbol: "tv", count: model.shows.count, chosen: chosen == .shows).tag(LibraryModel.Section.shows)
                // (Once it's empty it stays until the viewer goes elsewhere.)
                if !model.needsALook.isEmpty || model.section == .needsALook {
                    SidebarRow(name: "Needs a Look", symbol: "questionmark.circle", count: model.needsALook.count, chosen: chosen == .needsALook)
                        .help("Films and shows Tunnel couldn’t place by their names").tag(LibraryModel.Section.needsALook)
                }
            }
            let external = model.drives.filter { !$0.isThisMac && !$0.folders.isEmpty }
            if !external.isEmpty {
                Section("Drives") {
                    ForEach(external) { drive in
                        SidebarRow(name: drive.name, symbol: drive.symbol, picture: model.picture(of: drive), dimmed: !drive.connected, chosen: chosen == .drive(drive.id))
                        .help(drive.wants?.words ?? (drive.connected ? drive.free.map { "\(drive.name): \(sizeText($0)) free" } ?? drive.name + (drive.isUnprotected ? ", over a connection that isn’t protected" : "")
                            : drive.isCloud || drive.isServer ? drive.notHere : "\(drive.name): not connected"))
                        .tag(LibraryModel.Section.drive(drive.id))
                        .contextMenu { DriveMenu(model: model, drive: drive) }
                    }
                }
            }
            if let mac = model.drives.first(where: { $0.isThisMac && !$0.folders.isEmpty }) {
                Section("On this Mac") {
                    ForEach(mac.folders) { folder in
                        SidebarRow(name: folder.name, symbol: "folder", chosen: chosen == .folder(folder.id))
                            .help(folder.url?.path ?? folder.name)
                            .tag(LibraryModel.Section.folder(folder.id))
                            .contextMenu { FolderMenu(model: model, folder: folder) }
                    }
                }
            }
        }
        .safeAreaInset(edge: .bottom) {
            VStack(alignment: .leading, spacing: 8) {
                ForEach([model.activity, model.tmdbActivity].compactMap { $0 }, id: \.self) { activity in
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        ProgressView().controlSize(.small)
                        Text(activity).font(.callout).foregroundStyle(.secondary).lineLimit(2)
                    }
                    .transition(.opacity)
                }
                AddFilmsButton(chosen: chosen == .addFilms) { model.choose(.addFilms) }
                SidebarNews()
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .animation(.easeOut(duration: 0.2), value: [model.activity, model.tmdbActivity])
        }
        .navigationSplitViewColumnWidth(min: 200, ideal: 230, max: 320)
    }
}

/// One line of the sidebar. The chosen one is quiet, a little lighter than the rest: the Play button
/// stays the one solid amber thing on the page.
private struct SidebarRow: View {
    let name: String
    let symbol: String
    /// A cloud service's own, in place of the symbol.
    var picture: NSImage?
    var count: Int?
    var dimmed = false
    var chosen = false

    var body: some View {
        HStack(spacing: 6) {
            Label {
                Text(name).fontWeight(chosen ? .semibold : .regular).lineLimit(1).truncationMode(.middle).foregroundStyle(dimmed ? .secondary : .primary)
            } icon: {
                if let picture {
                    Image(nsImage: picture).resizable().interpolation(.high).frame(width: 19, height: 19).saturation(dimmed ? 0 : 1).opacity(dimmed ? 0.6 : 1)
                } else {
                    Image(systemName: symbol).foregroundStyle(dimmed ? AnyShapeStyle(.secondary) : AnyShapeStyle(Color.lamp))
                }
            }
            if let count, count > 0 {
                Spacer(minLength: 4)
                Text("\(count)").font(.callout).monospacedDigit().foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
        .background(QuietSelection())
        .listRowBackground(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(.white.opacity(chosen ? 0.13 : 0)).padding(.horizontal, 10))
    }
}

/// The way to the page for adding films, at the sidebar's foot. It looks like a row, and lights up like one.
private struct AddFilmsButton: View {
    let chosen: Bool
    let act: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: act) {
            Label { Text("Add Films and Shows").fontWeight(chosen ? .semibold : .regular).lineLimit(1) } icon: { Image(systemName: "plus").foregroundStyle(Color.lamp) }
                .padding(.horizontal, 8).padding(.vertical, 6)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(.white.opacity(chosen ? 0.13 : hovering ? 0.06 : 0)))
                .contentShape(RoundedRectangle(cornerRadius: 8))
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .padding(.horizontal, -6)
        .help("From a folder, a drive, the cloud, a NAS or a server")
        .accessibilityAddTraits(chosen ? .isSelected : [])
    }
}

/// Leaves out the filled highlight macOS draws behind a sidebar's chosen row (a row draws its own).
private struct QuietSelection: NSViewRepresentable {
    final class Finder: NSView {
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            quieten()
        }

        func quieten() {
            var view = superview
            while let here = view, !(here is NSTableView) { view = here.superview }
            if let table = view as? NSTableView, table.selectionHighlightStyle != .none { table.selectionHighlightStyle = .none }
        }
    }

    func makeNSView(context: Context) -> Finder { Finder() }
    func updateNSView(_ view: Finder, context: Context) { view.quieten() }
}

/// A drive's right-click menu in the sidebar.
private struct DriveMenu: View {
    let model: LibraryModel
    let drive: DriveSummary

    var body: some View {
        if let server = drive.server, let why = drive.wants { Button("Sign In…") { model.signIn(to: server, because: why) } }
        // (A server that didn't answer may do so by now.)
        Button("Look Through Again") { model.lookAgain(drive) }.disabled(drive.server == nil ? !drive.connected : drive.wants != nil)
        if drive.server == nil { Button("Show in Finder") { model.showInFinder(drive) }.disabled(!drive.connected) }
        Button("Add Another Folder from “\(drive.name)”…") {
            if let server = drive.server { model.chooseFolder(on: server) } else { model.chooseFolders(startingAt: drive.url) }
        }
        .disabled(drive.server == nil && !drive.connected)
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
        Button("Look Through Again") { model.lookAgain(folder) }.disabled(folder.address == nil && folder.url == nil)
        if folder.address == nil { Button("Show in Finder") { model.showInFinder(folder) }.disabled(folder.url == nil) }
        Button("Change Folder…") { model.chooseNewPlace(for: folder) }
        Divider()
        Button("Remove “\(folder.name)” from Library…") { model.askToRemove(folder) }
    }
}

/// A film's or an episode's right-click menu.
struct EntryMenu: View {
    let model: LibraryModel
    let entry: LibraryEntry
    var inContinueWatching = false

    var body: some View {
        let started = model.progress(entry) != nil
        Button(started ? "Resume" : "Play") { model.play(entry, start: started ? .resume : .usual) }
        if started { Button("Start Over") { model.play(entry, start: .beginning) } }
        Divider()
        if model.isWatched(entry) {
            Button("Mark as Unwatched") { model.setWatched([entry], false) }
        } else {
            Button("Mark as Watched") { model.setWatched([entry], true) }
        }
        if entry.kind != .server { Button("Show in Finder") { model.showInFinder(entry) }.disabled(!entry.connected || entry.missing) }
        if entry.episode == nil, model.tmdbAvailable { Button("Fix the Match…") { model.fixing = entry } }
        if inContinueWatching { Button("Remove from Continue Watching") { model.forgetPlace(entry) } }
        Button("Remove from Library") { model.hide([entry]) }
    }
}

/// A show's right-click menu.
struct ShowMenu: View {
    let model: LibraryModel
    let show: LibraryShow

    var body: some View {
        if let next = model.nextUp(in: show) {
            let started = model.progress(next) != nil
            Button(next.episode.map { "\(started ? "Resume" : "Play") \($0.code)" } ?? "Play") {
                model.play(next, start: started ? .resume : .usual)
            }
            if started { Button("Start Over") { model.play(next, start: .beginning) } }
            Divider()
            if next.kind != .server { Button("Show in Finder") { model.showInFinder(next) }.disabled(!next.connected || next.missing) }
        }
        let watched = show.episodes.filter { model.isWatched($0) }.count
        if watched < show.episodes.count { Button("Mark All as Watched") { model.setWatched(show.episodes, true) } }
        if watched > 0 { Button("Mark All as Unwatched") { model.setWatched(show.episodes, false) } }
        if model.tmdbAvailable { Button("Fix the Match…") { model.fixing = show.episodes[0] } }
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
                    EntryGrid(model: model, title: "“\(model.searchText)”", entries: model.searchResults,
                              people: model.searchText.count > 2 ? model.people(named: model.searchText.trimmingCharacters(in: .whitespaces)) : [])
                } else {
                switch model.section ?? .home {
                case .home: HomeView(model: model)
                case .films: EntryGrid(model: model, title: "Films", entries: model.films)
                case .shows: ShowsGrid(model: model)
                case .needsALook: NeedsALookView(model: model)
                case .addFilms: AddFilmsView(model: model)
                case .drive(let id):
                    EntryGrid(model: model, title: model.drives.first { $0.id == id }?.name ?? "Drive", entries: model.cards(for: model.entries(on: id)))
                        .environment(\.showsSources, false)
                case .folder(let id):
                    EntryGrid(model: model, title: model.folder(id)?.name ?? "Folder", entries: model.cards(for: model.entries(inFolder: id)))
                }
                }
            }
            .navigationDestination(for: LibraryModel.Page.self) { page in
                switch page {
                case .show(let name): if let show = model.show(named: name) { ShowView(model: model, show: show) }
                case .film(let id): if let film = model.entry(id) { FilmView(model: model, entry: film) }
                case .person(let id): if let person = model.person(id) { PersonView(model: model, person: person) }
                }
            }
        }
        .background(Color.night)
    }
}

private struct HomeView: View {
    @Bindable var model: LibraryModel

    var body: some View {
        // (The banner is the first of Continue Watching already.)
        let others = model.continueWatching.filter { $0.id != featured?.entry.id }
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                // Something that can play now: what the viewer was watching, else the newest arrival.
                if let hero = featured {
                    let entry = hero.entry
                    let art = Backdrop.art(for: entry)
                    HeroHeader(model: model, entry: entry, key: art.key, source: art.source) {
                        Text(hero.label.uppercased()).font(.callout.weight(.semibold)).tracking(1.6).foregroundStyle(.white.opacity(0.72))
                        TitleArt(model: model, entry: entry)
                        TitleFacts(entry: entry)
                        if let detail = entry.episode == nil ? nil : facts(entry) { Text(detail).font(.title3.weight(.medium)).lineLimit(1) }
                        if let plot = entry.episode == nil ? entry.plot : entry.showPlot { HomePlot(text: plot) }
                        PlayButtons(model: model, entry: entry, page: page(of: entry))
                    }
                    .id(pageTop)
                    .contextMenu { EntryMenu(model: model, entry: entry, inContinueWatching: model.continueWatching.contains(entry)) }
                } else {
                    Color.clear.frame(height: 60) // room under the toolbar
                }
                VStack(alignment: .leading, spacing: 30) {
                    if !others.isEmpty { Shelf(model: model, title: "Continue Watching", entries: others) }
                    PosterShelf(model: model, title: "Recently Added", entries: model.recentlyAdded)
                }
                .padding(.top, 22)
                .padding(.bottom, 36)
            }
        }
        .ignoresSafeArea(.container, edges: .top)
        .scrollEdgeEffectStyle(.soft, for: .top)
        .toned(model, by: featured?.entry)
        .keyboardPage(model) {
            [featured.map { model.buttonStops($0.entry, page: page(of: $0.entry)) } ?? [],
             others.map { entry in Stop(id: "card-\(entry.id)") { model.play(entry, start: .resume) } },
             model.posterStops(model.recentlyAdded)]
        }
    }

    private func page(of entry: LibraryEntry) -> LibraryModel.Page { entry.episode == nil ? .film(entry.id) : .show(entry.title) }

    private var featured: (entry: LibraryEntry, label: String)? {
        if let carryOn = model.continueWatching.first(where: \.connected) {
            return (carryOn, model.isUpNext(carryOn) ? "Up next" : "Continue watching")
        }
        if let newest = model.recentlyAdded.first(where: { $0.connected && !$0.missing }) { return (newest, "Recently added") }
        return nil
    }
}

/// The top of Home, a film or a show (D44): the backdrop runs the full width, under the glass
/// sidebar and toolbar; it drifts slower than the page and softens as it scrolls away, and the
/// words sit over its foot. A page eases in as it opens: a gentle zoom, or just a fade with Reduce Motion.
struct HeroHeader<Words: View>: View {
    let model: LibraryModel
    let entry: LibraryEntry
    let key: String
    let source: URL?
    let poster: URL?
    @ViewBuilder let words: () -> Words
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var posterArt: NSImage?
    @State private var shown = false
    /// The softened copy is made once the page has opened: it's unseen until the page scrolls.
    @State private var softReady = false
    @State private var previewPlays = false
    @State private var isAway = false
    @Environment(\.pageTone) private var tone
    @Environment(\.libraryPage) private var page
    /// Its poster came flying from the page before (PosterFlight.swift): it's there when that one lands.
    @State private var flewIn: Bool

    init(model: LibraryModel, entry: LibraryEntry, key: String, source: URL?, poster: URL? = nil, @ViewBuilder words: @escaping () -> Words) {
        self.model = model
        self.entry = entry
        self.key = key
        self.source = source
        self.poster = poster
        self.words = words
        _posterArt = State(initialValue: poster == nil ? nil : model.pictures.cachedArt(key + "-poster", from: poster))
        _flewIn = State(initialValue: model.flights.isComing(key))
    }

    var body: some View {
        let still = reduceMotion
        ZStack(alignment: .bottomLeading) {
            // Most of the window's height, and more when the words need it: they never climb into the title bar.
            Color.clear.frame(width: 1).containerRelativeFrame(.vertical) { height, _ in min(max(height * 0.62, 380), 640) }
            HStack(alignment: .bottom, spacing: 24) {
                if let posterArt {
                    Color.clear.frame(width: 150, height: 225)
                        .overlay { Image(nsImage: posterArt).resizable().aspectRatio(contentMode: .fill) } // (whatever its own shape)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                        .shadow(color: .black.opacity(0.5), radius: 18, y: 8)
                        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { model.flights.isAt(key, wide: false, $0) }
                        .opacity(model.flights.isComing(key) ? 0 : shown || flewIn ? 1 : 0)
                        .transition(.opacity)
                }
                VStack(alignment: .leading, spacing: 10) { words() }
                    .opacity(shown ? 1 : 0)
                    .offset(y: shown || still ? 0 : 14)
                    .environment(\.previewIsPlaying, previewPlays)
                    .foregroundStyle(.white)
                    .frame(maxWidth: 660, alignment: .leading)
            }
            .padding(.horizontal, 40)
            .padding(.top, 62) // the title bar, and a little air
            .padding(.bottom, 28)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            // The picture: sharp at rest, with a softened copy fading in over it as the page scrolls. It
            // fills the hero's box without setting its size (a picture's own shape would push the words down).
            Color.clear
                .overlay {
                    ZStack {
                        // (Home's is simply there; a page's comes up out of its colour, under the picture flying in.)
                        Backdrop(model: model, entry: entry, key: key, source: source)
                            .opacity(model.flights.isSpreading(key, on: page) ? 0 : shown || still || model.pages.isEmpty ? 1 : 0)
                        PreviewView(model: model, entry: model.previewed(entry), isPlaying: $previewPlays, isAway: isAway || model.live.open != nil)
                        if !still, softReady {
                            Backdrop(model: model, entry: entry, key: key, source: source)
                                .blur(radius: 26, opaque: true)
                                .visualEffect { content, proxy in content.opacity(HeroDepth.softness(proxy)) }
                        }
                    }
                    .visualEffect { content, proxy in content.offset(y: still ? 0 : HeroDepth.drift(proxy)) }
                    .scaleEffect(shown || still ? 1 : 1.04)
                }
                // Shades: the page's own colour at the foot, a little on the left for the words, a little at the top
                // for the toolbar. They go under the sidebar with the picture, so its colour fades away there too.
                // (Masks, not gradients of the colour: so it can flow into another.)
                .overlay {
                    tone.mask(LinearGradient(stops: [.init(color: .white, location: 0), .init(color: .white.opacity(0.72), location: 0.2), .init(color: .clear, location: 0.62)],
                                             startPoint: .bottom, endPoint: .top))
                }
                .overlay { tone.mask(LinearGradient(colors: [.white.opacity(0.68), .white.opacity(0.4), .clear], startPoint: .leading, endPoint: UnitPoint(x: 0.8, y: 0.5))) }
                .overlay { LinearGradient(colors: [.black.opacity(0.35), .clear], startPoint: .top, endPoint: UnitPoint(x: 0.5, y: 0.24)) }
                .clipped()
                .backgroundExtensionEffect()
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { model.flights.isAt(key, wide: true, $0) }
                // An opened poster's picture spreads over this one, and under the words.
                .overlay { FlightLayer(flights: model.flights, page: page, wide: true) }
        }
        .onScrollVisibilityChange(threshold: 0.55) { isAway = !$0 }
        .onAppear { withAnimation(.easeOut(duration: still ? 0.25 : 0.55)) { shown = true } }
        .task {
            try? await Task.sleep(for: .milliseconds(800))
            softReady = true
        }
        .task(id: key + (poster?.path ?? "")) {
            guard let poster else { return posterArt = nil } // ("Use No Match" takes it away)
            let image = await model.pictures.art(key + "-poster", from: poster, longestSide: 720)
            withAnimation(.easeOut(duration: 0.25)) { posterArt = image }
        }
    }
}

/// The story in Home's banner: it steps aside while a preview plays, and the title settles down in its place.
private struct HomePlot: View {
    let text: String
    @Environment(\.previewIsPlaying) private var previewIsPlaying

    var body: some View {
        if !previewIsPlaying {
            Text(text).font(.body).foregroundStyle(.white.opacity(0.78)).lineLimit(3).frame(maxWidth: 560, alignment: .leading)
                // (The lines above move through its place: it's gone before they come, and back once they've left.)
                .transition(.asymmetric(insertion: .opacity.animation(.easeOut(duration: 0.35).delay(PreviewView.fade * 0.75)), removal: .opacity.animation(.easeOut(duration: 0.18))))
        }
    }
}

/// How a hero answers the page scrolling (0 at rest), worked out from where it is, with no state to update.
private enum HeroDepth {
    /// How far the page has scrolled past the hero's top, in points.
    static func scrolled(_ proxy: GeometryProxy) -> CGFloat { max(0, -proxy.frame(in: .scrollView(axis: .vertical)).minY) }
    /// The picture drifts down at 40% of the page's speed, so it seems to sit further back.
    static func drift(_ proxy: GeometryProxy) -> CGFloat { scrolled(proxy) * 0.4 }
    /// The softened copy fades in over the first 320 points.
    static func softness(_ proxy: GeometryProxy) -> Double { Double(min(scrolled(proxy) / 320, 1)) }
}

/// A titled row of 16:9 cards (Continue Watching): as many fit across as the window allows, at
/// least 260 points each; the row settles on a card when scrolled.
private struct Shelf: View {
    @Bindable var model: LibraryModel
    let title: String
    let entries: [LibraryEntry]
    @State private var width: CGFloat = 900

    var body: some View {
        let size = ShelfSize(width: width, minimum: 260)
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.shelfTitle).padding(.horizontal, ShelfSize.margin)
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(alignment: .top, spacing: ShelfSize.spacing) {
                    ForEach(entries) { entry in
                        EntryCard(model: model, entry: entry).frame(width: size.card).id("card-\(entry.id)")
                            .contextMenu { EntryMenu(model: model, entry: entry, inContinueWatching: true) }
                    }
                }
                .scrollTargetLayout()
                .padding(.vertical, 14) // room for a card's lift and shadow
            }
            .contentMargins(.horizontal, ShelfSize.margin, for: .scrollContent)
            .scrollTargetBehavior(.viewAligned)
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
    }
}

/// How wide a shelf's cards are, so a whole number of them fill the window's width.
struct ShelfSize {
    static let margin: CGFloat = 40
    static let spacing: CGFloat = 20
    let card: CGFloat

    init(width: CGFloat, minimum: CGFloat) {
        let room = max(width - Self.margin * 2, minimum)
        let count = max(2, Int((room + Self.spacing) / (minimum + Self.spacing)))
        card = (room - Self.spacing * CGFloat(count - 1)) / CGFloat(count)
    }
}

private struct EntryGrid: View {
    @Bindable var model: LibraryModel
    let title: String
    let entries: [LibraryEntry]
    /// Searching: people whose name was typed.
    var people: [PersonInLibrary] = []
    @State private var width: CGFloat = 900

    var body: some View {
        let people = people.prefix(12).map(\.credit)
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text(title).font(.pageTitle).id(pageTop)
                if !people.isEmpty {
                    PeopleShelf(model: model, title: nil, people: people).padding(.horizontal, -ShelfSize.margin)
                } else if entries.isEmpty, title.hasPrefix("“") {
                    Text("Nothing in your library matches. Try part of a title, a genre or someone’s name.").font(.title3).foregroundStyle(.secondary)
                }
                LazyVGrid(columns: PosterGrid.columns, alignment: .leading, spacing: 26) {
                    ForEach(entries) { entry in
                        PosterCard(model: model, entry: entry, subtitle: entry.episode == nil ? nil : model.show(named: entry.title).map(episodeCount))
                            .id("poster-\(entry.id)")
                    }
                }
            }
            .padding([.horizontal, .bottom], ShelfSize.margin)
            .padding(.top, 14)
        }
        .scrollEdgeEffectStyle(.soft, for: .top)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .arrives()
        .keyboardPage(model) { [model.personStops(people, "cast")] + PosterGrid.rows(model.posterStops(entries), width: width) }
    }
}

private struct ShowsGrid: View {
    @Bindable var model: LibraryModel
    @State private var width: CGFloat = 900

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text("Shows").font(.pageTitle).id(pageTop)
                LazyVGrid(columns: PosterGrid.columns, alignment: .leading, spacing: 26) {
                    ForEach(model.shows) { show in
                        PosterCard(model: model, entry: show.episodes[0], subtitle: episodeCount(show)).id("poster-\(show.episodes[0].id)")
                    }
                }
            }
            .padding([.horizontal, .bottom], ShelfSize.margin)
            .padding(.top, 14)
        }
        .scrollEdgeEffectStyle(.soft, for: .top)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .arrives()
        .keyboardPage(model) { PosterGrid.rows(model.posterStops(model.shows.map { $0.episodes[0] }), width: width) }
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
                    .overlay(alignment: .bottom) { ProgressLine(value: model.progress(entry)) }
                    .overlay(alignment: .topLeading) { SourceBadge(source: entry.source) }
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                    .ring("card-\(entry.id)", in: RoundedRectangle(cornerRadius: 16))
                    .lift(hovering)
                    .comesAlive(model, entry, .still, hovering: hovering)
                Group {
                    Text(entry.title).font(.cardTitle).lineLimit(1)
                    Text(line).font(.body).foregroundStyle(.secondary).lineLimit(1)
                    if !entry.connected { NotConnected(entry: entry) }
                }
                .stepsAside(for: entry, .still, model)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .hovers($hovering)
        .accessibilityLabel(spoken(entry, model))
    }

    /// "S1 · E3  Low Tide · 38 min left", or "Next: S1 · E4  The Keeper’s Daughter".
    private var line: String {
        if model.isUpNext(entry) { return entry.detail.map { "Next: " + $0 } ?? "Next episode" }
        return facts(entry, progress: model.progress(entry)) ?? " "
    }
}

/// A row of posters (Recently Added): as many fit across as the window allows, at least 150 points each.
struct PosterShelf: View {
    @Bindable var model: LibraryModel
    let title: String
    let entries: [LibraryEntry]
    @State private var width: CGFloat = 900

    var body: some View {
        let size = ShelfSize(width: width, minimum: 150)
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.shelfTitle).padding(.horizontal, ShelfSize.margin)
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(alignment: .top, spacing: ShelfSize.spacing) {
                    ForEach(entries) { entry in PosterCard(model: model, entry: entry).frame(width: size.card).id("poster-\(entry.id)") }
                }
                .scrollTargetLayout()
                .padding(.vertical, 14) // room for a card's lift and shadow
            }
            .contentMargins(.horizontal, ShelfSize.margin, for: .scrollContent)
            .scrollTargetBehavior(.viewAligned)
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
    }
}

/// A film's or a show's poster (2:3): the viewer's own artwork or one fetched online, else one
/// made from the film's own frame. A film opens its page; a show, its seasons.
struct PosterCard: View {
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
    fileprivate static func wanted(_ entry: LibraryEntry) -> (key: String, source: URL?, id: String) {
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
            .accessibilityLabel(isShow ? showLabel : spoken(entry, model))
    }

    /// A film watched (and not being watched again), or a show with every episode watched.
    private func ticked(isShow: Bool) -> Bool {
        if isShow { return model.show(named: entry.title)?.episodes.allSatisfy { model.isWatched($0) } ?? false }
        return model.isWatched(entry) && model.progress(entry) == nil
    }

    private var showLabel: String {
        var parts = [entry.title, subtitle ?? "show"]
        if ticked(isShow: true) { parts.append("all watched") }
        if !entry.connected { parts.append(entry.kind == .cloud || entry.kind == .server ? entry.notHere : "on “\(entry.drive)”, not connected") }
        else if let source = model.source(of: entry, isShow: true) { parts.append(source.words) }
        return parts.joined(separator: ", ")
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
                        Image(nsImage: poster).resizable().aspectRatio(contentMode: .fill).transition(.opacity)
                    } else {
                        StandInPoster(model: model, entry: entry)
                    }
                }
                .overlay(alignment: .bottom) { if !isShow { ProgressLine(value: model.progress(entry)) } }
                .overlay(alignment: .topTrailing) { if ticked(isShow: isShow) { WatchedTick() } }
                .overlay(alignment: .topLeading) { SourceBadge(source: model.source(of: entry, isShow: isShow)) }
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .opacity(entry.connected && !entry.missing ? 1 : 0.5)
                .ring("poster-\(entry.id)", in: RoundedRectangle(cornerRadius: 16))
                .lift(hovering)
                .comesAlive(model, entry, .poster, hovering: hovering)
                .task(id: wanted.id) {
                    guard artFor != wanted.id || art == nil else { return }
                    let image = await model.pictures.art(wanted.key, from: wanted.source, longestSide: 720)
                    withAnimation(.easeOut(duration: 0.25)) {
                        art = image
                        artFor = wanted.id
                    }
                }
            Group {
                Text(entry.title).font(.cardTitle).lineLimit(1)
                Text(subtitle ?? (isShow ? "Show" : facts(entry, progress: model.progress(entry)) ?? " ")).font(.callout).foregroundStyle(.secondary).lineLimit(1)
                if !entry.connected { NotConnected(entry: entry) }
            }
            .stepsAside(for: entry, .poster, model)
        }
        .contentShape(Rectangle())
        .hovers($hovering)
    }
}

/// A card's poster as it is now, filling whatever box it's given.
struct PosterFace: View {
    let model: LibraryModel
    let entry: LibraryEntry
    /// For one that no card has read from disk yet.
    var reads = false
    @State private var read: NSImage?

    var body: some View {
        let wanted = PosterCard.wanted(entry)
        Color.clear.overlay {
            if let art = read ?? model.pictures.cachedArt(wanted.key, from: wanted.source) {
                Image(nsImage: art).resizable().aspectRatio(contentMode: .fill)
            } else {
                StandInPoster(model: model, entry: entry)
            }
        }
        .task(id: wanted.source) { if reads { read = await model.pictures.art(wanted.key, from: wanted.source, longestSide: 720) } }
    }
}

/// A poster made from the film's own frame when no poster is known (D43): the frame, darkened at
/// its foot and top, with a short line of Lamp, the title in Tunnel's serif and the year beneath.
private struct StandInPoster: View {
    let model: LibraryModel
    let entry: LibraryEntry

    var body: some View {
        // The card's box sets the size; the frame only fills it (its own shape would push the words off the card).
        Color.clear
            .overlay { CardPicture(model: model, entry: entry, otherwise: PosterCard.wanted(entry).source == nil ? .artwork : .nothing) } // (nothing while its poster is on its way)
            .overlay {
                LinearGradient(stops: [.init(color: .black.opacity(0.92), location: 0), .init(color: .black.opacity(0.4), location: 0.42),
                                       .init(color: .black.opacity(0.1), location: 0.7), .init(color: .black.opacity(0.45), location: 1)],
                               startPoint: .bottom, endPoint: .top)
            }
            .overlay(alignment: .bottomLeading) {
            VStack(alignment: .leading, spacing: 7) {
                Capsule().fill(Color.lamp).frame(width: 22, height: 2.5)
                Text(entry.title).font(.system(size: 19, weight: .semibold, design: .serif)).foregroundStyle(.white)
                    .lineLimit(4).minimumScaleFactor(0.7)
                if let line = entry.episode != nil ? "Show" : entry.year.map(String.init) {
                    Text(line.uppercased()).font(.caption.weight(.semibold)).tracking(1.4).foregroundStyle(.white.opacity(0.7))
                }
            }
            .padding(13)
            }
            .clipped()
    }
}

/// A wide picture for the top of Home or a page: the viewer's own backdrop (or one fetched online),
/// else a frame from the film.
struct Backdrop: View {
    let model: LibraryModel
    let entry: LibraryEntry
    let key: String
    let source: URL?
    @State private var art: NSImage?
    @State private var artFor: String?

    /// For Home: a film's own backdrop, or an episode's show's.
    static func art(for entry: LibraryEntry) -> (key: String, source: URL?) {
        entry.episode != nil ? ("show-\(entry.title)", entry.showBackdrop) : ("\(entry.id)", entry.backdrop)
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
        Color.clear.overlay {
            // The film's frame only while there's no backdrop (it can mean reading the film itself).
            if let art, artFor == wanted {
                Image(nsImage: art).resizable().aspectRatio(contentMode: .fill).transition(.opacity)
            } else {
                CardPicture(model: model, entry: entry, otherwise: source == nil ? .softened : .nothing).transition(.opacity)
            }
        }
        .clipped()
        .task(id: wanted) {
            guard artFor != wanted || art == nil else { return }
            let image = await model.pictures.art(key + "-backdrop", from: source, longestSide: 1800)
            withAnimation(.easeOut(duration: 0.3)) {
                art = image
                artFor = wanted
            }
        }
    }
}

/// "2 seasons · 14 episodes", or "4 episodes".
func episodeCount(_ show: LibraryShow) -> String {
    let seasons = show.seasons.filter { $0 != 0 }.count, episodes = show.episodes.count
    return (seasons > 1 ? "\(seasons) seasons · " : "") + "\(episodes) episode\(episodes == 1 ? "" : "s")"
}

func length(_ seconds: Double) -> String {
    let minutes = Int((seconds / 60).rounded())
    guard minutes >= 60 else { return "\(max(1, minutes)) min" }
    return minutes % 60 == 0 ? "\(minutes / 60) h" : "\(minutes / 60) h \(minutes % 60) min"
}

func left(_ seconds: Double) -> String { length(seconds) + " left" }

/// The film's own picture: a frame from it, made once. Where there can't be one (it's in the cloud or on a
/// server and hasn't been played, or its drive is away), its artwork; and a quiet symbol only when it has
/// neither. A picture that arrives fades in.
struct CardPicture: View {
    /// What to show without a frame. A poster is upright, so on a wide card it stands in front of itself, softened;
    /// at the top of a page only the softened one shows, under the words.
    enum Otherwise { case artwork, softened, nothing }

    let model: LibraryModel
    let entry: LibraryEntry
    let otherwise: Otherwise
    /// The picture, and which film it's from (a show's card can come to stand for another episode).
    @State private var image: NSImage?
    @State private var imageFor: Int64?
    /// Its artwork, and which artwork that is (Fix the Match gives it another).
    @State private var art: NSImage?
    @State private var artFor: String?

    init(model: LibraryModel, entry: LibraryEntry, otherwise: Otherwise = .artwork) {
        self.model = model
        self.entry = entry
        self.otherwise = otherwise
        _image = State(initialValue: model.pictures.cachedFrame(entry.id))
        _imageFor = State(initialValue: entry.id)
        // (A film that's here gets its frame in a moment: its artwork would only flash by.)
        guard otherwise != .nothing, entry.isFar || !entry.connected else { return }
        let known = Self.artwork(of: entry)
        _art = State(initialValue: known.lazy.compactMap { model.pictures.cachedArt($0.key, from: $0.source) }.first)
        _artFor = State(initialValue: Self.name(known))
    }

    /// A title's artwork, the best for a wide card first: an episode's own still, the backdrop, the poster. Under
    /// the same names and sizes as the page's top and the posters use, so each is read once for all of them.
    static func artwork(of entry: LibraryEntry) -> [(key: String, source: URL, size: Int)] {
        let wide = Backdrop.art(for: entry), poster = PosterCard.wanted(entry)
        return [("\(entry.id)-thumb", entry.thumb, 720), (wide.key + "-backdrop", wide.source, 1800), (poster.key, poster.source, 720)]
            .compactMap { key, source, size in source.map { (key, $0, size) } }
    }

    private static func name(_ artwork: [(key: String, source: URL, size: Int)]) -> String { artwork.map(\.source.path).joined(separator: "|") }

    var body: some View {
        let known = otherwise == .nothing ? [] : Self.artwork(of: entry), wanted = Self.name(known)
        // Its box says how big it is. The picture only fills it, and is cut to it: a wide film's (2.39:1) or an upright
        // one's own shape would make the card as wide or as tall, over its neighbours and under the sidebar.
        LinearGradient(colors: [Color(white: 0.16), Color(white: 0.08)], startPoint: .top, endPoint: .bottom)
            .overlay {
                if let image, imageFor == entry.id {
                    Image(nsImage: image).resizable().aspectRatio(contentMode: .fill).transition(.opacity)
                } else if let art, artFor == wanted {
                    standIn(art).transition(.opacity)
                } else {
                    Image(systemName: entry.episode == nil ? "film" : "tv").font(.system(size: 26)).foregroundStyle(.white.opacity(0.25))
                }
            }
        .opacity(entry.connected && !entry.missing ? 1 : 0.45)
        .clipped()
        .task(id: "\(entry.id)-\(entry.connected)-\(entry.isAway)-\(wanted)") {
            guard imageFor != entry.id || image == nil else { return }
            if let made = await model.pictures.frame(for: entry) {
                return withAnimation(.easeOut(duration: 0.25)) {
                    image = made
                    imageFor = entry.id
                }
            }
            guard art == nil || artFor != wanted else { return }
            for each in known {
                guard let found = await model.pictures.art(each.key, from: each.source, longestSide: each.size) else { continue }
                return withAnimation(.easeOut(duration: 0.25)) {
                    art = found
                    artFor = wanted
                }
            }
        }
    }

    @ViewBuilder private func standIn(_ art: NSImage) -> some View {
        if art.size.width > art.size.height {
            Image(nsImage: art).resizable().aspectRatio(contentMode: .fill)
        } else {
            Color.clear
                .overlay { Image(nsImage: art).resizable().aspectRatio(contentMode: .fill).blur(radius: 24, opaque: true).overlay(.black.opacity(0.35)) }
                .overlay { if otherwise == .artwork { Image(nsImage: art).resizable().aspectRatio(contentMode: .fit).shadow(color: .black.opacity(0.5), radius: 10) } }
        }
    }
}

struct ProgressLine: View {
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

struct NotConnected: View {
    let entry: LibraryEntry

    var body: some View {
        Label(entry.notHere, systemImage: entry.kind == .cloud ? CloudDrive.symbol(entry.drive) : entry.kind == .server ? "server.rack" : "externaldrive.badge.xmark")
            .font(.callout.weight(.medium))
            .foregroundStyle(.secondary)
            .lineLimit(1)
    }
}

/// "2026 · 1 h 48 min", or "S1 · E3  Low Tide · 52 min" for an episode; "38 min left" once started.
func facts(_ entry: LibraryEntry, short: Bool = false, progress: Double? = nil) -> String? {
    var parts: [String] = []
    if !short, let detail = entry.detail { parts.append(detail) }
    if let duration = entry.duration, duration > 0 {
        parts.append(progress.map { left(duration * (1 - $0)) } ?? length(duration))
    }
    if entry.missing { parts.append("missing") }
    return parts.isEmpty ? nil : parts.joined(separator: " · ")
}

/// What VoiceOver says for a film or an episode: its name, how far the viewer got, and whether it can play.
@MainActor func spoken(_ entry: LibraryEntry, _ model: LibraryModel) -> String {
    var parts = [entry.episode.map { $0.season == 0 ? "\(entry.title), special \($0.episode)" : "\(entry.title), season \($0.season), episode \($0.episode)" } ?? entry.title]
    if let progress = model.progress(entry), let duration = entry.duration, duration > 0 {
        parts.append(left(duration * (1 - progress)))
    } else if model.isUpNext(entry) {
        parts.append("next episode")
    } else if model.isWatched(entry) {
        parts.append("watched")
    }
    if entry.missing { parts.append("missing") }
    if !entry.connected { parts.append(entry.kind == .cloud || entry.kind == .server ? entry.notHere : "on “\(entry.drive)”, not connected") }
    else if let source = entry.source { parts.append(source.words) }
    return parts.joined(separator: ", ")
}

/// Play, or Resume and Start Over with the time left: the top of Home, a film's page and a show's.
struct PlayButtons: View {
    let model: LibraryModel
    let entry: LibraryEntry
    /// A film's page adds its tick, which marks it watched or not.
    var withTick = false
    /// Home adds More Info: the film's or the show's page.
    var page: LibraryModel.Page?

    var body: some View {
        ViewThatFits(in: .horizontal) {
            buttons(short: false)
            buttons(short: true)
            buttons(short: true, withTimeLeft: false)
        }
        .padding(.top, 6)
    }

    private func buttons(short: Bool, withTimeLeft: Bool = true) -> some View {
        let episode = entry.episode.map { " \($0.code)" } ?? "", progress = model.progress(entry)
        return HStack(spacing: 12) {
            if progress != nil {
                Button { model.play(entry, start: .resume) } label: { Label("Resume" + episode, systemImage: "play.fill") }
                    .buttonStyle(PillButtonStyle(prominent: true)).ring("button-play", in: Capsule())
                Button { model.play(entry, start: .beginning) } label: {
                    if short { Image(systemName: "arrow.counterclockwise").frame(height: 20) } else { Label("Start Over", systemImage: "arrow.counterclockwise") }
                }
                .buttonStyle(PillButtonStyle()).ring("button-over", in: Capsule())
                .accessibilityLabel("Start Over")
                .help("Play\(episode) from the beginning")
            } else {
                Button { model.play(entry) } label: { Label("Play" + episode, systemImage: "play.fill") }
                    .buttonStyle(PillButtonStyle(prominent: true)).ring("button-play", in: Capsule())
            }
            if let page {
                NavigationLink(value: page) { Label("More Info", systemImage: "info.circle") }
                    .buttonStyle(PillButtonStyle()).ring("button-info", in: Capsule())
            }
            if withTick { WatchedButton(model: model, entry: entry).ring("button-tick", in: Circle()) }
            if withTimeLeft, let progress, let duration = entry.duration, duration > 0 {
                Text(left(duration * (1 - progress))).font(.body).foregroundStyle(.white.opacity(0.7)).padding(.leading, 4)
            }
        }
        .fixedSize()
    }
}

/// A film's tick beside Play: lit in Lamp once it's watched; a click marks it either way.
struct WatchedButton: View {
    let model: LibraryModel
    let entry: LibraryEntry
    var size: CGFloat = 42

    var body: some View {
        let watched = model.isWatched(entry)
        Button { withAnimation(.snappy(duration: 0.25)) { model.setWatched([entry], !watched) } } label: {
            Image(systemName: "checkmark")
                .font(.system(size: size * 0.38, weight: .bold))
                .foregroundStyle(watched ? Color.black.opacity(0.85) : .white)
                .frame(width: size, height: size)
                .tunnelGlass(.regular, interactive: true, tint: watched ? .lamp : nil, in: Circle())
        }
        .buttonStyle(.plain)
        .help(watched ? "Watched. Click to mark it unwatched." : "Mark as Watched")
        .accessibilityLabel(watched ? "Watched" : "Mark as Watched")
        .accessibilityHint(watched ? "Marks it unwatched" : "")
    }
}

/// The tick on a watched film's or episode's picture.
struct WatchedTick: View {
    var body: some View {
        Image(systemName: "checkmark")
            .font(.system(size: 10, weight: .heavy))
            .foregroundStyle(Color.black.opacity(0.85))
            .frame(width: 22, height: 22)
            .background(Circle().fill(Color.lamp))
            .shadow(color: .black.opacity(0.45), radius: 3, y: 1)
            .padding(8)
            .accessibilityHidden(true) // the card says "watched"
    }
}

// MARK: - First run

/// Nothing added yet (design round 1's first run): where are your films and shows?
private struct FirstRunView: View {
    @Bindable var model: LibraryModel
    @State private var width: CGFloat = 960

    var body: some View {
        ScrollView {
            VStack(spacing: 26) {
                TunnelMark(motion: .draw).frame(width: 96, height: 96)
                VStack(spacing: 10) {
                    Text("Welcome to Tunnel").font(.system(size: 34, weight: .bold))
                    Text("Show Tunnel where your films and shows are. It builds your library from them and never moves or changes a file.")
                        .font(.system(size: 16)).foregroundStyle(.white.opacity(0.75)).multilineTextAlignment(.center).frame(maxWidth: 520)
                }
                SourcesGrid(model: model, columns: SourcesGrid.columns(in: min(width - 96, 860))).frame(maxWidth: 860)
                if let activity = model.activity {
                    HStack(spacing: 8) { ProgressView().controlSize(.small); Text(activity).foregroundStyle(.secondary) }
                }
                VStack(spacing: 10) {
                    Text("Private by design").font(.system(size: 13, weight: .semibold))
                    Text("Tunnel works without the internet and never tracks you. It only goes online for what you switch on or open yourself.")
                        .font(.system(size: 13)).foregroundStyle(.secondary).multilineTextAlignment(.center).frame(maxWidth: 520)
                    if model.tmdbAvailable {
                        Toggle("Fetch posters and details online", isOn: $model.tmdbOn).toggleStyle(.switch).fixedSize()
                        TMDBCredit()
                    }
                }
                Text("Just want to watch something? Drop a file onto this window to play it now.")
                    .font(.system(size: 13)).foregroundStyle(.secondary)
                SidebarNews().frame(maxWidth: 280) // for people who only open files and never see the sidebar
            }
            .padding(48)
            .frame(maxWidth: .infinity)
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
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
                Image(systemName: item.cloud?.symbol ?? (item.server == nil ? "externaldrive.badge.xmark" : "server.rack")).font(.system(size: 30)).foregroundStyle(Color.lamp)
                VStack(alignment: .leading, spacing: 6) {
                    Text(item.headline).font(.system(size: 19, weight: .semibold)).fixedSize(horizontal: false, vertical: true)
                    if !item.facts.isEmpty { Text(item.facts).font(.system(size: 13)).foregroundStyle(.secondary) }
                }
            }
            Text(item.cloud.map { cloud in cloud.app == nil ? "Its files aren’t on this Mac at the moment. Your place, artwork and history stay here."
                    : "\(cloud.service) shows its files only while it’s running. Your place, artwork and history stay here." }
                ?? item.server.map { "\($0.why) Your place, artwork and history stay here." }
                ?? "Your place, artwork and history stay here while the drive is away.")
                .font(.system(size: 14)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            if let problem = model.connectProblem {
                Label(problem, systemImage: "exclamationmark.triangle").font(.system(size: 13)).fixedSize(horizontal: false, vertical: true)
            }
            HStack {
                if model.connecting {
                    ProgressView().controlSize(.small)
                    Text("Connecting…").font(.system(size: 13)).foregroundStyle(.secondary)
                }
                Spacer()
                Button("Not now") { model.away = nil }.keyboardShortcut(.cancelAction)
                if item.network != nil || item.server != nil {
                    Button(item.server == nil ? "Connect" : "Try Again") { model.connect(item) }.disabled(model.connecting)
                        .keyboardShortcut(.defaultAction).buttonStyle(.borderedProminent).tint(Color.lamp)
                } else if let cloud = item.cloud, cloud.app != nil {
                    Button("Open \(cloud.service)") { model.openCloud(item) }
                        .keyboardShortcut(.defaultAction).buttonStyle(.borderedProminent).tint(Color.lamp)
                } else {
                    Button(item.cloud == nil ? "Play when it’s connected" : "Play when they’re back") { model.playWhenConnected(item.entry) }
                        .keyboardShortcut(.defaultAction).buttonStyle(.borderedProminent).tint(Color.lamp)
                }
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
    /// Whether TVmaze and AniList had a part in it.
    var withBackups = true

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                if let url = Bundle.main.url(forResource: "TMDB", withExtension: "svg"), let logo = NSImage(contentsOf: url) {
                    Image(nsImage: logo).resizable().scaledToFit().frame(height: 11)
                }
                Text(TMDB.notice).font(.system(size: 11)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            if withBackups {
                Text(LocalizedStringKey(TVmaze.credit + " " + AniList.credit)).font(.system(size: 11)).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: 520, alignment: withBackups ? .center : .leading)
    }
}

// MARK: - Look (D44)

extension Color {
    /// The library's background: near-black, like a cinema.
    static let night = Color(red: 9 / 255, green: 9 / 255, blue: 11 / 255)
}

/// Apple's text styles, with weights; a hero's title is the one display size.
extension Font {
    static let heroTitle = Font.system(size: 40, weight: .bold)
    static let pageTitle = Font.largeTitle.weight(.bold)
    static let shelfTitle = Font.title.weight(.semibold)
    static let cardTitle = Font.title3.weight(.semibold)
}

/// A card rising toward the viewer under the pointer: a little larger and higher, with a soft
/// shadow and a faint rim. With Reduce Motion it only gains the rim and shadow. The rim and
/// shadow exist only on the card under the pointer, so a grid of hundreds stays light.
private struct Lift: ViewModifier {
    let raised: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        let moving = raised && !reduceMotion
        content
            .overlay {
                if raised { RoundedRectangle(cornerRadius: 12).strokeBorder(.white.opacity(0.24), lineWidth: 1).transition(.opacity) }
            }
            .background {
                if raised {
                    RoundedRectangle(cornerRadius: 12).fill(.black.opacity(0.55)).blur(radius: 16).offset(y: 12).transition(.opacity)
                }
            }
            .scaleEffect(moving ? 1.035 : 1)
            .offset(y: moving ? -3 : 0)
            .animation(reduceMotion ? .easeOut(duration: 0.15) : .spring(response: 0.32, dampingFraction: 0.78), value: raised)
    }
}

/// A page without a big picture eases in the first time it's shown; coming back to it, it's simply there.
private struct Arrives: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var here = false

    func body(content: Content) -> some View {
        content
            .opacity(here ? 1 : 0)
            .offset(y: here || reduceMotion ? 0 : 8)
            .onAppear { withAnimation(.easeOut(duration: 0.22)) { here = true } }
    }
}

extension View {
    func lift(_ raised: Bool) -> some View { modifier(Lift(raised: raised)) }
    func arrives() -> some View { modifier(Arrives()) }
}
