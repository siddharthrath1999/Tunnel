// Adding films from a server of the viewer's own (D97): its address, and the name and password it wants; a look at
// its fingerprint the first time; then the folder with their films, chosen from a plain list of what's there. The
// same page asks for the password of a server in the library, when nothing on this Mac has it.
import AppKit
import SwiftUI

@MainActor @Observable
final class ServerVisit: Identifiable {
    enum Purpose {
        case add
        /// Another folder in place of this one.
        case change(FolderSummary)
        /// Only its password, or its new fingerprint, is missing.
        case signIn
    }

    /// A folder there, as the page shows it.
    struct Place: Equatable {
        let path: String
        let folders: [String]
        let films: Int
    }

    let purpose: Purpose
    /// Set when it's a server the library knows.
    private(set) var server: SFTPAddress?
    let isKnown: Bool
    var text = "" { didSet { if text != oldValue { (problem, fingerprint, isAnother) = (nil, nil, false) } } }
    var user = ""
    var password = ""
    var keepsPassword = true
    private(set) var problem: String?
    /// Of a server Tunnel hasn't met, or that has another than last time: the viewer has to say it's theirs.
    private(set) var fingerprint: String?
    private(set) var isAnother = false
    /// Being asked right now.
    private(set) var isAsking = false
    private(set) var place: Place?
    @ObservationIgnored private var start: URL?
    @ObservationIgnored private var attempt = 0
    /// The folder with their films; and that the server let Tunnel in.
    @ObservationIgnored var onChosen: (URL) -> Void = { _ in }
    @ObservationIgnored var onSignedIn: () -> Void = {}
    @ObservationIgnored var onNotKept: () -> Void = {}

    /// One the library doesn't know yet, with what's known of its address.
    init(typed: String = "") {
        (purpose, isKnown, text) = (.add, false, typed)
    }

    init(_ purpose: Purpose, on server: SFTPAddress, from start: URL? = nil, because why: WebProblem? = nil) {
        (self.purpose, self.server, isKnown, self.start) = (purpose, server, true, start)
        user = server.user
        (problem, fingerprint, isAnother) = (why?.words, why?.fingerprint, why?.isAnother ?? false)
    }

    var host: String { server?.host ?? "the server" }
    /// Nothing is missing that macOS couldn't give, if the viewer lets it (as it asks after each update of Tunnel).
    var canTryAtOnce: Bool { isKnown && (problem == nil || (fingerprint == nil && server.map { Passwords.quietly(for: $0.link) == .behindAQuestion } == true)) }
    var canConnect: Bool {
        !isAsking && (isKnown || !text.trimmingCharacters(in: .whitespaces).isEmpty)
    }

