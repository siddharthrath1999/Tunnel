// The opening card (D84): as a film starts, or carries on, an amber strip grows in the top left
// corner and the age rating, what it's for, genres, year and length slide out from behind it; a few
// seconds later they slide back. Once per opening, never after a pause. What it says comes
// from the library, or from the film's own name.
import SwiftUI

struct OpeningFacts: Equatable, Sendable {
    /// "Rated R", "Rated 16+", "For all ages".
    var rating: String?
    /// What the rating is for ("Violence", "Strong language"), where the viewer's country says so.
    var notes: [String] = []
    var genres: [String] = []
    var year: Int?
    var duration: Double = 0

    /// Its lines, the biggest first. A length alone says nothing worth a card: a home video gets none.
    var lines: [String] {
        guard rating != nil || !genres.isEmpty || year != nil else { return [] }
        let genres = genres.prefix(3).joined(separator: ", "), notes = Self.sentence(notes)
        var last = [year.map(String.init), duration >= 60 ? length(duration) : nil].compactMap { $0 }
        if rating != nil, !notes.isEmpty, !genres.isEmpty { last.append(genres) }
        return [rating, notes.isEmpty ? genres : notes, last.joined(separator: "  ·  ")].compactMap { $0 }.filter { !$0.isEmpty }
    }

    /// "Violence, strong language, smoking".
    static func sentence(_ notes: [String]) -> String {
        let words = notes.prefix(4).map { $0.trimmingCharacters(in: .whitespaces).lowercased() }.joined(separator: ", ")
        return words.prefix(1).uppercased() + words.dropFirst()
    }

    /// A rating as its country writes it ("R", "TV-MA", "16", "FSK 12") or as an NFO file does ("US:R",
    /// "Rated PG-13"), in words. Nil for one that says it has none.
    static func rating(_ certification: String?) -> String? {
        var text = (certification ?? "").components(separatedBy: " / ")[0].trimmingCharacters(in: .whitespaces)
        text = text.replacingOccurrences(of: #"^[A-Za-z]{2}:\s*"#, with: "", options: .regularExpression)
        text = text.replacingOccurrences(of: #"^rated\s+"#, with: "", options: [.regularExpression, .caseInsensitive])
        guard !text.isEmpty, text.count <= 16, !["nr", "not rated", "unrated", "ur", "n/a", "none", "exempt"].contains(text.lowercased()) else { return nil }
        if let age = Int(text) { return age == 0 ? "For all ages" : "Rated \(age)+" }
        return "Rated \(text)"
    }

    init(rating: String? = nil, notes: [String] = [], genres: [String] = [], year: Int? = nil, duration: Double = 0) {
        (self.rating, self.notes, self.genres, self.year, self.duration) = (rating, notes, genres, year, duration)
    }

    /// What the library knows about a film or episode.
    init(_ entry: LibraryEntry, duration: Double) {
        self.init(rating: Self.rating(entry.certification), notes: entry.ratingNotes, genres: entry.genres, year: entry.year, duration: duration)
    }
}

struct OpeningCard: View {
    let facts: OpeningFacts
    let shown: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { window in
            let size = min(1.2, max(0.6, window.size.height / 860)) // a small window's card is small
            HStack(spacing: 0) {
                RoundedRectangle(cornerRadius: 3 * size)
                    .fill(LinearGradient(colors: [.lamp, Color(rgb: 0xFF6B2C)], startPoint: .top, endPoint: .bottom))
                    .frame(width: 6 * size)
                    .shadow(color: .lamp.opacity(0.45), radius: 9 * size)
                    // It grows from the top as it comes, and runs off the bottom as it goes.
                    .scaleEffect(y: shown || reduceMotion ? 1 : 0.001, anchor: shown ? .top : .bottom)
                    .opacity(shown ? 1 : 0)
                    .animation(shown ? .spring(duration: 0.55, bounce: 0.12) : .easeIn(duration: 0.3).delay(0.22), value: shown)
                VStack(alignment: .leading, spacing: 6 * size) {
                    ForEach(Array(facts.lines.enumerated()), id: \.offset) { row, line in
                        Text(line)
                            .font(.system(size: [37, 22, 18.5][min(row, 2)] * size, weight: [.bold, .semibold, .medium][min(row, 2)]))
                            .foregroundStyle(.white.opacity([1, 0.94, 0.78][min(row, 2)]))
                            .offset(x: shown || reduceMotion ? 0 : -46 * size)
                            .opacity(shown ? 1 : 0)
                            .animation(shown ? .spring(duration: 0.6, bounce: 0.08).delay(0.2 + 0.09 * Double(row))
                                : .easeIn(duration: 0.26).delay(0.05 * Double(facts.lines.count - 1 - row)), value: shown)
                    }
                }
                .lineLimit(1)
                .shadow(color: .black.opacity(0.7), radius: 7 * size, y: 1)
                .padding(.vertical, 4 * size)
                .padding(.leading, 17 * size)
                // The words come out from behind the strip, not across it.
                .mask(alignment: .leading) { Rectangle().padding(.vertical, -20).padding(.trailing, -40) }
            }
            .fixedSize()
            .accessibilityElement()
            .accessibilityLabel(facts.lines.joined(separator: ". "))
            .accessibilityHidden(!shown)
            .padding(.leading, max(26, window.size.width * 0.034))
            .padding(.top, max(46, window.size.height * 0.075)) // clear of the window's buttons
            .background(alignment: .topLeading) {
                // A soft darkness, so it reads over a bright picture.
                RadialGradient(colors: [.black.opacity(0.62), .black.opacity(0.3), .clear], center: .topLeading, startRadius: 0, endRadius: 620 * size)
                    .frame(width: 760 * size, height: 620 * size)
                    .opacity(shown ? 1 : 0)
                    .animation(.easeInOut(duration: 0.6), value: shown)
            }
        }
        .allowsHitTesting(false)
        .onChange(of: shown) { _, now in
            if now { AccessibilityNotification.Announcement(facts.lines.joined(separator: ". ")).post() }
        }
    }
}

extension PlayerModel {
    /// Where the opening card has got to: it waits for the picture, comes once and is done.
    enum Opening: Equatable {
        case waiting(playingSince: Date?)
        case showing(since: Date)
        case leaving(since: Date)
        case done
    }

