// Prototype 9 (D128): can Tunnel send a film to a TV by AirPlay? On a Mac only Apple's own film player (AVPlayer) does that, and
// the TV fetches the film itself, as a stream in Apple's format. This makes one from a film, serves it from this Mac, and plays
// it: `--check` tries many films silently, without a TV; without it, a window with the button for a real TV (Window.swift).
import AppKit

setvbuf(stdout, nil, _IOLBF, 0)
var given = Array(CommandLine.arguments.dropFirst())
if given.first == "--check" {
    given.removeFirst()
    let lossless = given.first == "--lossless", from = ProcessInfo.processInfo.environment["P9_FROM"].flatMap(Double.init) ?? 0
    if lossless { given.removeFirst() }
    let folder = URL(fileURLWithPath: given.removeFirst())
    let films = given
    Task { @MainActor in
        for film in films { print(await Check.one(film, in: folder.appendingPathComponent("stream"), lossless: lossless, from: from)) }
        exit(0)
    }
    RunLoop.main.run()
} else {
    MainActor.assumeIsolated { Window.open(given.first) }
}
