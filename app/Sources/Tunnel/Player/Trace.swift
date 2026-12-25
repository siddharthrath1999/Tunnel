// A recording of what the player does with the pointer, for finding problems
// that only happen with a real mouse: every click (where it landed, which
// view took it, whether it paused or played the film), the controls showing
// and hiding and why, and the window's state. Off unless Tunnel is opened
// with TUNNEL_TRACE set to a file path:
//   open --env TUNNEL_TRACE=/path/trace.log -a build/Tunnel.app
// Nothing leaves the Mac; the file is plain text.
import AppKit

@MainActor
enum Trace {
    private nonisolated static let handle: FileHandle? = {
        guard let path = ProcessInfo.processInfo.environment["TUNNEL_TRACE"], !path.isEmpty else { return nil }
        FileManager.default.createFile(atPath: path, contents: nil)
        return FileHandle(forWritingAtPath: path)
    }()
    private nonisolated static let start = Date()

    nonisolated static var enabled: Bool { handle != nil }

    nonisolated static func note(_ text: String) {
        guard let handle else { return }
        let line = String(format: "%7.2f  ", Date().timeIntervalSince(start)) + text + "\n"
        handle.write(Data(line.utf8))
    }
}
