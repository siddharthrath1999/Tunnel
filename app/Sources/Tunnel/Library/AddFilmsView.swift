// "Add Films and Shows" (D103): every place films can come from, on one page, whether this Mac has it yet or not.
// A cloud service shows its own app's picture; one whose app isn't here is grey, and says how to add it. Tunnel only
// looks at which folders and apps are there: it opens no folder until the viewer chooses one.
import SwiftUI

/// One place on the page.
struct Source: Identifiable {
    enum State: Equatable {
        /// In the library already: so many folders of it.
        case added(Int)
        case ready
        /// Its app is here, but nobody signed in yet.
        case closed
        /// Not on this Mac: it's grey.
        case missing
    }

    let id, name: String
    /// What a click does, or how things stand, in a few words.
    let line: String
    var state = State.ready
    /// A picture of macOS's or of the service's own app; else the symbol.
    var picture: NSImage?
    let symbol: String
    let help: String
    let act: @MainActor () -> Void
}

/// What of all that is on this Mac now.
struct SourcesHere: Equatable, Sendable {
    var clouds: [CloudDrive] = []
    /// The services whose app is here, by name.
    var apps: [String: URL] = [:]
    var drives: [Volume] = []
    /// The services whose app keeps a plain folder in the home folder, as an older Dropbox does: all its files are here.
    var plain: [String: URL] = [:]

    static func look() -> SourcesHere {
        SourcesHere(clouds: CloudDrive.onThisMac(), apps: CloudService.all.reduce(into: [:]) { $0[$1.name] = $1.app }, drives: Volume.pluggedIn(),
                    plain: CloudService.all.reduce(into: [:]) { $0[$1.name] = $1.plainFolder })
    }

    static func == (one: SourcesHere, other: SourcesHere) -> Bool {
        one.clouds == other.clouds && one.apps == other.apps && one.plain == other.plain && one.drives.map(\.uuid) == other.drives.map(\.uuid)
    }
}

extension LibraryModel {
    struct SourceGroup: Identifiable {
        let title: String
        let sources: [Source]
        var id: String { title }
    }

    var sourceGroups: [SourceGroup] {
        [SourceGroup(title: "On this Mac and its drives", sources: nearSources),
         SourceGroup(title: "In the cloud", sources: cloudSources),
         SourceGroup(title: "On your network and the web", sources: farSources)]
    }

    private func state(_ folders: Int) -> Source.State { folders == 0 ? .ready : .added(folders) }
    private func line(_ folders: Int) -> String {
        folders == 0 ? "Choose a folder" : folders == 1 ? "In your library" : "\(folders) folders in your library"
    }

    private var nearSources: [Source] {
        let mac = drives.first(where: \.isThisMac)?.folders.count ?? 0
        let movies = FileManager.default.urls(for: .moviesDirectory, in: .userDomainMask).first
        let drivesHere = sourcesHere.drives.map { volume in
            let folders = drives.first { $0.uuid == volume.uuid }?.folders.count ?? 0
            return Source(id: volume.uuid, name: volume.name, line: line(folders), state: state(folders),
                          picture: volume.network == nil ? NSWorkspace.shared.icon(forFile: volume.url.path) : nil,
                          symbol: volume.network == nil ? "externaldrive" : "externaldrive.connected.to.line.below",
                          help: "Choose a folder on “\(volume.name)”, or all of it. Tunnel remembers it, even when it’s away.") { [weak self] in
                self?.chooseFolders(startingAt: volume.url, message: "Choose the folder with your films, or press Add for all of “\(volume.name)”.")
            }
        }
        let none = Source(id: "drive", name: "External Drive", line: "Plug one in and it shows here", state: .missing, symbol: "externaldrive",
                          help: "Tunnel remembers a drive’s films, even when it’s away") { [weak self] in self?.chooseFolders(startingAt: URL(filePath: "/Volumes", directoryHint: .isDirectory)) }
        return [Source(id: "folder", name: "Folder on This Mac", line: line(mac), state: state(mac), picture: NSWorkspace.shared.icon(for: .folder), symbol: "folder",
                       help: "A folder with films or shows, such as Movies") { [weak self] in self?.chooseFolders(startingAt: movies) }]
            + (drivesHere.isEmpty ? [none] : drivesHere)
    }

