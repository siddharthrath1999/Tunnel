// "What did they say?" (decision D68): one key goes back ten seconds with subtitles on, for
// that moment only. Once the film is past where the viewer asked, they go away again.
import CTunnel
import Foundation

/// The moment being heard again.
struct SaidAgain: Equatable {
    var from: Double
    /// Where the viewer asked: the subtitles go once the film is past it.
    let until: Double
}

extension PlayerModel {
    /// How far back it goes: a sentence or two, and what led to them.
    static let sayAgainLength = 10.0
    /// Heard lines are listened for from a little earlier, so the first word isn't cut in half.
    private static let listenLead = 2.0

    func whatDidTheySay() {
        guard duration > 0 else { return }
        if onTV { return skip(-Self.sayAgainLength) } // (subtitles for a moment are drawn here, not on the TV)
        let asked = scrubbing ?? seekTarget ?? time
        let moment = SaidAgain(from: max(0, asked - Self.sayAgainLength), until: max(asked, saidAgain?.until ?? 0))
        Trace.note(String(format: "what did they say? from %.1f s back to %.1f s", asked, moment.from))
        sayAgainTask?.cancel()
        sayAgainTask = nil
        if !isPlaying, !ended { togglePlay(from: "what did they say?") }
        if ended { session.setPlaying(true) }
        showPulse(.sayAgain("What did they say?"))
        // Subtitles are on already; or in picture in picture, where they'd have to be drawn into every picture first.
        let on = session.subtitleTracks.first { $0.index == selectedSubtitle }.map { !$0.is_forced } ?? (selectedSubtitle != nil)
        if on || pictureInPictureActive { return seek(to: moment.from) }
        saidAgain = moment
        if let id = subtitlesForAMoment() {
            session.showForAMoment(subtitleChoice(id))
            seek(to: moment.from)
        } else {
            seek(to: moment.from)
            hearAgain(moment)
        }
    }

    /// The film has gone on past the moment, or the viewer has gone elsewhere: their own subtitles again, or none.
    func endSaidAgain(_ why: String) {
        guard saidAgain != nil else { return }
        Trace.note("what they said: over (\(why))")
        saidAgain = nil
        sayAgainTask?.cancel()
        sayAgainTask = nil
        session.endMoment()
    }

    /// Called as the film plays.
    func updateSaidAgain() {
        guard let moment = saidAgain, seekTarget == nil, scrubbing == nil else { return }
        if time < moment.from - 1.5 || time > moment.until + 6 { return endSaidAgain("somewhere else") }
        // The line on screen stays until it's done, within reason.
        if time > moment.until + 1, !session.lineOnScreen || time > moment.until + 5 { endSaidAgain("past it") }
    }

    /// The full subtitles most likely to be read: in the viewer's usual language, their Mac's, or the
    /// one being spoken; the film's own, then a file's; then any that don't say their language.
    func subtitlesForAMoment() -> Int32? {
        let spoken = session.audio.flatMap { PlayerModel.languageCode(cString($0.language)) }
        let tracks = session.subtitleTracks.filter { PlayerModel.canDraw($0) && !$0.is_forced }
        for language in [ViewerMemory.subtitleLanguage, PlayerModel.viewerLanguage, spoken] {
            guard let language, language != "off" else { continue }
            if let track = PlayerModel.best(tracks, language) { return track.index }
            let files = subtitleFiles.filter { $0.language.flatMap(PlayerModel.languageCode) == language }
            if let file = files.first(where: { !$0.isPictures }) ?? files.first { return file.id }
        }
        return tracks.first { PlayerModel.languageCode(cString($0.language)) == nil }?.index ?? subtitleFiles.first { $0.language == nil }?.id
    }

    /// A film without subtitles: this Mac listens to those few seconds, if it has the speech model
    /// for the language already. (Nothing is downloaded for this: Make Subtitles asks for it.)
    private func hearAgain(_ moment: SaidAgain) {
        guard let audio = session.audio else { return }
        let film = url, locale = Locale(identifier: PlayerModel.languageCode(cString(audio.language)) ?? PlayerModel.viewerLanguage)
        let started = Date()
        sayAgainTask = Task { [weak self] in
            let cues = try? await SubtitleMaker.hear(film, stream: audio.index, locale: locale,
                                                     from: max(0, moment.from - Self.listenLead), until: moment.until + 1)
            guard !Task.isCancelled, let self, saidAgain == moment else { return }
            guard let cues else {
                showPulse(.sayAgain("No subtitles in this film"))
                return endSaidAgain("nothing to show")
            }
            Trace.note(String(format: "what they said: heard %d lines in %.2f s", cues.count, Date().timeIntervalSince(started)))
            if !cues.isEmpty { session.showForAMoment(.file(id: -1, content: .text(cues.srt), scale: 1, offset: 0)) }
        }
    }
}
