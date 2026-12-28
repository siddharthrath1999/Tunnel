// File > Open Web Link… (D90): a small window for pasting a link to a film's file, on the web or on an SFTP
// server (D95). It stays until the film plays, so a link that doesn't work can be put right in its place, and asks
// for a name and password only when the server does. Neither they nor the link are kept.
import AppKit
import SwiftUI

@MainActor @Observable
final class LinkOpener {
    var text = "" { didSet { if text != oldValue { (problem, asksForSignIn, fingerprint, isAnother) = (nil, false, nil, false) } } }
    var user = ""
    var password = ""
    private(set) var problem: String?
    private(set) var asksForSignIn = false
    /// Of a server Tunnel hasn't met: pressing Play again says it's the viewer's.
    private(set) var fingerprint: String?
    /// The server had another last time.
    private(set) var isAnother = false
    /// The server being asked.
    private(set) var asking: String?
    @ObservationIgnored private var url: URL?
    @ObservationIgnored var onOpen: (URL, OpenedFilm) -> Void = { _, _ in }

    var canOpen: Bool { asking == nil && !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !(asksForSignIn && user.isEmpty) }

    func open() {
        guard canOpen else { return }
        do {
            var (url, signIn) = try WebLink.read(text)
            let given = asksForSignIn ? URLCredential(user: user, password: password, persistence: .forSession) : signIn
            if url.scheme == "sftp" {
                let host = url.host() ?? "The server"
                guard let given, let name = given.user, !name.isEmpty else {
                    (problem, asksForSignIn) = ("\(host) asks for a name, and a password unless it knows this Mac’s key.", true)
                    return
                }
                url = try WebLink.onServer(url, user: name)
                if let address = SFTPAddress(url) {
                    SFTPServer.at(address).remember(password: given.password.flatMap { $0.isEmpty ? nil : $0 }, trusting: fingerprint, anew: isAnother)
                }
            } else { WebFilm.signIn(given, to: url) }
            (problem, fingerprint, isAnother) = (nil, nil, false)
            asking = url.host() ?? "the server"
            self.url = url
            NetworkOpening.open(url, quietly: true) { [weak self] result in self?.came(result, from: url) }
        } catch {
            problem = error.words
        }
    }

    private func came(_ result: Result<OpenedFilm, any Error>, from url: URL) {
        guard self.url == url else { return }
        (self.url, asking) = (nil, nil)
        switch result {
        case .success(let film):
            password = ""
            onOpen(url, film)
        case .failure(let error):
            if case .web(let why)? = error as? PlayerError {
                // (A server that has to be trusted first is asked again with the same name and password.)
                (problem, fingerprint, isAnother) = (why.words, why.fingerprint, why.isAnother)
                asksForSignIn = why.needsSignIn || (asksForSignIn && why.fingerprint != nil)
                if why.needsSignIn, user.isEmpty, let name = url.user(percentEncoded: false) { user = name }
            } else {
                problem = (error as? PlayerError)?.forViewer ?? "\(error)"
            }
        }
    }

    /// Closed, or Cancel.
    func giveUp() {
        if let url { NetworkOpening.giveUp(url) }
        (url, asking) = (nil, nil)
    }
}

@MainActor
final class OpenLinkWindowController: NSWindowController, NSWindowDelegate {
    let opener = LinkOpener()

    /// `play` gets the film once its server has handed over the beginning.
    init(play: @escaping (URL, OpenedFilm) -> Void) {
        let window = NSPanel(contentRect: .zero, styleMask: [.titled, .closable, .fullSizeContentView], backing: .buffered, defer: false)
        window.title = "Open Web Link"
        window.appearance = NSAppearance(named: .darkAqua)
        window.isReleasedWhenClosed = false
        window.hidesOnDeactivate = false // (the link is in another app)
        super.init(window: window)
        window.delegate = self
        let content = NSHostingController(rootView: OpenLinkView(opener: opener) { [weak self] in self?.window?.close() })
        content.sizingOptions = .preferredContentSize // it grows with what it has to say
        window.contentViewController = content
        window.center()
        opener.onOpen = { [weak self] url, film in
            self?.window?.close()
            play(url, film)
        }
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    override func showWindow(_ sender: Any?) {
        if window?.isVisible != true {
            (opener.text, opener.user, opener.password) = ("", "", "")
            window?.center()
        }
        if SelfTest.inCorner, let window { return SelfTest.takeCorner(window, size: window.frame.size) }
        super.showWindow(sender)
        window?.makeKeyAndOrderFront(nil)
    }

    func windowWillClose(_ notification: Notification) { opener.giveUp() }
}

private struct OpenLinkView: View {
    @Bindable var opener: LinkOpener
    let close: () -> Void
    private enum Field { case link, user, password }
    @FocusState private var field: Field?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Play a film from a web link").font(.title3.weight(.semibold))
            Text("Paste the link to the film’s file, as a Download button has it, or its address on an SFTP server. Pages like YouTube’s or Netflix’s aren’t files, so Tunnel can’t play them.")
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true).padding(.top, 4)
            TextField("https://example.com/film.mkv", text: $opener.text)
                .textFieldStyle(.roundedBorder).controlSize(.large).autocorrectionDisabled()
                .focused($field, equals: .link).onSubmit { if !opener.isAnother { opener.open() } }.padding(.top, 16)
                .accessibilityLabel("Link to the film")
            if opener.asksForSignIn {
                HStack(spacing: 8) {
                    TextField("Name", text: $opener.user).focused($field, equals: .user)
                    SecureField("Password", text: $opener.password).focused($field, equals: .password)
                }
                .textFieldStyle(.roundedBorder).controlSize(.large).onSubmit { if !opener.isAnother { opener.open() } }.padding(.top, 8)
            }
            if let problem = opener.problem {
                Label { Text(problem).fixedSize(horizontal: false, vertical: true).textSelection(.enabled) } icon: {
                    Image(systemName: opener.isAnother ? "exclamationmark.triangle" : opener.fingerprint != nil ? "questionmark.circle" : opener.asksForSignIn ? "lock" : "exclamationmark.triangle").foregroundStyle(Color.lamp)
                }
                .font(.callout).padding(.top, 12)
            }
            HStack(spacing: 10) {
                if let server = opener.asking {
                    ProgressView().controlSize(.small)
                    Text("Connecting to \(server)…").font(.callout).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                }
                Spacer(minLength: 0)
                Button("Cancel", action: close).keyboardShortcut(.cancelAction)
                // (A changed fingerprint is never accepted by pressing Return out of habit.)
                Button(opener.fingerprint == nil ? "Play" : "Trust and Play", action: opener.open).keyboardShortcut(opener.isAnother ? nil : .defaultAction).disabled(!opener.canOpen)
            }
            .controlSize(.large).padding(.top, 20)
        }
        .padding(24)
        .frame(width: 500)
        .onAppear { field = .link }
        .onChange(of: opener.asksForSignIn) { if opener.asksForSignIn { field = opener.user.isEmpty ? .user : .password } }
    }
}
