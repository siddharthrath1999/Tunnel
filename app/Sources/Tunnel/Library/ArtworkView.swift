// The page for "Change Artwork…" (decision D127): the poster and the wide picture of a film or a show, each with every
// picture there is for it. A click puts one in place at once, behind the page, so it's seen where it will be; the first
// one is always the original. By keyboard as on the library's own pages: the arrow keys, Return and Escape.
import SwiftUI
import UniformTypeIdentifiers

@MainActor @Observable
final class ArtworkPage: Identifiable {
    /// One picture to choose.
    enum Tile: Hashable, Identifiable {
        /// What Tunnel shows without a choice; and a choice that's in none of the lists below.
        case original, mine(ArtChoice), browse
        case beside(URL)
        case tmdb(TMDB.Picture)

        var id: String {
            switch self {
            case .original: "art-original"
            case .mine: "art-mine"
            case .browse: "art-browse"
            case .beside(let url): "art-beside-" + url.lastPathComponent + "-\(url.path.hashValue)"
            case .tmdb(let picture): "art-tmdb-" + picture.path
            }
        }
    }
    struct Beside { let url: URL, kind: ArtKind, picture: NSImage }
    enum Online { case off, asking, unknown, unreachable, here }

    @ObservationIgnored let model: LibraryModel
    private let first: LibraryEntry
    /// As the library has it now: a choice changes it.
    var entry: LibraryEntry {
        _ = model.entries // (what the page watches: the library's index by number isn't watched)
        return model.entry(first.id) ?? first
    }
    var kind = ArtKind.poster { didSet { if kind != oldValue { note = nil } } }
    private(set) var beside: [Beside] = []
    private(set) var fromTMDB: [ArtKind: [TMDB.Picture]] = [:]
    private(set) var asked: Online?
    /// The one being put in place.
    private(set) var busy: String?
    private(set) var note: String?
    /// Where the arrow keys are; nil until the first of them.
    private(set) var ring: String?

    init(model: LibraryModel, entry: LibraryEntry) { (self.model, first) = (model, entry) }

    nonisolated var id: ObjectIdentifier { ObjectIdentifier(self) }
    var isShow: Bool { first.episode != nil }
    var columns: Int { kind == .poster ? 5 : 3 }

    // MARK: What there is

    var online: Online {
        if !model.tmdbOn { return .off }
        if entry.tmdbID == nil { return model.tmdbActivity != nil || asked == .asking ? .asking : asked == .unreachable ? .unreachable : .unknown }
        return asked ?? .asking
    }

    var choice: ArtChoice? { entry.chosenArt[kind] }

    /// The original, the viewer's own and any other picture; and TMDB's.
    var tiles: (own: [Tile], tmdb: [Tile]) {
        let folder = beside.filter { $0.kind == kind && $0.url != original }.map { Tile.beside($0.url) }, online = (fromTMDB[kind] ?? []).map(Tile.tmdb)
        let mine = choice.flatMap { choice in (folder + online).contains { isInUse($0) } ? nil : Tile.mine(choice) }
        return ([.original] + [mine].compactMap { $0 } + folder + [.browse], online)
    }

    /// What Tunnel shows without a choice: from the title's folder or from TMDB, or nothing.
    var original: URL? {
        let shown = entry[keyPath: kind.place(in: entry)]
        return choice != nil && shown == choice?.file ? entry.originalArt[kind] : shown // (one that's still to come isn't shown yet)
    }

    func isInUse(_ tile: Tile) -> Bool {
        switch tile {
        case .original: choice == nil
        case .mine: true
        case .browse: false
        case .beside(let url): choice.map { $0.tmdb == nil && $0.origin == (url.isFileURL ? url.path : url.absoluteString) } ?? false
        case .tmdb(let picture): choice.map { $0.tmdb != nil && $0.picture == picture.path } ?? false
        }
    }

    func lookBeside() async {
        let files = model.filesWithArt(of: first)
        var found: [Beside] = []
        for url in await Task.detached(priority: .userInitiated, operation: { Artwork.besideFiles(files) }).value {
            // (The copy it's told to keep nothing of is nowhere: it's only read, small.)
            guard !Task.isCancelled else { return }
            guard let picture = await CardPictures.readArt(url, kept: Artwork.folder.appendingPathComponent("none"), keepCopy: false, longestSide: 480),
                  let kind = Artwork.kind(width: picture.size.width, height: picture.size.height) else { continue }
            found.append(Beside(url: url, kind: kind, picture: picture))
            beside = found
        }
    }

