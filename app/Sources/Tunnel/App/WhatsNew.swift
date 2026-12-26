// What's New in Tunnel (decision D74): the stories of the version that's open, each a few words
// and a moving picture of Tunnel itself. They come from the same list as the website's page
// (site/whats-new/releases.json), packed into the app with small copies of this version's pictures,
// so nothing goes online. The window opens from Help > What's New in Tunnel, or from one line in the
// library's sidebar, "New in 1.4", which shows once after an update and never for someone new.
import AppKit
import AVFoundation
import SwiftUI

struct WhatsNewRelease: Decodable, Identifiable {
    struct Story: Decodable, Identifiable {
        let title: String, text: String, clip: String, alt: String
        /// Its width and height: "1280 / 534".
        let shape: String
        /// The moment that says it best, in seconds, for people who ask their Mac for less motion.
        let still: Double?
        /// The open film it's from, whose licence asks for its makers' name; or the film we made up for it.
        let credit: String?, made: String?

        var from: String? { credit.map { "\($0) · (CC) Blender Foundation, studio.blender.org" } ?? made }
        var id: String { title }
        var ratio: CGFloat {
            let sides = shape.split(separator: "/").compactMap { Double($0.trimmingCharacters(in: .whitespaces)) }
            return sides.count == 2 && sides[1] > 0 ? sides[0] / sides[1] : 16.0 / 9
        }
        /// "player/said" is packed as said.mp4.
        var picture: URL? { WhatsNew.folder?.appending(path: (clip as NSString).lastPathComponent + ".mp4") }
    }

    let version: String, summary: String
    let stories: [Story]?
    let more: [String]

    var id: String { version }
    /// "1.4.1" belongs to 1.4.
    var family: String { WhatsNew.family(version) }
}

/// What this version brought, and whether the sidebar still has to say so.
@MainActor @Observable
final class WhatsNew {
    static let shared = WhatsNew()

    /// "1.4" while the sidebar says there's something new to see.
    private(set) var fresh: String?
    /// This version's releases, newest first: 1.4.1 and 1.4, say. The stories are the big one's.
    let releases: [WhatsNewRelease]

    nonisolated static let folder = Bundle.main.resourceURL?.appending(path: "WhatsNew")
    nonisolated static func family(_ version: String) -> String { version.split(separator: ".").prefix(2).joined(separator: ".") }
    static let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""

    private init() {
        struct List: Decodable { let releases: [WhatsNewRelease] }
        let list = Self.folder.flatMap { try? Data(contentsOf: $0.appending(path: "releases.json")) }.flatMap { try? JSONDecoder().decode(List.self, from: $0) }
        let family = Self.family(Self.version)
        releases = list?.releases.filter { $0.family == family } ?? []
    }

    var stories: [WhatsNewRelease.Story] { releases.compactMap(\.stories).first ?? [] }

    /// As Tunnel opens, before anything else notes that it has: whether to say there's something new.
    func start() {
        let here = Self.family(Self.version), seen = ViewerMemory.newsSeen
        if Self.shouldShow(here: here, hasStories: !stories.isEmpty, seen: seen, usedBefore: ViewerMemory.usedBefore) {
            fresh = here
        } else if seen != here {
            ViewerMemory.newsSeen = here
        }
        if SelfTest.enabled { fresh = ProcessInfo.processInfo.environment["TUNNEL_NEWS"] == "new" ? here : nil }
    }

    /// Someone who had Tunnel before this version hears about it once; someone new has nothing to compare it with.
    nonisolated static func shouldShow(here: String, hasStories: Bool, seen: String?, usedBefore: Bool) -> Bool {
        hasStories && seen != here && (seen != nil || usedBefore)
    }

    /// Opened, or waved away.
    func settled() {
        fresh = nil
        ViewerMemory.newsSeen = Self.family(Self.version)
    }
}

@MainActor
final class WhatsNewWindowController: NSWindowController {
    init() {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 660, height: 740),
                              styleMask: [.titled, .closable, .resizable, .fullSizeContentView], backing: .buffered, defer: false)
        window.title = "What’s New in Tunnel"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.appearance = NSAppearance(named: .darkAqua)
        window.backgroundColor = NSColor(Color.night)
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: WhatsNewView())
        window.contentMinSize = NSSize(width: 480, height: 420)
        window.setContentSize(NSSize(width: 660, height: 740))
        window.center()
        window.setFrameAutosaveName("What's New")
        super.init(window: window)
    }

    required init?(coder: NSCoder) { fatalError("not used") }
}

