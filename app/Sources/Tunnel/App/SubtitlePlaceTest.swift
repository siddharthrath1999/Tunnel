// TUNNEL_PROBE=subtitle-place, on a film with a line always on screen (testdata/p3-sdr-srt.mkv): the line's
// place is read off the layers as they move. It keeps clear of the controls, goes back to where it was made to
// be, comes through full screen (the window growing and shrinking the same way) and glides without a jump.
// Works in a corner of the screen (TUNNEL_SLOT) while somebody uses the Mac.
import AppKit
import AVFoundation

extension SelfTest {
    /// Where the line's foot was at each new picture of the screen.
    @MainActor private final class Watcher: NSObject {
        private(set) var feet: [(time: Double, read: Double, foot: CGFloat, line: ObjectIdentifier?)] = []
        private let video: VideoView
        private var link: CADisplayLink?

        init(_ video: VideoView) {
            self.video = video
            super.init()
            link = video.displayLink(target: self, selector: #selector(tick(_:)))
            link?.add(to: .main, forMode: .common)
        }

        @objc private func tick(_ link: CADisplayLink) {
            CATransaction.flush() // what has been asked for so far goes to the screen first, a move together with its glide
            if let place = video.subtitlePlaceNow { feet.append((link.timestamp, CACurrentMediaTime(), place.minY, video.shownSubtitle.map { ObjectIdentifier($0.image) })) }
        }

        func stop() { link?.invalidate() }

        /// The longest wait between two looks, the furthest step between two, and how often the line turned round.
        var motion: (wait: Double, step: CGFloat, turns: Int, moved: CGFloat) {
            var (wait, step, turns, way) = (0.0, CGFloat(0), 0, CGFloat(0))
            for (a, b) in zip(feet, feet.dropFirst()) {
                wait = max(wait, b.time - a.time)
                guard a.line == b.line else { continue } // the next line comes where it belongs straight away
                let moved = b.foot - a.foot
                if abs(moved) > 25 { print("self-test: a jump: \(feet.map { String(format: "%.3f:%.0f", $0.time - feet[0].time, $0.foot) }.joined(separator: " "))") }
                // For each sixtieth of a second between the two readings themselves: a layer tells where it is as it's
                // asked, which can be a few milliseconds sooner or later after the screen's own picture.
                step = max(step, abs(moved) / max(0.5, CGFloat((b.read - a.read) * 60)))
                if abs(moved) > 0.3 {
                    if way != 0, (moved > 0) != (way > 0) { turns += 1 }
                    way = moved
                }
            }
            return (wait, step, turns, (feet.map(\.foot).max() ?? 0) - (feet.map(\.foot).min() ?? 0))
        }
    }

    static func probeSubtitlePlace(_ player: PlayerWindowController) async {
        let model = player.model
        guard let window = player.window, let content = window.contentView,
              let video = content.subviews.compactMap({ $0 as? VideoView }).first else { return finish() }
        func pause(_ seconds: Double) async { try? await Task.sleep(for: .seconds(seconds)) }
        // As when the pointer leaves, always on the same line of the film: lines end at heights of their own.
        func hide() async {
            model.seek(to: 20.4)
            await pause(0.5)
            model.pointerLeft()
            await pause(0.9)
        }
        func show() async {
            model.touch()
            await pause(0.9)
        }
        func resize(_ width: CGFloat) async { // as `move` does for full screen
            await NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.5
                context.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                window.animator().setFrame(NSRect(x: window.frame.minX, y: window.frame.minY, width: width, height: width * 9 / 16), display: true)
            }
            await pause(0.4)
        }
        /// The film's picture: full screen has black bars above and below it where the screen isn't 16:9.
        var picture: CGRect { AVMakeRect(aspectRatio: CGSize(width: 16, height: 9), insideRect: content.bounds) }
        /// The line's foot, in points.
        var foot: CGFloat { video.subtitlePlaceNow?.minY ?? -999 }
        /// The foot of its letters: its picture has an empty margin around them, for their soft edge, that grows
        /// in steps with the size and not along with it.
        var letters: CGFloat {
            guard let line = video.shownSubtitle, let data = line.image.dataProvider?.data, let bytes = CFDataGetBytePtr(data) else { return -999 }
            let image = line.image
            let last = (0..<image.height).last { row in (0..<image.width).contains { bytes[row * image.bytesPerRow + $0 * 4 + 1] > 200 } }
            return foot + CGFloat(image.height - 1 - (last ?? 0)) / CGFloat(image.height) * line.place.height * picture.height
        }
        /// The same as a share of the picture's height.
        var share: CGFloat { (letters - picture.minY) / picture.height }
        func told(_ value: CGFloat) -> String { String(format: "%.0f pt", value) }
        let clear = PlayerModel.controlsTop

