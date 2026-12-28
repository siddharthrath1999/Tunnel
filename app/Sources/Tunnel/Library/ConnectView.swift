// Connecting to a NAS, or a folder another computer shares, without a trip to Finder (D91): the ones on the
// viewer's network by name, or any by its address. macOS does the connecting, in its own window: it asks for
// the name and password (Tunnel never sees them), keeps them in the keychain if the viewer likes, and asks which
// shared folder. Then the viewer chooses the folder with their films, as with any drive.
import AppKit
import Network
import SwiftUI

enum ShareAddress {
    /// The address in what the viewer typed: "nas.local", "nas/Films", "\\nas\Films" or "smb://192.168.1.20/Films".
    static func read(_ text: String) throws(WebProblem) -> URL {
        let nothing = WebProblem(words: "That doesn’t look like an address. It’s something like nas.local, 192.168.1.20 or smb://nas/Films.")
        var text = text.trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: "\"“”'"))).replacingOccurrences(of: "\\", with: "/")
        if !text.contains("://") { text = "smb://" + text.drop { $0 == "/" } }
        guard let url = URL(string: text), var parts = URLComponents(url: url, resolvingAgainstBaseURL: false), let host = url.host(), !host.isEmpty, !host.contains("%20") else { throw nothing }
        switch parts.scheme?.lowercased() {
        case "smb", "cifs": parts.scheme = "smb"
        case "nfs", "afp": break
        case "http", "https": throw WebProblem(words: "That’s a web link. To play a film from it, use File > Open Web Link.")
        case "ftp", "ftps", "sftp", "ssh": throw WebProblem(words: "That isn’t a shared folder. Add its films with Server (SFTP or FTP) instead.") // (`connectToTyped` leads there)
        default: throw nothing
        }
        // (macOS asks for the password itself.)
        (parts.password, parts.query, parts.fragment) = (nil, nil, nil)
        guard let address = parts.url else { throw nothing }
        return address
    }

    /// A server found on the network, by the name it goes by there.
    static func found(_ name: String) -> URL? {
        name.addingPercentEncoding(withAllowedCharacters: .alphanumerics.union(CharacterSet(charactersIn: "-_"))).flatMap { URL(string: "smb://\($0)._smb._tcp.local") }
    }
}

/// Servers that say on the network that they share folders. Looks only while the page is open.
@MainActor @Observable
final class ServerConnector {
    /// For self-tests: names found, instead of a look at the real network.
    static var standIn: [String]?

    var text = "" { didSet { if text != oldValue { problem = nil } } }
    private(set) var found: [String] = []
    /// A while has passed and there's none.
    private(set) var foundNone = false
    /// macOS keeps Tunnel from looking.
    private(set) var mayNotLook = false
    /// The one being connected to.
    private(set) var asking: String?
    private(set) var problem: String?
    @ObservationIgnored private var browser: NWBrowser?
    @ObservationIgnored private var attempt = 0
    /// Where macOS put the shared folders on this Mac.
    @ObservationIgnored var onConnected: ([String]) -> Void = { _ in }
    /// It's an SFTP or FTP server's address, which has a page of its own.
    @ObservationIgnored var onServer: (String) -> Void = { _ in }

    func look() {
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(4))
            self?.foundNone = true
        }
        if let names = Self.standIn { found = names; return }
        guard browser == nil else { return }
        let browser = NWBrowser(for: .bonjour(type: "_smb._tcp", domain: nil), using: .tcp)
        browser.browseResultsChangedHandler = { [weak self] results, _ in
            let names = results.compactMap { result -> String? in if case .service(let name, _, _, _) = result.endpoint { name } else { nil } }
            MainActor.assumeIsolated { self?.found = Set(names).subtracting([Host.current().localizedName ?? ""]).sorted { $0.localizedStandardCompare($1) == .orderedAscending } }
        }
        browser.stateUpdateHandler = { [weak self] state in
            var refused = false
            if case .waiting(.dns(let code)) = state { refused = code == -65570 } // kDNSServiceErr_PolicyDenied
            MainActor.assumeIsolated { self?.mayNotLook = refused }
        }
        browser.start(queue: .main)
        self.browser = browser
    }

    func stop() {
        browser?.cancel()
        browser = nil
        attempt += 1
        asking = nil
    }

    func connect(to name: String) {
        guard let address = ShareAddress.found(name) else { return }
        connect(to: address, name: name)
    }

    func connectToTyped() {
        let typed = text.trimmingCharacters(in: .whitespaces)
        if ["sftp://", "ssh://", "ftp://", "ftps://", "ftpes://"].contains(where: typed.lowercased().hasPrefix) { return onServer(typed) }
        do {
            let address = try ShareAddress.read(text)
            connect(to: address, name: address.path().count > 1 ? address.lastPathComponent : address.host() ?? text)
        } catch { problem = error.words }
    }

    private func connect(to address: URL, name: String) {
        guard asking == nil else { return }
        (asking, problem) = (name, nil)
        attempt += 1
        NetworkConnection.open(address, name: name) { [weak self, attempt] problem, places in
            guard let self, attempt == self.attempt else { return } // (the page was closed meanwhile)
            (asking, self.problem) = (nil, problem)
            if !places.isEmpty { onConnected(places) }
        }
    }
}

