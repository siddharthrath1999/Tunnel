// TUNNEL_SELFTEST=library TUNNEL_PROBE=spare: a library whose file was damaged is back from its spare copy (D131), or new
// when there was none, and the viewer is told; one damaged where nobody has looked yet is found out when the next copy is
// made; what was forgotten is forgotten in the copy too. Works while the screen is locked.
import AppKit

@MainActor
enum SpareTest {
    private static let place = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("tunnel-spare-test\(ViewerMemory.testSpace)", isDirectory: true)
    private static var films: URL { place.appendingPathComponent("Films", isDirectory: true) }
    private static var prepared = "nothing"

    private static func film(_ name: String) {
        let testdata = Bundle.main.bundleURL.deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("testdata")
        try? FileManager.default.createDirectory(at: films, withIntermediateDirectories: true)
        try? FileManager.default.copyItem(at: testdata.appendingPathComponent("tmdb/Qzxv Lumbering Teapot (2031).mkv"), to: films.appendingPathComponent(name))
    }

    /// Writes nonsense into a file, as a failing disk may.
    private static func damage(_ path: String, from: UInt64, _ count: Int) {
        guard let file = FileHandle(forWritingAtPath: path) else { return }
        try? file.seek(toOffset: from)
        try? file.write(contentsOf: Data((0..<count).map { UInt8(truncatingIfNeeded: $0 &* 131 &+ 7) }))
        try? file.close()
    }

    /// Before the library's window opens: a library with two films and a match made by hand, its spare copy, one more film, and then the damage.
    static func prepare() {
        try? FileManager.default.removeItem(at: place)
        film("Quiet Harbour (2011).mkv")
        film("Long Road (2012).mkv")
        let path = LibraryModel.databaseURL.path
        do {
            let library = try Library(path: path)
            _ = try library.addFolder(films)
            _ = try library.refresh()
            guard let first = try library.entries().first(where: { $0.url.lastPathComponent.hasPrefix("Quiet") }) else { return prepared = "no film" }
            try library.choose(.chosen(884), for: first.lookup.key)
            try LibrarySpare.keep(library.store, path)
            film("Late Arrival (2013).mkv")
            _ = try library.refresh()
            prepared = "\(try library.itemCount()) films"
        } catch { prepared = "\(error)" }
        for folder in [CardPictures.folder, Previews.folder] {
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        }
        for name in ["2.jpg", "3.jpg", "3-thumb.jpg", "44-wide.jpg", "person-9.jpg"] { try? Data([1]).write(to: CardPictures.folder.appendingPathComponent(name)) }
        damage(path, from: 0, 9000)
    }

