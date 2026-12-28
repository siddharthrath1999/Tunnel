// File > Open Web Link… (D90): a small window for pasting a link to a film's file, on the web or on an SFTP
// server (D95). It stays until the film plays, so a link that doesn't work can be put right in its place, and asks
// for a name and password only when the server does. Neither they nor the link are kept.
import AppKit
import SwiftUI

@MainActor @Observable
final class LinkOpener {
    var text = "" { didSet { if text != oldValue { (why, asksForSignIn, goesUnprotected) = (nil, false, false) } } }
    var user = ""
    var password = ""
    var code = ""
    private var why: WebProblem?
    var problem: String? { why?.words }
    private(set) var asksForSignIn = false
    /// Of a server Tunnel hasn't met: pressing Play again says it's the viewer's.
    var fingerprint: String? { why?.fingerprint }
    /// The server had another last time.
    var isAnother: Bool { why?.isAnother ?? false }
    /// It wants a code besides.
    var asks: String? { why?.asks }
    /// Pressing Play again says that's all right.
    var isUnprotected: Bool { why?.isUnprotected ?? false }
    @ObservationIgnored private var goesUnprotected = false
    /// The server being asked.
    private(set) var asking: String?
    @ObservationIgnored private var url: URL?
    @ObservationIgnored var onOpen: (URL, OpenedFilm) -> Void = { _, _ in }

    var canOpen: Bool { asking == nil && !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !(asksForSignIn && user.isEmpty) && !(code.isEmpty && ServerVisit.wantsText(asks)) }

    func open() {
        guard canOpen else { return }
        do {
            var (url, signIn) = try WebLink.read(text)
            let given = asksForSignIn ? URLCredential(user: user, password: password, persistence: .forSession) : signIn
            if let kind = url.scheme.flatMap(ServerAddress.Kind.init) {
                let host = url.host() ?? "The server"
                // (Many FTP servers let anybody in, by this name.)
                guard let name = given?.user.flatMap({ $0.isEmpty ? nil : $0 }) ?? (kind == .sftp ? nil : "anonymous") else {
                    (why, asksForSignIn) = (WebProblem(words: "\(host) asks for a name, and a password unless it knows this Mac’s key."), true)
                    return
                }
                url = try WebLink.onServer(url, user: name)
                if isUnprotected { goesUnprotected = true }
                if let address = ServerAddress(url)?.choices(unprotected: goesUnprotected).first {
                    url = address.url(url.path(percentEncoded: false))
                    FilmServer.at(address).remember(password: given?.password.flatMap { $0.isEmpty ? nil : $0 }, trusting: fingerprint, anew: isAnother, code: why?.answer(code))
                }
            } else { WebFilm.signIn(given, to: url) }
            (why, code) = (nil, "")
            asking = url.host() ?? "the server"
            self.url = url
            NetworkOpening.open(url, quietly: true) { [weak self] result in self?.came(result, from: url) }
        } catch {
            why = error
        }
    }

    private func came(_ result: Result<OpenedFilm, any Error>, from url: URL) {
        guard self.url == url else { return }
        (self.url, asking) = (nil, nil)
        switch result {
        case .success(let film):
            (password, code) = ("", "")
            onOpen(url, film)
        case .failure(let error):
            if case .web(let why)? = error as? PlayerError {
                // (A server that has to be trusted first is asked again with the same name and password.)
                self.why = why
                asksForSignIn = why.needsSignIn || (asksForSignIn && (why.fingerprint != nil || why.asks != nil || why.isUnprotected))
                if why.needsSignIn, user.isEmpty, let name = url.user(percentEncoded: false), name != "anonymous" { user = name }
            } else {
                why = WebProblem(words: (error as? PlayerError)?.forViewer ?? "\(error)")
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
            (opener.text, opener.user, opener.password, opener.code) = ("", "", "", "")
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
    private enum Field { case link, user, password, code }
    @FocusState private var field: Field?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Play a film from a web link").font(.title3.weight(.semibold))
            Text("Paste the link to the film’s file, as a Download button has it, or its address on an SFTP or FTP server. Pages like YouTube’s or Netflix’s aren’t files, so Tunnel can’t play them.")
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true).padding(.top, 4)
            TextField("https://example.com/film.mkv", text: $opener.text)
                .textFieldStyle(.roundedBorder).controlSize(.large).autocorrectionDisabled()
                .focused($field, equals: .link).onSubmit(submit).padding(.top, 16)
                .accessibilityLabel("Link to the film")
            if opener.asksForSignIn {
                HStack(spacing: 8) {
                    TextField("Name", text: $opener.user).focused($field, equals: .user)
                    SecureField("Password", text: $opener.password).focused($field, equals: .password)
                }
                .textFieldStyle(.roundedBorder).controlSize(.large).onSubmit(submit).padding(.top, 8)
            }
            if opener.asks != nil {
                TextField("Code", text: $opener.code).textContentType(.oneTimeCode).focused($field, equals: .code)
                    .textFieldStyle(.roundedBorder).controlSize(.large).autocorrectionDisabled().onSubmit(submit).padding(.top, 8)
            }
            if let problem = opener.problem {
                Label { Text(problem).fixedSize(horizontal: false, vertical: true).textSelection(.enabled) } icon: {
                    Image(systemName: opener.isAnother ? "exclamationmark.triangle" : opener.isUnprotected ? "lock.open" : opener.fingerprint != nil ? "questionmark.circle" : opener.asksForSignIn || opener.asks != nil ? "lock" : "exclamationmark.triangle").foregroundStyle(Color.lamp)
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
                // (Neither a changed fingerprint nor an open connection is ever accepted by pressing Return out of habit.)
                Button(opener.isUnprotected ? "Play Anyway" : opener.fingerprint == nil ? "Play" : "Trust and Play", action: opener.open)
                    .keyboardShortcut(opener.isAnother || opener.isUnprotected ? nil : .defaultAction).disabled(!opener.canOpen)
            }
            .controlSize(.large).padding(.top, 20)
        }
        .padding(24)
        .frame(width: 500)
        .onAppear { field = .link }
        .onChange(of: opener.asksForSignIn) { if opener.asksForSignIn { field = opener.user.isEmpty ? .user : .password } }
        .onChange(of: opener.asks) { if opener.asks != nil { field = .code } }
    }

    private func submit() { if !opener.isAnother, !opener.isUnprotected { opener.open() } }
}
