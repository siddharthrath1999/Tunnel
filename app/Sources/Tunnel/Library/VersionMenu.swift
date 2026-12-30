// A film's or an episode's versions, chosen on its page from a small menu beside Play, and the row of what comes with it
// (decision D125). The rules are in Versions.swift and Extras.swift.
import SwiftUI

/// Beside Play, only where there are several: it says which one that would be, and opens the menu.
struct VersionButton: View {
    let model: LibraryModel
    let entry: LibraryEntry
    /// In a narrow window: "4K" for "4K · Films 2026".
    var short = false
    @Environment(\.libraryPage) private var page

    var body: some View {
        let files = model.versions(of: entry), name = Versions.names(files)[entry.id]
        let open = model.menus.opened(on: page) == .version, spot = ListMenus.Spot(page: page, menu: .version)
        Button { if open { model.menus.close() } else { model.open(.version) } } label: {
            HStack(spacing: 8) {
                Text(short ? name?.short.components(separatedBy: " · ")[0] ?? "" : name?.short ?? "").lineLimit(1)
                Image(systemName: "chevron.down").font(.system(size: 11, weight: .bold)).opacity(0.7).rotationEffect(.degrees(open ? 180 : 0))
            }
            .frame(height: 20)
        }
        .buttonStyle(PillButtonStyle())
        .animation(.easeOut(duration: 0.15), value: open)
        .ring("line-version", in: Capsule())
        .help("Choose which version plays")
        .accessibilityLabel("Version: \(name?.full ?? ""), \(files.count) to choose from")
        .accessibilityHint("Opens a menu")
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { model.menus.buttons[spot] = $0 }
        .onDisappear { model.menus.buttons[spot] = nil }
    }
}

/// The menu itself, over the page and under its button.
private struct VersionLayer: ViewModifier {
    let model: LibraryModel
    let entry: LibraryEntry?
    let page: LibraryModel.Page
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        let isOpen = model.menus.opened(on: page) == .version
        content
            .allowsHitTesting(!isOpen)
            .overlay {
                GeometryReader { space in
                    let here = space.frame(in: .global)
                    ZStack(alignment: .topLeading) {
                        Color.clear.allowsHitTesting(false)
                        if isOpen, let entry, let button = model.menus.buttons[.init(page: page, menu: .version)] {
                            let width = min(400, here.width - 24), y = button.maxY - here.minY + 8
                            MenuBox(model: model, name: "Version", most: max(here.height - y - 14, 130)) { VersionLines(model: model, entry: entry) }
                                .frame(width: width)
                                .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { model.menus.panel = $0 }
                                .offset(x: min(max(button.minX - here.minX, 12), here.width - width - 12), y: y)
                                .transition(reduceMotion ? .opacity : .opacity.combined(with: .scale(scale: 0.96, anchor: UnitPoint(x: (button.midX - here.minX) / max(here.width, 1), y: y / max(here.height, 1)))))
                        }
                    }
                    .animation(.spring(response: 0.24, dampingFraction: 0.9), value: isOpen)
                    .onChange(of: here.minX, initial: true) { model.menus.pageLeft = here.minX }
                }
            }
            .onChange(of: entry.map { model.versions(of: $0).count } ?? 0) { _, count in if count < 2, isOpen { model.menus.close() } }
            .onDisappear { if model.menus.page == page { model.menus.close() } }
    }
}

private struct VersionLines: View {
    let model: LibraryModel
    let entry: LibraryEntry

    var body: some View {
        let files = model.versions(of: entry), names = Versions.names(files)
        VStack(spacing: 1) {
            ForEach(files) { file in
                let name = names[file.id]!
                MenuLine(name: name.full, more: "", below: name.more, isChosen: file.id == entry.id, isFaint: !file.canPlay, ring: "menu-version-\(file.id)", hint: "Play starts this one from now on") {
                    model.pickVersion(file)
                }
            }
        }
        .padding(7)
    }
}

extension View {
    /// For a film's page, or a show's with the episode Play would start.
    func versionMenu(_ model: LibraryModel, _ entry: LibraryEntry?, on page: LibraryModel.Page) -> some View { modifier(VersionLayer(model: model, entry: entry, page: page)) }
}

extension LibraryModel {
    /// The film, or the episode, that the page on show would play.
    private var playedOnPage: LibraryEntry? {
        switch pages.last {
        case .film(let id)?: film(id)
        case .show(let name)?: show(named: name).flatMap(nextUp)
        default: nil
        }
    }

    func versionStops() -> [[Stop]] {
        (playedOnPage.map(versions(of:)) ?? []).map { file in [Stop(id: "menu-version-\(file.id)") { self.pickVersion(file) }] }
    }

