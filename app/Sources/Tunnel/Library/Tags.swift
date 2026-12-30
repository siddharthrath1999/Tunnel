// What's good about a film's file in a few plain words (decisions D110, D113): "4K", "Dolby Vision", "Dolby Atmos",
// "Subtitles in 6 languages", "Audio description". Only what the file itself says, or its name until it has been read;
// never a logo (D73), and never on a picture.
import SwiftUI

extension LibraryEntry {
    /// All there is to say of it.
    var tags: [String] {
        [quality?.resolution, quality?.hdr, facts?.soundTag, facts?.languageTag, facts?.subtitleTag, facts?.isDescribed == true ? FileFacts.described : nil,
         facts?.isForDeaf == true ? FileFacts.forDeaf : nil, facts?.hasCommentary == true ? "Commentary" : nil, edition].compactMap { $0 }
    }
    /// For an opened card, or its page: two short lines at most. (The page's details say the rest in full.)
    var fewTags: [String] { tags.count > 6 ? tags.filter { $0 != "Commentary" && $0 != facts?.languageTag } : tags }

    /// "Director’s cut", "Extended version": which version of a film it is, as people write it after the year in a file's
    /// name, or after its title where its folder has the year. (Before that it's the film's title: "Uncut Gems".)
    var edition: String? {
        guard episode == nil else { return nil }
        func plain(_ text: some StringProtocol) -> String { text.lowercased().replacingOccurrences(of: "[._]", with: " ", options: .regularExpression).replacingOccurrences(of: "’", with: "'") }
        let rest: String
        if let year = path.range(of: #"(?:19|20)\d\d(?!.*/)(?=[^/]*$)"#, options: .regularExpression) {
            rest = plain(path[year.upperBound...])
        } else if self.year != nil, plain(stem).hasPrefix(plain(lookup.title)) {
            rest = String(plain(stem).dropFirst(plain(lookup.title).count))
        } else { return nil }
        return Self.editions.first { rest.range(of: "(?<![a-z])" + $0.words + "(?![a-z])", options: .regularExpression) != nil }?.name
    }
    private static let editions: [(words: String, name: String)] = [
        ("director'?s'? cut", "Director’s cut"), ("(?:final|ultimate) cut", "Final cut"), ("extended(?: (?:cut|edition|version))?", "Extended version"),
        ("(?:unrated|uncut|uncensored)", "Uncut version"), ("theatrical(?: (?:cut|version))?", "Theatrical version"), ("imax", "IMAX"), ("(?:remastered|restored)", "Remastered"),
    ]
}

extension FileFacts {
    static let described = "Audio description", forDeaf = "Subtitles for the deaf"

    /// The best of its sound tracks, when that's more than stereo.
    var soundTag: String? {
        for name in ["Dolby Atmos", "DTS:X"] where films.contains(where: { $0.name == name }) { return name }
        guard let fullest = films.max(by: { $0.channels < $1.channels }), fullest.channels >= 6, fullest.channels <= 8 else { return nil }
        return fullest.layout + " sound"
    }

    var languageTag: String? {
        let languages = Set(films.compactMap { Self.languageName($0.language) })
        return languages.count > 1 ? "Sound in \(languages.count) languages" : nil
    }

    var subtitleTag: String? {
        let whole = texts.filter { $0.kind == .full || $0.kind == .forDeaf }, languages = Set(whole.compactMap { Self.languageName($0.language) })
        if languages.count > 1 { return "Subtitles in \(languages.count) languages" }
        return languages.first.map { "\($0) subtitles" } ?? (whole.isEmpty ? nil : "Subtitles")
    }
}

struct TagRow: View {
    let tags: [String]
    /// For a film's or a show's page. ("1080p" and nothing else says no more than the details below it.)
    init(tags: [String]) { self.tags = tags }
    init?(of entry: LibraryEntry) {
        tags = entry.fewTags
        guard tags.count > 1 || tags == ["4K"] else { return nil }
    }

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
struct Flow: Layout {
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
