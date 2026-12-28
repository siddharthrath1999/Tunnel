// Age ratings as each country writes them ("R", "TV-MA", "16", "FSK 12"), or as an NFO file does
// ("US:R", "Rated PG-13").
import Foundation

enum AgeRating {
    /// The rating alone. Nil for none, or for one that says it has none.
    static func plain(_ certification: String?) -> String? {
        var text = (certification ?? "").components(separatedBy: " / ")[0].trimmingCharacters(in: .whitespaces)
        text = text.replacingOccurrences(of: #"^[A-Za-z]{2}:\s*"#, with: "", options: .regularExpression)
        text = text.replacingOccurrences(of: #"^rated\s+"#, with: "", options: [.regularExpression, .caseInsensitive])
        guard !text.isEmpty, text.count <= 16, !["nr", "not rated", "unrated", "ur", "n/a", "none", "exempt"].contains(text.lowercased()) else { return nil }
        return text
    }

    /// Whether it's a rating for adults (D85): R, NC-17, X, TV-MA, India's A, Hong Kong's III, and any that
    /// names an age of 18 or more. Nil when nothing is said.
    static func isForAdults(_ certification: String?) -> Bool? {
        guard let text = plain(certification)?.uppercased() else { return nil }
        if ["R", "NC-17", "NC17", "X", "XXX", "TV-MA", "TVMA", "A", "AO", "III", "RC", "RESTRICTED", "RESTRICTED SCREENING", "ADULTS ONLY"].contains(text) { return true }
        if text.hasPrefix("TV-MA") { return true } // ("TV-MA-LV")
        return text.split { !$0.isNumber }.compactMap { Int($0) }.contains { $0 >= 18 }
    }
}
