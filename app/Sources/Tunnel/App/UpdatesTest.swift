// TUNNEL_PROBE=updates (scripts/check-updates.sh), on the demo library with a list of versions on
// this Mac: Tunnel asks once in its sidebar, downloads a pretend new version by itself, shows
// "Relaunch to update" there without opening any window, and hands over to it. TUNNEL_UPDATES=look:
// it only looks, and says in the sidebar that a new version is out. TUNNEL_UPDATES=no: a viewer who
// said no to looking isn't asked again, and nothing goes out. TUNNEL_UPDATES=slow and late: a yes that
// comes while Tunnel still reads a slow list, or once it has said that a version is out, downloads it at once.
import AppKit

@MainActor
enum UpdatesTest {
    static func run(_ controller: LibraryWindowController) {
        Task {
            switch ProcessInfo.processInfo.environment["TUNNEL_UPDATES"] {
            case "look": await looks()
            case "no": await declined()
            case "slow": await yes(when: "the list is still being read") { Updates.shared.isLooking }
            case "late": await yes(when: "a new version has been mentioned") { news.found != nil }
            default: await downloads(controller)
            }
        }
    }

    private static let news = Updates.shared.news
    /// Windows on screen besides the library's own.
    private static func otherWindows(_ controller: LibraryWindowController? = nil) -> [String] {
        NSApp.windows.filter { $0.isVisible && $0.canBecomeMain && !($0.windowController is LibraryWindowController) }.map(\.title)
    }
    private static func wait(_ seconds: Double, for ready: () -> Bool) async -> Bool {
        let end = Date().addingTimeInterval(seconds)
        while Date() < end { if ready() { return true }; try? await Task.sleep(for: .milliseconds(200)) }
        return ready()
    }
    /// The script takes a picture of the window when it reads this line.
    private static func look(_ name: String) async {
        print("updates: look \(name)"); fflush(stdout)
        try? await Task.sleep(for: .seconds(2.5))
    }

    private static func downloads(_ controller: LibraryWindowController) async {
        SelfTest.check(news.asking && news.ready == nil && news.found == nil, "someone who lets Tunnel look for updates is asked, once, if it may download them")
        SelfTest.check(!Updates.shared.downloadsAutomatically, "nothing downloads before that")
        await look("question")
        Updates.shared.answer(true)
        SelfTest.check(!news.asking && ViewerMemory.askedAboutUpdates, "a yes settles the question")
        SelfTest.check(Updates.shared.checksAutomatically && Updates.shared.downloadsAutomatically, "Settings shows both switched on")
        let ready = await wait(40) { news.ready != nil }
        SelfTest.check(ready && news.ready == "9.9", "the new version downloads by itself: \(news.ready ?? "nothing came")")
        SelfTest.check(otherWindows().isEmpty, "and no window opens for it \(otherWindows())")
        await look("ready")
        let menu = NSApp.mainMenu?.items.first?.submenu
        menu?.update()
        SelfTest.check(menu?.items.contains { $0.title == "Relaunch to Update" } == true, "the Tunnel menu says Relaunch to Update")
        guard ready else { return SelfTest.finish() }
        print("self-test: \(SelfTest.failures == 0 ? "all passed" : "\(SelfTest.failures) failed")")
        Updates.shared.relaunch() // it quits, and the script looks at the version that's there afterwards
        SelfTest.after(20) { SelfTest.check(false, "Tunnel didn't quit to update"); exit(1) }
    }

    private static func looks() async {
        let found = await wait(30) { news.found != nil }
        SelfTest.check(found && news.found == "9.9", "a new version is only mentioned: \(news.found ?? "nothing came")")
        SelfTest.check(news.ready == nil && otherWindows().isEmpty, "nothing downloads and no window opens \(otherWindows())")
        Updates.shared.answer(false)
        SelfTest.check(!news.asking && !Updates.shared.downloadsAutomatically && Updates.shared.checksAutomatically, "a no to downloading leaves looking as it was")
        await look("found")
        Updates.shared.checkForUpdates()
        let window = await wait(8) { !otherWindows().isEmpty }
        SelfTest.check(window, "a click on it opens the window with what's new")
        SelfTest.finish()
    }

    private static func yes(when moment: String, _ isNow: () -> Bool) async {
        let came = await wait(30) { isNow() }
        SelfTest.check(came && news.asking && news.ready == nil, "the question is there while \(moment)")
        Updates.shared.answer(true)
        let ready = await wait(40) { news.ready != nil }
        SelfTest.check(ready && news.ready == "9.9" && news.found == nil, "a yes then downloads it at once: \(news.ready ?? "nothing came")")
        SelfTest.check(otherWindows().isEmpty, "and no window opens for it \(otherWindows())")
        SelfTest.finish() // (and the script looks whether it went in)
    }

    private static func declined() async {
        try? await Task.sleep(for: .seconds(6))
        SelfTest.check(!news.asking && news.ready == nil && news.found == nil, "a viewer who said no isn't asked, and nothing is looked up")
        SelfTest.finish()
    }
}
