// The menu bar. Playback and View commands go to the front player window
// through the responder chain; plain keys like Space work there too.
import AppKit

/// The menu bar's plain keys (Space, the arrows, M, W, C and more) are for a film. A menu keeps such a key
/// for itself even while its item is greyed out, so in the library, Settings or a text field they'd be lost:
/// there the menu bar leaves them to the window.
final class MenuBar: NSMenu {
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        let plain = event.modifierFlags.isDisjoint(with: [.command, .control, .option])
        if plain, !(NSApp.keyWindow?.windowController is PlayerWindowController) { return false }
        return super.performKeyEquivalent(with: event)
    }
}

@MainActor
enum MainMenu {
    static func make() -> NSMenu {
        let main = MenuBar()

        let app = submenu(in: main, title: "Tunnel")
        app.addItem(withTitle: "About Tunnel", action: #selector(AppDelegate.showAbout(_:)), keyEquivalent: "")
        app.addItem(withTitle: "Check for Updates…", action: #selector(AppDelegate.checkForUpdates(_:)), keyEquivalent: "")
        app.addItem(.separator())
        app.addItem(withTitle: "Settings…", action: #selector(AppDelegate.showSettings(_:)), keyEquivalent: ",")
        app.addItem(.separator())
        app.addItem(withTitle: "Hide Tunnel", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        let others = app.addItem(withTitle: "Hide Others", action: #selector(NSApplication.hideOtherApplications(_:)), keyEquivalent: "h")
        others.keyEquivalentModifierMask = [.command, .option]
        app.addItem(withTitle: "Show All", action: #selector(NSApplication.unhideAllApplications(_:)), keyEquivalent: "")
        app.addItem(.separator())
        app.addItem(withTitle: "Quit Tunnel", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")

        let file = submenu(in: main, title: "File")
        file.addItem(withTitle: "Open…", action: #selector(AppDelegate.openDocument(_:)), keyEquivalent: "o")
        file.addItem(withTitle: "Open Web Link…", action: #selector(AppDelegate.openWebLink(_:)), keyEquivalent: "u")
        file.addItem(withTitle: "Add Films and Shows…", action: #selector(AppDelegate.addFilms(_:)), keyEquivalent: "")
        let add = file.addItem(withTitle: "Add Folder to Library…", action: #selector(AppDelegate.addFolderToLibrary(_:)), keyEquivalent: "o")
        add.keyEquivalentModifierMask = [.command, .shift]
        file.addItem(withTitle: "Connect to a NAS or Shared Folder…", action: #selector(AppDelegate.connectToServer(_:)), keyEquivalent: "k")
        file.addItem(withTitle: "Add Films from a Server (SFTP or FTP)…", action: #selector(AppDelegate.addFromServer(_:)), keyEquivalent: "")
        file.addItem(.separator())
        file.addItem(withTitle: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")

        // (Cut, Copy and Paste reach a text field only through the menu bar.)
        let edit = submenu(in: main, title: "Edit")
        item(edit, "Undo", Selector(("undo:")), "z", [.command])
        item(edit, "Redo", Selector(("redo:")), "z", [.command, .shift])
        edit.addItem(.separator())
        item(edit, "Cut", #selector(NSText.cut(_:)), "x", [.command])
        item(edit, "Copy", #selector(NSText.copy(_:)), "c", [.command])
        item(edit, "Paste", #selector(NSText.paste(_:)), "v", [.command])
        item(edit, "Select All", #selector(NSText.selectAll(_:)), "a", [.command])
        edit.addItem(.separator())
        item(edit, "Find in Library", #selector(AppDelegate.findInLibrary(_:)), "f", [.command])

        // The library, from anywhere: its window opens if it was closed.
        let go = submenu(in: main, title: "Go")
        item(go, "Back", #selector(AppDelegate.goBack(_:)), "[", [.command])
        go.addItem(.separator())
        item(go, "Home", #selector(AppDelegate.goHome(_:)), "1", [.command])
        item(go, "Films", #selector(AppDelegate.goToFilms(_:)), "2", [.command])
        item(go, "Shows", #selector(AppDelegate.goToShows(_:)), "3", [.command])
        item(go, "My List", #selector(AppDelegate.goToMyList(_:)), "4", [.command])
        item(go, "Genres", #selector(AppDelegate.goToGenres(_:)), "5", [.command])

        let playback = submenu(in: main, title: "Playback")
        item(playback, "Play", #selector(PlayerWindowController.togglePlayback(_:)), " ", [])
        item(playback, skipTitle(back: true), #selector(PlayerWindowController.skipBackward(_:)), arrow(NSLeftArrowFunctionKey), [])
        item(playback, skipTitle(back: false), #selector(PlayerWindowController.skipForward(_:)), arrow(NSRightArrowFunctionKey), [])
        item(playback, "Start Over", #selector(PlayerWindowController.startOver(_:)), "0", [])
        playback.addItem(.separator())
        item(playback, "Play on a TV…", #selector(PlayerWindowController.playOnTV(_:)), "a", [])
        item(playback, "Play on This Mac", #selector(PlayerWindowController.playHere(_:)), "", []) // only while a film is on a TV
        playback.addItem(.separator())
        let chapters = submenu(in: playback, title: "Chapters")
        item(chapters, "Next Chapter", #selector(PlayerWindowController.nextChapter(_:)), arrow(NSRightArrowFunctionKey), [.shift])
        item(chapters, "Previous Chapter", #selector(PlayerWindowController.previousChapter(_:)), arrow(NSLeftArrowFunctionKey), [.shift])
        chapters.delegate = ChaptersMenu.shared // (the film's chapters follow, when the menu opens)
        let speed = submenu(in: playback, title: "Speed")
        for value in PlayerModel.speeds {
            item(speed, value == 1 ? "Normal" : speedText(value), #selector(PlayerWindowController.chooseSpeed(_:)), "", [])
            speed.items.last?.tag = Int(value * 100)
        }
        speed.addItem(.separator())
        item(speed, "Slower", #selector(PlayerWindowController.slower(_:)), "<", [])
        item(speed, "Faster", #selector(PlayerWindowController.faster(_:)), ">", [])
        item(playback, "Next Frame", #selector(PlayerWindowController.nextFrame(_:)), ".", [])
        item(playback, "Previous Frame", #selector(PlayerWindowController.previousFrame(_:)), ",", [])
        playback.addItem(.separator())
        item(playback, "Volume Up", #selector(PlayerWindowController.volumeUp(_:)), arrow(NSUpArrowFunctionKey), [])
        item(playback, "Volume Down", #selector(PlayerWindowController.volumeDown(_:)), arrow(NSDownArrowFunctionKey), [])
        item(playback, "Mute", #selector(PlayerWindowController.toggleMute(_:)), "m", [])
        let boost = submenu(in: playback, title: "Dialogue Boost")
        for choice in SoundChoice.Dialogue.allCases {
            item(boost, choice.title, #selector(PlayerWindowController.chooseDialogueBoost(_:)), "", [])
            boost.items.last?.representedObject = choice.rawValue
        }
        item(playback, "Night Mode", #selector(PlayerWindowController.toggleNightMode(_:)), "", [])
        let sync = submenu(in: playback, title: "Lip Sync")
        item(sync, "Sound Earlier", #selector(PlayerWindowController.soundEarlier(_:)), "[", [])
        item(sync, "Sound Later", #selector(PlayerWindowController.soundLater(_:)), "]", [])
        sync.addItem(.separator())
        item(sync, "In Time", #selector(PlayerWindowController.soundInTime(_:)), "", []) // says how far off it is when it's moved
        playback.addItem(.separator())
        item(playback, "What Did They Say?", #selector(PlayerWindowController.whatDidTheySay(_:)), "w", [])
        item(playback, "Subtitles On", #selector(PlayerWindowController.toggleSubtitles(_:)), "c", [])
        item(playback, "Audio and Subtitles…", #selector(PlayerWindowController.showAudioAndSubtitles(_:)), "", [])
        item(playback, "Add a Subtitle File…", #selector(PlayerWindowController.addSubtitleFile(_:)), "", [])
        item(playback, "Sync Subtitles to the Speech", #selector(PlayerWindowController.syncSubtitles(_:)), "", [])
        item(playback, "Make Subtitles in Your Language", #selector(PlayerWindowController.makeSubtitles(_:)), "", []) // named for the language when shown

        let view = submenu(in: main, title: "View")
        item(view, "Enter Full Screen", #selector(NSWindow.toggleFullScreen(_:)), "f", [.command, .control])

        item(view, "Picture in Picture", #selector(PlayerWindowController.togglePictureInPicture(_:)), "p", [.command, .option])

        let window = submenu(in: main, title: "Window")
        window.addItem(withTitle: "Minimize", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        window.addItem(withTitle: "Zoom", action: #selector(NSWindow.performZoom(_:)), keyEquivalent: "")
        window.addItem(.separator())
        window.addItem(withTitle: "Bring All to Front", action: #selector(NSApplication.arrangeInFront(_:)), keyEquivalent: "")
        NSApp.windowsMenu = window

        let help = submenu(in: main, title: "Help")
        help.addItem(withTitle: "Tunnel Help", action: #selector(AppDelegate.openHelp(_:)), keyEquivalent: "?")
        help.addItem(withTitle: "What’s New in Tunnel", action: #selector(AppDelegate.showWhatsNew(_:)), keyEquivalent: "")
        help.addItem(.separator())
        help.addItem(withTitle: "Tunnel Website", action: #selector(AppDelegate.openWebsite(_:)), keyEquivalent: "")
        help.addItem(withTitle: "Opening Tunnel for the First Time", action: #selector(AppDelegate.openInstallGuide(_:)), keyEquivalent: "")
        help.addItem(.separator())
        help.addItem(withTitle: "Report a Problem…", action: #selector(AppDelegate.reportProblem(_:)), keyEquivalent: "")
        help.addItem(withTitle: "Tunnel on GitHub", action: #selector(AppDelegate.openGitHub(_:)), keyEquivalent: "")
        NSApp.helpMenu = help

        return main
    }

    /// "Back 10 Seconds", with the length chosen in Settings.
    static func skipTitle(back: Bool) -> String {
        "\(back ? "Back" : "Forward") \(Int(Preferences.shared.skipSeconds)) Seconds"
    }

    /// Renames the skip items after the length changes in Settings.
    static func updateSkipTitles() {
        func visit(_ menu: NSMenu) {
            for item in menu.items {
                if item.action == #selector(PlayerWindowController.skipBackward(_:)) { item.title = skipTitle(back: true) }
                if item.action == #selector(PlayerWindowController.skipForward(_:)) { item.title = skipTitle(back: false) }
                if let submenu = item.submenu { visit(submenu) }
            }
        }
        if let main = NSApp.mainMenu { visit(main) }
    }

    private static func submenu(in menu: NSMenu, title: String) -> NSMenu {
        let item = menu.addItem(withTitle: title, action: nil, keyEquivalent: "")
        let submenu = NSMenu(title: title)
        item.submenu = submenu
        return submenu
    }

    private static func item(_ menu: NSMenu, _ title: String, _ action: Selector, _ key: String, _ modifiers: NSEvent.ModifierFlags) {
        let item = menu.addItem(withTitle: title, action: action, keyEquivalent: key)
        item.keyEquivalentModifierMask = modifiers
    }

    private static func arrow(_ key: Int) -> String { String(Character(UnicodeScalar(key)!)) }
}