    private var cloudSources: [Source] {
        let known = CloudService.all.flatMap { service in
            let here = sourcesHere.clouds.filter { $0.service == service.name }
            if here.isEmpty, let folder = sourcesHere.plain[service.name], sourcesHere.apps[service.name] != nil {
                return [Source(id: "service-" + service.name, name: service.name, line: line(0), picture: picture(of: service), symbol: "cloud",
                               help: "Choose a folder in \(service.name)") { [weak self] in self?.chooseFolders(startingAt: folder) }]
            }
            return here.isEmpty ? [missing(service)] : here.map { source($0, of: service, isOneOf: here.count) }
        }
        // (Another service whose app keeps its folder where macOS wants it.)
        let others = sourcesHere.clouds.filter { CloudService.named($0.service) == nil }.map { source($0, of: nil, isOneOf: 1) }
        return known + others
    }

    private func source(_ cloud: CloudDrive, of service: CloudService?, isOneOf count: Int) -> Source {
        let folders = drives.first { $0.uuid == cloud.address }?.folders.count ?? 0
        return Source(id: cloud.address, name: count > 1 ? cloud.account.map { "\(cloud.service) (\($0))" } ?? cloud.service : cloud.service,
                      line: line(folders), state: state(folders), picture: service.flatMap(picture), symbol: cloud.symbol,
                      help: service?.brings == .wholeFilms ? "Choose a folder in \(cloud.service). It brings a whole film to this Mac before it plays."
                          : "Choose a folder in \(cloud.service). Its films play from there.") { [weak self] in self?.chooseFolders(startingAt: cloud.url) }
    }

    private func missing(_ service: CloudService) -> Source {
        // (In the library from when its app was here.)
        let folders = drives.filter { $0.isCloud && $0.uuid.hasPrefix(service.isICloud ? "cloud:iCloud" : "cloud:" + service.folder) }.map(\.folders.count).reduce(0, +)
        let hasApp = sourcesHere.apps[service.name] != nil
        return Source(id: "service-" + service.name, name: service.name,
                      line: folders > 0 ? "In your library, but not on this Mac" : hasApp ? "Open it and sign in" : service.isICloud ? "How to turn it on" : "How to add it",
                      state: hasApp ? .closed : .missing, picture: hasApp ? picture(of: service) : nil, symbol: service.isICloud ? "icloud" : "cloud",
                      help: hasApp ? "\(service.name) is on this Mac, but nobody has signed in to it" : "\(service.name) isn’t on this Mac yet. Click to see how to add it.") { [weak self] in
            self?.addingService = service
        }
    }

    private var farSources: [Source] {
        let shares = drives.filter(\.isNetwork).map(\.folders.count).reduce(0, +), servers = drives.filter(\.isServer).map(\.folders.count).reduce(0, +)
        return [
            Source(id: "nas", name: "NAS or Shared Folder", line: shares == 0 ? "Find it on your network" : line(shares), state: state(shares), symbol: "externaldrive.connected.to.line.below",
                   help: "A NAS, or a folder another computer shares") { [weak self] in self?.askingForServer = true },
            Source(id: "server", name: "Server", line: servers == 0 ? "By SFTP or FTP" : line(servers), state: state(servers), symbol: "server.rack",
                   help: "A folder on a server that offers SFTP or FTP") { [weak self] in self?.addFromServer() },
            Source(id: "link", name: "Web Link", line: "Paste one and watch", symbol: "link", help: "Plays a film straight from its address on the web") {
                (NSApp.delegate as? AppDelegate)?.openWebLink(nil)
            },
        ]
    }

    /// A service's own picture, kept while Tunnel is open.
    func picture(of service: CloudService) -> NSImage? {
        if let kept = servicePictures[service.name] { return kept }
        let picture = service.picture
        servicePictures[service.name] = picture
        return picture
    }

    /// For the sidebar: the picture of the service whose folder a drive is.
    func picture(of drive: DriveSummary) -> NSImage? {
        guard drive.isCloud else { return nil }
        let folder = drive.uuid.dropFirst("cloud:".count).prefix { $0 != "-" }
        return CloudService.all.first { $0.isICloud ? folder == "iCloud" : $0.folder == folder }.flatMap(picture)
    }

    /// Looks what's on this Mac, away from the windows.
    func lookForSources() async {
        let found = await Task.detached { SourcesHere.look() }.value
        guard found != sourcesHere else { return }
        for service in CloudService.all where found.apps[service.name] != sourcesHere.apps[service.name] { servicePictures[service.name] = nil }
        sourcesHere = found
    }
}

// MARK: - The page

