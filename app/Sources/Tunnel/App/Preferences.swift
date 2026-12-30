// The viewer's settings (Tunnel > Settings), kept in the app's preferences.
// Tests get a store of their own (ViewerMemory.defaults), so they never touch
// the viewer's. Players and the library read them here and follow changes.
import Foundation
import Observation

@MainActor @Observable
final class Preferences {
    static let shared = Preferences()
    /// Posted when any setting changes (open players follow at once).
    static let changed = Notification.Name("app.tunnel.preferencesChanged")

    // MARK: Playback

    /// Something left part-way carries on where the viewer stopped; otherwise it starts from the
    /// beginning (Resume and Continue Watching still carry on).
    var resume = true { didSet { save("resume", resume) } }
    /// Intros and recaps are skipped without a click.
    var skipIntros = false { didSet { save("skipIntros", skipIntros) } }
    /// The next episode plays by itself when the countdown ends.
    var playNextEpisode = true { didSet { save("playNextEpisode", playNextEpisode) } }
    /// How long Up Next counts down before the next episode, in seconds.
    var upNextCountdown: Double = 10 { didSet { save("upNextCountdown", upNextCountdown) } }
    /// How far the arrow keys, J and L, and the skip buttons jump, in seconds.
    var skipSeconds: Double = 10 { didSet { save("skipSeconds", skipSeconds) } }
    static let skipChoices: [Double] = [5, 10, 15, 30] // the lengths Apple draws a skip symbol for
    /// Films open in full screen.
    var openFullScreen = false { didSet { save("openFullScreen", openFullScreen) } }
    /// The age rating and a few facts slide in as a film starts (OpeningCard.swift).
    var openingCard = true { didSet { save("openingCard", openingCard) } }

    // MARK: Subtitles and sound

    /// nil: Automatic (the film's own choice, or the viewer's language when the sound is in another);
    /// "off"; or a language code such as "en". Also learned from what the viewer picks while watching.
    var subtitleLanguage: String? { didSet { save("subtitleLanguage", subtitleLanguage) } }
    /// Subtitles for the deaf and hard of hearing, when a film has both kinds.
    var subtitleSDH = false { didSet { save("subtitleSDH", subtitleSDH) } }
    /// How big plain subtitles (SRT, WebVTT) are: 1 is Tunnel's own size.
    var subtitleSize: Double = 1 { didSet { save("subtitleSize", subtitleSize) } }
    static let subtitleSizes: [(String, Double)] = [("Small", 0.8), ("Standard", 1), ("Large", 1.25), ("Largest", 1.5)]
    /// The rest of their look (SubtitleLook).
    var subtitleFont = SubtitleLook.standard.font { didSet { save("subtitleFont", subtitleFont) } }
    var subtitleBold = false { didSet { save("subtitleBold", subtitleBold) } }
    var subtitleColour = SubtitleLook.standard.colour { didSet { save("subtitleColour", Int(subtitleColour)) } }
    var subtitleEdge = SubtitleLook.standard.edge { didSet { save("subtitleEdge", Int(subtitleEdge.rawValue)) } }
    var subtitleBox: Double = 0 { didSet { save("subtitleBox", subtitleBox) } }
    var subtitleHeight = SubtitleLook.standard.height { didSet { save("subtitleHeight", subtitleHeight) } }
    var subtitleLook: SubtitleLook {
        get {
            SubtitleLook(font: subtitleFont, bold: subtitleBold, size: subtitleSize, colour: subtitleColour, edge: subtitleEdge,
                         box: subtitleBox, height: subtitleHeight)
        }
        set {
            (subtitleFont, subtitleBold, subtitleSize) = (newValue.font, newValue.bold, newValue.size)
            (subtitleColour, subtitleEdge) = (newValue.colour, newValue.edge)
            (subtitleBox, subtitleHeight) = (newValue.box, newValue.height)
        }
    }
    /// nil: the film's own choice; or a language code: the sound in that language when a film has it.
    var audioLanguage: String? { didSet { save("audioLanguage", audioLanguage) } }

    /// IntroDB's list fills in intros Tunnel can't find itself (IntroList.swift). Nil: not asked yet.
    var introList: Bool? { didSet { save("introList", introList) } }

    /// Dialogue Boost and Night Mode, for every film (D120, SoundStage.swift).
    var dialogueBoost = SoundChoice.Dialogue.off { didSet { save("dialogueBoost", dialogueBoost.rawValue) } }
    var nightMode = false { didSet { save("nightMode", nightMode) } }

    // MARK: Library

