// Lip Sync (D121): the sound a little earlier or later. For a film whose lips and voices don't match, and
// for speakers and TVs that are always late: what's set stays with the one or the other. (How the sound
// moves without stopping is in Session.swift and SoundStage.swift.)
import Foundation

/// How far the sound is moved, in seconds: more than 0 is later. The film's part and the speakers' part add
/// up, so a film that's off is still right on speakers that are late.
struct LipSync: Equatable {
    enum Scope: CaseIterable { case film, speakers }
    static let step = 0.05, reach = 5.0

    private(set) var film: Double
    private(set) var speakers: Double
    /// Which of the two changes when the sound is moved.
    private(set) var scope: Scope
    /// The speakers' part as the film opened: moved for the speakers and then kept for this film only, other
    /// films have that again.
    private var speakersBefore: Double

    init(film: Double = 0, speakers: Double = 0) {
        (self.film, self.speakers, speakersBefore) = (film, speakers, speakers)
        scope = film == 0 && speakers != 0 ? .speakers : .film
    }

    var total: Double { Self.whole(film + speakers) }

    /// To the nearest step (and no trace of adding up twentieths).
    private static func whole(_ seconds: Double) -> Double { (min(max(seconds, -reach), reach) * 20).rounded() / 20 }

    mutating func set(_ total: Double) {
        let total = Self.whole(total)
        if scope == .film { film = Self.whole(total - speakers) } else { speakers = Self.whole(total - film) }
    }

    /// Keeps what's heard now for this film alone, or for everything on these speakers.
    mutating func keep(for scope: Scope) {
        guard scope != self.scope else { return }
        let total = total
        self.scope = scope
        if scope == .film { speakers = speakersBefore }
        if scope == .speakers { film = 0 }
        set(total)
    }

    /// Other speakers have been plugged in, or connected.
    mutating func plug(in speakers: Double) {
        (self.speakers, speakersBefore) = (speakers, speakers)
        if film == 0 { scope = speakers != 0 ? .speakers : .film }
    }

    /// "0.10 s later", or "In time".
    static func words(_ seconds: Double) -> String {
        seconds == 0 ? "In time" : String(format: "%.2f s %@", abs(seconds), seconds > 0 ? "later" : "earlier")
    }
}

extension ViewerMemory {
    static func lipSync(for film: URL) -> LipSync { LipSync(film: soundMove(for: film), speakers: speakersMove) }

    /// How late the speakers in use are, as the viewer set it. (Only looked up once some are.)
    static var speakersMove: Double {
        guard let all = defaults.dictionary(forKey: "speakerMoves") as? [String: Double], !all.isEmpty, let speakers = Speakers.current else { return 0 }
        return all[speakers] ?? 0
    }

    static func rememberSpeakersMove(_ seconds: Double) {
        guard let speakers = Speakers.current else { return }
        var all = defaults.dictionary(forKey: "speakerMoves") as? [String: Double] ?? [:]
        all[speakers] = seconds == 0 ? nil : seconds
        defaults.set(all, forKey: "speakerMoves")
    }
}

extension PlayerModel {
    /// One step, or back to where the film has it (nil). `pulse` says it on screen, for keys and the menu bar.
    func moveSound(later: Bool?, pulse: Bool = false) {
        guard hasSound else { return }
        if onTV { lipSync.keep(for: .film) } // (the speakers' part is this Mac's)
        lipSync.set(later.map { lipSync.total + ($0 ? LipSync.step : -LipSync.step) } ?? 0)
        soundMoved()
        if pulse { showPulse(.lipSync(lipSync.total)) }
    }

    func keepLipSync(for scope: LipSync.Scope) {
        lipSync.keep(for: scope)
        soundMoved()
    }

    /// The Mac plays on other speakers now, which have a time of their own.
    func speakersChanged() {
        let now = ViewerMemory.speakersMove
        guard now != lipSync.speakers else { return }
        lipSync.plug(in: now)
        leaveScopeRow()
        session.moveSound(by: lipSync.total)
    }

    /// Back in time there's nothing to keep, and the row that asks for whom goes: the keyboard with it.
    private func leaveScopeRow() {
        if lipSync.total == 0, menuCursor == MenuSpot(column: .audio, row: lipSyncRow + 1) { menuCursor?.row = lipSyncRow }
    }

    private func soundMoved() {
        leaveScopeRow()
        ViewerMemory.rememberSoundMove(lipSync.film, for: url)
        if ViewerMemory.speakersMove != lipSync.speakers { ViewerMemory.rememberSpeakersMove(lipSync.speakers) }
        session.moveSound(by: lipSync.total)
        tv.choiceMayHaveChanged()
        if let file = selectedSubtitleFile, followsSpeech(file) {
            let timing = timing(of: file)
            session.setSubtitleTiming(scale: timing.scale, offset: timing.offset)
        }
        touch()
    }

    // MARK: Subtitles that belong to the voices

    /// Made on this Mac by listening, or lined up with the speech: they go where the film's voices go. (Not with
    /// the speakers' part: on those the voices are heard when the film has them.)
    private func followsSpeech(_ file: SubtitleFile) -> Bool { Self.followsSpeech(file, among: subtitleFiles) }
    private static func followsSpeech(_ file: SubtitleFile, among files: [SubtitleFile]) -> Bool {
        switch file.origin {
        case .made: true
        case .translated: files.contains { $0.origin == .made }
        case .beside, .added: ViewerMemory.subtitleTiming(for: file.url) != nil
        }
    }

    func timing(of file: SubtitleFile) -> (scale: Double, offset: Double) { Self.timing(of: file, among: subtitleFiles, lipSync) }
    static func timing(of file: SubtitleFile, among files: [SubtitleFile], _ lipSync: LipSync) -> (scale: Double, offset: Double) {
        let own = ViewerMemory.subtitleTiming(for: file.url) ?? (1, 0)
        return (own.scale, own.offset + (followsSpeech(file, among: files) ? lipSync.film : 0))
    }
}
