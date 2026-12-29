// What's good about a film's file in a few plain words (decision D110): "4K", "Dolby Vision", "Dolby Atmos",
// "Subtitles in 6 languages". Only what the file itself says, or its name until it has been read; never a logo (D73),
// and never on a picture.
import SwiftUI

extension LibraryEntry {
    var tags: [String] {
        [quality?.resolution, quality?.hdr, facts?.soundTag, facts?.subtitleTag].compactMap { $0 }
    }
}

extension FileFacts {
    /// The best of its sound tracks, when that's more than stereo.
    var soundTag: String? {
        for name in ["Dolby Atmos", "DTS:X"] where sounds.contains(where: { $0.name == name }) { return name }
        guard let fullest = sounds.max(by: { $0.channels < $1.channels }), fullest.channels >= 6, fullest.channels <= 8 else { return nil }
        return fullest.layout + " sound"
    }

    var subtitleTag: String? {
        let languages = Set(subtitles.compactMap(Self.languageName))
        if languages.count > 1 { return "Subtitles in \(languages.count) languages" }
        return languages.first.map { "\($0) subtitles" } ?? (subtitles.isEmpty ? nil : "Subtitles")
    }
}

struct TagRow: View {
    let tags: [String]

    var body: some View {
        Flow(spacing: 6) {
            ForEach(tags, id: \.self) { tag in
                Text(tag).font(.callout.weight(.medium)).foregroundStyle(.white.opacity(0.9)).lineLimit(1).fixedSize()
                    .padding(.horizontal, 8).padding(.vertical, 4)
                    .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(.white.opacity(0.11)))
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(tags.joined(separator: ", "))
    }
}

/// One after another, and on to the next line where they don't fit.
private struct Flow: Layout {
    let spacing: CGFloat

    private func places(_ width: CGFloat, _ views: Subviews) -> (points: [CGPoint], size: CGSize) {
        var points: [CGPoint] = [], at = CGPoint.zero, line: CGFloat = 0, widest: CGFloat = 0
        for view in views {
            let size = view.sizeThatFits(.unspecified)
            if at.x > 0, at.x + size.width > width { at = CGPoint(x: 0, y: at.y + line + spacing); line = 0 }
            points.append(at)
            at.x += size.width + spacing
            (line, widest) = (max(line, size.height), max(widest, at.x - spacing))
        }
        return (points, CGSize(width: widest, height: at.y + line))
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize { places(proposal.width ?? .infinity, subviews).size }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (view, point) in zip(subviews, places(bounds.width, subviews).points) {
            view.place(at: CGPoint(x: bounds.minX + point.x, y: bounds.minY + point.y), proposal: .unspecified)
        }
    }
}
