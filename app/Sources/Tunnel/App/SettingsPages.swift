// The pages of Tunnel > Settings (D116). A setting says what it does right under its name; what only matters while
// another is on hangs under that one.
import AppKit
import SwiftUI

// MARK: - Playback

struct PlaybackSettings: View {
    let library: LibraryModel
    @Bindable private var prefs = Preferences.shared

    var body: some View {
        SettingsScroll(title: "Playback") {
            SettingsGroup("When a film starts") {
                SettingsSwitch("Carry on where you left off", "When off, films start from the beginning. Resume and Continue Watching still carry on.", on: $prefs.resume)
                SettingsSwitch("Open films in full screen", on: $prefs.openFullScreen)
                SettingsSwitch("Show the age rating", "It slides in for a moment, with a few facts about the film.", on: $prefs.openingCard)
            }
            SettingsGroup("Skipping") {
                SettingsRow("Skip back and forward by", "For the arrow keys, J and L, the buttons on screen and your keyboard’s media keys.") {
                    Picker("Skip back and forward by", selection: $prefs.skipSeconds) {
                        ForEach(Preferences.skipChoices, id: \.self) { Text("\(Int($0)) s").tag($0).accessibilityLabel("\(Int($0)) seconds") }
                    }
                    .labelsHidden().pickerStyle(.segmented)
                }
            }
            SettingsGroup("Episodes") {
                SettingsSwitch("Skip intros and recaps automatically", "When off, a Skip button shows instead.", on: $prefs.skipIntros)
                SettingsSwitch("Play the next episode automatically", on: $prefs.playNextEpisode)
                SettingsUnder(on: prefs.playNextEpisode) {
                    SettingsRow("Count down for") {
                        Picker("Count down for", selection: $prefs.upNextCountdown) {
                            ForEach([5.0, 10, 15, 20], id: \.self) { Text("\(Int($0)) s").tag($0).accessibilityLabel("\(Int($0)) seconds") }
                        }
                        .labelsHidden().pickerStyle(.segmented)
                    }
                }
                SettingsSwitch("Find missing intros with IntroDB", "A free list made by viewers, for episodes whose intro Tunnel can’t find itself. It brings up the Skip button, but never skips by itself.",
                               on: Binding(get: { prefs.introList ?? false }, set: { IntroList.shared.use($0) }))
                SettingsUnder(on: prefs.introList == true) {
                    if !library.tmdbOn {
                        SettingsRow("Needs posters and details online", "They bring a show’s IMDb number, which the list goes by. They’re off now.") { EmptyView() }
                    }
                    SettingsLink(title: "IntroDB’s list", detail: IntroList.credit, state: IntroList.shared.state, outside: true) { NSWorkspace.shared.open(IntroList.website) }
                }
            }
            SettingsGroup("Sound", note: "While Dialogue Boost or Night Mode is on, Dolby Atmos plays as ordinary surround sound.") {
                SettingsRow("Language", "For films with more than one. What you pick while watching stays with that film or show.") {
                    Picker("Language for sound", selection: Binding(get: { prefs.audioLanguage ?? "" }, set: { prefs.audioLanguage = $0.isEmpty ? nil : $0 })) {
                        Text("The film’s own").tag("")
                        Divider()
                        ForEach(Languages.list(including: prefs.audioLanguage), id: \.self) { Text(PlayerModel.languageName($0)).tag($0) }
                    }
                    .labelsHidden()
                }
                SettingsRow("Dialogue Boost", "Brings the talk out from under music and effects. High turns the rest down as well.") {
                    Picker("Dialogue Boost", selection: $prefs.dialogueBoost) {
                        ForEach(SoundChoice.Dialogue.allCases, id: \.self) { Text($0.title).tag($0) }
                    }
                    .labelsHidden().pickerStyle(.segmented)
                }
                SettingsSwitch("Night Mode", "Quiet talk comes up and loud moments come down, so the volume can stay where it is.", on: $prefs.nightMode)
            }
        }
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

struct SubtitleSettings: View {
    let library: LibraryModel
    @Bindable private var prefs = Preferences.shared
    @State private var otherFonts: [String] = []

    var body: some View {
        SettingsScroll(title: "Subtitles") {
            SettingsGroup("Language") {
                SettingsRow("Show subtitles", "Automatic shows them when a film asks for them, or its sound isn’t in your language. What you pick while watching stays with that film or show.") {
                    Picker("Show subtitles", selection: Binding(get: { prefs.subtitleLanguage ?? "" }, set: { prefs.subtitleLanguage = $0.isEmpty ? nil : $0 })) {
                        Text("Automatic").tag("")
                        Text("Off").tag("off")
                        Divider()
                        ForEach(Languages.list(including: prefs.subtitleLanguage), id: \.self) { Text(PlayerModel.languageName($0)).tag($0) }
                    }
                    .labelsHidden()
                }
                SettingsSwitch("Prefer subtitles for the deaf (SDH)", "They also say who’s speaking and describe sounds.", on: $prefs.subtitleSDH)
            }
            SettingsGroup("Look", note: "A film that’s playing changes as you choose. Styled subtitles and a disc’s keep the look their makers gave them.") {
                ExampleFrame(library: library, look: prefs.subtitleLook)
                    .padding(.vertical, 14)
                    .frame(maxWidth: .infinity)
                    .background(.black.opacity(0.35))
                SettingsRow("Font") {
                    Picker("Font", selection: $prefs.subtitleFont) {
                        ForEach(SubtitleLook.goodFonts, id: \.self) { Text($0).tag($0) }
                        if !SubtitleLook.goodFonts.contains(prefs.subtitleFont), !otherFonts.contains(prefs.subtitleFont) {
                            Text(prefs.subtitleFont).tag(prefs.subtitleFont) // (until the others are listed, or once it's gone from this Mac)
                        }
                        Divider()
                        ForEach(otherFonts, id: \.self) { Text($0).tag($0) }
                    }
                    .labelsHidden()
                }
                SettingsSwitch("Bold", on: $prefs.subtitleBold)
                SettingsRow("Size") {
                    Picker("Size", selection: $prefs.subtitleSize) { ForEach(Preferences.subtitleSizes, id: \.1) { Text($0.0).tag($0.1) } }
                        .labelsHidden().pickerStyle(.segmented)
                }
                SettingsRow("Colour") { ColourChoice(colour: $prefs.subtitleColour) }
                SettingsRow("Edge") {
                    Picker("Edge", selection: $prefs.subtitleEdge) { ForEach(SubtitleLook.Edge.allCases, id: \.self) { Text($0.name).tag($0) } }
                        .labelsHidden().pickerStyle(.segmented)
                }
                SettingsRow("Box behind") {
                    Picker("Box behind", selection: $prefs.subtitleBox) { ForEach(SubtitleLook.boxes, id: \.1) { Text($0.0).tag($0.1) } }
                        .labelsHidden().pickerStyle(.segmented)
                }
                SettingsRow("Height") {
                    HStack(spacing: 8) {
                        Text("Low").font(.system(size: 12)).foregroundStyle(.secondary)
                        Slider(value: $prefs.subtitleHeight, in: SubtitleLook.heights) { Text("Height") }.labelsHidden().frame(width: 180)
                        Text("Middle").font(.system(size: 12)).foregroundStyle(.secondary)
                    }
                }
                SettingsRow("Tunnel’s own look") {
                    Button("Reset") { prefs.subtitleLook = .standard }.disabled(prefs.subtitleLook == .standard).accessibilityLabel("Reset to Tunnel’s own look")
                }
            }
        }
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

// MARK: - Folders

struct FolderSettings: View {
    @Bindable var library: LibraryModel
    @Bindable private var prefs = Preferences.shared

    var body: some View {
        let folders = library.drives.flatMap { drive in drive.folders.map { (drive, $0) } }
        SettingsScroll(title: "Folders", about: "Where your films and shows are. Tunnel never moves, changes or deletes a file.") {
            VStack(alignment: .leading, spacing: 12) {
                SettingsGroup {
                    if folders.isEmpty { SettingsRow("No folders yet", "Add one with films or shows in it.") { EmptyView() } }
                    ForEach(folders, id: \.1.id) { drive, folder in
                        FolderRow(library: library, drive: drive, folder: folder)
                    }
                }
                HStack(spacing: 10) {
                    Button("Add Films and Shows…", systemImage: "plus") { (NSApp.delegate as? AppDelegate)?.addFilms(nil) }
                    Button("Look for New Films Now", systemImage: "arrow.clockwise") { library.refresh() }.disabled(folders.isEmpty || library.activity != nil)
                    if let activity = library.activity {
                        ProgressView().controlSize(.small).padding(.leading, 4)
                        Text(activity).font(.system(size: 12)).foregroundStyle(.secondary).lineLimit(1)
                    }
                }
            }
            SettingsGroup {
                SettingsSwitch("Add new films automatically", "When you copy a film into one of these folders, or plug in a drive that has some.", on: $prefs.lookWhenConnected)
                SettingsRow("Films you removed", library.hiddenCount == 0 ? "None. A film you remove from Tunnel can be put back here." : (library.hiddenCount == 1 ? "1 film or episode." : "\(library.hiddenCount) films and episodes.") + " Their files are where they were.") {
                    if library.hiddenCount > 0 { Button("Put Them Back") { library.unhideAll() } }
                }
            }
        }
    }
}

/// A folder in Settings: where it is, how much is in it, and what can be done with it.
private struct FolderRow: View {
    let library: LibraryModel
    let drive: DriveSummary
    let folder: FolderSummary

    var body: some View {
        HStack(spacing: 13) {
            Group {
                if let picture = library.picture(of: drive) {
                    Image(nsImage: picture).resizable().interpolation(.high).frame(width: 24, height: 24)
                } else {
                    Image(systemName: drive.isCloud || drive.isServer || !drive.isThisMac ? drive.symbol : "folder").font(.system(size: 18)).foregroundStyle(.white.opacity(0.78))
                }
            }
            .frame(width: 26)
            .opacity(drive.connected ? 1 : 0.55)
            VStack(alignment: .leading, spacing: 3) {
                Text(folder.name).font(.system(size: 14)).lineLimit(1).truncationMode(.middle)
                Text(place).font(.system(size: 12)).foregroundStyle(drive.wants != nil ? AnyShapeStyle(Color.lamp) : AnyShapeStyle(.secondary)).lineLimit(1).truncationMode(.middle)
            }
            .help(place)
            Spacer(minLength: 8)
            Text(LibraryModel.describe(library.entries(inFolder: folder.id)).nilIfEmpty ?? "Empty")
                .font(.system(size: 13)).foregroundStyle(.secondary).lineLimit(1).layoutPriority(1)
            Menu {
                actions
            } label: {
                Image(systemName: "ellipsis").font(.system(size: 14, weight: .semibold)).frame(width: 26, height: 22).contentShape(Rectangle())
            }
            .menuStyle(.button).buttonStyle(.borderless)
            .menuIndicator(.hidden)
            .fixedSize()
            .help("Change or remove it, or look through it again")
            .accessibilityLabel("Actions for “\(folder.name)”")
        }
        .padding(.leading, 16).padding(.trailing, 10).padding(.vertical, 10)
        .frame(minHeight: 52)
        .contentShape(Rectangle())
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

    /// "On “Films 2026” · Movies", "On this Mac · Movies/Films" (from the viewer's own folder), or not connected.
    private var place: String {
        if drive.isThisMac {
            let whole = folder.url?.path ?? "/" + folder.path, home = NSHomeDirectory() + "/"
            return "On this Mac · " + (whole.hasPrefix(home) ? String(whole.dropFirst(home.count)) : whole)
        }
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

// MARK: - Posters and previews

struct PosterSettings: View {
    @Bindable private var prefs = Preferences.shared

    var body: some View {
        SettingsScroll(title: "Posters and Previews") {
            SettingsGroup("Posters") {
                SettingsSwitch("Open a poster when the pointer rests on it", "It shows the story, the score and a Play button.", on: $prefs.livePosters)
                SettingsSwitch("Mark films that aren’t on this Mac", "A small icon in the corner, for a drive, a network or the cloud.", on: $prefs.sourceIcons)
            }
            SettingsGroup("Silent previews", note: "Tunnel makes previews on this Mac from your own files, and keeps at most 1 GB of them. They never show what you haven’t reached yet in a film you’ve started.") {
                SettingsSwitch("Play silent previews", "A few moments from early in a film play without sound: on Home, on its page and in its opened poster.", on: $prefs.previews)
                SettingsUnder(on: prefs.previews) {
                    SettingsSwitch("Also for films and shows rated for adults", on: $prefs.adultPreviews)
                    SettingsSwitch("Also for films in Google Drive and Dropbox", "Fetches small pieces of a film when you stop at it, usually less than 100 MB. Never over a phone’s hotspot or in Low Data Mode. In other clouds, a film gets its preview once you’ve played it.",
                                   on: Binding(get: { prefs.cloudPreviews ?? false }, set: { prefs.cloudPreviews = $0 }))
                }
            }
        }
    }
}

// MARK: - Details and scores

struct DetailSettings: View {
    @Bindable var library: LibraryModel

    var body: some View {
        SettingsScroll(title: "Details and Scores") {
            VStack(alignment: .leading, spacing: 14) {
                SettingsGroup("Posters and details", note: "Tunnel sends only a title and its year, never file names, folders or what you watch. Nothing fetched is kept longer than six months.") {
                    SettingsSwitch("Fetch posters and details online", library.tmdbAvailable ? "The story, cast, score and artwork of your films and shows. Your own posters and NFO files always come first."
                                   : "This copy of Tunnel was built without a TMDB key.", on: $library.tmdbOn)
                        .disabled(!library.tmdbAvailable)
                    SettingsUnder(on: library.tmdbOn) {
                        SettingsRow(library.postersSummary, library.tmdbActivity, waiting: library.tmdbActivity != nil) { EmptyView() }
                        let misses = library.needsALook.count
                        if misses > 0 {
                            SettingsRow(misses == 1 ? "1 needs a look" : "\(misses) need a look", misses == 1 ? "Tunnel couldn’t tell what it is." : "Tunnel couldn’t tell what they are.") {
                                HStack(spacing: 8) {
                                    Button("Try Again") { library.retryOnline() }.disabled(library.tmdbActivity != nil)
                                    Button("Show \(misses == 1 ? "It" : "Them")") { (NSApp.delegate as? AppDelegate)?.goToNeedsALook(nil) }
                                }
                            }
                        }
                    }
                }
                TMDBCredit(centred: false).padding(.horizontal, 2)
            }
            ScoreSettings(library: library)
        }
    }
}

/// Other sites' scores (D75), with the viewer's own MDBList key: tried before it's kept.
private struct ScoreSettings: View {
    let library: LibraryModel
    @State private var key = ""
    @State private var trying = false
    @State private var problem: String?

    var body: some View {
        SettingsGroup("More scores", note: "About once a week Tunnel sends MDBList your key and TMDB’s numbers for your titles, nothing else. The key is kept in a private file on this Mac.") {
            if !library.tmdbOn {
                SettingsRow("IMDb, Rotten Tomatoes, Metacritic and Letterboxd", "Switch on “Fetch posters and details online” first: these scores come on top.") { EmptyView() }
            } else if library.scoresKey != nil {
                SettingsRow("IMDb, Rotten Tomatoes, Metacritic and Letterboxd", library.scoresProblem == nil ? "On, with your MDBList key." : nil) {
                    Button("Remove Key") { library.removeScoresKey() }
                }
                if let problem = library.scoresProblem { SettingsWarning(text: problem).padding(.horizontal, 16).padding(.vertical, 12).frame(maxWidth: .infinity, alignment: .leading) }
            } else {
                SettingsRow("IMDb, Rotten Tomatoes, Metacritic and Letterboxd", "Needs a free MDBList account, and its key.") {
                    Link("Get a Free Key", destination: MDBList.preferences).buttonStyle(.bordered)
                }
                VStack(alignment: .leading, spacing: 9) {
                    HStack(spacing: 10) {
                        SecureField("MDBList key", text: $key, prompt: Text("Paste your key")).labelsHidden().textFieldStyle(.roundedBorder).onSubmit(use)
                        if trying { ProgressView().controlSize(.small) }
                        Button("Use Key", action: use).disabled(typed.isEmpty || trying)
                    }
                    if let problem { SettingsWarning(text: problem) }
                }
                .padding(.horizontal, 16).padding(.vertical, 12)
            }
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

// MARK: - Updates

/// Updates (D46, D73): whether Tunnel looks for a new version by itself and gets it ready, and a way to look now.
struct UpdateSettings: View {
    @State private var looks = Updates.shared.checksAutomatically
    @State private var downloads = Updates.shared.downloadsAutomatically
    private let news = Updates.shared.news

    var body: some View {
        SettingsScroll(title: "Updates") {
            SettingsGroup {
                SettingsRow("Tunnel \(VersionNames.short)", news.ready.map { "Tunnel \($0) is ready. It goes in when you relaunch or quit." } ?? news.found.map { "Tunnel \($0) is out." } ?? "The version you have.") {
                    Button(news.ready == nil ? "Check for Updates Now" : "Relaunch to Update") { Updates.shared.checkForUpdates() }
                }
                SettingsLink(title: "What’s new in Tunnel") { (NSApp.delegate as? AppDelegate)?.showWhatsNew(nil) }
            }
            SettingsGroup("Automatic updates", note: "Tunnel reads the short list of versions on its website. Nothing about you or what you watch is sent. Each update carries Tunnel’s own signature, so only genuine ones go in.") {
                SettingsSwitch("Check for updates automatically", "About once a day.", on: Binding(get: { looks }, set: { looks = $0; Updates.shared.checksAutomatically = $0 }))
                SettingsUnder(on: looks) {
                    SettingsSwitch("Download new versions automatically", "They go in when you relaunch or quit, never during a film.", on: Binding(get: { downloads }, set: { downloads = $0; Updates.shared.downloadsAutomatically = $0 }))
                }
            }
        }
        // The sidebar's question may have been answered since this page was last on screen.
        .onAppear { looks = Updates.shared.checksAutomatically; downloads = Updates.shared.downloadsAutomatically }
    }
}

// MARK: - Privacy

/// Everything that goes online, in one place, each with its state and the way to its switch; and what's kept here.
struct PrivacySettings: View {
    let library: LibraryModel
    let model: SettingsModel
    private let prefs = Preferences.shared

    var body: some View {
        SettingsScroll(title: "Privacy", about: "Tunnel works without the internet and never tracks you.") {
            SettingsGroup("What goes online", note: "Besides these, only links you click and films you open from the web, a server or a cloud. Subtitles are made and translated on this Mac.") {
                SettingsLink(title: "Posters and details", detail: "Sends a title and its year.", state: word(library.tmdbOn)) { model.page = .details }
                SettingsLink(title: "More scores", detail: "Sends your MDBList key and numbers for your titles.", state: word(library.tmdbOn && library.scoresKey != nil)) { model.page = .details }
                SettingsLink(title: "Missing intros", detail: "Fetches IntroDB’s whole list once a week. Nobody is told what you watch.", state: word(prefs.introList == true)) { model.page = .playback }
                SettingsLink(title: "Updates", detail: "Reads the list of versions on Tunnel’s website.", state: word(Updates.shared.checksAutomatically)) { model.page = .updates }
                SettingsLink(title: "Previews of films in the cloud", detail: "Fetches small pieces of your own films.", state: word(prefs.previews && prefs.cloudPreviews == true)) { model.page = .posters }
            }
            SettingsGroup("Kept on this Mac") {
                SettingsRow("Continue Watching", library.continueWatching.isEmpty ? "Nothing at the moment." : "Where you stopped in each film and episode.") {
                    Button("Clear…") { library.askToClearContinueWatching() }.disabled(library.continueWatching.isEmpty).accessibilityLabel("Clear Continue Watching…")
                }
                SettingsRow("Posters and details from the internet", "Your own posters and NFO files aren’t touched.") {
                    Button("Remove…") { library.askToForgetOnline() }.accessibilityLabel("Remove posters and details from the internet…")
                }
            }
        }
    }

    private func word(_ on: Bool) -> String { on ? "On" : "Off" }
}

// MARK: - About

struct AboutSettings: View {
    var body: some View {
        SettingsScroll(title: "About") {
            HStack(spacing: 18) {
                Image(nsImage: NSApp.applicationIconImage).resizable().interpolation(.high).frame(width: 76, height: 76).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Tunnel").font(.system(size: 21, weight: .bold))
                    Text("Version \(VersionNames.short)").font(.system(size: 13)).foregroundStyle(.secondary).textSelection(.enabled)
                    Text("A free, open-source video player for Mac.").font(.system(size: 13)).foregroundStyle(.secondary)
                }
            }
            SettingsGroup {
                SettingsLink(title: "Help and guides", outside: true) { NSWorkspace.shared.open(Links.help) }
                SettingsLink(title: "Tunnel’s website", outside: true) { NSWorkspace.shared.open(Links.website) }
                SettingsLink(title: "Report a problem", outside: true) { NSWorkspace.shared.open(Links.issues) }
                SettingsLink(title: "Tunnel on GitHub", outside: true) { NSWorkspace.shared.open(Links.github) }
                SettingsLink(title: "Licences and credits") { (NSApp.delegate as? AppDelegate)?.showAbout(nil) }
            }
            SettingsNote("Open source under the MPL-2.0. Tunnel plays with FFmpeg and libass, under the LGPL and ISC licences.").padding(.horizontal, 2)
        }
    }
}
