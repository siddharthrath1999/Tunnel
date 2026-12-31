// The sound and subtitles the viewer chose, kept for that film; or for the whole show, when it's
// an episode: the next one has the same languages, wherever its tracks happen to sit in the file.
import CTunnel
import Foundation

/// A sound or subtitle track, as well as Tunnel can know it again in another file.
struct KeptTrack: Codable, Equatable {
    var index: Int32
    /// Two letters where the language has them ("ja"); nil when the file doesn't say.
    var language: String?
    var title: String
    var channels: Int32 = 0
    var sdh = false, forced = false, pictures = false
    /// The file marks it as a commentary or an audio description, whatever its name says.
    var extra: Bool?

    init(index: Int32, language: String?, title: String = "", channels: Int32 = 0, sdh: Bool = false, forced: Bool = false, pictures: Bool = false) {
        (self.index, self.language, self.title, self.channels) = (index, language, title, channels)
        (self.sdh, self.forced, self.pictures) = (sdh, forced, pictures)
    }

    @MainActor init(_ info: TNStreamInfo) {
        self.init(index: info.index, language: PlayerModel.languageCode(cString(info.language)), title: cString(info.title), channels: info.channels,
                  sdh: PlayerModel.isSDH(info), forced: info.is_forced, pictures: PlayerModel.isPictures(info))
        if info.isDescribed || info.isCommentary { extra = true }
    }

    /// Someone talking over the film, not the film's own sound or words.
    private var isExtra: Bool { extra == true || ["comment", "descri"].contains { title.localizedCaseInsensitiveContains($0) } }
    /// Only the signs and songs, as anime often has beside the full subtitles.
    private var isSigns: Bool { ["sign", "song"].contains { title.localizedCaseInsensitiveContains($0) } }

    /// The film's own words, all of them.
    var isFull: Bool { !isExtra && !isSigns }

    /// This track among another file's: the very same, else one in its language of the same kind.
    /// nil when there's none: better the film's own choice than, say, its commentary.
    func same(in tracks: [KeptTrack]) -> KeptTrack? {
        let candidates = tracks.filter { $0.language == language && $0.forced == forced }
        func named(_ track: KeptTrack) -> Bool { track.title.localizedCaseInsensitiveCompare(title) == .orderedSame }
        if let found = candidates.first(where: { named($0) && $0.index == index && $0.channels == channels })
            ?? candidates.first(where: { named($0) && !title.isEmpty && $0.channels == channels })
            ?? candidates.first(where: { named($0) && !title.isEmpty }) { return found }
        guard language != nil, !isExtra else { return nil }
        let alike = candidates.filter { !$0.isExtra && $0.isSigns == isSigns }
        return alike.first { $0.sdh == sdh && $0.pictures == pictures && $0.channels == channels }
            ?? alike.first { $0.sdh == sdh && $0.pictures == pictures && $0.index == index } // (its channels were counted wrong once)
            ?? alike.first { $0.sdh == sdh && $0.pictures == pictures } ?? alike.first { $0.sdh == sdh } ?? alike.first
    }
}

/// What the viewer chose for a film or a show; nil where they left it as it was.
struct KeptTracks: Codable, Equatable {
    enum Subtitles: Codable, Equatable {
        case off
        case track(KeptTrack)
        /// A file beside the film, made on this Mac or added.
        case file(name: String, language: String?, stream: Int32)
    }
    var sound: KeptTrack?
    var subtitles: Subtitles?
    /// The subtitle file the viewer added from somewhere else: always this film's or episode's own.
    var added: String?
    /// How far the viewer moved this very film's or episode's sound, in seconds (LipSync.swift).
    var soundMove: Double?
    var saved = Date().timeIntervalSince1970
}

extension ViewerMemory {
    /// An episode's show, or the film itself.
    private static func tracksKey(for url: URL) -> String {
        EpisodeNumber.parse(url).map { "show|" + $0.show } ?? key(for: url)
    }

    /// (Kept by an older Tunnel, it may be under the name that one read.)
    static func tracks(for url: URL) -> KeptTracks? {
        allTracks[tracksKey(for: url)] ?? MediaName.earlier.lazy.compactMap { version in
            let before = MediaName.parse(url.titled, version: version)
            return allTracks[before.episode == nil ? key(for: url) : "show|" + before.title.lowercased()]
        }.first
    }

    static func rememberTracks(for url: URL, _ change: (inout KeptTracks) -> Void) { keepTracks(tracksKey(for: url), change) }

    /// The subtitle file added for this very film or episode, if it's still there.
    static func addedSubtitles(for url: URL) -> URL? {
        guard let path = allTracks[key(for: url)]?.added, FileManager.default.fileExists(atPath: path) else { return nil }
        return URL(fileURLWithPath: path)
    }

    static func rememberAddedSubtitles(_ file: URL, for url: URL) { keepTracks(key(for: url)) { $0.added = file.path } }

    static func soundMove(for url: URL) -> Double { allTracks[key(for: url)]?.soundMove ?? 0 }