    func lookOnline() async {
        guard model.tmdbOn, model.tmdbAvailable else { return }
        asked = .asking
        do {
            // (A title whose own files say everything was never asked about.)
            if entry.tmdbID == nil, model.tmdbActivity == nil { try await model.askAbout(first) }
            guard let id = entry.tmdbID else { asked = .unknown; return }
            fromTMDB = try await TMDB.pictures(first.lookup.kind, id: id)
            asked = .here
        } catch { if !Task.isCancelled { asked = .unreachable } }
    }

    // MARK: Choosing

    func choose(_ tile: Tile) {
        guard busy == nil else { return }
        guard tile != .browse else { return browse() }
        guard !isInUse(tile) || choice.map({ !FileManager.default.fileExists(atPath: $0.file.path) }) == true else { return }
        (busy, note) = (tile.id, nil)
        let kind = kind, id = entry.tmdbID
        Task {
            switch tile {
            case .original: await put(nil, as: kind)
            case .mine(let choice): await put(choice, as: kind)
            case .beside(let url): await use(url, as: kind)
            case .tmdb(let picture):
                let choice = ArtChoice(tmdb: id, picture: picture.path)
                if let data = try? await TMDB.image(picture.path, width: kind.width), NSImage(data: data) != nil {
                    try? FileManager.default.createDirectory(at: TMDB.pictures, withIntermediateDirectories: true)
                    try? data.write(to: choice.file, options: .atomic)
                    await put(choice, as: kind)
                } else { note = "TMDB can’t be reached. Is this Mac online?" }
            case .browse: break
            }
            busy = nil
        }
    }

    /// Any picture on this Mac.
    private func browse() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        panel.allowsMultipleSelection = false
        panel.directoryURL = entry.connected && entry.url.isFileURL ? entry.url.deletingLastPathComponent() : nil
        panel.prompt = "Use This Picture"
        panel.message = "Choose a \(kind == .poster ? "poster" : "wide picture") for “\(entry.title)”. Tunnel keeps a copy, and leaves yours as it is."
        guard panel.runModal() == .OK, let url = panel.url else { return }
        take(url)
    }

    /// A picture picked in that panel, or dropped here.
    func take(_ url: URL) {
        guard busy == nil else { return }
        (busy, note) = ("art-browse", nil)
        let kind = kind
        Task {
            await use(url, as: kind)
            busy = nil
        }
    }

    private func use(_ url: URL, as kind: ArtKind) async {
        guard let choice = await Artwork.keep(url, as: kind) else { note = "Tunnel can’t read “\(url.lastPathComponent)” as a picture."; return }
        await put(choice, as: kind)
    }

    private func put(_ choice: ArtChoice?, as kind: ArtKind) async {
        if !(await model.chooseArt(kind, choice, for: first)) { note = "That didn’t work. Try it once more." }
    }

    func fixTheMatch() { (model.fixNext, model.artwork) = (entry, nil) }

    // MARK: By keyboard

    var rows: [[String]] {
        let (own, tmdb) = tiles
        func lines(_ tiles: [Tile]) -> [[String]] { stride(from: 0, to: tiles.count, by: columns).map { tiles[$0..<min($0 + columns, tiles.count)].map(\.id) } }
        return [ArtKind.allCases.map { "art-" + $0.rawValue }] + lines(own) + lines(tmdb) + ([.off, .unknown, .unreachable].contains(online) ? [["art-online"]] : []) + [["art-done"]]
    }

    /// True when the key was for this page. (`KeyboardBrowsing.swift` has the codes.)
    func pressed(_ key: UInt16) -> Bool {
        let rows = rows, all = tiles, tiles = all.own + all.tmdb
        let here = ring.flatMap { ring in rows.enumerated().lazy.compactMap { row, ids in ids.firstIndex(of: ring).map { (row, $0) } }.first }
        switch key {
        case 123, 124, 125, 126:
            guard let (row, column) = here else { ring = (tiles.first(where: isInUse) ?? .original).id; return true }
            if key == 123 || key == 124 {
                let next = column + (key == 124 ? 1 : -1)
                if rows[row].indices.contains(next) { ring = rows[row][next] }
            } else {
                let next = row + (key == 125 ? 1 : -1)
                if rows.indices.contains(next) { ring = rows[next][min(column, rows[next].count - 1)] }
            }
        case 36, 49:
            guard let ring else { if key == 36 { model.artwork = nil }; return key == 36 } // (the space bar may be for a switch)
            if ring == "art-done" { model.artwork = nil } else if ring == "art-online" { goOnline() } else if let kind = ArtKind.allCases.first(where: { "art-" + $0.rawValue == ring }) { self.kind = kind }
            else if let tile = tiles.first(where: { $0.id == ring }) { choose(tile) }
        case 53: model.artwork = nil
        default: return false
        }
        return true
    }

    /// What there is to do while TMDB's aren't here.
    func goOnline() {
        switch online {
        case .off: if model.tmdbAvailable { model.tmdbOn = true }
        case .unknown: fixTheMatch()
        case .unreachable: Task { await lookOnline() }
        case .asking, .here: break
        }
    }

    /// The pointer takes over.
    func clicked() { ring = nil }
}

