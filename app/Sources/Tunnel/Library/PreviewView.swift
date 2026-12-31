// A title's silent preview over its still picture (D85): it fades in once the page has rested a moment, plays once
// and fades back. Apple's player plays it, apart from Tunnel's own, which only ever plays films.
import AVFoundation
import SwiftUI

extension EnvironmentValues {
    /// A preview is playing behind these words: on Home they make room for it.
    @Entry var previewIsPlaying = false
}

struct PreviewView: View {
    let model: LibraryModel
    /// The film or episode it's of (`LibraryModel.previewed`).
    let entry: LibraryEntry
    @Binding var isPlaying: Bool
    /// The page is scrolled away from it: it waits.
    let isAway: Bool
    /// How long a page rests before its picture starts to move, in seconds.
    var rest = 1.2
    /// It's in an opened poster, whose page isn't open: whatever is being made for the page goes first.
    var byPointer = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @Environment(\.accessibilityPlayAnimatedImages) private var playsPictures
    @State private var player: PreviewPlayer?
    /// It has played since the page opened: once is enough.
    @State private var hasPlayed: Int64?

    /// How long the fade takes, in seconds.
    static let fade = 0.9

    var body: some View {
        let clip = model.previews.mayPlay && !reduceMotion && !voiceOver && playsPictures ? model.previewClip(entry) : nil
        ZStack {
            if let player { PreviewSurface(player: player).opacity(isPlaying ? 1 : 0) }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .task(id: entry.id) { await ask() }
        .onChange(of: isAway) { player?.isAway = isAway }
        .task(id: clip) { await play(clip) }
        .onDisappear {
            stop()
            hasPlayed = nil
        }
    }

    private func ask() async {
        guard !reduceMotion, !voiceOver, playsPictures else { return }
        // (Something may be fetched for a film in the cloud: only when the viewer stays with it, not in passing.)
        if entry.isAway, byPointer || model.pages.isEmpty { try? await Task.sleep(for: .seconds(1.5)) }
        guard !Task.isCancelled else { return }
        model.previews.want(entry, onHome: byPointer || model.pages.isEmpty, byPointer: byPointer)
    }

    private func play(_ clip: Previews.Clip?) async {
        if player != nil { // another one, or none any more: the still picture first
            withAnimation(.easeOut(duration: 0.3)) { isPlaying = false }
            try? await Task.sleep(for: .seconds(0.3))
            stop()
        }
        guard let clip, hasPlayed != clip.id else { return }
        try? await Task.sleep(for: .seconds(rest))
        while isAway, !Task.isCancelled { try? await Task.sleep(for: .seconds(0.3)) }
        guard !Task.isCancelled else { return }
        let player = PreviewPlayer(clip.url, length: clip.length)
        self.player = player
        guard await player.start() else {
            if !Task.isCancelled { model.previews.isBroken(clip) }
            return stop()
        }
        hasPlayed = clip.id
        withAnimation(.easeInOut(duration: Self.fade)) { isPlaying = true }
        await player.untilNearlyOver(Self.fade)
        guard !Task.isCancelled else { return }
        model.previews.played(clip)
        withAnimation(.easeInOut(duration: Self.fade)) { isPlaying = false }
        try? await Task.sleep(for: .seconds(Self.fade + 0.1))
        if !Task.isCancelled { stop() }
    }

    private func stop() {
        player?.stop()
        player = nil
        isPlaying = false
    }
}

/// The picture of a title that has no preview (D113): it comes a little closer, slowly and once, so that a page, an
/// opened poster and Home's banner are never quite still. Not with Reduce Motion, on a Mac that's saving its battery,
/// or where previews are switched off.
struct Drift: ViewModifier {
    let model: LibraryModel
    /// The film or episode whose preview would play there.
    let entry: LibraryEntry
    /// The page is scrolled away from it, or something lies over it: it waits.
    var isAway = false
    var rest = 0.9
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityPlayAnimatedImages) private var playsPictures
    @State private var closer = false

    static let closest = 1.07, takes = 12.0

    func body(content: Content) -> some View {
        let may = !reduceMotion && playsPictures && model.previews.mayDrift(entry)
        content
            .scaleEffect(closer && !reduceMotion ? Self.closest : 1, anchor: UnitPoint(x: 0.56, y: 0.42))
            .task(id: may && !isAway) {
                guard may, !isAway, !closer else { return }
                try? await Task.sleep(for: .seconds(rest))
                guard !Task.isCancelled else { return }
                withAnimation(.easeInOut(duration: Self.takes)) { closer = true }
            }
    }
}

/// Plays one small film, once. It waits while its window can't be seen or the page is scrolled away.
@MainActor
final class PreviewPlayer {
    let player = AVPlayer()
    /// The one playing now, for the self-test.
    private(set) static weak var current: PreviewPlayer?
    fileprivate(set) weak var surface: NSView?
    let length: Double
    private(set) var stopped = false
    var isAway = false { didSet { follow() } }
    var isHidden = false { didSet { follow() } }
    private var started = false

