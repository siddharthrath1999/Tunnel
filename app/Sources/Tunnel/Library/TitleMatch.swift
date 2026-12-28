// How alike a title from a file's name and one from TMDB, TVmaze or AniList are, and which of several
// answers to believe (D100). File names leave out apostrophes, dots and first words, spell things
// wrongly and are a year off, so an answer is judged by its title, its year and how many people know
// it. A wrong poster is still worse than none: what's only a little alike is turned down.
import Foundation

enum TitleMatch {
    /// The least alike first.
    enum Likeness: Int, Comparable {
        case none
        /// A letter or two apart ("Edge of Tommorrow").
        case misspelt
        /// One holds the other, or they share nearly every word ("Furious 6" in "Fast & Furious 6").
        case holds
        /// One goes on where the other stops ("Frieren" and "Frieren: Beyond Journey's End").
        case goesOn
        case same
        static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }
    }

    /// A title's words, for comparing only: no case, accents, apostrophes or leading "The", letters with dots
    /// between them as one word ("K.G.F" is "kgf"), and numbers as digits ("Part II" is "part 2", "Alien³" "alien3").
    static func words(_ title: String) -> [String] {
        var text = title.precomposedStringWithCompatibilityMapping.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil).replacingOccurrences(of: "&", with: " and ")
        text = String(text.unicodeScalars.filter { !apostrophes.contains($0) }.map { CharacterSet.alphanumerics.contains($0) ? Character($0) : " " })
        var words: [String] = []
        var letters = 0 // how many single letters in a row the last word is made of
        for word in text.split(separator: " ").map(String.init) {
            let single = word.count == 1 && word.first!.isLetter
            if single, letters > 0 { words[words.count - 1] += word } else { words.append(word) }
            letters = single ? letters + 1 : 0
        }
        if let first = words.first, ["the", "a", "an"].contains(first), words.count > 1 { words.removeFirst() }
        return words.enumerated().map { place, word in
            if ["v", "vs", "versus"].contains(word) { return word == "v" && place == words.count - 1 ? "5" : "vs" }
            return numbers[word] ?? word
        }
    }

    /// Whether two titles are the same with their numbers written the same way too ("Nine" isn't "9").
    private static func isLiteral(_ a: String, _ b: String) -> Bool {
        func plain(_ text: String) -> String { String(text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil).filter { $0.isLetter || $0.isNumber }) }
        return plain(a) == plain(b)
    }

    static func likeness(_ ours: [String], _ theirs: [String]) -> Likeness {
        guard !ours.isEmpty, !theirs.isEmpty else { return .none }
        let a = ours.joined(), b = theirs.joined()
        if a == b { return .same }
        let (short, long) = ours.count <= theirs.count ? (ours, theirs) : (theirs, ours)
        // A number only the file has is another film's ("Iron Man 3" isn't "Iron Man"; "Dune Part One" is "Dune").
        let numbersLeft = Set(ours.filter(isNumber)).subtracting(theirs).subtracting(["1"])
        if long.starts(with: short), numbersLeft.isEmpty { return .goesOn }
        if short.count > 1, (0...(long.count - short.count)).contains(where: { Array(long[$0..<($0 + short.count)]) == short }) { return .holds }
        guard ours.filter(isNumber) == theirs.filter(isNumber) else { return .none }
        var left = theirs
        let common = ours.count { word in left.firstIndex(of: word).map { left.remove(at: $0) } != nil }
        if 2 * Double(common) / Double(ours.count + theirs.count) >= 0.8 { return .holds }
        if min(a.count, b.count) >= 8, distance(a, b) <= (min(a.count, b.count) >= 14 ? 2 : 1) { return .misspelt }
        return .none
    }

    /// How much an answer is worth, or nil to turn it down. `names` are all it goes by; `votes` is how many people
    /// scored it on TMDB, as good a sign as any of how many know it, or nil where nobody counts.
    static func worth(_ title: String, _ names: [String], year: Int?, theirYear: Int?, votes: Int?) -> Double? {
        names.compactMap { worth(title, $0, year, theirYear, votes ?? 1000) }.max()
    }

    private static func worth(_ title: String, _ name: String, _ year: Int?, _ theirYear: Int?, _ known: Int) -> Double? {
        let ours = words(title), theirs = words(name), alike = likeness(ours, theirs)
        let fame = log10(Double(known) + 1) // 0 to about 4.6
        // What goes on past a title of one word is mostly something else ("Family Videos" isn't "Family").
        let goesOn = theirs.count > 1 || ours.count == 1
        guard let year else {
            switch alike {
            case .same: return 40 + fame - (isLiteral(title, name) ? 0 : 3)
            // "KGF" is the first of its films, not the second.
            case .goesOn: return known >= (goesOn ? 10 : 1000) && !isLaterPart(theirs, of: ours) ? 20 + fame : nil
            case .misspelt: return known >= 100 ? 10 + fame : nil
            case .holds, .none: return nil
            }
        }
        guard let theirYear, abs(theirYear - year) <= 1 else { return nil }
        let exactly = theirYear == year
        switch alike {
        case .same where exactly && known >= 10: return 40 + fame - (isLiteral(title, name) ? 0 : 3)
        // Between a title nobody knows from this very year, the same title a year off, and a longer
        // one from this year, the best known is meant.
        case .same: return 30 + fame + (exactly ? 1.3 : 0)
        case .goesOn: return known >= (goesOn ? 10 : 100) && (exactly || goesOn) ? (exactly ? 30 : 20) + fame : nil
        case .holds, .misspelt: return known >= 20 ? 10 + fame + (exactly ? 1 : 0) : nil
        case .none:
            // Somebody's own number for it ("Avengers 4 Endgame"), when all else agrees.
            let bare = ours.filter { !isNumber($0) }
            return exactly && known >= 100 && bare.count > 1 && bare.count < ours.count && likeness(bare, theirs) > .misspelt ? 5 + fame : nil
        }
    }

    /// Nothing better can come: the same title from the same year, or the same one when no year is known.
    static let certain = 40.0

    /// Whether what was found under a title is that very title, and its year.
    static func isExact(_ title: String, _ year: Int?, _ found: String, _ foundYear: Int?) -> Bool {
        words(title) == words(found) && (year == nil || year == foundYear)
    }

    /// What a film or show is called once it's found: as it's really written, unless the file's name says more
    /// ("Star Wars Episode IV" stays) or it's another language's.
    static func written(_ file: String, found: String) -> String {
        guard file != found else { return file }
        let ours = words(file), theirs = words(found)
        let alike = likeness(ours, theirs)
        guard alike != .none else { return file }
        return alike != .same && ours.starts(with: theirs) ? file : found
    }

    /// Parts of a title to ask for when all of it finds nothing: without its longest words, one at a time, as one
    /// may be misspelt. (A search has to match every word; the whole title is compared all the same.)
    static func parts(of title: String) -> [String] {
        let words = title.split(separator: " ").map(String.init)
        guard (2...7).contains(words.count) else { return [] }
        return words.indices.sorted { words[$0].count > words[$1].count }.prefix(3).map { left in
            words.enumerated().filter { $0.offset != left }.map(\.element).joined(separator: " ")
        }
    }

    /// "01 - Iron Man" → "Iron Man": the place in somebody's own order.
    static func withoutListNumber(_ title: String) -> String? {
        guard let number = title.range(of: #"^\d{1,2} ?[-–)] ?(?=\S)"#, options: .regularExpression), number.upperBound < title.endIndex else { return nil }
        return String(title[number.upperBound...])
    }

    private static func isLaterPart(_ theirs: [String], of ours: [String]) -> Bool {
        let added = theirs.dropFirst(ours.count)
        guard let number = added.first(where: isNumber).flatMap({ Int($0) }) else { return false }
        return number > 1 && number < 100
    }

    private static func isNumber(_ word: String) -> Bool { word.allSatisfy(\.isNumber) }

    /// How many letters have to be put in, taken out, changed or swapped with the next to make one of the other.
    private static func distance(_ a: String, _ b: String) -> Int {
        let a = Array(a.unicodeScalars), b = Array(b.unicodeScalars)
        guard abs(a.count - b.count) <= 2 else { return .max }
        var (before, last) = ([Int](), Array(0...b.count))
        for i in 1...a.count {
            var row = [i]
            for j in 1...b.count {
                var cost = min(last[j] + 1, row[j - 1] + 1, last[j - 1] + (a[i - 1] == b[j - 1] ? 0 : 1))
                if i > 1, j > 1, a[i - 1] == b[j - 2], a[i - 2] == b[j - 1] { cost = min(cost, before[j - 2] + 1) }
                row.append(cost)
            }
            (before, last) = (last, row)
        }
        return last[b.count]
    }

    private static let apostrophes = CharacterSet(charactersIn: "'’‘ʼ`´")
    private static let numbers = ["ii": "2", "iii": "3", "iv": "4", "vi": "6", "vii": "7", "viii": "8", "ix": "9", "one": "1", "two": "2", "three": "3",
                                  "four": "4", "five": "5", "six": "6", "seven": "7", "eight": "8", "nine": "9", "ten": "10", "eleven": "11", "twelve": "12", "thirteen": "13"]
}
