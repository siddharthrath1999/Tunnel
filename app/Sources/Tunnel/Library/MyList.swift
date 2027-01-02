// My List (decision D112): films and shows the viewer puts aside for later with the bookmark on any title. It's kept
// with where they stopped and what they watched, on this Mac only, and stays while a drive is away or a film moves.
import SwiftUI

/// One title on My List, as it's kept.
struct Listed: Equatable {
    let added: Double
    /// What it's known by: a film's file, and what its name says it is, should the file be replaced by a better one;
    /// a show by its name and the ones its files have, which can differ once its details are found.
    let keys: [String]

    @MainActor static func keys(film: LibraryEntry) -> [String] {
        ["file|" + ViewerMemory.key(name: film.url.lastPathComponent, size: film.size), film.lookup.key]
    }
    @MainActor static func keys(show: LibraryShow) -> [String] {
        ["name|" + TMDB.normalized(show.name)] + Set(show.episodes.map(\.lookup.key)).sorted()
    }
}

extension ViewerMemory {
    /// Read from the preferences once, then kept here. In the order they were added.
    static var cachedList: [Listed]?

    static var myList: [Listed] {
        get {
            if let cachedList { return cachedList }
            let stored = (defaults.array(forKey: "myList") as? [[String: Any]] ?? []).compactMap { item in
                (item["keys"] as? [String]).map { Listed(added: item["added"] as? Double ?? 0, keys: $0) }
            }
            cachedList = stored
            return stored
        }
        set {
            cachedList = newValue
            defaults.set(newValue.map { ["added": $0.added, "keys": $0.keys] as [String: Any] }, forKey: "myList")
        }
    }
}

/// Finds what's on My List among the library's titles.
@MainActor
struct ListedFinder {
    private var files: [String: LibraryEntry] = [:], titles: [String: LibraryEntry] = [:]
    private var shows: [String: LibraryEntry] = [:]

    init(films: [LibraryEntry], shows: [LibraryShow], files versions: (LibraryEntry) -> [LibraryEntry] = { [$0] }) {
        for film in films {
            // (Any of its files finds it: the one that was there when it was put on the list may not be what plays now.)
            for keys in versions(film).map(Listed.keys(film:)) {
                files[keys[0]] = film
                // (Of two files of one film, the one that can play.)
                if let other = titles[keys[1]], other.connected && !other.missing || film.missing { continue }
                titles[keys[1]] = film
            }
        }
        for show in shows { for key in Listed.keys(show: show) where self.shows[key] == nil { self.shows[key] = show.episodes[0] } }
    }

    /// The film, or a show's card; nil while the library doesn't have it.
    func find(_ item: Listed) -> LibraryEntry? {
        let file = item.keys.lazy.compactMap { files[$0] }.first
        if let file, !file.missing { return file }
        return item.keys.lazy.compactMap { titles[$0] ?? shows[$0] }.first ?? file
    }
}

extension LibraryModel {
    /// A film, or an episode's show.
    func isInMyList(_ entry: LibraryEntry) -> Bool { listed.contains(page(of: entry)) }

    /// The bookmark: puts a title on My List, or takes it off.
    func setInMyList(_ entry: LibraryEntry, _ isIn: Bool) {
        let its = page(of: entry), finder = listedFinder
        var list = ViewerMemory.myList.filter { item in finder.find(item).map(page(of:)) != its }
        if isIn {
            let keys = entry.episode == nil ? Listed.keys(film: entry) : show(named: entry.title).map(Listed.keys(show:)) ?? []
            if !keys.isEmpty { list.append(Listed(added: Date().timeIntervalSince1970, keys: keys)) }
        }
        ViewerMemory.myList = list
        // An opened card whose own place on the page goes with it closes where it is.
        if !isIn, let card = live.open, card.page == nil, card.stop?.hasPrefix("mine-") == true || (section == .mine && searchText.isEmpty) { live.hold() }
        withAnimation(.easeInOut(duration: 0.25)) { updateMyList() }
    }

    /// "Add to My List", or for an episode "Add “Harbour Lights” to My List".
    func listWords(_ entry: LibraryEntry) -> String {
        let name = entry.episode == nil ? "" : "“\(entry.title)” "
        return isInMyList(entry) ? "Remove \(name)from My List" : "Add \(name)to My List"
    }
}

/// The bookmark beside Play: outlined, or filled in Lamp once the title is on My List. (Not a tick: that means watched.)
struct MyListButton: View {
    let model: LibraryModel
    let entry: LibraryEntry
    var size: CGFloat = 42
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let isIn = model.isInMyList(entry)
        Button { model.setInMyList(entry, !isIn) } label: {
            Image(systemName: isIn ? "bookmark.fill" : "bookmark")
                .font(.system(size: size * 0.4, weight: .semibold))
                .foregroundStyle(isIn ? Color.lamp : .white)
                .contentTransition(.symbolEffect(.replace))
                .symbolEffect(.bounce.up, options: .speed(1.3), value: isIn && !reduceMotion)
                .frame(width: size, height: size)
        }
        .buttonStyle(RoundButtonStyle())
        .animation(.snappy(duration: 0.25), value: isIn)
        .help(isIn ? "On My List. Click to take it off." : "Add to My List")
        .accessibilityLabel(isIn ? "On My List" : "Add to My List")
        .accessibilityHint(isIn ? "Takes it off" : "")
    }
}

/// My List with nothing on it: what it's for.
struct EmptyList: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Image(systemName: "bookmark").font(.system(size: 34, weight: .medium)).foregroundStyle(Color.lamp).accessibilityHidden(true)
            Text("Nothing on your list yet").font(.title2.weight(.semibold))
            Text("Found something you want to watch later? Click the bookmark on its page, or right-click its poster. It waits here, and on Home.")
                .font(.title3).foregroundStyle(.secondary).frame(maxWidth: 480, alignment: .leading).fixedSize(horizontal: false, vertical: true)
        }
        .padding(.top, 28)
    }
}
