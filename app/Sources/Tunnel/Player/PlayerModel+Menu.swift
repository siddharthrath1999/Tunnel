// The Audio and Subtitles panel by keyboard: ←/→ choose a column, ↑/↓ a row (rows that
// can't be used are passed over), Return or Space chooses, Escape closes. On Lip Sync, ←/→
// move the sound, and Return puts it back in time. While the panel
// is open the arrow keys belong to it, never to the film's place or volume.
import AppKit

/// Where the keyboard is in the panel: a column, and a row in it.
struct MenuSpot: Hashable {
    enum Column: Hashable { case audio, subtitles }
    var column: Column
    var row: Int
}

extension PlayerModel {
    /// A column's rows, in the panel's order: the audio tracks, Dialogue Boost, Night Mode and Lip Sync (with whom it's
    /// kept for once the sound is moved); or Off, the subtitle tracks and
    /// the actions below them (none while subtitles are being made).
    private func menuRows(_ column: MenuSpot.Column) -> [(enabled: Bool, run: @MainActor () -> Void)] {
        switch column {
        case .audio:
            guard !audioTracks.isEmpty else { return [] }
            return audioTracks.map { track in (track.enabled, { [unowned self] in selectAudio(track.id) }) }
                + [(hasSound, { [unowned self] in nextDialogueBoost() }), (hasSound, { Preferences.shared.nightMode.toggle() }),
                   (hasSound, { [unowned self] in moveSound(later: nil) }),
                   (hasSound && lipSync.total != 0, { [unowned self] in keepLipSync(for: lipSync.scope == .film ? .speakers : .film) })]
        case .subtitles:
            var rows: [(enabled: Bool, run: @MainActor () -> Void)] = [(true, { [unowned self] in selectSubtitle(nil) })]
            rows += subtitleTracks.map { track in (track.enabled, { [unowned self] in selectSubtitle(track.id) }) }
            if subtitleWork == nil {
                rows.append((true, { [unowned self] in chooseSubtitleFile() }))
                rows.append((selectedSubtitleFile != nil, { [unowned self] in syncSubtitles() }))
                rows.append((canMakeSubtitles, { [unowned self] in makeSubtitles() }))
                rows.append((true, { [unowned self] in chooseSubtitleLook() }))
            }
            return rows
        }
    }

    /// Where the keyboard starts when the panel opens: on the subtitles in use, or Off.
    func menuStart() -> MenuSpot {
        let row = selectedSubtitle.flatMap { id in subtitleTracks.firstIndex { $0.id == id } }.map { $0 + 1 } ?? 0
        return MenuSpot(column: .subtitles, row: row)
    }

    /// Lip Sync's row, in the audio column.
    var lipSyncRow: Int { audioTracks.count + 2 }

    /// ← and →: the sound earlier or later on Lip Sync's row, the other column anywhere else.
    func menuSideways(_ way: Int) {
        guard menuOpen, menuCursor == MenuSpot(column: .audio, row: lipSyncRow) else { return menuMove(columns: way) }
        moveSound(later: way > 0)
    }

    /// Moves the keyboard's place: to the other column (onto the track in use there), or up and down.
    func menuMove(columns: Int = 0, rows: Int = 0) {
        guard menuOpen else { return }
        var spot = menuCursor ?? menuStart()
        if columns != 0 {
            let column: MenuSpot.Column = columns < 0 ? .audio : .subtitles
            guard column != spot.column, !menuRows(column).isEmpty else { return }
            spot = column == .subtitles ? menuStart()
                : MenuSpot(column: .audio, row: selectedAudio.flatMap { id in audioTracks.firstIndex { $0.id == id } } ?? 0)
        }
        if rows != 0 {
            let list = menuRows(spot.column)
            var row = spot.row
            repeat { row += rows } while list.indices.contains(row) && !list[row].enabled
            guard list.indices.contains(row) else { return }
            spot.row = row
        }
        menuCursor = spot
    }

    /// Return or Space: does what the row under the keyboard does.
    func menuChoose() {
        guard menuOpen, let spot = menuCursor else { return }
        let list = menuRows(spot.column)
        guard list.indices.contains(spot.row), list[spot.row].enabled else { return }
        list[spot.row].run()
    }

    /// Settings opens at how subtitles look, beside the film: what's chosen there shows in it at once.
    func chooseSubtitleLook() {
        menuOpen = false
        (NSApp.delegate as? AppDelegate)?.showSubtitleSettings()
    }
}