    /// New films in the library's folders appear by themselves: while Tunnel is open, when it opens,
    /// and when one of the library's drives is plugged in.
    var lookWhenConnected = true { didSet { save("lookWhenConnected", lookWhenConnected) } }

    /// Silent previews play on Home and on films' and shows' pages (Previews.swift).
    var previews = true { didSet { save("previews", previews) } }
    /// Also for films and shows rated for adults (AgeRating.isForAdults).
    var adultPreviews = false { didSet { save("adultPreviews", adultPreviews) } }
    /// Whether small pieces of a film in the cloud may be fetched for its preview (D113). Nil: not asked yet.
    var cloudPreviews: Bool? { didSet { save("cloudPreviews", cloudPreviews) } }

    /// A poster the pointer rests on opens up (LivePosters.swift).
    var livePosters = true { didSet { save("livePosters", livePosters) } }
    /// A small icon on the posters of films that aren't on this Mac (SourceBadge.swift).
    var sourceIcons = true { didSet { save("sourceIcons", sourceIcons) } }

    /// Every key kept here, for resetting the self-test's store.
    static let keys = ["resume", "skipIntros", "playNextEpisode", "upNextCountdown", "skipSeconds", "openFullScreen",
                       "openingCard", "subtitleLanguage", "subtitleSDH", "subtitleSize", "subtitleFont", "subtitleBold",
                       "subtitleColour", "subtitleEdge", "subtitleBox", "subtitleHeight", "audioLanguage", "dialogueBoost", "nightMode", "lookWhenConnected",
                       "previews", "adultPreviews", "cloudPreviews", "livePosters", "sourceIcons", "introList"]

    @ObservationIgnored private var loading = false

    private init() { load() }

    /// Reads every setting from the preferences (again, after the self-test resets them).
    func load() {
        loading = true
        defer { loading = false }
        let d = ViewerMemory.defaults
        resume = d.object(forKey: "resume") as? Bool ?? true
        skipIntros = d.bool(forKey: "skipIntros")
        playNextEpisode = d.object(forKey: "playNextEpisode") as? Bool ?? true
        upNextCountdown = d.object(forKey: "upNextCountdown") as? Double ?? 10
        let skip = d.object(forKey: "skipSeconds") as? Double ?? 10
        skipSeconds = Self.skipChoices.contains(skip) ? skip : 10
        openFullScreen = d.bool(forKey: "openFullScreen")
        openingCard = d.object(forKey: "openingCard") as? Bool ?? true
        subtitleLanguage = d.string(forKey: "subtitleLanguage")
        subtitleSDH = d.bool(forKey: "subtitleSDH")
        subtitleSize = min(2, max(0.5, d.object(forKey: "subtitleSize") as? Double ?? 1))
        subtitleFont = d.string(forKey: "subtitleFont") ?? SubtitleLook.standard.font
        subtitleBold = d.bool(forKey: "subtitleBold")
        subtitleColour = (d.object(forKey: "subtitleColour") as? Int).flatMap { UInt32(exactly: $0) } ?? SubtitleLook.standard.colour
        subtitleEdge = (d.object(forKey: "subtitleEdge") as? Int).flatMap { Int32(exactly: $0) }.flatMap(SubtitleLook.Edge.init) ?? .outline
        subtitleBox = min(1, max(0, d.double(forKey: "subtitleBox")))
        let height = d.object(forKey: "subtitleHeight") as? Double ?? SubtitleLook.standard.height
        subtitleHeight = min(SubtitleLook.heights.upperBound, max(SubtitleLook.heights.lowerBound, height))
        audioLanguage = d.string(forKey: "audioLanguage")
        dialogueBoost = d.string(forKey: "dialogueBoost").flatMap(SoundChoice.Dialogue.init) ?? .off
        nightMode = d.bool(forKey: "nightMode")
        lookWhenConnected = d.object(forKey: "lookWhenConnected") as? Bool ?? true
        previews = d.object(forKey: "previews") as? Bool ?? true
        adultPreviews = d.bool(forKey: "adultPreviews")
        cloudPreviews = d.object(forKey: "cloudPreviews") as? Bool
        introList = d.object(forKey: "introList") as? Bool
        livePosters = d.object(forKey: "livePosters") as? Bool ?? true
        sourceIcons = d.object(forKey: "sourceIcons") as? Bool ?? true
    }

    private func save(_ key: String, _ value: Any?) {
        guard !loading else { return }
        if let value { ViewerMemory.defaults.set(value, forKey: key) } else { ViewerMemory.defaults.removeObject(forKey: key) }
        NotificationCenter.default.post(name: Self.changed, object: nil)
    }

}