    /// The address in what the viewer typed: "nas.local", "nas.local:2222/Films", "sftp://anna@nas.local/~/Films".
    /// Without a folder, the viewer's own on that server.
    nonisolated static func read(_ text: String, user: String) throws(WebProblem) -> (url: URL, password: String?) {
        let nothing = WebProblem(words: "That doesn’t look like a server’s address. It’s something like nas.local, 192.168.1.20 or sftp://nas.local/Films.")
        var text = text.trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: "\"“”'")))
        if !text.contains("://") { text = "sftp://" + text }
        guard var parts = URLComponents(string: text), let scheme = parts.scheme?.lowercased() else { throw nothing }
        switch scheme {
        case "sftp", "ssh": parts.scheme = "sftp"
        case "ftp", "ftps": throw WebProblem(words: "Tunnel can’t connect to \(scheme) servers yet, only to those that offer SFTP. Many offer both: try it with sftp:// at the start.")
        case "smb", "nfs", "afp": throw WebProblem(words: "That’s a shared folder. Add it with NAS or Shared Folder instead.")
        case "http", "https": throw WebProblem(words: "That’s a web link. To play a film from it, use File > Open Web Link.")
        default: throw nothing
        }
        let password = parts.password, named = user.trimmingCharacters(in: .whitespaces)
        if !named.isEmpty { parts.user = named }
        (parts.password, parts.query, parts.fragment) = (nil, nil, nil)
        guard let host = parts.host, !host.isEmpty else { throw nothing }
        guard parts.user?.isEmpty == false else { throw WebProblem(words: "\(host) needs to know who you are: type the name you have there.", needsSignIn: true) }
        if ["", "/"].contains(parts.path) { parts.path = "/~" }
        guard let url = parts.url, SFTPAddress(url) != nil else { throw nothing }
        return (url, password)
    }

    func connect() {
        guard canConnect else { return }
        do {
            var given = password
            if !isKnown {
                let read = try Self.read(text, user: user)
                (server, start) = (SFTPAddress(read.url), read.url)
                if let name = server?.user, user != name { user = name }
                if given.isEmpty, let word = read.password { given = word; password = word }
            }
            guard let server else { return }
            SFTPServer.at(server).remember(password: given.isEmpty ? nil : given, trusting: fingerprint, anew: isAnother)
            if case .signIn = purpose { ask(server) { () throws(WebProblem) in try SFTPServer.at(server).meet(); return nil } } else { look(in: SFTPAddress.path(start ?? server.url("/~"))) }
        } catch { problem = error.words }
    }

    func goInto(_ folder: String) { if let place { look(in: ServerTree.path(folder, in: place.path)) } }
    func goUp() { if let place, place.path != "/" { look(in: (place.path as NSString).deletingLastPathComponent) } }

    private func look(in path: String) {
        guard let server else { return }
        ask(server) { () throws(WebProblem) in try SFTPServer.at(server).look(in: path, deep: false) }
    }

    /// Asks the server on a thread of its own; `work` gives the folder that was asked for, if one was.
    private func ask(_ server: SFTPAddress, _ work: @escaping @Sendable () throws(WebProblem) -> ServerTree?) {
        attempt += 1
        (isAsking, problem, fingerprint, isAnother) = (true, nil, nil, false)
        DispatchQueue.global(qos: .userInitiated).async { [weak self, attempt] in
            let result = Result<ServerTree?, WebProblem> { () throws(WebProblem) in try SFTPServer.at(server).asViewer(work) }
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard let self, attempt == self.attempt else { return } // (the page was closed meanwhile)
                    self.isAsking = false
                    switch result {
                    case .success(let tree): self.came(tree)
                    case .failure(let why):
                        (self.problem, self.fingerprint, self.isAnother) = (why.words, why.fingerprint, why.isAnother)
                        if why.needsViewer { self.place = nil }
                    }
                }
            }
        }
    }

    private func came(_ tree: ServerTree?) {
        guard let tree else {
            keepPassword()
            return onSignedIn()
        }
        let here = tree.folders[tree.root] ?? [:]
        place = Place(path: tree.root, folders: here.filter { $1.isFolder && SFTPServer.isLookedInto($0) && !$0.hasPrefix(".") }.map(\.key).sorted { $0.localizedStandardCompare($1) == .orderedAscending },
                      films: tree.films.count)
        if isKnown { keepPassword() }
    }

    /// "Add This Folder".
    func choose() {
        guard let server, let place, !isAsking else { return }
        keepPassword()
        onChosen(server.url(place.path))
    }

    /// In the keychain, if the viewer wants that and the server wanted it.
    private func keepPassword() {
        guard let server, !password.isEmpty, SFTPServer.at(server).tookPassword else { return }
        if case .signIn = purpose, !ServerDrive.isUsed(server) { return } // (only for those in the library)
        if keepsPassword {
            if !Passwords.keep(password, for: server.link) { onNotKept() }
        } else { Passwords.forget(server.link) }
        password = ""
    }

    /// Closed, or Cancel.
    func leave() {
        attempt += 1
        isAsking = false
        password = ""
    }
}

