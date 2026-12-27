// How plain subtitles look (Settings > Subtitles): font, size, colour, edge, box and height, drawn
// by the engine (tunnel-subtitles' look.rs). Styled subtitles keep their makers' look, and a
// disc's pictures come as they were made. Settings' example is drawn by the engine too, so it's
// exactly what a film will show.
import AppKit
import CTunnel

struct SubtitleLook: Equatable, Sendable {
    /// What sets the letters off from the picture; the numbers are the engine's.
    enum Edge: Int32, CaseIterable, Sendable {
        case outline, thick, shadow, none

        var name: String {
            switch self {
            case .outline: "Outline"
            case .thick: "Thick"
            case .shadow: "Shadow"
            case .none: "None"
            }
        }
    }

    /// A font family on this Mac.
    var font = "Helvetica Neue"
    var bold = false
    /// 1 is Tunnel's own size.
    var size: Double = 1
    /// 0xRRGGBB.
    var colour: UInt32 = 0xFFFFFF
    var edge = Edge.outline
    /// How solid the box behind the lines is: 0 is no box.
    var box: Double = 0
    /// How far up the picture the lowest line stands, as a part of the picture's height.
    var height: Double = 64.0 / 1080

    /// Tunnel's own look.
    static let standard = SubtitleLook()
    static let boxes: [(String, Double)] = [("None", 0), ("See-through", 0.55), ("Solid", 1)]
    static let heights: ClosedRange<Double> = 0.02...0.5
    static let colours: [(String, UInt32)] = [("White", 0xFFFFFF), ("Cream", 0xFFF0CC), ("Grey", 0xBDBDC2), ("Yellow", 0xFFD93B),
                                              ("Green", 0x86EFAC), ("Blue", 0x8FD3FF)]

    /// Gives it to a track (from any thread: the engine locks it).
    func apply(to subtitles: OpaquePointer) {
        font.withCString { font in
            var look = TNSubtitleLook(font: font, bold: bold, scale: size, colour: colour, edge: edge.rawValue, panel: box, height: height)
            tn_subtitles_set_look(subtitles, &look)
        }
    }

    /// Fonts to choose from: those that read well over a film first, then every other on this Mac
    /// that the engine can draw letters in (some of Apple's are locked away in macOS, and symbols
    /// and long-gone alphabets have none). Worked out once, in the background.
    static let goodFonts = ["Helvetica Neue", "Avenir Next", "Arial", "Verdana", "Trebuchet MS", "Gill Sans", "Futura", "Optima",
                            "Georgia", "Palatino", "Baskerville", "American Typewriter"]
    static let otherFonts: Task<[String], Never> = Task.detached(priority: .userInitiated) {
        let letters = CharacterSet(charactersIn: "AZaz09?!"), example = SubtitleExample("Say it again?")
        func drawn(_ font: String) -> Data? {
            example.picture(SubtitleLook(font: font), size: CGSize(width: 640, height: 360))?.image.dataProvider?.data as Data?
        }
        // (A font the engine can't find is drawn like any made-up name: in Helvetica.)
        let unknown = drawn("No Such Font Anywhere")
        return ((CTFontManagerCopyAvailableFontFamilyNames() as? [String]) ?? [])
            .filter { !$0.hasPrefix(".") && !goodFonts.contains($0) && !$0.contains("Emoji") }
            .filter { (CTFontCopyCharacterSet(CTFontCreateWithName($0 as CFString, 12, nil)) as CharacterSet).isSuperset(of: letters) }
            .filter { drawn($0) != unknown }
            .sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }
}

/// Two lines of dialogue drawn by the engine in a look, for Settings.
final class SubtitleExample {
    private var track: OpaquePointer?
    private var drawn: (look: SubtitleLook, size: CGSize, picture: Picture?)?

    /// The lines, and where they stand in the picture, in pixels from its top left.
    struct Picture {
        let image: CGImage
        let frame: CGRect
    }

    init(_ words: String = "Is this the last ferry tonight?\nIt is. Unless you can swim.") {
        tn_subtitles_open_text("1\n00:00:00,000 --> 00:01:00,000\n\(words)\n", &track)
    }

    deinit { if let track { tn_subtitles_close(track) } }

    /// `size`: the picture they're for, in pixels.
    func picture(_ look: SubtitleLook, size: CGSize) -> Picture? {
        if let drawn, drawn.look == look, drawn.size == size { return drawn.picture }
        guard let track else { return nil }
        tn_subtitles_set_size(track, Int32(size.width), Int32(size.height), 1920, 1080)
        look.apply(to: track)
        var out = TNSubtitleImage()
        var picture: Picture?
        if tn_subtitles_render(track, 1000, &out) == 1, let image = makeCaptionImage(out) {
            picture = Picture(image: image, frame: CGRect(x: Int(out.x), y: Int(out.y), width: Int(out.width), height: Int(out.height)))
        }
        drawn = (look, size, picture)
        return picture
    }
}