struct AddFilmsView: View {
    @Bindable var model: LibraryModel
    @State private var width: CGFloat = 900

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Add Films and Shows").font(.pageTitle).accessibilityAddTraits(.isHeader)
                    Text("Choose where yours are. Tunnel never moves or changes a file.")
                        .font(.title3).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
                .id(pageTop)
                SourcesGrid(model: model, columns: columns)
            }
            .padding([.horizontal, .bottom], ShelfSize.margin)
            .padding(.top, 14)
            .frame(maxWidth: 1180, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollEdgeEffectStyle(.soft, for: .top)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .arrives()
        .keyboardPage(model) {
            model.sourceGroups.flatMap { group in
                let stops = group.sources.map { Stop(id: "source-" + $0.id, act: $0.act) }
                return stride(from: 0, to: stops.count, by: columns).map { Array(stops[$0..<min($0 + columns, stops.count)]) }
            }
        }
    }

    private var columns: Int { SourcesGrid.columns(in: min(width, 1180) - ShelfSize.margin * 2) }
}

/// The places themselves, on that page and on the first one a new viewer sees.
struct SourcesGrid: View {
    let model: LibraryModel
    let columns: Int

    private static let gap: CGFloat = 14
    static func columns(in width: CGFloat) -> Int { max(1, min(4, Int((width + gap) / (238 + gap)))) }

    var body: some View {
        VStack(alignment: .leading, spacing: 26) {
            ForEach(model.sourceGroups) { group in
                VStack(alignment: .leading, spacing: 12) {
                    Text(group.title).font(.headline).foregroundStyle(.secondary).accessibilityAddTraits(.isHeader)
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: Self.gap), count: columns), spacing: Self.gap) {
                        ForEach(group.sources) { SourceTile(source: $0) }
                    }
                }
            }
            Text("Tunnel needs no account for a cloud service: it plays films from the folder the service’s own Mac app keeps here. Another service works too, if its app does that.")
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true).frame(maxWidth: 640, alignment: .leading)
        }
        // What's plugged in, signed in or closed meanwhile shows by itself, while the page does.
        .task {
            while !Task.isCancelled {
                await model.lookForSources()
                try? await Task.sleep(for: .seconds(2))
            }
        }
    }
}

private struct SourceTile: View {
    let source: Source
    @State private var hovering = false

    var body: some View {
        let missing = source.state == .missing
        Button(action: source.act) {
            HStack(spacing: 14) {
                SourcePicture(picture: source.picture, symbol: source.symbol, dimmed: missing, size: 46)
                VStack(alignment: .leading, spacing: 3) {
                    Text(source.name).font(.body.weight(.semibold)).foregroundStyle(.white.opacity(missing ? 0.62 : 1)).lineLimit(1).truncationMode(.middle)
                    HStack(spacing: 5) {
                        if case .added = source.state { Image(systemName: "checkmark.circle.fill").symbolRenderingMode(.monochrome).foregroundStyle(Color.lamp) }
                        Text(source.line).foregroundStyle(.white.opacity(hovering ? 0.85 : 0.62)).lineLimit(1).minimumScaleFactor(0.85)
                    }
                    .font(.callout)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 16)
            .frame(maxWidth: .infinity, minHeight: 82, alignment: .leading)
            .background { glow }
            .background(RoundedRectangle(cornerRadius: 18).fill(.white.opacity(hovering ? 0.1 : missing ? 0.03 : 0.06)))
            .overlay {
                RoundedRectangle(cornerRadius: 18).strokeBorder(.white.opacity(hovering ? 0.22 : missing ? 0.1 : 0.07), style: StrokeStyle(lineWidth: 1, dash: missing ? [5, 4] : []))
            }
            .contentShape(RoundedRectangle(cornerRadius: 18))
        }
        .buttonStyle(.plain)
        .hovers($hovering)
        .animation(.easeOut(duration: 0.15), value: hovering)
        .ring("source-" + source.id, in: RoundedRectangle(cornerRadius: 18))
        .id("source-" + source.id)
        .help(source.help)
        .accessibilityLabel("\(source.name), \(source.line)")
        .accessibilityHint(source.help)
    }

    /// The picture's own colours, softly, behind it: what's here is alive, what's missing is grey.
    @ViewBuilder private var glow: some View {
        if let picture = source.picture {
            Color.clear
                .overlay(alignment: .leading) {
                    Image(nsImage: picture).resizable().frame(width: 120, height: 120).blur(radius: 34).opacity(hovering ? 0.42 : 0.26).offset(x: -22)
                }
                .clipShape(RoundedRectangle(cornerRadius: 18)).allowsHitTesting(false).accessibilityHidden(true)
        }
    }
}

/// A place's picture, or its symbol on a small dark square, both the same size.
struct SourcePicture: View {
    let picture: NSImage?
    let symbol: String
    var dimmed = false
    let size: CGFloat