    /// One is all there's to choose, so the menu closes.
    func pickVersion(_ file: LibraryEntry) {
        closeMenu()
        withAnimation(.easeInOut(duration: 0.2)) { choose(version: file) }
    }
}

/// The same choice in a right-click menu.
struct VersionSubmenu: View {
    let model: LibraryModel
    let entry: LibraryEntry

    var body: some View {
        let files = model.versions(of: entry), now = model.shown(entry).id
        if files.count > 1 {
            let names = Versions.names(files)
            Menu("Version") {
                ForEach(files) { file in
                    Toggle("\(names[file.id]!.full) (\(names[file.id]!.more))", isOn: Binding { file.id == now } set: { _ in model.choose(version: file) })
                }
            }
        }
    }
}

// MARK: - Extras

/// What comes with a film or a show, side by side: a click plays it.
struct ExtrasShelf: View {
    let model: LibraryModel
    let extras: [LibraryEntry]
    @State private var width: CGFloat = 900

    var body: some View {
        let size = ShelfSize(width: width, minimum: 210)
        VStack(alignment: .leading, spacing: 10) {
            Text("Extras").font(.shelfTitle).padding(.horizontal, ShelfSize.margin).accessibilityAddTraits(.isHeader)
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(alignment: .top, spacing: ShelfSize.spacing) {
                    ForEach(extras) { extra in ExtraCard(model: model, entry: extra).frame(width: size.card).id("extra-\(extra.id)") }
                }
                .scrollTargetLayout()
                .padding(.vertical, 12) // room for a card's lift and shadow
            }
            .contentMargins(.horizontal, ShelfSize.margin, for: .scrollContent)
            .scrollTargetBehavior(.viewAligned)
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
    }
}

private struct ExtraCard: View {
    let model: LibraryModel
    let entry: LibraryEntry
    @State private var hovering = false
    private static let corner: CGFloat = 12

    var body: some View {
        let progress = model.progress(entry), shape = RoundedRectangle(cornerRadius: Self.corner, style: .continuous)
        Button { model.play(entry) } label: {
            VStack(alignment: .leading, spacing: 8) {
                CardPicture(model: model, entry: entry)
                    .aspectRatio(16 / 9, contentMode: .fit)
                    .overlay {
                        Image(systemName: "play.fill").font(.system(size: 17, weight: .semibold)).foregroundStyle(.white).padding(.leading, 2)
                            .frame(width: 46, height: 46).background(Circle().fill(.black.opacity(0.55))).opacity(hovering ? 1 : 0)
                    }
                    .overlay(alignment: .bottom) { ProgressLine(value: progress) }
                    .overlay(alignment: .topTrailing) { if model.isWatched(entry), progress == nil { WatchedTick() } }
                    .clipShape(shape)
                    .ring("extra-\(entry.id)", in: RoundedRectangle(cornerRadius: Self.corner + 4, style: .continuous))
                    .lift(hovering, corner: Self.corner)
                VStack(alignment: .leading, spacing: 2) {
                    Text(entry.title).font(.cardTitle).lineLimit(1)
                    Text(caption(progress)).font(.callout).foregroundStyle(.secondary).lineLimit(1)
                    if !entry.connected { NotConnected(entry: entry) }
                }
                .padding(.horizontal, 2)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .hovers($hovering)
        .animation(.easeOut(duration: 0.15), value: hovering)
        .contextMenu {
            Button(progress == nil ? "Play" : "Resume") { model.play(entry, start: progress == nil ? .usual : .resume) }
            if progress != nil { Button("Start Over") { model.play(entry, start: .beginning) } }
            Divider()
            Button(model.isWatched(entry) ? "Mark as Unwatched" : "Mark as Watched") { model.setWatched([entry], !model.isWatched(entry)) }
            if entry.kind != .server { Button("Show in Finder") { model.showInFinder(entry) }.disabled(!entry.canPlay) }
            Button("Remove from Library") { model.hide([entry]) }
        }
        .accessibilityLabel([entry.title, caption(progress)].joined(separator: ", "))
        .help(entry.title)
    }

    /// "Deleted scene · 3 min", "Behind the scenes · 12 min left"; what it is isn't said twice.
    private func caption(_ progress: Double?) -> String {
        let kind = entry.extra?.kind.name ?? "", time = entry.duration.flatMap { $0 > 0 ? $0 : nil }.map { whole in progress.map { left(whole * (1 - $0)) } ?? length(whole) }
        return [entry.title.hasPrefix(kind) || entry.title.lowercased().contains(kind.lowercased()) ? nil : kind, time, entry.missing ? "missing" : nil].compactMap { $0 }.joined(separator: " · ")
    }
}

extension LibraryModel {
    func extraStops(_ extras: [LibraryEntry]) -> [Stop] { extras.map { extra in Stop(id: "extra-\(extra.id)") { self.play(extra) } } }
}