extension LibraryModel {
    /// Every file that shows this title's artwork: a film's versions, a show's episodes.
    func filesWithArt(of entry: LibraryEntry) -> [LibraryEntry] {
        let now = self.entry(entry.id) ?? entry
        let files = entries.filter { $0.artKey == now.artKey && $0.extra == nil }
        return files.isEmpty ? [now] : files
    }

    /// Shows this picture for the title from now on; nil: the original again.
    func chooseArt(_ kind: ArtKind, _ choice: ArtChoice?, for entry: LibraryEntry) async -> Bool {
        let keys = Set(filesWithArt(of: entry).map(\.lookup.key)).sorted()
        return await withCheckedContinuation { resume in
            chooseArt(kind, choice, keys) { done in resume.resume(returning: done) }
        }
    }
}

/// At the foot of a film's or a show's page: quiet, as they're rarely needed.
struct FootButtons: View {
    let model: LibraryModel
    let entry: LibraryEntry

    var body: some View {
        HStack(spacing: 18) {
            FixMatchButton(model: model, entry: entry).ring("foot-match", in: RoundedRectangle(cornerRadius: 5)).id("foot-match")
            Button("Change Artwork…") { model.artwork = ArtworkPage(model: model, entry: entry) }
                .buttonStyle(QuietWords())
                .help("Choose another poster or wide picture")
                .ring("foot-artwork", in: RoundedRectangle(cornerRadius: 5)).id("foot-artwork")
        }
    }

    static func stops(_ model: LibraryModel, _ entry: LibraryEntry) -> [Stop] {
        (model.tmdbAvailable ? [Stop(id: "foot-match") { model.fixing = entry }] : []) + [Stop(id: "foot-artwork") { model.artwork = ArtworkPage(model: model, entry: entry) }]
    }
}

struct ArtworkView: View {
    @Bindable var model: LibraryModel
    let page: ArtworkPage
    @State private var isOver = false

