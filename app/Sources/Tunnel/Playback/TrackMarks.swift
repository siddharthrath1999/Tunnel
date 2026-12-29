// What a sound or subtitle track is for, beyond its language (decision D113): audio description, subtitles for the deaf
// and hard of hearing, a commentary. The file marks it, or only its name says so ("Director's Commentary"), in one of
// the languages such names come in.
import CTunnel

extension TNStreamInfo {
    private var name: String { cString(title).lowercased() }

    /// Someone says what can be seen, for viewers who can't.
    var isDescribed: Bool { kind == 2 && (is_described || TrackMarks.isDescribed(name)) }
    /// Someone talks over the film: its director, say.
    var isCommentary: Bool { is_commentary || TrackMarks.isCommentary(name) }
    /// Subtitles that say what can be heard too, for viewers who can't.
    var isForDeaf: Bool { kind == 3 && (is_for_deaf || TrackMarks.isForDeaf(name)) }
}

enum TrackMarks {
    static func isDescribed(_ name: String) -> Bool {
        ["audio descri", "audiodescri", "audiodeskription", "descriptive", "described video", "hörfilm"].contains { name.contains($0) } || !words(name).isDisjoint(with: ["ad", "dvs"])
    }

    static func isCommentary(_ name: String) -> Bool { ["comment", "kommentar", "comentari", "comentári"].contains { name.contains($0) } }

    static func isForDeaf(_ name: String) -> Bool {
        ["sdh", "hearing", "malentendant", "hörgeschädigt", "sordos", "non udenti"].contains { name.contains($0) } || name.hasPrefix("cc") || words(name).contains("hoh")
    }

    private static func words(_ name: String) -> Set<Substring> { Set(name.split { !$0.isLetter }) }
}
