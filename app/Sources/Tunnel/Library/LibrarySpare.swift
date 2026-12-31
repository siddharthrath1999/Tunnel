// A spare copy of the library (D131), beside it, made once a day and only from a library that's whole. Should the
// library's file ever be damaged (a disk fault, a clean-up tool), Tunnel puts the spare in its place and says so. It
// holds what would be lost otherwise: the folders, the matches put right by hand, chosen artwork, what was looked up.
// (Where the viewer stopped, what they watched and My List are kept apart, in ViewerMemory.)
import Foundation
import SQLite3

enum LibrarySpare {
    static let lasts: TimeInterval = 20 * 3600

    /// "Library.sqlite" has "Library spare.sqlite" beside it, and the one that was damaged is kept as "Library damaged.sqlite".
    static func place(_ path: String, _ word: String = "spare") -> String { (path as NSString).deletingPathExtension + " \(word).sqlite" }

    private static func removeAll(_ path: String) {
        for ending in ["", "-wal", "-shm", "-journal"] { try? FileManager.default.removeItem(atPath: path + ending) }
    }

    static func age(_ path: String) -> TimeInterval? {
        ((try? FileManager.default.attributesOfItem(atPath: place(path)))?[.modificationDate] as? Date).map { -$0.timeIntervalSinceNow }
    }

    /// Makes the spare again if it's old, or at once with `afresh`: when the viewer has things forgotten, it forgets them too.
    /// Throws what SQLite says of a library that isn't whole any more; its spare stays as it is then.
    @discardableResult
    static func keep(_ store: Store, _ path: String, afresh: Bool = false) throws -> Bool {
        if !afresh, let age = age(path), age >= 0, age < lasts { return false }
        guard try store.isWhole() else { throw StoreError(description: "the library's file is damaged", code: SQLITE_CORRUPT) }
        let new = place(path, "spare new")
        removeAll(new)
        try store.run("VACUUM INTO ?", new)
        guard rename(new, place(path)) == 0 else { throw StoreError(description: "the spare copy can't take its place (errno \(errno))") }
        return true
    }

    /// Sets the damaged library aside (nobody may have it open) and puts the spare in its place; the day it was made, or nil
    /// when there's none that's whole: the next library starts empty.
    static func putBack(_ path: String) -> Date? {
        let files = FileManager.default, damaged = place(path, "damaged"), spare = place(path)
        removeAll(damaged)
        for ending in ["", "-wal", "-shm"] { try? files.moveItem(atPath: path + ending, toPath: damaged + ending) }
        removeAll(path)
        guard let made = (try? files.attributesOfItem(atPath: spare))?[.modificationDate] as? Date,
              (try? Store(path: spare).isWhole()) == true, (try? files.copyItem(atPath: spare, toPath: path)) != nil else {
            removeAll(path)
            return nil
        }
        return made
    }

    /// Card pictures and previews are kept under the library's own numbers, which a library that was put back gives out
    /// again from its last one on: those of films it never knew go, before a new film gets their number.
    static func clearPictures(after last: Int64) {
        for folder in [CardPictures.folder, Previews.folder] {
            for file in (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? [] {
                if let number = Int64(file.prefix { $0.isNumber }), number > last { try? FileManager.default.removeItem(at: folder.appendingPathComponent(file)) }
            }
        }
    }
}