    init(_ url: URL, length: Double) {
        self.length = length
        let item = AVPlayerItem(url: url)
        item.forwardPlaybackEndTime = CMTime(seconds: length, preferredTimescale: 600)
        player.isMuted = true
        player.actionAtItemEnd = .pause
        player.preventsDisplaySleepDuringVideoPlayback = false
        player.allowsExternalPlayback = false
        player.replaceCurrentItem(with: item)
        Self.current = self
    }

    /// Ready and playing; false when the file can't be played.
    func start() async -> Bool {
        for _ in 0..<100 {
            guard !stopped, !Task.isCancelled else { return false }
            switch player.currentItem?.status {
            case .readyToPlay:
                started = true
                follow()
                return true
            case .failed: return false
            default: try? await Task.sleep(for: .milliseconds(30))
            }
        }
        return false
    }

    /// Returns when this many seconds are left of it, or it was stopped.
    func untilNearlyOver(_ left: Double) async {
        while !stopped, !Task.isCancelled, player.currentTime().seconds < length - left {
            try? await Task.sleep(for: .milliseconds(100))
        }
    }

    /// For the self-test: SwiftUI has put it where it plays.
    var isOnPage: Bool { surface?.window != nil }

    /// For the self-test: whether the shades (the only masked layers of its size) really lie over the film.
    var isShaded: Bool {
        guard let surface, var layer = surface.layer else { return false }
        let own = surface.convert(surface.bounds, to: nil).size // (Home's is drawn a little larger than its frame)
        func hasMask(_ layer: CALayer) -> Bool { layer.mask != nil || (layer.sublayers ?? []).contains(where: hasMask) }
        while let up = layer.superlayer, let place = up.sublayers?.firstIndex(where: { $0 === layer }) {
            if (up.sublayers ?? []).dropFirst(place + 1).contains(where: { 0.9...1.1 ~= $0.bounds.width / own.width && 0.9...1.1 ~= $0.bounds.height / own.height && hasMask($0) }) { return true }
            layer = up
        }
        return false
    }

    /// What lies over it, for a self-test that says it's bare.
    var around: String {
        guard let surface, var layer = surface.layer else { return "no surface" }
        var said = "\(surface.convert(surface.bounds, to: nil).size)"
        while let up = layer.superlayer, let place = up.sublayers?.firstIndex(where: { $0 === layer }) {
            for over in (up.sublayers ?? []).dropFirst(place + 1) { said += " · \(Int(over.bounds.width)) × \(Int(over.bounds.height))" }
            layer = up
        }
        return said
    }

    func stop() {
        stopped = true
        player.pause()
        player.replaceCurrentItem(with: nil)
    }

    private func follow() {
        guard started, !stopped else { return }
        if isAway || isHidden { player.pause() } else { player.play() }
    }
}

/// What lies over a preview: the shades under the words, and on a card the words themselves. A preview is an AppKit
/// view and they aren't, and when AppKit sorts its views anew it can put the film over all of them, where SwiftUI
/// leaves it (words on a bare bright picture). With a view of their own they stay on top.
struct OverPreview: ViewModifier {
    func body(content: Content) -> some View {
        content.background { Place().allowsHitTesting(false).accessibilityHidden(true) }.compositingGroup()
    }

    private struct Place: NSViewRepresentable {
        func makeNSView(context: Context) -> NSView { Nothing() }
        func updateNSView(_ view: NSView, context: Context) {}
    }

    private final class Nothing: NSView {
        override func hitTest(_ point: NSPoint) -> NSView? { nil }
    }
}

private struct PreviewSurface: NSViewRepresentable {
    let player: PreviewPlayer

    func makeNSView(context: Context) -> Surface { Surface(player) }
    func updateNSView(_ view: Surface, context: Context) {}

    final class Surface: NSView {
        private let preview: PreviewPlayer
        private let picture: AVPlayerLayer
        private var observer: NSObjectProtocol?

        init(_ preview: PreviewPlayer) {
            self.preview = preview
            picture = AVPlayerLayer(player: preview.player)
            super.init(frame: .zero)
            wantsLayer = true
            picture.videoGravity = .resizeAspectFill
            layer?.masksToBounds = true
            layer?.addSublayer(picture)
            preview.surface = self
        }

        required init?(coder: NSCoder) { fatalError("not used") }

        override func layout() {
            super.layout()
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            picture.frame = bounds
            CATransaction.commit()
        }

        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            observer.map(NotificationCenter.default.removeObserver)
            observer = nil
            guard let window else { return preview.isHidden = true }
            observer = NotificationCenter.default.addObserver(forName: NSWindow.didChangeOcclusionStateNotification, object: window, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.look() }
            }
            look()
        }

        private func look() { preview.isHidden = window?.occlusionState.contains(.visible) != true && !SelfTest.inCorner }
    }
}