struct ConnectView: View {
    let model: LibraryModel
    @State private var connector = ServerConnector()
    @FocusState private var typing: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Connect to a NAS or shared folder").font(.system(size: 19, weight: .semibold))
            Text("macOS asks for the name and password, and Tunnel never sees them. Then you choose the folder with your films.")
                .font(.system(size: 13)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true).padding(.top, 6)
            Text("On your network").font(.system(size: 13, weight: .semibold)).foregroundStyle(.secondary).padding(.top, 20)
            Group {
                if connector.found.isEmpty { nothingYet } else { servers }
            }
            .frame(maxWidth: .infinity, alignment: .leading).padding(.top, 8)
            Text("Or by its address").font(.system(size: 13, weight: .semibold)).foregroundStyle(.secondary).padding(.top, 20)
            TextField("nas.local or smb://192.168.1.20/Films", text: $connector.text)
                .textFieldStyle(.roundedBorder).controlSize(.large).autocorrectionDisabled().focused($typing)
                .onSubmit { if canConnect { connector.connectToTyped() } }.padding(.top, 8)
                .accessibilityLabel("Address of the NAS or shared folder")
            if let problem = connector.problem {
                Label { Text(problem).fixedSize(horizontal: false, vertical: true) } icon: { Image(systemName: "exclamationmark.triangle").foregroundStyle(Color.lamp) }
                    .font(.system(size: 13)).padding(.top, 12)
            }
            HStack(spacing: 10) {
                if let name = connector.asking {
                    ProgressView().controlSize(.small)
                    Text("Connecting to “\(name)”…").font(.system(size: 13)).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                } else {
                    Button("Use SFTP or FTP Instead…") { connector.onServer(connector.text) }.buttonStyle(.plain).font(.system(size: 13)).foregroundStyle(Color.lamp)
                        .help("For a server that offers SFTP or FTP rather than shared folders")
                }
                Spacer(minLength: 0)
                Button("Cancel") { model.askingForServer = false }.keyboardShortcut(.cancelAction)
                Button("Connect") { connector.connectToTyped() }.disabled(!canConnect)
                    .keyboardShortcut(.defaultAction).buttonStyle(.borderedProminent).tint(Color.lamp)
            }
            .padding(.top, 22)
        }
        .padding(26)
        .frame(width: 520)
        .onAppear {
            model.connector = connector
            connector.onConnected = { places in model.connected(at: places) }
            connector.onServer = { typed in model.addFromServer(typed) }
            connector.look()
        }
        .onDisappear { connector.stop() }
    }

    private var canConnect: Bool { connector.asking == nil && !connector.text.trimmingCharacters(in: .whitespaces).isEmpty }

    private var servers: some View {
        ScrollView {
            VStack(spacing: 0) {
                ForEach(connector.found, id: \.self) { name in
                    HStack(spacing: 10) {
                        Image(systemName: "externaldrive.connected.to.line.below").foregroundStyle(Color.lamp).accessibilityHidden(true)
                        Text(name).lineLimit(1).truncationMode(.middle)
                        Spacer()
                        Button("Connect") { connector.connect(to: name) }.buttonStyle(PillButtonStyle(small: true))
                            .disabled(connector.asking != nil).accessibilityLabel("Connect to \(name)")
                    }
                    .frame(height: Self.row)
                }
            }
        }
        .scrollBounceBehavior(.basedOnSize)
        .frame(height: min(CGFloat(connector.found.count), 4.5) * Self.row) // (half a row says there's more)
    }
    private static let row: CGFloat = 44

    @ViewBuilder private var nothingYet: some View {
        if connector.mayNotLook {
            Text("macOS doesn’t let Tunnel look on your network. Allow it in System Settings > Privacy & Security > Local Network, or type the address.")
                .font(.system(size: 13)).fixedSize(horizontal: false, vertical: true)
        } else if connector.foundNone {
            Text("None found so far. One that doesn’t show itself can still be reached by its address.")
                .font(.system(size: 13)).fixedSize(horizontal: false, vertical: true)
        } else {
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text("Looking…").font(.system(size: 13)).foregroundStyle(.secondary)
            }
        }
    }
}

/// Where films can come from, wherever Tunnel offers to add some: a folder or drive, each cloud service's folder
/// on this Mac, a NAS, and a server.
struct AddMenuItems: View {
    let model: LibraryModel

    var body: some View {
        Button("Folder or Drive…", systemImage: "folder") { model.chooseFolders() }
        ForEach(model.cloudFolders, id: \.address) { cloud in
            Button("\(cloud.name)…", systemImage: cloud.symbol) { model.chooseFolders(startingAt: cloud.url) }
        }
        Button("NAS or Shared Folder…", systemImage: "externaldrive.connected.to.line.below") {
            (NSApp.delegate as? AppDelegate)?.connectToServer(nil) // (also from Settings, with the library closed)
        }
        Button("Server (SFTP or FTP)…", systemImage: "server.rack") { (NSApp.delegate as? AppDelegate)?.addFromServer(nil) }
    }
}