    /// How long it takes to come once the film plays, how long it stays, and how long it takes to go.
    private static let cardComesAfter = 0.9, cardStays = 6.5, cardLeavesIn = 0.8

    /// Called with every tick of the clock.
    func updateOpeningCard() {
        let now = Date()
        switch opening {
        case .waiting(let since):
            guard let since else {
                if isPlaying, session.isShowingPicture { opening = .waiting(playingSince: now) }
                return
            }
            // Paused, ended or gone wrong before it came: it doesn't come later, in the middle of the film.
            if !isPlaying || ended || notice != nil { return finishOpening("the film stopped first") }
            // It waits for the window to be done growing into full screen.
            guard now.timeIntervalSince(max(since, fullScreenChanged)) >= Self.cardComesAfter, !loading else { return }
            guard Preferences.shared.openingCard, let openingFacts, !openingFacts.lines.isEmpty else {
                // What the library knows can take a moment longer than the picture.
                if now.timeIntervalSince(since) > 4 || !Preferences.shared.openingCard { finishOpening("nothing to say") }
                return
            }
            opening = .showing(since: now)
            Trace.note("opening card: \(openingFacts.lines.joined(separator: " | "))")
        case .showing(let since):
            if ended || showPauseScreen || notice != nil || now.timeIntervalSince(since) >= Self.cardStays { opening = .leaving(since: now) }
        case .leaving(let since):
            if now.timeIntervalSince(since) >= Self.cardLeavesIn { finishOpening("shown") }
        case .done: return
        }
    }

    private func finishOpening(_ why: String) {
        opening = .done
        openingFacts = nil
        Trace.note("opening card: done (\(why))")
    }

    var showsOpeningCard: Bool { if case .showing = opening { true } else { false } }
}