    static let size = NSSize(width: 720, height: 560)

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header.padding(.horizontal, 28).padding(.top, 24).padding(.bottom, 14)
            pictures
            footer.padding(.horizontal, 28).padding(.vertical, 16).background(.white.opacity(0.03))
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .overlay { if isOver { RoundedRectangle(cornerRadius: 20).strokeBorder(Color.lamp, lineWidth: 3).padding(4) } }
        .environment(\.pickedStop, page.ring)
        .dropDestination(for: URL.self) { urls, _ in
            guard let picture = urls.first(where: \.isFileURL) else { return false }
            page.take(picture)
            return true
        } isTargeted: { isOver = $0 }
        .task { await page.lookBeside() }
        .task(id: "\(model.tmdbOn) \(page.entry.tmdbID ?? 0)") { await page.lookOnline() }
    }

    private var header: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Change Artwork").font(.title2.weight(.semibold))
                Text(page.entry.title).font(.body).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
            }
            Spacer(minLength: 20)
            HStack(spacing: 4) {
                ForEach(ArtKind.allCases, id: \.self) { kind in
                    let chosen = page.kind == kind
                    Button { page.kind = kind } label: {
                        Text(kind.name).font(.body.weight(chosen ? .semibold : .regular)).foregroundStyle(chosen ? .white : .white.opacity(0.66))
                            .padding(.horizontal, 14).padding(.vertical, 7)
                            .background(Capsule().fill(.white.opacity(chosen ? 0.16 : 0)))
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .ring("art-" + kind.rawValue, in: Capsule(), gap: 2)
                    .accessibilityAddTraits(chosen ? .isSelected : [])
                }
            }
            .fixedSize()
        }
    }

    // MARK: The pictures

    private var pictures: some View {
        let (own, tmdb) = page.tiles
        return ScrollViewReader { list in
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    if let note = page.note {
                        Text(note).font(.callout).foregroundStyle(Color.lamp).fixedSize(horizontal: false, vertical: true)
                    }
                    grid(own)
                    VStack(alignment: .leading, spacing: 12) {
                        Text("From TMDB").font(.headline)
                        online(tmdb)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 28).padding(.top, 8).padding(.bottom, 24)
            }
            .onChange(of: page.ring) { if let ring = page.ring { withAnimation(.easeOut(duration: 0.2)) { list.scrollTo(ring, anchor: .center) } } }
            .onChange(of: page.kind) { list.scrollTo(ArtworkPage.Tile.original.id, anchor: .center) }
        }
        .frame(maxHeight: .infinity)
    }

    private func grid(_ tiles: [ArtworkPage.Tile]) -> some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 14, alignment: .top), count: page.columns), alignment: .leading, spacing: 14) {
            ForEach(tiles) { tile in ArtworkTile(model: model, page: page, tile: tile, kind: page.kind).id(tile.id) }
        }
    }

    @ViewBuilder private func online(_ tiles: [ArtworkPage.Tile]) -> some View {
        switch page.online {
        case .off:
            VStack(alignment: .leading, spacing: 10) {
                Text("Looking things up online is switched off. Switched on, it fills in posters and stories for your whole library, and Tunnel sends only titles and years.")
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                if model.tmdbAvailable { Toggle("Fetch posters and details online", isOn: $model.tmdbOn).toggleStyle(.switch).ring("art-online", in: Capsule(), gap: 6) }
            }
        case .asking: ProgressView().controlSize(.small).frame(maxWidth: .infinity, minHeight: 90)
        case .unknown:
            VStack(alignment: .leading, spacing: 6) {
                Text("TMDB doesn’t know which \(page.isShow ? "show" : "film") this is.").font(.callout).foregroundStyle(.secondary)
                Button("Fix the Match…") { page.goOnline() }.buttonStyle(QuietWords()).ring("art-online", in: RoundedRectangle(cornerRadius: 5))
            }
        case .unreachable:
            VStack(alignment: .leading, spacing: 6) {
                Text("TMDB can’t be reached. Is this Mac online?").font(.callout).foregroundStyle(.secondary)
                Button("Try Again") { page.goOnline() }.buttonStyle(QuietWords()).ring("art-online", in: RoundedRectangle(cornerRadius: 5))
            }
        case .here:
            if tiles.isEmpty { Text("TMDB has no \(page.kind == .poster ? "posters" : "wide pictures") for this one.").font(.callout).foregroundStyle(.secondary) } else { grid(tiles) }
        }
    }

    private var footer: some View {
        HStack(alignment: .center, spacing: 20) {
            if page.online == .here { TMDBCredit(withBackups: false) } else {
                Text("You can drop a picture here too. Yours stay where they are: Tunnel keeps a copy.").font(.callout).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            Button("Done") { model.artwork = nil }
                .keyboardShortcut(.cancelAction).controlSize(.large).fixedSize()
                .ring("art-done", in: Capsule(), gap: 3)
        }
    }
}

