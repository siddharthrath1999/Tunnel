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
            ("Subtitles", "captions.bubble", AnyView(SubtitleSettings())),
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
    @Bindable private var prefs = Preferences.shared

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
                Note("Automatic shows subtitles when a film asks for them, or when its sound isn’t in your language. What you pick while watching stays with that film, or with the whole show.")
            }
            Section {
                Picker("Size", selection: $prefs.subtitleSize) {
                    ForEach(Preferences.subtitleSizes, id: \.1) { Text($0.0).tag($0.1) }
                }
                .pickerStyle(.segmented)
                SubtitlePreview(scale: prefs.subtitleSize)
                    .frame(maxWidth: .infinity)
            } header: {
                Text("Subtitle size")
            } footer: {
                Note("For plain subtitles. Styled subtitles, and those from a Blu-ray or DVD, keep the sizes their makers chose.")
            }
        }
        .formStyle(.grouped)
        .frame(width: 600)
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// How plain subtitles look at the chosen size, over a dark frame (in proportion to a film's picture).
private struct SubtitlePreview: View {
    let scale: Double
    private let height: CGFloat = 230

    var body: some View {
        // Tunnel's own style: Helvetica Neue at 64 on a 1080-line picture, white with a dark edge.
        let size = height * 64 / 1080 * scale
        ZStack(alignment: .bottom) {
            LinearGradient(colors: [Color(red: 0.20, green: 0.25, blue: 0.33), Color(red: 0.06, green: 0.06, blue: 0.08)],
                           startPoint: .top, endPoint: .bottom)
            Text("Is this the last ferry tonight?")
                .font(.custom("Helvetica Neue", size: size))
                .foregroundStyle(.white)
                .shadow(color: .black, radius: 0.8)
                .shadow(color: .black.opacity(0.8), radius: 1.6)
                .padding(.bottom, height * 64 / 1080)
                .animation(.easeOut(duration: 0.15), value: scale)
        }
        .frame(width: height * 16 / 9, height: height)
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .accessibilityHidden(true)
    }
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
                    Button("Add a Folder or Drive…") { library.chooseFolders() }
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
        .frame(width: 600, height: min(640, 340 + 52 * CGFloat(max(1, folders.count))))
    }
}

/// A folder in Settings: where it is, how much is in it, and what can be done with it.
private struct FolderRow: View {
    let library: LibraryModel
    let drive: DriveSummary
    let folder: FolderSummary

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: folder.path.isEmpty ? (drive.isThisMac ? "internaldrive" : "externaldrive") : "folder")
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
            .help("Look through it again, show it in Finder, change it or remove it")
            .accessibilityLabel("Actions for “\(folder.name)”")
        }
        .contextMenu { actions }
    }

    @ViewBuilder private var actions: some View {
        Button("Look Through Again") { library.lookAgain(folder) }.disabled(folder.url == nil)
        Button("Show in Finder") { library.showInFinder(folder) }.disabled(folder.url == nil)
        Button("Change Folder…") { library.chooseNewPlace(for: folder) }
        Divider()
        Button("Remove from Library…") { library.askToRemove(folder) }
    }

    /// "On “Films 2026” · Movies", "On this Mac · /Users/…/Movies", or not connected.
    private var place: String {
        if drive.isThisMac { return "On this Mac · " + (folder.url?.path ?? "/" + folder.path) }
        let inside = folder.path.isEmpty ? "the whole drive" : folder.path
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
                    if library.onlineMisses > 0 {
                        HStack {
                            Text("\(library.onlineMisses) couldn’t be found online.").foregroundStyle(.secondary)
                            Spacer()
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
                Note("Tunnel works without the internet and never tracks you. It goes online only for what you switch on in these settings, and to open the links you click. Subtitles are made and translated on this Mac.")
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
