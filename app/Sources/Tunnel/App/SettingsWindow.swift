// Tunnel > Settings: Playback, Subtitles, Library, Privacy and About, as tabs
// along the top like every Mac app's settings. Every choice applies at once,
// to a film that's playing too.
import AppKit
import SwiftUI

@MainActor
final class SettingsWindowController: NSWindowController {
    init(library: LibraryModel) {
        let tabs = NSTabViewController()
        tabs.tabStyle = .toolbar
        let pages: [(String, String, AnyView)] = [
            ("Playback", "play.rectangle", AnyView(PlaybackSettings())),
            ("Subtitles", "captions.bubble", AnyView(SubtitleSettings(library: library))),
            ("Library", "film.stack", AnyView(LibrarySettings(library: library))),
            ("Privacy", "hand.raised", AnyView(PrivacySettings(library: library))),
            ("About", "info.circle", AnyView(AboutSettings())),
        ]
        for (title, symbol, page) in pages {
            let host = NSHostingController(rootView: page)
            host.sizingOptions = [.preferredContentSize] // the window fits each tab
            host.title = title
            let item = NSTabViewItem(viewController: host)
            item.label = title
            item.image = NSImage(systemSymbolName: symbol, accessibilityDescription: title)
            tabs.addTabViewItem(item)
        }
        let window = NSWindow(contentViewController: tabs)
        window.styleMask = [.titled, .closable]
        window.appearance = NSAppearance(named: .darkAqua)
        window.isReleasedWhenClosed = false
        window.collectionBehavior.insert(.fullScreenAuxiliary) // it opens over a film in full screen too
        window.center()
        window.setFrameAutosaveName("Settings")
        super.init(window: window)
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    /// Opens on a tab by its name (for the self-test's pictures, and for "Manage Folders…").
    func show(tab title: String) {
        guard let tabs = window?.contentViewController as? NSTabViewController,
              let index = tabs.tabViewItems.firstIndex(where: { $0.label == title }) else { return }
        tabs.selectedTabViewItemIndex = index
    }
}

/// A short explanation under a setting.
private struct Note: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
    }
}

// MARK: - Playback

private struct PlaybackSettings: View {
    @Bindable private var prefs = Preferences.shared