/// One picture to choose, as a card of the library shows it: the one in use has the lamp's edge and a tick.
private struct ArtworkTile: View {
    let model: LibraryModel
    let page: ArtworkPage
    let tile: ArtworkPage.Tile
    let kind: ArtKind
    @State private var picture: NSImage?
    @State private var pictureOf: String?
    @State private var hovering = false

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 10) }

    var body: some View {
        let inUse = page.isInUse(tile), entry = page.entry
        Button { page.clicked(); page.choose(tile) } label: {
            VStack(alignment: .leading, spacing: 6) {
                Color.white.opacity(0.06)
                    .aspectRatio(kind == .poster ? 2 / 3 : 16 / 9, contentMode: .fit)
                    .overlay { face(entry) }
                    .overlay { if page.busy == tile.id { Color.black.opacity(0.5).overlay { ProgressView().controlSize(.small) } } }
                    .clipShape(shape)
                    .overlay { shape.strokeBorder(inUse ? Color.lamp : .white.opacity(hovering ? 0.5 : 0.1), lineWidth: inUse ? 2.5 : 1) }
                    .overlay(alignment: .topTrailing) {
                        if inUse {
                            Image(systemName: "checkmark").font(.system(size: 11, weight: .bold)).foregroundStyle(.black.opacity(0.85))
                                .frame(width: 22, height: 22).background(Circle().fill(Color.lamp)).padding(8)
                        }
                    }
                    .ring(tile.id, in: RoundedRectangle(cornerRadius: 13), gap: 4)
                if let words { Text(words).font(.callout).foregroundStyle(inUse ? .primary : .secondary).lineLimit(1) }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.15), value: hovering)
        .animation(.easeOut(duration: 0.2), value: inUse)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken + (inUse ? ", used now" : ""))
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { page.choose(tile) }
        .task(id: wanted(entry)) { await load(entry) }
    }

    private var words: String? {
        switch tile {
        case .original: "Original"
        case .mine: "Your picture"
        case .browse: "Choose a Picture…"
        case .beside: "In its folder"
        case .tmdb: nil
        }
    }

    private var spoken: String {
        let what = kind == .poster ? "Poster" : "Wide picture"
        return switch tile {
        case .original: "Original \(what.lowercased())"
        case .mine: "Your picture"
        case .browse: "Choose a Picture…"
        case .beside(let url): "\(what) \(url.lastPathComponent)"
        case .tmdb(let one): "\(what) \((page.fromTMDB[kind]?.firstIndex(of: one) ?? 0) + 1) from TMDB"
        }
    }

    @ViewBuilder private func face(_ entry: LibraryEntry) -> some View {
        if tile == .browse {
            Image(systemName: "photo.badge.plus").font(.system(size: 26, weight: .light)).foregroundStyle(.white.opacity(hovering ? 0.9 : 0.6))
        } else if let picture, pictureOf == wanted(entry) {
            Image(nsImage: picture).resizable().aspectRatio(contentMode: .fill).transition(.opacity)
        } else if tile == .original, page.original == nil {
            // (What a title without any picture gets: its name over a frame of the film, or the frame alone.)
            if kind == .poster { StandInPoster(model: model, entry: withoutArt(entry)) } else { CardPicture(model: model, entry: withoutArt(entry)) }
        }
    }

    private func withoutArt(_ entry: LibraryEntry) -> LibraryEntry {
        var entry = entry
        entry[keyPath: kind.place(in: entry)] = nil
        return entry
    }

    private func wanted(_ entry: LibraryEntry) -> String {
        switch tile {
        case .original: "original " + (page.original?.path ?? "")
        case .mine(let choice): "mine " + choice.picture
        default: tile.id
        }
    }

    private func load(_ entry: LibraryEntry) async {
        let wanted = wanted(entry), side = 480
        var found: NSImage?
        switch tile {
        case .browse: return
        case .original:
            guard let original = page.original else { return }
            // (Under the name its own cards use, so it shows while its drive is away.)
            found = await model.pictures.art(entry.artKey + (kind == .poster ? "-poster" : "-backdrop"), from: original, longestSide: kind == .poster ? 720 : 1800)
        case .mine(let choice): found = await CardPictures.readArt(choice.file, kept: choice.file, keepCopy: false, longestSide: side)
        case .beside(let url): found = page.beside.first { $0.url == url }?.picture
        case .tmdb(let one):
            guard let data = try? await TMDB.image(one.path, width: kind == .poster ? "w342" : "w780") else { return }
            found = await Task.detached(priority: .userInitiated) { Artwork.decoded(data, longestSide: side) }.value // (not as the list scrolls)
        }
        guard !Task.isCancelled, let found else { return }
        withAnimation(.easeOut(duration: 0.2)) { (picture, pictureOf) = (found, wanted) }
    }
}