struct ServerView: View {
    @Bindable var visit: ServerVisit
    let close: () -> Void
    private enum Field { case address, user, password }
    @FocusState private var field: Field?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let place = visit.place { folders(place) } else { signIn }
        }
        .padding(26)
        .frame(width: 520)
        .onAppear {
            if visit.canTryAtOnce { visit.connect() }
            field = visit.isKnown ? .password : .address
        }
        .onDisappear { visit.leave() }
    }

    // MARK: Signing in

    @ViewBuilder private var signIn: some View {
        Text(visit.isKnown ? "Sign in to \(visit.host)" : "Add films from a server").font(.system(size: 19, weight: .semibold)).lineLimit(1).truncationMode(.middle)
        Text(visit.isKnown ? "Tunnel signs in as \(visit.user)." : "For a server that offers SFTP, as most NAS boxes and Linux computers can. Tunnel plays films straight from it, and never changes anything there.")
            .font(.system(size: 13)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true).padding(.top, 6)
        VStack(alignment: .leading, spacing: 8) {
            if !visit.isKnown {
                TextField("nas.local or sftp://192.168.1.20/Films", text: $visit.text).focused($field, equals: .address).accessibilityLabel("Address of the server")
            }
            HStack(spacing: 8) {
                if !visit.isKnown { TextField("Name", text: $visit.user).focused($field, equals: .user) }
                SecureField("Password", text: $visit.password).focused($field, equals: .password)
            }
        }
        .textFieldStyle(.roundedBorder).controlSize(.large).autocorrectionDisabled().onSubmit { if !visit.isAnother { visit.connect() } }.padding(.top, 18)
        Toggle("Remember the password in this Mac’s keychain", isOn: $visit.keepsPassword).font(.system(size: 13)).padding(.top, 12)
        Text("Leave the password empty if the server knows this Mac’s SSH key.").font(.system(size: 12)).foregroundStyle(.secondary).padding(.top, 6)
        problem
        HStack(spacing: 10) {
            asking("Connecting to \(visit.host)…")
            Spacer(minLength: 0)
            Button("Cancel", action: close).keyboardShortcut(.cancelAction)
            // (A changed fingerprint is never accepted by pressing Return out of habit.)
            Button(visit.fingerprint == nil ? "Connect" : "Trust and Connect") { visit.connect() }.disabled(!visit.canConnect)
                .keyboardShortcut(visit.isAnother ? nil : .defaultAction).buttonStyle(.borderedProminent).tint(Color.lamp)
        }
        .padding(.top, 22)
    }

    @ViewBuilder private var problem: some View {
        if let words = visit.problem {
            Label { Text(words).fixedSize(horizontal: false, vertical: true).textSelection(.enabled) } icon: {
                Image(systemName: visit.fingerprint != nil && !visit.isAnother ? "questionmark.circle" : "exclamationmark.triangle").foregroundStyle(Color.lamp)
            }
            .font(.system(size: 13)).padding(.top, 14)
        }
    }

    @ViewBuilder private func asking(_ words: String) -> some View {
        if visit.isAsking {
            ProgressView().controlSize(.small)
            Text(words).font(.system(size: 13)).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
        }
    }

    // MARK: Choosing a folder

    private var isChange: Bool { if case .change = visit.purpose { true } else { false } }

    @ViewBuilder private func folders(_ place: ServerVisit.Place) -> some View {
        Text("Choose the folder with your films").font(.system(size: 19, weight: .semibold))
        Text("Everything inside it joins your library, and new films you put there later.").font(.system(size: 13)).foregroundStyle(.secondary).padding(.top, 6)
        HStack(spacing: 10) {
            Button { visit.goUp() } label: { Image(systemName: "chevron.left").font(.system(size: 13, weight: .semibold)).frame(width: 28, height: 28).contentShape(Rectangle()) }
                .buttonStyle(.plain).disabled(place.path == "/" || visit.isAsking).opacity(place.path == "/" ? 0.3 : 1)
                .help("The folder above").accessibilityLabel("The folder above")
            Text(place.path == "/" ? visit.host : (place.path as NSString).lastPathComponent).font(.system(size: 14, weight: .semibold)).lineLimit(1).truncationMode(.middle)
            Spacer(minLength: 8)
            Text(place.films == 0 ? "" : place.films == 1 ? "1 film here" : "\(place.films) films here").font(.system(size: 12)).foregroundStyle(.secondary).fixedSize()
        }
        .help(place.path)
        .padding(.top, 16)
        Group {
            if place.folders.isEmpty {
                Text("No folders in here.").font(.system(size: 13)).foregroundStyle(.secondary).frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(place.folders, id: \.self) { name in ServerFolderRow(name: name) { visit.goInto(name) } }
                    }
                    .padding(6)
                }
                .id(place.path) // (each folder from its top)
                .disabled(visit.isAsking)
            }
        }
        .frame(height: 246)
        .background(RoundedRectangle(cornerRadius: 10).fill(.white.opacity(0.05)))
        .padding(.top, 8)
        problem
        HStack(spacing: 10) {
            asking("Looking…")
            Spacer(minLength: 0)
            Button("Cancel", action: close).keyboardShortcut(.cancelAction)
            Button(isChange ? "Use This Folder" : "Add This Folder") { visit.choose() }.disabled(visit.isAsking)
                .keyboardShortcut(.defaultAction).buttonStyle(.borderedProminent).tint(Color.lamp)
        }
        .padding(.top, 20)
    }
}

private struct ServerFolderRow: View {
    let name: String
    let open: () -> Void
    @State private var isUnder = false

    var body: some View {
        Button(action: open) {
            HStack(spacing: 10) {
                Image(systemName: "folder.fill").foregroundStyle(Color.lamp).accessibilityHidden(true)
                Text(name).lineLimit(1).truncationMode(.middle)
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary).accessibilityHidden(true)
            }
            .font(.system(size: 13))
            .padding(.horizontal, 10)
            .frame(height: 34)
            .background(RoundedRectangle(cornerRadius: 7).fill(.white.opacity(isUnder ? 0.1 : 0)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isUnder = $0 }
        .accessibilityHint("Opens the folder")
    }
}
