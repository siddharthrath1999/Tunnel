// TUNNEL_PROBE=outside, on any film: a click on the picture while the Audio and Subtitles panel, or the speed
// panel, is open only closes it. The film carries on as it was; the next click pauses it as ever.
import AppKit

extension SelfTest {
    static func probeOutside(_ player: PlayerWindowController) async {
        let model = player.model
        guard let window = player.window, let content = window.contentView else { return finish() }
        func pause(_ seconds: Double) async { try? await Task.sleep(for: .seconds(seconds)) }
        func post(_ type: NSEvent.EventType, _ point: NSPoint, _ clicks: Int) {
            NSApp.postEvent(NSEvent.mouseEvent(with: type, location: point, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                                               windowNumber: window.windowNumber, context: nil, eventNumber: testEventNumber,
                                               clickCount: clicks, pressure: type == .leftMouseDown ? 1 : 0)!, atStart: false)
        }
        func click(_ point: NSPoint, count: Int = 1) async {
            post(.mouseMoved, point, 0)
            await pause(0.15)
            for number in 1...count {
                post(.leftMouseDown, point, number)
                await pause(0.08)
                post(.leftMouseUp, point, number)
                await pause(0.08)
            }
            await pause(0.8)
        }
        if inCorner { // the panels are windows of their own: as good as invisible too, for whoever is using the Mac
            for name in [NSPopover.willShowNotification, NSPopover.didShowNotification] {
                NotificationCenter.default.addObserver(forName: name, object: nil, queue: nil) { note in
                    nonisolated(unsafe) let popover = note.object as? NSPopover
                    MainActor.assumeIsolated {
                        popover?.animates = false
                        popover?.contentViewController?.view.window?.alphaValue = 0.02
                    }
                }
            }
        } else {
            NSApp.activate()
            window.makeKeyAndOrderFront(nil)
        }
        window.setContentSize(NSSize(width: 1120, height: 630))
        if !model.isPlaying { model.togglePlay() }
        await pause(0.8)
        NSApp.accessibilitySetValue(true as NSNumber, forAttribute: NSAccessibility.Attribute(rawValue: "AXEnhancedUserInterface"))
        let size = content.bounds.size
        let picture = NSPoint(x: 120, y: size.height - 120) // away from both panels
        let bar = (left: (size.width - min(size.width - 56, 1040)) / 2, width: min(size.width - 56, 1040), middle: CGFloat(26 + 35))
        let buttons = ["the Audio and Subtitles panel": bar.left + bar.width - 10 - 3 * 50 - 3 * 4 - 25, "the speed panel": bar.left + bar.width - 10 - 4 * 50 - 4 * 4 - 25]
        await click(picture)
        guard !model.isPlaying else {
            print("qa: skip clicks outside a panel: the window can't take a click here")
            return finish()
        }
        await click(picture)
        check(model.isPlaying, "a click on the picture pauses the film, and another plays it")
        for (name, panel) in [("the Audio and Subtitles panel", \PlayerModel.menuOpen), ("the speed panel", \PlayerModel.speedOpen)] {
            for playing in [true, false] {
                if model.isPlaying != playing { model.togglePlay() }
                let state = playing ? "playing" : "paused"
                model.touch()
                model[keyPath: panel] = true
                await pause(0.8)
                if playing {
                    let nameless = LayoutTest.nameless(in: window)
                    check(nameless.isEmpty, "\(name) and the controls: everything that can be pressed has a name to say\(nameless.isEmpty ? "" : ", but not " + nameless.joined(separator: "; "))")
                }
                await click(picture)
                check(!model[keyPath: panel], "\(name), \(state): a click on the picture closes it")
                check(model.isPlaying == playing, "and the film is still \(state)")
                await click(picture)
                check(model.isPlaying != playing, "the next click on the picture \(playing ? "pauses" : "plays") it")
            }
            if !model.isPlaying { model.togglePlay() }
            model.touch()
            model[keyPath: panel] = true
            await pause(0.8)
            await click(picture, count: 2)
            check(!model[keyPath: panel] && model.isPlaying && !model.isFullScreen, "\(name): a double-click outside closes it too, and nothing else")
            model.touch()
            await click(NSPoint(x: buttons[name]!, y: bar.middle))
            check(model[keyPath: panel], "\(name): its button opens it")
            await click(NSPoint(x: buttons[name]!, y: bar.middle))
            check(!model[keyPath: panel], "and closes it again")
        }
        finish()
    }
}
