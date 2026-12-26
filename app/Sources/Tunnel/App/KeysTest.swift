// TUNNEL_SELFTEST=library-demo TUNNEL_PROBE=keys TUNNEL_DEMO=testdata/demo: the library by keyboard alone
// (decision D76), with real key presses sent to its window: arrow keys, Return, Escape, the menu bar's
// shortcuts, a search, and pasting into the search field. Needs an unlocked screen.
import AppKit
import SwiftUI

@MainActor
enum KeysTest {
    private enum Key { // (code, character)
        static let left: (UInt16, String) = (123, "\u{F702}"), right: (UInt16, String) = (124, "\u{F703}"), down: (UInt16, String) = (125, "\u{F701}"), up: (UInt16, String) = (126, "\u{F700}")
        static let enter: (UInt16, String) = (36, "\r"), escape: (UInt16, String) = (53, "\u{1b}")
    }

    /// For pictures: TUNNEL_DEMO_KEYS="right down down" goes that way from the sidebar.
    static func press(_ names: String, _ controller: LibraryWindowController) {
        guard let window = controller.window else { return }
        controller.takeSidebar()
        let keys = ["left": Key.left, "right": Key.right, "up": Key.up, "down": Key.down, "enter": Key.enter, "escape": Key.escape]
        Task { @MainActor in
            for name in names.split(separator: " ") {
                if let key = keys[String(name)] { press(key, [], in: window) }
                try? await Task.sleep(for: .seconds(name == "enter" ? 1 : 0.3))
            }
        }
    }

    private static func press(_ key: (UInt16, String), _ modifiers: NSEvent.ModifierFlags, in window: NSWindow) {
        let arrow = key.1.unicodeScalars.first!.value >= 0xF700
        for type in [NSEvent.EventType.keyDown, .keyUp] {
            guard let event = NSEvent.keyEvent(with: type, location: .zero, modifierFlags: arrow ? modifiers.union([.function, .numericPad]) : modifiers,
                                               timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber, context: nil,
                                               characters: key.1, charactersIgnoringModifiers: key.1, isARepeat: false, keyCode: key.0) else { return }
            NSApp.sendEvent(event)
        }
    }

    static func run(_ controller: LibraryWindowController) {
        guard let window = controller.window else { return }
        let model = controller.model
        let pasteboard = NSPasteboard.general, before = pasteboard.string(forType: .string)

        func press(_ key: (UInt16, String), _ modifiers: NSEvent.ModifierFlags = []) { Self.press(key, modifiers, in: window) }
        var ring: String? { model.keys.ring(on: model.pages.last) }
        func command(_ letter: String) { press((0, letter), .command) }

        Task { @MainActor in
            /// Waits, and takes the keyboard back if someone using the Mac clicked elsewhere meanwhile.
            @MainActor func wait(_ seconds: Double = 0.45) async {
                try? await Task.sleep(for: .seconds(seconds))
                for attempt in 0..<20 where !window.isKeyWindow {
                    if attempt == 0 { print("keys: the window lost the keyboard to something else") }
                    NSApp.activate()
                    window.makeKeyAndOrderFront(nil)
                    try? await Task.sleep(for: .seconds(0.5))
                }
            }
            window.makeKeyAndOrderFront(nil)
            NSApp.activate()
            await wait(1.5)
            SelfTest.check(window.isKeyWindow, "the library's window has the keys")
            controller.takeSidebar()
            await wait()

            // Down the sidebar, and into the page.
            press(Key.down)
            await wait()
            SelfTest.check(model.section == .films, "down in the sidebar goes to Films")
            press(Key.right)
            await wait()
            let first = model.films.first.map { "poster-\($0.id)" }
            SelfTest.check(ring == first && first != nil, "right goes into the page, to the first film (\(ring ?? "nothing"))")
            press(Key.right)
            await wait()
            let second = model.films.dropFirst().first
            SelfTest.check(ring == second.map { "poster-\($0.id)" }, "right again, to the second")
            press(Key.enter)
            await wait(1)
            SelfTest.check(second != nil && model.pages == [.film(second!.id)] && ring == "button-play", "Return opens its page, with the ring on Play (\(ring ?? "nothing"))")

            // On a film's page: the tick, the people, someone's page, and back twice.
            while let on = ring, !on.hasPrefix("cast-") {
                press(Key.down)
                await wait(0.3)
                if ring == on { break }
            }
            let someone = ring
            SelfTest.check(someone?.hasPrefix("cast-") == true, "down the page to the cast (\(someone ?? "nothing"))")
            press(Key.enter)
            await wait(1)
            SelfTest.check(model.pages.count == 2 && ring?.hasPrefix("poster-") == true, "Return opens someone's page, with the ring on a film of theirs")
            press(Key.escape)
            await wait(1)
            SelfTest.check(model.pages.count == 1 && ring == someone, "Escape goes back, the ring where it was (\(ring ?? "nothing"))")
            command("[")
            await wait(1)
            SelfTest.check(model.pages.isEmpty && ring == second.map { "poster-\($0.id)" }, "⌘[ goes back too (\(ring ?? "nothing"))")
            press(Key.left)
            await wait()
            press(Key.left)
            await wait()
            SelfTest.check(ring == nil, "left from the first film leaves the page")
            press(Key.up)
            await wait()
            SelfTest.check(model.section == .home, "and up goes to Home in the sidebar")

            // A search: ⌘F, pasted, Return to its results, Escape to leave it.
            command("f")
            await wait()
            pasteboard.clearContents()
            pasteboard.setString("north", forType: .string)
            command("v")
            await wait()
            SelfTest.check(model.searchText == "north", "⌘F and ⌘V search for what was copied (“\(model.searchText)”)")
            pasteboard.clearContents() // (what the owner had copied goes back)
            if let before { pasteboard.setString(before, forType: .string) }
            press(Key.enter)
            await wait()
            SelfTest.check(ring?.hasPrefix("poster-") == true, "Return goes to the results (\(ring ?? "nothing"))")
            press(Key.escape)
            await wait()
            SelfTest.check(model.searchText.isEmpty, "Escape leaves the search")

            // Every key that means something to a film is a plain letter here.
            command("f")
            await wait()
            for letter in "mwc 0.,k" { press((0, String(letter))) }
            await wait()
            SelfTest.check(model.searchText == "mwc 0.,k", "typing in the search field loses no letter (“\(model.searchText)”)")
            model.searchText = ""
            await wait()

            // Choosing in the sidebar always goes there, whatever was open.
            model.searchText = "north"
            await wait()
            command("2")
            await wait()
            SelfTest.check(model.searchText.isEmpty && model.section == .films, "⌘2 goes to Films out of a search")
            if let film = model.films.first { model.pages = [.film(film.id)] }
            await wait(0.8)
            let opened = model.pages.count == 1
            model.choose(.films)
            await wait()
            SelfTest.check(opened && model.pages.isEmpty, "choosing Films again goes back to it from a film's page")

            // A show: the seasons and episodes are reached one by one.
            command("3")
            await wait()
            if let show = model.shows.first {
                model.pages = [.show(show.name)]
                await wait(1)
                controller.takePage()
                await wait()
                var seen: [String] = []
                for _ in 0..<14 {
                    if let on = ring, seen.last != on { seen.append(on) }
                    press(Key.down)
                    await wait(0.25)
                }
                SelfTest.check(seen.filter { $0.hasPrefix("episode-") }.count == show.episodes.count, "down a show's page passes each of its \(show.episodes.count) episodes (\(seen.joined(separator: ", ")))")
            }
            SelfTest.finish()
        }
    }
}