        if model.selectedSubtitle == nil { model.toggleSubtitles() }
        if !model.isPlaying { model.togglePlay() }
        await resize(960)
        await hide()
        let made = share
        check(foot > 0 && made < 0.15, "with the controls hidden, the letters' foot is \(told(letters)) up, where it was made to be")
        await show()
        check(foot >= clear, "with the controls showing, \(told(foot)): clear of them (\(told(clear)))")
        for (width, name) in [(1280.0, "bigger"), (800, "smaller")] {
            await show()
            await resize(width)
            await show()
            check(foot >= clear, "the window grown \(name) with the controls showing: \(told(foot)), still clear of them")
            await hide()
            check(abs(share - made) < 0.002, "then the controls hidden: \(told(letters)), back where it was made to be (\(told(picture.minY + made * picture.height)))")
        }
        if !inCorner { // in front: macOS's full screen itself, there and back, the controls showing all the way
            for name in ["into", "out of"] {
                await show()
                window.toggleFullScreen(nil)
                for _ in 0..<12 { model.touch(); await pause(0.2) }
                check(model.isFullScreen == (name == "into") && foot >= clear, "\(name) full screen with the controls showing: \(told(foot)), clear of them")
                await hide()
                check(abs(share - made) < 0.002, "then the controls hidden: \(told(letters)), back where it was made to be (\(told(picture.minY + made * picture.height)))")
            }
        }
        await resize(1280)
        // Six times shown and hidden, by pausing and playing on, twice turning round half way.
        var worst = (wait: 0.0, step: CGFloat(0), turns: 0)
        for round in 0..<6 {
            for pausing in [true, false] {
                let watcher = Watcher(video)
                if pausing { model.togglePlay() } else {
                    model.togglePlay()
                    model.pointerLeft()
                }
                await pause(round < 4 ? 0.9 : 0.12)
                watcher.stop()
                let motion = watcher.motion
                worst = (max(worst.wait, motion.wait), max(worst.step, motion.step), max(worst.turns, motion.turns))
                if round < 4 {
                    print(String(format: "self-test: %@: moved %.0f pt, %d looks, longest wait %.0f ms, furthest step %.1f pt, turned round %d times", pausing ? "paused" : "played",
                                 motion.moved, watcher.feet.count, motion.wait * 1000, motion.step, motion.turns))
                }
            }
        }
        check(worst.wait < 0.05, String(format: "nothing holds the glide up (longest wait between two pictures: %.0f ms)", worst.wait * 1000))
        check(worst.step < 14, String(format: "it never jumps (furthest in a sixtieth of a second: %.1f pt)", worst.step))
        check(worst.turns <= 1, "and never shakes (turned round \(worst.turns) times in one glide)")
        await pause(0.9)
        // The window growing, picture by picture: the line keeps its place in the picture as it does.
        await hide()
        let watcher = Watcher(video)
        await resize(800)
        await resize(1280)
        watcher.stop()
        let motion = watcher.motion
        check(motion.wait < 0.05, String(format: "nothing holds the window up as it shrinks and grows (longest wait: %.0f ms, furthest step %.1f pt)", motion.wait * 1000, motion.step))
        finish()
    }
}