    static func rememberSoundMove(_ seconds: Double, for url: URL) {
        guard seconds != soundMove(for: url) else { return }
        keepTracks(key(for: url)) { $0.soundMove = seconds == 0 ? nil : seconds }
    }

    private static func keepTracks(_ key: String, _ change: (inout KeptTracks) -> Void) {
        var all = allTracks, kept = all[key] ?? KeptTracks()
        change(&kept)
        kept.saved = Date().timeIntervalSince1970
        all[key] = kept
        if all.count > 2000 { // forget the oldest
            for (old, _) in all.sorted(by: { $0.value.saved < $1.value.saved }).prefix(all.count - 2000) { all[old] = nil }
        }
        allTracks = all
    }

    private static var allTracks: [String: KeptTracks] {
        get {
            if let cachedTracks { return cachedTracks }
            let stored = defaults.data(forKey: "tracks").flatMap { try? JSONDecoder().decode([String: KeptTracks].self, from: $0) } ?? [:]
            cachedTracks = stored
            return stored
        }
        set {
            cachedTracks = newValue
            if let data = try? JSONEncoder().encode(newValue) { defaults.set(data, forKey: "tracks") }
        }
    }
}

extension PlayerModel {
    /// What a film's subtitles start as.
    enum StartingSubtitles: Equatable { case off, track(Int32), file(Int32) }

    /// The sound the viewer chose for this film or show, among its tracks.
    static func keptSound(for url: URL, in tracks: [TNStreamInfo]) -> Int32? {
        ViewerMemory.tracks(for: url)?.sound?.same(in: tracks.filter(canPlaySound).map { KeptTrack($0) })?.index
    }

    /// What the viewer chose for this film or show, where it has that; else their habit and the film's own choice.
    static func startingSubtitles(for url: URL, tracks: [TNStreamInfo], files: [SubtitleFile], audio: TNStreamInfo?) -> StartingSubtitles {
        let usable = tracks.filter { canDraw($0) }.map { KeptTrack($0) }
        func file(in language: String?) -> SubtitleFile? {
            guard let language else { return nil }
            let fitting = files.filter { $0.language.flatMap(languageCode) == language }
            return fitting.first { !$0.isPictures } ?? fitting.first
        }
        let isEpisode = EpisodeNumber.parse(url) != nil
        switch ViewerMemory.tracks(for: url)?.subtitles {
        case .off?:
            // A show's: the odd line in another language still shows, as when it was first opened.
            guard isEpisode, let forced = preferredSubtitle(in: tracks, audio: audio, habit: "off") else { return .off }
            return .track(forced)
        case .track(let kept)?:
            if let track = kept.same(in: usable) { return .track(track.index) }
            if let file = file(in: kept.language) { return .file(file.id) }
        case .file(let name, let language, let stream)?:
            if let same = files.first(where: { $0.url.lastPathComponent == name && $0.stream == stream }) ?? file(in: language) { return .file(same.id) }
            if let language, let track = KeptTrack(index: -1, language: language).same(in: usable) { return .track(track.index) }
        case nil: break
        }
        if let track = preferredSubtitle(in: tracks, audio: audio, habit: ViewerMemory.subtitleLanguage) { return .track(track) }
        return preferredFile(files).map { .file($0.id) } ?? .off
    }

    /// Keeps the viewer's subtitle choice for this film or show, and as their habit for films to come.
    /// A show's stays with the show: subtitles on for a series in Japanese don't follow the viewer
    /// into every film (unless they've no habit yet, and like them in the language being spoken).
    func rememberSubtitleChoice(_ id: Int32?) {
        var language = "off", sdh: Bool?
        if let id, let file = subtitleFiles.first(where: { $0.id == id }) {
            ViewerMemory.rememberTracks(for: url) {
                $0.subtitles = .file(name: file.url.lastPathComponent, language: file.language.flatMap(PlayerModel.languageCode),
                                     stream: file.stream)
            }
            if file.origin == .added { ViewerMemory.rememberAddedSubtitles(file.url, for: url) }
            guard let named = file.language.flatMap(PlayerModel.languageCode) else { return }
            language = named
        } else if let id, let info = session.subtitleTracks.first(where: { $0.index == id }) {
            ViewerMemory.rememberTracks(for: url) { $0.subtitles = .track(KeptTrack(info)) }
            guard !info.is_forced, let named = PlayerModel.languageCode(cString(info.language)) else { return } // forced lines aren't a habit
            (language, sdh) = (named, PlayerModel.isSDH(info))
        } else {
            ViewerMemory.rememberTracks(for: url) { $0.subtitles = .off }
        }
        let spoken = session.audio.flatMap { PlayerModel.languageCode(cString($0.language)) }
        if EpisodeNumber.parse(url) != nil, ViewerMemory.subtitleLanguage != nil || language != spoken { return }
        ViewerMemory.subtitleLanguage = language
        if let sdh { ViewerMemory.subtitleSDH = sdh }
    }
}