struct WhatsNewView: View {
    private let news = WhatsNew.shared

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 44) {
                VStack(alignment: .leading, spacing: 8) {
                    TunnelMark(motion: .draw).frame(width: 46, height: 46).padding(.bottom, 4).padding(.leading, -7) // (its strokes start inside)
                    Text("What’s New in Tunnel \(WhatsNew.family(WhatsNew.version))").font(.system(size: 30, weight: .bold))
                        .accessibilityAddTraits(.isHeader)
                    if let summary = news.releases.first(where: { $0.stories != nil })?.summary ?? news.releases.first?.summary {
                        Text(summary).font(.title3).foregroundStyle(.secondary)
                    }
                }
                ForEach(news.stories) { StoryView(story: $0) }
                ForEach(news.releases) { release in
                    VStack(alignment: .leading, spacing: 12) {
                        Text(release.stories == nil ? "New in \(release.version)" : "Also in \(release.version)").font(.title3.weight(.semibold))
                            .accessibilityAddTraits(.isHeader)
                        ForEach(release.more, id: \.self) { line in
                            HStack(alignment: .firstTextBaseline, spacing: 10) {
                                Circle().fill(Color.lamp).frame(width: 5, height: 5).alignmentGuide(.firstTextBaseline) { $0[.bottom] + 3 }
                                    .accessibilityHidden(true)
                                words(line)
                            }
                        }
                    }
                }
                Button("Every version, on the website") { NSWorkspace.shared.open(Links.whatsNew) }
                    .buttonStyle(.link)
                    .tint(Color.lamp)
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: 720, alignment: .leading)
            .padding(.horizontal, 40)
            .padding(.top, 54)
            .padding(.bottom, 44)
            .frame(maxWidth: .infinity)
        }
        .background(Color.night)
        .ignoresSafeArea()
    }
}

/// A line of the list, with its keys ([[W]]) standing out.
private func words(_ line: String) -> some View {
    var text = AttributedString()
    for (i, part) in line.components(separatedBy: "[[").enumerated() {
        guard i > 0, let end = part.range(of: "]]") else { text += AttributedString(part); continue }
        var key = AttributedString(String(part[..<end.lowerBound]))
        key.font = .body.weight(.bold)
        key.foregroundColor = .white
        text += key + AttributedString(String(part[end.upperBound...]))
    }
    return Text(text).font(.body).foregroundStyle(.white.opacity(0.7)).lineSpacing(3)
}

private struct StoryView: View {
    let story: WhatsNewRelease.Story

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            LoopingPicture(story: story)
                .aspectRatio(story.ratio, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay { RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(.white.opacity(0.1), lineWidth: 1) }
                .accessibilityElement()
                .accessibilityLabel(story.alt)
                .accessibilityAddTraits(.isImage)
            VStack(alignment: .leading, spacing: 6) {
                Text(story.title).font(.title2.weight(.semibold)).accessibilityAddTraits(.isHeader)
                words(story.text)
                if let from = story.from { Text(from).font(.caption).foregroundStyle(.white.opacity(0.4)).padding(.top, 2) }
            }
        }
    }
}

/// The story's picture, moving while it's on screen: silent, and over again. With Reduce Motion, its best moment, still.
private struct LoopingPicture: View {
    let story: WhatsNewRelease.Story
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var visible = false

    var body: some View {
        Player(url: story.picture, still: reduceMotion ? story.still ?? 0 : nil, playing: visible && !reduceMotion)
            .onScrollVisibilityChange(threshold: 0.35) { visible = $0 }
    }

    private struct Player: NSViewRepresentable {
        let url: URL?
        let still: Double?
        let playing: Bool

        func makeNSView(context: Context) -> LoopView { LoopView(url) }
        func updateNSView(_ view: LoopView, context: Context) { view.show(playing: playing, still: still) }
        static func dismantleNSView(_ view: LoopView, coordinator: ()) { view.show(playing: false, still: nil) }
    }
}

final class LoopView: NSView {
    private let player = AVQueuePlayer()
    private var looper: AVPlayerLooper?
    private var playing = false
    private var still: Double?

    init(_ url: URL?) {
        super.init(frame: .zero)
        wantsLayer = true
        player.isMuted = true
        player.preventsDisplaySleepDuringVideoPlayback = false
        if let url { looper = AVPlayerLooper(player: player, templateItem: AVPlayerItem(url: url)) }
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    override func makeBackingLayer() -> CALayer {
        let layer = AVPlayerLayer(player: player)
        layer.videoGravity = .resizeAspectFill
        layer.backgroundColor = NSColor.black.cgColor
        return layer
    }

    func show(playing: Bool, still: Double?) {
        if let still, self.still != still { player.seek(to: CMTime(seconds: still, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero) }
        self.still = still
        self.playing = playing
        update()
    }

    private func update() {
        if playing, window?.occlusionState.contains(.visible) == true { player.play() } else { player.pause() }
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        NotificationCenter.default.removeObserver(self)
        if let window { // nothing plays in a window that's closed or covered
            NotificationCenter.default.addObserver(self, selector: #selector(covered), name: NSWindow.didChangeOcclusionStateNotification, object: window)
        }
        update()
    }

    @objc private func covered() { update() }

    /// How far the picture is, for the self-test.
    var seconds: Double { player.currentTime().seconds }
    var state: String { "playing: \(playing), window seen: \(window?.occlusionState.contains(.visible) == true), \(frame.size)" }
}
