// TUNNEL_PROBE=whatsnew with TUNNEL_NEWS=new, on the demo library: who hears about a new version, that its
// stories came along in the app, and that the window opens with its picture moving (TUNNEL_STAY=1 leaves it open).
import AppKit

@MainActor
enum WhatsNewTest {
    static func run() {
        // Seen last, used before, and whether the line shows (in 1.4, which has stories).
        for (seen, before, wanted) in [(nil, false, false), (nil, true, true), ("1.3", true, true), ("1.4", true, false)] as [(String?, Bool, Bool)] {
            SelfTest.check(WhatsNew.shouldShow(here: "1.4", hasStories: true, seen: seen, usedBefore: before) == wanted,
                           "seen \(seen ?? "nothing"), \(before ? "had Tunnel before" : "new to Tunnel"): \(wanted ? "says" : "doesn't say") what's new")
        }
        SelfTest.check(!WhatsNew.shouldShow(here: "1.4", hasStories: false, seen: "1.3", usedBefore: true), "and says nothing with nothing to show")
        let news = WhatsNew.shared
        SelfTest.check(!news.stories.isEmpty, "this version (\(WhatsNew.version)) has \(news.stories.count) stories")
        for story in news.stories {
            SelfTest.check((story.picture.flatMap { try? $0.resourceValues(forKeys: [.fileSizeKey]).fileSize } ?? 0) > 10_000, "“\(story.title)” has its picture")
        }
        SelfTest.check(news.fresh != nil, "the sidebar says there's something new")
        SelfTest.after(2) {
            NSApp.sendAction(#selector(AppDelegate.showWhatsNew(_:)), to: nil, from: nil)
            let window = NSApp.windows.first { $0.windowController is WhatsNewWindowController }
            SelfTest.check(window?.isVisible == true, "the window opens")
            SelfTest.check(news.fresh == nil && ViewerMemory.newsSeen != nil, "and the line has gone, for good")
            SelfTest.after(3) {
                let picture = window?.contentView.flatMap(loop)
                SelfTest.check((picture?.seconds ?? 0) > 1, String(format: "its picture moves (%.1f s in; ", picture?.seconds ?? 0) + (picture?.state ?? "no picture") + ")")
                if ProcessInfo.processInfo.environment["TUNNEL_STAY"] == nil { SelfTest.finish() }
            }
        }
    }

    private static func loop(in view: NSView) -> LoopView? {
        (view as? LoopView) ?? view.subviews.lazy.compactMap { loop(in: $0) }.first
    }
}
