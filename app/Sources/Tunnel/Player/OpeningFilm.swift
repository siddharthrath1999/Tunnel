// A film on its way (D138): its window is there the moment Play is clicked, with the film's own artwork and Tunnel's
// light, while the film is opened away from the main thread. Its drive may have been asleep, and nothing used to say
// that the click had counted. Once the film is open the player moves into this same window, and the artwork makes way
// for the first picture.
import AppKit
import SwiftUI

@MainActor
final class OpeningFilm: NSObject, NSWindowDelegate {
    let window: NSWindow
    let curtain: Curtain
    /// The viewer closed the window before the film was open.
    var onGiveUp: (() -> Void)?

    /// `shape`: the film's, where the library knows it, so its window opens as big as it stays.
    init(_ url: URL, picture: NSImage?, shape: CGSize?) {
        window = PlayerWindowController.makeWindow(named: url.filmName)
        curtain = Curtain(picture)
        super.init()
        window.collectionBehavior = [.fullScreenNone] // (the player allows it, once it's in)
        let view = NSView()
        window.contentView = view
        PlayerWindowController.size(window, for: shape ?? CGSize(width: 1280, height: 720))
        window.center()
        curtain.frame = view.bounds
        curtain.autoresizingMask = [.width, .height]
        view.addSubview(curtain)
        window.delegate = self
    }

    func show() {
        if SelfTest.inCorner { SelfTest.takeCorner(window, size: window.frame.size) }
        window.makeKeyAndOrderFront(nil)
        PlayerWindowController.hideStrip(of: window)
    }

    /// The film won't open, or is somewhere else: the window goes, and nobody gave up.
    func close() {
        onGiveUp = nil
        window.close()
    }

    func windowDidUpdate(_ notification: Notification) { PlayerWindowController.hideStrip(of: window) }
    func windowWillClose(_ notification: Notification) { onGiveUp?() }
}

/// What the window shows until the film's first picture: its artwork, dimmed, with Tunnel's light breathing in the
/// middle. It never takes a click: the controls work as soon as they're there.
final class Curtain: NSHostingView<CurtainFace> {
    private let state = CurtainState()

    init(_ picture: NSImage?) {
        super.init(rootView: CurtainFace(picture: picture, state: state))
        sizingOptions = []
        safeAreaRegions = []
    }

    required init(rootView: CurtainFace) { super.init(rootView: rootView) }
    required init?(coder: NSCoder) { fatalError("not used") }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    /// The player's own light comes on when a picture takes its time: never two.
    func dimLight() { state.light = false }

    /// Makes way for the picture.
    func lift() {
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = 0.3
            context.timingFunction = CAMediaTimingFunction(name: .easeOut)
            animator().alphaValue = 0
        }, completionHandler: { [weak self] in MainActor.assumeIsolated { self?.removeFromSuperview() } })
    }
}

@MainActor @Observable final class CurtainState { var light = true }

struct CurtainFace: View {
    let picture: NSImage?
    let state: CurtainState
    @State private var shown = false

    var body: some View {
        ZStack {
            Color.black
            if let picture {
                Color.clear
                    .overlay { Image(nsImage: picture).resizable().scaledToFill() }
                    .clipped()
                    .overlay { RadialGradient(colors: [.black.opacity(0.35), .black.opacity(0.78)], center: .center, startRadius: 40, endRadius: 900) }
                    .opacity(shown ? 1 : 0)
            }
            LoadingLight(still: false).opacity(state.light ? 1 : 0)
        }
        .ignoresSafeArea()
        .animation(.easeOut(duration: 0.25), value: shown)
        .animation(.easeOut(duration: 0.2), value: state.light)
        .onAppear { shown = true }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Opening the film")
    }
}

extension LibraryEntry {
    /// The film's width and height, once the library has read its file.
    var shape: CGSize? {
        guard let facts, facts.width > 0, facts.height > 0 else { return nil }
        return CGSize(width: facts.width, height: facts.height)
    }
}