    var body: some View {
        Group {
            if let picture {
                Image(nsImage: picture).resizable().interpolation(.high)
            } else {
                Image(systemName: symbol).font(.system(size: size * 0.42, weight: .medium)).foregroundStyle(.white.opacity(dimmed ? 0.4 : 0.88))
                    .frame(width: size * 0.84, height: size * 0.84)
                    .background(RoundedRectangle(cornerRadius: size * 0.2, style: .continuous).fill(.white.opacity(dimmed ? 0.05 : 0.12)))
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

// MARK: - How to add one

/// The steps for a service this Mac doesn't have yet. Each is ticked by itself once it's done.
struct AddServiceView: View {
    let model: LibraryModel
    let service: CloudService

    var body: some View {
        let hasApp = model.sourcesHere.apps[service.name] != nil, folder = model.sourcesHere.clouds.first { $0.service == service.name }
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 16) {
                SourcePicture(picture: hasApp || folder != nil ? model.picture(of: service) : nil, symbol: service.isICloud ? "icloud" : "cloud", dimmed: true, size: 56)
                VStack(alignment: .leading, spacing: 4) {
                    Text(folder == nil ? "Add \(service.name)" : "\(service.name) is here").font(.system(size: 19, weight: .semibold))
                    Text("Tunnel plays films from the folder \(service.isICloud ? "macOS" : service.name + "’s own Mac app") keeps on this Mac. It never sees your password.")
                        .font(.system(size: 13)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
            }
            VStack(alignment: .leading, spacing: 18) {
                if service.isICloud {
                    Step(number: 1, title: "Turn on iCloud Drive", detail: "In System Settings, click your name, then iCloud, then Drive.", done: folder != nil, isNext: folder == nil) {
                        Button("Open System Settings") { NSWorkspace.shared.open(service.site) }
                    }
                } else {
                    Step(number: 1, title: "Get the \(service.name) app", detail: "From \(service.maker)’s own website.", done: hasApp || folder != nil, isNext: !hasApp && folder == nil) {
                        Button("Go to \(service.site.host()?.replacingOccurrences(of: "www.", with: "") ?? "the Website")") { NSWorkspace.shared.open(service.site) }
                    }
                    Step(number: 2, title: "Open it and sign in", detail: "It puts its folder on this Mac by itself.", done: folder != nil, isNext: hasApp && folder == nil) {
                        if let app = model.sourcesHere.apps[service.name] { Button("Open \(service.name)") { NSWorkspace.shared.openApplication(at: app, configuration: .init()) } }
                    }
                }
                Step(number: service.isICloud ? 2 : 3, title: "Choose the folder with your films", detail: "Come back here: \(service.name) shows by itself.", done: false, isNext: folder != nil) {
                    if let folder {
                        Button("Choose a Folder…") {
                            model.addingService = nil
                            Task { try? await Task.sleep(for: .seconds(0.4)); model.chooseFolders(startingAt: folder.url) } // (this page closes first)
                        }
                    }
                }
            }
            .padding(.top, 24)
            Label(howFilmsComeIn, systemImage: "info.circle")
                .font(.system(size: 13)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true).padding(.top, 22)
            HStack { Spacer(); Button(folder == nil ? "Close" : "Not Now") { model.addingService = nil }.keyboardShortcut(.cancelAction) }.padding(.top, 22)
        }
        .padding(26)
        .frame(width: 520)
        .animation(.easeOut(duration: 0.25), value: model.sourcesHere)
    }

    private var howFilmsComeIn: String {
        switch service.brings {
        case .pieces: "Films play while they come in: only what you watch is downloaded."
        case .wholeFilms: "\(service.name) brings a whole film to this Mac before it plays, so the first time takes a while."
        case .untried: "Tunnel hasn’t been tried with \(service.name) yet. It should work like the others, but a film may need to download before it plays."
        }
    }

    private struct Step<Action: View>: View {
        let number: Int
        let title, detail: String
        let done, isNext: Bool
        @ViewBuilder let action: Action

        var body: some View {
            HStack(alignment: .top, spacing: 16) {
                Image(systemName: done ? "checkmark.circle.fill" : "\(number).circle").symbolRenderingMode(.monochrome).font(.system(size: 22))
                    .foregroundStyle(done || isNext ? AnyShapeStyle(Color.lamp) : AnyShapeStyle(.secondary)).contentTransition(.symbolEffect(.replace))
                    .frame(width: 56) // (under the service's picture)
                    .accessibilityLabel(done ? "Step \(number), done" : "Step \(number)")
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).font(.system(size: 14, weight: .semibold))
                    Text(detail).font(.system(size: 13)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 8)
                if !done { action.controlSize(.large) }
            }
            .opacity(done || isNext ? 1 : 0.8)
        }
    }
}
