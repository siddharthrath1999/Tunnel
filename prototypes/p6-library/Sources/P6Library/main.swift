// Prototype 6: the library on external drives.
//
//   P6Library test                 the scripted check: makes drives from disk images,
//                                  unplugs, renames and rearranges them (about a minute)
//   P6Library add <folder>         try it with a real drive: add a folder and scan it
//   P6Library refresh              walk every folder again (disconnected drives are left alone)
//   P6Library list                 what the library holds, and where
//   P6Library where <file name>    where to play it from, or which drive to connect
//   P6Library watch                print drives as they come, go and get renamed
//
// The manual commands keep their library in testdata/p6/my-library.sqlite.
import Foundation

let repo = URL(fileURLWithPath: #filePath)
    .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    .deletingLastPathComponent().deletingLastPathComponent()
let arguments = Array(CommandLine.arguments.dropFirst())

func openLibrary() -> Library {
    let folder = repo.appendingPathComponent("testdata/p6")
    try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    do { return try Library(path: folder.appendingPathComponent("my-library.sqlite").path) } catch {
        print("can't open the library: \(error)"); exit(1)
    }
}

var eventsPrinted = 0
func printEvents(_ library: Library) {
    library.events.dropFirst(eventsPrinted).forEach { print("  · \($0)") }
    eventsPrinted = library.events.count
}

switch arguments.first {
case "test":
    exit(runTests(repo: repo))
case "add" where arguments.count == 2:
    let library = openLibrary()
    do { print(try library.addFolder(URL(fileURLWithPath: arguments[1]))) } catch { print("error: \(error)") }
    printEvents(library)
case "refresh":
    let library = openLibrary()
    do { try library.refresh().forEach { print($0) } } catch { print("error: \(error)") }
    printEvents(library)
case "list":
    let library = openLibrary()
    try? library.refreshDrives()
    printEvents(library)
    (try? library.list())?.forEach { print($0) }
case "where" where arguments.count == 2:
    let library = openLibrary()
    guard let id = try? library.item(named: arguments[1]) else { print("no item called \(arguments[1])"); exit(1) }
    switch try? library.locate(id) {
    case .ready(let url): print("ready: \(url.path)")
    case .driveAway(let words), .missing(let words): print(words)
    case nil: print("error")
    }
    printEvents(library)
case "watch":
    let library = openLibrary()
    let queue = DispatchQueue(label: "watch")
    let watcher = DriveWatcher(queue: queue) { mount in
        if let mount, let volume = Volume(url: mount) {
            print("mounted or renamed: '\(volume.name)' at \(mount.path)")
            _ = try? library.remember(volume)
        } else {
            print("a drive went away")
        }
        printEvents(library)
    }
    print("watching drives; press Control-C to stop")
    withExtendedLifetime(watcher) { dispatchMain() }
default:
    print("usage: P6Library test | add <folder> | refresh | list | where <file name> | watch")
    exit(2)
}