    var body: some View {
        Form {
            Section {
                Toggle("Carry on where you left off", isOn: $prefs.resume)
                Toggle("Open films in full screen", isOn: $prefs.openFullScreen)
                Toggle("Show the age rating as a film starts", isOn: $prefs.openingCard)
                Picker("Skip back and forward by", selection: $prefs.skipSeconds) {
                    ForEach(Preferences.skipChoices, id: \.self) { Text("\(Int($0)) seconds").tag($0) }
                }
            } footer: {
                Note("With “Carry on” off, films start from the beginning; Resume and Continue Watching still carry on. Skips are for the arrow keys, J and L, the buttons on screen and the keyboard’s media keys.")
            }
            Section("Episodes") {
                Toggle("Skip intros and recaps automatically", isOn: $prefs.skipIntros)
                Toggle("Play the next episode automatically", isOn: $prefs.playNextEpisode)
                Picker("Count down for", selection: $prefs.upNextCountdown) {
                    ForEach([5.0, 10, 15, 20], id: \.self) { Text("\(Int($0)) seconds").tag($0) }
                }
                .disabled(!prefs.playNextEpisode)
            }
            Section {
                Picker("Language for sound", selection: Binding(get: { prefs.audioLanguage ?? "" },
                                                                 set: { prefs.audioLanguage = $0.isEmpty ? nil : $0 })) {
                    Text("The film’s own choice").tag("")
                    Divider()
                    ForEach(Languages.list(including: prefs.audioLanguage), id: \.self) { Text(PlayerModel.languageName($0)).tag($0) }
                }
            } header: {
                Text("Sound")
            } footer: {
                Note("For films with their sound in more than one language. What you pick while watching stays with that film, or with the whole show.")
            }
        }
        .formStyle(.grouped)
        .frame(width: 600)
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// Languages to choose from: the Mac's own first, then the most common in films.
@MainActor
enum Languages {
    private static let common = ["en", "es", "fr", "de", "it", "pt", "nl", "sv", "no", "da", "fi", "pl", "cs", "hu", "ro", "el",
                                 "ru", "uk", "tr", "ar", "he", "fa", "hi", "bn", "ta", "te", "th", "vi", "id", "ms", "ja", "ko", "zh"]

    static func list(including chosen: String?) -> [String] {
        let mine = Locale.preferredLanguages.compactMap { Locale(identifier: $0).language.languageCode?.identifier(.alpha2) }
        var seen = Set<String>()
        let others = (common + [chosen].compactMap { $0 }.filter { $0 != "off" })
            .sorted { PlayerModel.languageName($0).localizedStandardCompare(PlayerModel.languageName($1)) == .orderedAscending }
        return (mine + others).filter { seen.insert($0).inserted }
    }
}

// MARK: - Subtitles

private struct SubtitleSettings: View {
    let library: LibraryModel
    @Bindable private var prefs = Preferences.shared
    @State private var otherFonts: [String] = []

    var body: some View {
        Form {
            Section {
                Picker("Subtitles", selection: Binding(get: { prefs.subtitleLanguage ?? "" },
                                                       set: { prefs.subtitleLanguage = $0.isEmpty ? nil : $0 })) {
                    Text("Automatic").tag("")
                    Text("Off").tag("off")
                    Divider()
                    ForEach(Languages.list(including: prefs.subtitleLanguage), id: \.self) { Text(PlayerModel.languageName($0)).tag($0) }
                }
                Toggle("Prefer subtitles for the deaf and hard of hearing (SDH)", isOn: $prefs.subtitleSDH)
            } footer: {
                Note("Automatic: when a film asks for them, or its sound isn’t in your language. What you pick while watching stays with that film or show.")
            }
            Section {
                ExampleFrame(library: library, look: prefs.subtitleLook)
                    .frame(maxWidth: .infinity)
                HStack(spacing: 14) {
                    Picker("Font", selection: $prefs.subtitleFont) {
                        ForEach(SubtitleLook.goodFonts, id: \.self) { Text($0).tag($0) }
                        if !SubtitleLook.goodFonts.contains(prefs.subtitleFont), !otherFonts.contains(prefs.subtitleFont) {
                            Text(prefs.subtitleFont).tag(prefs.subtitleFont) // (until the others are listed, or once it's gone from this Mac)
                        }
                        Divider()
                        ForEach(otherFonts, id: \.self) { Text($0).tag($0) }
                    }
                    Toggle("Bold", isOn: $prefs.subtitleBold).toggleStyle(.checkbox).fixedSize()
                }
                Picker("Size", selection: $prefs.subtitleSize) {
                    ForEach(Preferences.subtitleSizes, id: \.1) { Text($0.0).tag($0.1) }
                }
                .pickerStyle(.segmented)
                LabeledContent("Colour") { ColourChoice(colour: $prefs.subtitleColour) }
                Picker("Edge", selection: $prefs.subtitleEdge) {
                    ForEach(SubtitleLook.Edge.allCases, id: \.self) { Text($0.name).tag($0) }
                }
                .pickerStyle(.segmented)
                Picker("Box behind", selection: $prefs.subtitleBox) {
                    ForEach(SubtitleLook.boxes, id: \.1) { Text($0.0).tag($0.1) }
                }
                .pickerStyle(.segmented)
                Slider(value: $prefs.subtitleHeight, in: SubtitleLook.heights) { Text("Height") } minimumValueLabel: {
                    Text("Low").foregroundStyle(.secondary)
                } maximumValueLabel: {
                    Text("Middle").foregroundStyle(.secondary)
                }
            } header: {
                Text("How they look")
            } footer: {
                HStack(alignment: .top, spacing: 16) {
                    Note("A film that’s playing changes as you choose. Styled subtitles and a disc’s keep the look their makers gave them.")
                    Spacer(minLength: 0)
                    Button("Back to Standard") { prefs.subtitleLook = .standard }
                        .disabled(prefs.subtitleLook == .standard)
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 600, height: min(832, (NSScreen.main?.visibleFrame.height ?? 900) - 90)) // (a small screen's scrolls)
        .task { otherFonts = await SubtitleLook.otherFonts.value }
    }
}

/// White, cream, yellow… and any other colour at the end.
private struct ColourChoice: View {
    @Binding var colour: UInt32

    var body: some View {
        HStack(spacing: 10) {
            ForEach(SubtitleLook.colours, id: \.1) { name, value in
                Button { colour = value } label: {
                    Circle().fill(Color(rgb: value)).frame(width: 20, height: 20)
                        .overlay(Circle().strokeBorder(.black.opacity(0.25)))
                        .padding(3)
                        .overlay(Circle().strokeBorder(Color.lamp, lineWidth: 2).opacity(colour == value ? 1 : 0))
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .help(name)
                .accessibilityLabel(name)
                .accessibilityAddTraits(colour == value ? .isSelected : [])
            }
            ColorPicker("Another colour", selection: Binding(get: { Color(rgb: colour) }, set: { colour = $0.rgb ?? colour }), supportsOpacity: false)
                .labelsHidden()
                .help("Another colour")
        }
    }
}

extension Color {
    /// 0xRRGGBB.
    init(rgb: UInt32) {
        self.init(.sRGB, red: Double(rgb >> 16 & 255) / 255, green: Double(rgb >> 8 & 255) / 255, blue: Double(rgb & 255) / 255)
    }

    var rgb: UInt32? {
        guard let c = NSColor(self).usingColorSpace(.sRGB) else { return nil }
        return [c.redComponent, c.greenComponent, c.blueComponent].reduce(0) { $0 << 8 | UInt32((min(max($1, 0), 1) * 255).rounded()) }
    }
}

/// Two lines of dialogue in the chosen look over one of the viewer's own films (or an evening sky),
/// in proportion to a film's whole picture. The engine draws them, as it does in a film.
private struct ExampleFrame: View {
    let library: LibraryModel
    let look: SubtitleLook
    @State private var example = SubtitleExample()
    @Environment(\.displayScale) private var scale
    private let size = CGSize(width: 336, height: 189)

    var body: some View {
        ZStack(alignment: .topLeading) {
            background
            if let lines = example.picture(look, size: CGSize(width: size.width * scale, height: size.height * scale)) {
                Image(decorative: lines.image, scale: scale)
                    .offset(x: lines.frame.minX / scale, y: lines.frame.minY / scale)
            }
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .accessibilityElement()
        .accessibilityLabel("Example of the subtitles")
    }

    @ViewBuilder private var background: some View {
        if let film = library.continueWatching.first(where: Self.hasArt) ?? library.entries.first(where: Self.hasArt) {
            let art = Backdrop.art(for: film)
            Backdrop(model: library, entry: film, key: art.key, source: art.source)
                .frame(width: size.width, height: size.height)
                .clipped()
        } else {
            LinearGradient(stops: [.init(color: Color(rgb: 0x1B2A41), location: 0), .init(color: Color(rgb: 0x5B6C86), location: 0.42),
                                   .init(color: Color(rgb: 0xE0A878), location: 0.62), .init(color: Color(rgb: 0x2A2A33), location: 0.63),
                                   .init(color: Color(rgb: 0x101015), location: 1)], startPoint: .top, endPoint: .bottom)
        }
    }

    private static func hasArt(_ entry: LibraryEntry) -> Bool { Backdrop.art(for: entry).source != nil }
}

// MARK: - Library

private struct LibrarySettings: View {
    @Bindable var library: LibraryModel
    @Bindable private var prefs = Preferences.shared

    var body: some View {
        let folders = library.drives.flatMap { drive in drive.folders.map { (drive, $0) } }
        Form {
            Section {
                if folders.isEmpty {
                    Text("No folders yet. Add one with films or shows in it.").foregroundStyle(.secondary)
                }
                ForEach(folders, id: \.1.id) { drive, folder in
                    FolderRow(library: library, drive: drive, folder: folder)
                }
            } header: {
                Text("Folders and drives")
            } footer: {
                HStack(spacing: 10) {
                    Button("Add Films and Shows…") { (NSApp.delegate as? AppDelegate)?.addFilms(nil) }
                    Button("Look Through Everything Again") { library.refresh() }.disabled(folders.isEmpty)
                    Spacer()
                    if let activity = library.activity {
                        ProgressView().controlSize(.small)
                        Text(activity).font(.callout).foregroundStyle(.secondary).lineLimit(1)
                    }
                }
            }
            Section {
                Toggle("Add new films automatically", isOn: $prefs.lookWhenConnected)
            } footer: {
                Note("A film copied into one of these folders, or on a drive you plug in, joins your library on its own. Removing a folder or drive takes its films out of Tunnel, never off your disk. Tunnel never moves, changes or deletes a file.")
            }
            Section {
                Toggle(isOn: $prefs.sourceIcons) {
                    Text("Mark films that aren’t on this Mac")
                    Text("A small icon on the poster, for a drive, a network or the cloud")
                }
                Toggle("Open a poster when the pointer rests on it", isOn: $prefs.livePosters)
                Toggle("Play silent previews", isOn: $prefs.previews)
                Toggle("Also for films and shows rated for adults", isOn: $prefs.adultPreviews).disabled(!prefs.previews)
                Toggle(isOn: Binding(get: { prefs.cloudPreviews ?? false }, set: { prefs.cloudPreviews = $0 })) {
                    Text("Also for films in Google Drive and Dropbox")
                    Text("Fetches small pieces of a film when you stop at it, usually less than 100 MB")
                }
                .disabled(!prefs.previews)
            } footer: {
                Note("A few moments from early in a film play without sound on Home, on its page and in its opened poster. Tunnel makes them on this Mac from your own file, never shows what you haven’t reached yet once you’ve started it, and keeps at most 1 GB of them. For other clouds, a film gets its preview once you’ve played it. Nothing is fetched over a phone’s hotspot or in Low Data Mode.")
            }
            Section {
                LabeledContent {
                    Button("Put Them Back") { library.unhideAll() }.disabled(library.hiddenCount == 0)
                } label: {
                    Text("Removed from your library")
                    Text(library.hiddenCount == 0 ? "Nothing removed"
                         : library.hiddenCount == 1 ? "1 film or episode" : "\(library.hiddenCount) films and episodes")
                }
                LabeledContent {
                    Button("Clear…") { library.askToClearContinueWatching() }.disabled(library.continueWatching.isEmpty)
                } label: {
                    Text("Continue Watching")
                    Text("Where you stopped in each film and episode")
                }
            }
        }
        .formStyle(.grouped)
        // As tall as its folders need, up to a point: then the list scrolls.
        .frame(width: 600, height: min(800, 690 + 52 * CGFloat(max(1, folders.count))))
    }
}

/// A folder in Settings: where it is, how much is in it, and what can be done with it.
private struct FolderRow: View {
    let library: LibraryModel
    let drive: DriveSummary
    let folder: FolderSummary

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: drive.isCloud || drive.isServer ? drive.symbol : folder.path.isEmpty ? (drive.isThisMac ? "internaldrive" : "externaldrive") : "folder")
                .font(.system(size: 17))
                .foregroundStyle(.secondary)
                .frame(width: 22)
            VStack(alignment: .leading, spacing: 2) {
                Text(folder.name)
                Text(place).font(.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
            }
            Spacer(minLength: 8)
            Text(LibraryModel.describe(library.entries(inFolder: folder.id)).nilIfEmpty ?? "Empty")
                .font(.callout).foregroundStyle(.secondary).lineLimit(1)
            Menu {
                actions
            } label: {
                Image(systemName: "ellipsis.circle").font(.system(size: 15))
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .help(drive.isServer ? "Look through it again, change it or remove it" : "Look through it again, show it in Finder, change it or remove it")
            .accessibilityLabel("Actions for “\(folder.name)”")
        }
        .contextMenu { actions }
    }

    @ViewBuilder private var actions: some View {
        if let server = drive.server, let why = drive.wants { Button("Sign In…") { library.signIn(to: server, because: why) } }
        Button("Look Through Again") { library.lookAgain(folder) }.disabled(drive.isServer ? drive.wants != nil : folder.url == nil)
        if !drive.isServer { Button("Show in Finder") { library.showInFinder(folder) }.disabled(folder.url == nil) }
        Button("Change Folder…") { library.chooseNewPlace(for: folder) }
        Divider()
        Button("Remove from Library…") { library.askToRemove(folder) }
    }

    /// "On “Films 2026” · Movies", "On this Mac · /Users/…/Movies", or not connected.
    private var place: String {
        if drive.isThisMac { return "On this Mac · " + (folder.url?.path ?? "/" + folder.path) }
        if drive.isServer {
            let state = drive.wants != nil ? ", waiting for you to sign in" : drive.connected ? "" : ", not answering"
            return "On “\(drive.name)”\(state) · /\(folder.path)"
        }
        let inside = folder.path.isEmpty ? "the whole drive" : folder.path
        if drive.isCloud { return drive.connected ? "In \(drive.name) · \(inside)" : "In \(drive.name) · \(drive.notHere) · \(inside)" }
        return drive.connected ? "On “\(drive.name)” · \(inside)" : "On “\(drive.name)”, not connected · \(inside)"
    }
}

private extension String {
    var nilIfEmpty: String? { isEmpty ? nil : self }
}

// MARK: - Privacy

/// Updates (D46, D73): whether Tunnel looks for a new version by itself and gets it ready, and a way to look now.
private struct UpdateSettings: View {
    @State private var looks = Updates.shared.checksAutomatically
    @State private var downloads = Updates.shared.downloadsAutomatically
    private let news = Updates.shared.news

    var body: some View {
        Section {
            Toggle("Check for updates automatically", isOn: $looks)
                .onChange(of: looks) { _, on in Updates.shared.checksAutomatically = on }
            Toggle("Download new versions automatically", isOn: $downloads)
                .disabled(!looks)
                .onChange(of: downloads) { _, on in Updates.shared.downloadsAutomatically = on }
            Note("About once a day Tunnel reads the short list of versions on its website. A new one downloads quietly and goes in when you relaunch or quit; Tunnel never interrupts a film for it. Nothing about you or what you watch is sent. Each update carries Tunnel's own signature, so only genuine ones install.")
            Button(news.ready == nil ? "Check for Updates Now" : "Relaunch to Update") { Updates.shared.checkForUpdates() }
        } header: {
            Text("Updates")
        }
        // The sidebar's question may have been answered since this tab was last on screen.
        .onAppear { looks = Updates.shared.checksAutomatically; downloads = Updates.shared.downloadsAutomatically }
    }
}

/// Other sites' scores (D75), with the viewer's own MDBList key: tried before it's kept.
private struct ScoresSettings: View {
    let library: LibraryModel
    @State private var key = ""
    @State private var trying = false
    @State private var problem: String?

    var body: some View {
        Section {
            Note("With a free MDBList account, Tunnel can also show what IMDb, Rotten Tomatoes, Metacritic and Letterboxd say. About once a week it sends MDBList your key and TMDB’s numbers for your titles, nothing else. The key is kept in a private file on this Mac.")
            if library.scoresKey != nil {
                HStack {
                    if let problem = library.scoresProblem {
                        Label(problem, systemImage: "exclamationmark.triangle.fill").foregroundStyle(Color.lamp)
                    } else {
                        Label("Your key is in use", systemImage: "checkmark.circle.fill").foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("Remove Key") { library.removeScoresKey() }
                }
            } else {
                HStack {
                    SecureField("MDBList key", text: $key, prompt: Text("Paste your key"))
                        .onSubmit(use)
                    if trying { ProgressView().controlSize(.small) }
                    Button("Use Key", action: use).disabled(typed.isEmpty || trying)
                }
                if let problem { Label(problem, systemImage: "exclamationmark.triangle.fill").foregroundStyle(Color.lamp).fixedSize(horizontal: false, vertical: true) }
                Link("Get a free key from MDBList", destination: MDBList.preferences)
            }
        } header: {
            Text("More scores")
        }
    }

    private var typed: String { key.trimmingCharacters(in: .whitespacesAndNewlines) }

    private func use() {
        guard !typed.isEmpty, !trying else { return }
        (trying, problem) = (true, nil)
        Task {
            problem = await library.useScoresKey(typed)
            trying = false
            if problem == nil { key = "" }
        }
    }
}

private struct PrivacySettings: View {
    @Bindable var library: LibraryModel

    var body: some View {
        Form {
            Section {
                Toggle("Fetch posters and details online", isOn: $library.tmdbOn)
                    .disabled(!library.tmdbAvailable)
                Note("Your own posters and NFO files always come first. TMDB fills in the rest (the story, score, cast and artwork), with TVmaze for shows and AniList for anime when TMDB doesn’t know a title. Tunnel sends only a film’s or show’s title and year, never file names, folders or what you watch. Nothing fetched is kept longer than six months.")
                if !library.tmdbAvailable {
                    Note("This copy of Tunnel was built without a TMDB key.")
                }
                if library.tmdbOn {
                    Text(library.postersSummary)
                    let misses = library.needsALook.count
                    if misses > 0 {
                        HStack {
                            Text(misses == 1 ? "1 needs a look: Tunnel couldn’t place it." : "\(misses) need a look: Tunnel couldn’t place them.").foregroundStyle(.secondary)
                            Spacer()
                            Button("Show \(misses == 1 ? "It" : "Them")") { (NSApp.delegate as? AppDelegate)?.goToNeedsALook(nil) }
                            Button("Try Again") { library.retryOnline() }.disabled(library.tmdbActivity != nil)
                        }
                    }
                }
                if let activity = library.tmdbActivity {
                    HStack(spacing: 8) { ProgressView().controlSize(.small); Text(activity).foregroundStyle(.secondary) }
                }
                TMDBCredit()
                Button("Remove Everything Fetched Online") { library.forgetTMDB() }
            } header: {
                Text("Posters and details")
            }
            if library.tmdbOn { ScoresSettings(library: library) }
            Section {
                Note("Tunnel works without the internet and never tracks you. It goes online only for what you switch on in these settings, for the links you click, and for films you open from the web. Subtitles are made and translated on this Mac.")
            } header: {
                Text("Private by design")
            }
        }
        .formStyle(.grouped)
        .frame(width: 600)
        .fixedSize(horizontal: false, vertical: true)
    }
}

// MARK: - About

private struct AboutSettings: View {
    var body: some View {
        Form {
            Section {
                LabeledContent("Version", value: [Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String,
                                                   Bundle.main.object(forInfoDictionaryKey: "TunnelReleaseName") as? String]
                                                   .compactMap { $0 }.joined(separator: " · "))
            }
            UpdateSettings()
            Section {
                Link("Tunnel on GitHub", destination: Links.github)
                Link("Website and install guide", destination: Links.website)
                Link("Report a problem", destination: Links.issues)
            } footer: {
                Note("Tunnel is free and open source (MPL-2.0). It plays with FFmpeg and libass, under the LGPL.")
            }
        }
        .formStyle(.grouped)
        .frame(width: 600)
        .fixedSize(horizontal: false, vertical: true)
    }
}
