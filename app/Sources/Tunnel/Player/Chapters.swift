// Chapters (decision D61): small gaps in the timeline where each one starts, their names over the
// timeline, and a menu and keys to go through them.
import AppKit
import SwiftUI

extension Chapter {
    /// The film's chapters as the viewer sees them: in order, inside the film, each at least a second
    /// long and each with a name. One chapter says nothing, so it counts as none.
    static func forViewing(_ chapters: [Chapter], duration: Double) -> [Chapter] {
        var starts: [Chapter] = []
        for chapter in chapters.sorted(by: { $0.start < $1.start }) where chapter.start >= 0 && chapter.start < duration - 1 {
            if let last = starts.last, chapter.start - last.start < 1 { continue }
            starts.append(chapter)
        }
        guard starts.count > 1 else { return [] }
        return starts.enumerated().map { i, chapter in
            Chapter(start: chapter.start, end: i + 1 < starts.count ? starts[i + 1].start : duration, title: name(chapter.title) ?? "Chapter \(i + 1)")
        }
    }

    /// The name the file gives, unless it's only a time ("00:12:30.000"), as some programs write.
    private static func name(_ title: String?) -> String? {
        guard let title = title?.trimmingCharacters(in: .whitespacesAndNewlines), !title.isEmpty,
              title.contains(where: { !$0.isNumber && !":.,;".contains($0) }) else { return nil }
        return title
    }
}

extension PlayerModel {
    func chapter(at seconds: Double) -> Chapter? { chapters.last { $0.start <= seconds + 0.05 } }

    /// The start of the next chapter; or of this one, and in its first seconds of the one before.
    func changeChapter(forward: Bool) {
        let place = scrubbing ?? seekTarget ?? time
        if forward {
            guard let next = chapters.first(where: { $0.start > place + 0.05 }) else { return }
            goTo(next, forward: true)
        } else if let target = chapters.last(where: { $0.start < place - 3 }) ?? chapters.first {
            goTo(target, forward: false)
        }
    }

    func goTo(_ chapter: Chapter, forward: Bool? = nil) {
        showPulse(.chapter(chapter.title ?? "", forward: forward ?? (chapter.start > time)))
        seek(to: chapter.start)
    }
}

/// The timeline with a gap where each chapter starts, to cut the track with. None where they'd be so
/// close that the line would look dotted.
struct ChapterGaps: Shape {
    let chapters: [Chapter]
    let duration: Double
    static let gap: CGFloat = 2.5

    func path(in rect: CGRect) -> Path {
        // (Past the edges, so the glow around what's played stays.)
        var path = Path(rect.insetBy(dx: -24, dy: -24))
        for x in Self.places(chapters, duration: duration, width: rect.width) {
            path.addRect(CGRect(x: rect.minX + x - Self.gap / 2, y: rect.minY - 24, width: Self.gap, height: rect.height + 48))
        }
        return path
    }

    static func places(_ chapters: [Chapter], duration: Double, width: CGFloat) -> [CGFloat] {
        guard duration > 0, chapters.count > 1, width / CGFloat(chapters.count) >= 9 else { return [] }
        var places: [CGFloat] = []
        for chapter in chapters.dropFirst() {
            let x = width * chapter.start / duration
            if x > 6, x < width - 4, x - (places.last ?? 0) >= 6 { places.append(x) }
        }
        return places
    }
}

/// Playback > Chapters: the front film's, with their times and a tick on the one playing.
@MainActor
final class ChaptersMenu: NSObject, NSMenuDelegate {
    static let shared = ChaptersMenu()

    func menuNeedsUpdate(_ menu: NSMenu) {
        fill(menu, for: NSApp.target(forAction: #selector(PlayerWindowController.chooseChapter(_:))) as? PlayerWindowController)
    }

    func fill(_ menu: NSMenu, for player: PlayerWindowController?) {
        menu.items.filter { $0.tag > 0 || $0.isSeparatorItem }.forEach(menu.removeItem)
        guard let model = player?.model, !model.chapters.isEmpty else { return }
        menu.addItem(.separator())
        let playing = model.chapter(at: model.time)
        for (i, chapter) in model.chapters.enumerated() {
            let item = menu.addItem(withTitle: chapter.title ?? "", action: #selector(PlayerWindowController.chooseChapter(_:)), keyEquivalent: "")
            item.tag = i + 1
            item.badge = NSMenuItemBadge(string: timeText(chapter.start))
            item.state = chapter == playing ? .on : .off
        }
    }
}