    static func run(_ controller: LibraryWindowController) {
        let model = controller.model
        Task { @MainActor in
            let check = SelfTest.check
            let expect: (String, Double, () -> Bool) async -> Void = { what, seconds, isTrue in await NetworkTest.expect(what, within: seconds, isTrue) }
            func there(_ name: String) -> Bool { FileManager.default.fileExists(atPath: CardPictures.folder.appendingPathComponent(name).path) }
            check(prepared == "3 films", "a library with three films was damaged after its spare copy was made with two (\(prepared))")
            await expect("the viewer is told that it's back, and from which day", 10) {
                model.message?.title == "Your library was damaged, and is back" && model.message?.detail.contains(Date().formatted(.dateTime.day().month(.wide))) == true
            }
            await expect("all three films are there, the one that came later too", 15) { model.films.count == 3 && model.films.allSatisfy(\.connected) }
            check(model.films.first { $0.url.lastPathComponent.hasPrefix("Quiet") }?.match == .chosen(884), "the match made by hand is as it was")
            check(there("2.jpg") && there("person-9.jpg") && !there("3-thumb.jpg") && !there("44-wide.jpg"), "pictures kept for films it doesn't know any more are gone, the others stay")
            check(FileManager.default.fileExists(atPath: LibrarySpare.place(LibraryModel.databaseURL.path, "damaged")), "the damaged file is set aside")
            model.message = nil

            // On their own, without a window.
            final class Told { var all: [LibraryBox.Trouble] = [] }
            @MainActor func box(_ name: String, spareAfter: Double = 99) -> (LibraryBox, Told, String) {
                let path = place.appendingPathComponent(name).path, told = Told()
                let box = LibraryBox(path: path, spareAfter: spareAfter)
                box.onTrouble = { told.all.append($0) }
                return (box, told, path)
            }
            func count(_ box: LibraryBox) async -> Int? {
                await withCheckedContinuation { done in box.run({ try $0.itemCount() }) { done.resume(returning: $0) } }
            }
            do {
                let path = place.appendingPathComponent("New.sqlite").path
                try? Data("This is no library at all, only words. ".utf8).write(to: URL(filePath: path))
                let (new, told, _) = box("New.sqlite")
                let films = await count(new)
                check(films == 0 && told.all == [.damaged(back: nil, last: 0)], "without a spare copy there's a new, empty library that works (\(films ?? -1) films, \(told.all))")
                check(LibraryMessage(.damaged(back: nil, last: 0)).detail.contains("Add your folders again"), "and the viewer is told what to do")
            }
            do {
                let path = place.appendingPathComponent("Middle.sqlite").path
                try? {
                    let library = try Library(path: path)
                    try library.store.transaction { for number in 0..<4000 { try library.store.run("INSERT INTO events (at, text) VALUES (?, ?)", Double(number), String(repeating: "word ", count: 30)) } }
                    try LibrarySpare.keep(library.store, path)
                    try library.store.exec("PRAGMA wal_checkpoint(TRUNCATE)")
                }()
                try? FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSinceNow: -30 * 3600)], ofItemAtPath: LibrarySpare.place(path))
                damage(path, from: 40 * 4096, 60 * 4096)
                let (middle, told, _) = box("Middle.sqlite", spareAfter: 0.4)
                await expect("damage in the middle is found when the next spare copy is due, and mended from the last one", 8) {
                    if case .damaged(_?, _) = told.all.first { return told.all.count == 1 }
                    return false
                }
                let lines: Int64? = await withCheckedContinuation { done in
                    middle.run({ try $0.store.rows("SELECT COUNT(*) FROM events WHERE length(text) = 150")[0][0] as? Int64 }) { done.resume(returning: $0 ?? nil) }
                }
                check(lines == 4000, "with everything in it (\(lines ?? -1) of 4000)")
            }
            do {
                let (shut, told, _) = box("no such folder/Library.sqlite")
                let films = await count(shut)
                check(films == nil && told.all == [.shut], "one that can't be opened at all is said, and nothing is thrown away (\(told.all))")
            }
            do {
                let path = place.appendingPathComponent("Daily.sqlite").path
                let library = try? Library(path: path)
                let days: [Bool?] = [0, 0, -30 * 3600].map { (moved: Double) -> Bool? in
                    if moved != 0 { try? FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSinceNow: moved)], ofItemAtPath: LibrarySpare.place(path)) }
                    return library.flatMap { try? LibrarySpare.keep($0.store, path) }
                }
                check(days == [true, false, true], "a spare copy is made once a day (\(days))")
                try? library?.store.run("INSERT INTO scores (key, json, fetched) VALUES ('movie|1', '[]', 9e9)")
                if let library { _ = try? LibrarySpare.keep(library.store, path, afresh: true) }
                func scores() -> Int64? { (try? Store(path: LibrarySpare.place(path)).rows("SELECT COUNT(*) FROM scores"))?[0][0] as? Int64 }
                let before = scores()
                library.map { library in _ = try? library.forgetScores(); _ = try? LibrarySpare.keep(library.store, path, afresh: true) }
                check(before == 1 && scores() == 0, "what's forgotten is forgotten there too (\(before ?? -1), then \(scores() ?? -1))")
            }
            if let folder = model.drives.flatMap(\.folders).first {
                await withCheckedContinuation { done in model.removeFolder(folder.id) { done.resume() } }
                await expect("a folder taken out of the library leaves the spare copy as well", 5) {
                    ((try? Store(path: LibrarySpare.place(LibraryModel.databaseURL.path)).rows("SELECT COUNT(*) FROM items"))?[0][0] as? Int64) == 0
                }
            } else { check(false, "the folder is in the library") }
            try? FileManager.default.removeItem(at: place)
            SelfTest.finish()
        }
    }
}
