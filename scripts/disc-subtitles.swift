// Draws a short Blu-ray subtitle track (PGS) for scripts/make-disc-subtitle-clips.sh, which turns
// it into DVD, TV and DivX subtitles too: FFmpeg can copy and convert picture subtitles, but it
// can't draw them.
//   swift scripts/disc-subtitles.swift <out.sup> <width> <height> <shades> <language>
// shades: 256, or 4 for DivX's. What shows when (seconds), always the same:
//   2 to 5     one line low down
//   5 to 8     another, straight after it
//   10 to 14   one line at the top and one low down
//   16 to 20   a line that fades in: its picture comes once, then only its colours change
import AppKit

let arguments = CommandLine.arguments
let width = Int(arguments[2])!, height = Int(arguments[3])!, shades = Int(arguments[4])!, language = arguments[5]
let screen = height
var out = Data()

func bytes(_ value: Int, _ count: Int) -> [UInt8] {
    (0..<count).reversed().map { UInt8(truncatingIfNeeded: value >> (8 * $0)) }
}
func segment(_ type: UInt8, at seconds: Double, _ body: [UInt8]) {
    let time = Int(seconds * 90_000)
    out.append(contentsOf: Array("PG".utf8) + bytes(time, 4) + bytes(0, 4) + [type] + bytes(body.count, 2) + body)
}

/// A line of writing as palette numbers: 0 is see-through; up from there black to white, or (four
/// colours) black, grey and white.
struct Drawing {
    let width: Int, height: Int
    var pixels: [UInt8]

    init(_ text: String) {
        let size = CGFloat(screen) * 0.055
        let font = NSFont.systemFont(ofSize: size, weight: .semibold)
        let words = NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: NSColor.white])
        let edge = NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: NSColor.white,
                                                                 .strokeColor: NSColor.white, .strokeWidth: 12])
        let w = Int(words.size().width + size * 0.4) & ~1, h = Int(words.size().height + size * 0.2) & ~1
        func coverage(_ string: NSAttributedString) -> [UInt8] {
            let image = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: w, pixelsHigh: h, bitsPerSample: 8, samplesPerPixel: 4,
                                         hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: w * 4, bitsPerPixel: 32)!
            NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: image)
            string.draw(at: NSPoint(x: size * 0.2, y: size * 0.1))
            return (0..<w * h).map { image.bitmapData![$0 * 4 + 3] }
        }
        let fill = coverage(words), outline = coverage(edge)
        width = w
        height = h
        pixels = (0..<w * h).map { i in
            if shades == 4 { return fill[i] > 160 ? 3 : fill[i] > 60 ? 2 : outline[i] > 90 ? 1 : 0 }
            if fill[i] > 8 { return UInt8(128 + Int(fill[i]) / 2) }
            return UInt8(Int(outline[i]) / 2)
        }
    }

    var encoded: [UInt8] {
        var rle: [UInt8] = []
        for y in 0..<height {
            var x = 0
            while x < width {
                let colour = pixels[y * width + x]
                var run = 1
                while x + run < width, run < 16_383, pixels[y * width + x + run] == colour { run += 1 }
                if colour != 0, run < 3 {
                    rle += Array(repeating: colour, count: run)
                } else {
                    let kind: UInt8 = colour == 0 ? 0 : 0x80
                    rle += run < 64 ? [0, kind | UInt8(run)] : [0, kind | 0x40 | UInt8(run >> 8), UInt8(run & 255)]
                    if colour != 0 { rle.append(colour) }
                }
                x += run
            }
            rle += [0, 0]
        }
        return rle
    }
}

/// The colours, `strength` of the way to solid.
func palette(_ strength: Double) -> [UInt8] {
    var body: [UInt8] = [0, 0]
    func entry(_ index: Int, _ luma: Int, _ alpha: Int) {
        body += [UInt8(index), UInt8(16 + luma * 219 / 255), 128, 128, UInt8(Double(alpha) * strength)]
    }
    entry(0, 0, 0)
    if shades == 4 {
        entry(1, 0, 255); entry(2, 150, 255); entry(3, 255, 255)
    } else {
        for i in 1..<128 { entry(i, 0, i * 2) }
        for i in 128..<256 { entry(i, (i - 128) * 2, 255) }
    }
    return body
}

var number = 0
/// What's on screen from `seconds`. `lines`: the pictures and how far down each one's middle is.
func show(at seconds: Double, _ lines: [(Drawing, Double)], strength: Double = 1, onlyColours: Bool = false) {
    let places = lines.map { ((width - $0.0.width) / 2, Int(Double(height) * $0.1) - $0.0.height / 2) }
    number += 1
    var description = bytes(width, 2) + bytes(height, 2) + [0x10] + bytes(number, 2)
    description += [onlyColours || lines.isEmpty ? 0x00 : 0x80, onlyColours ? 0x80 : 0, 0, UInt8(lines.count)]
    for (i, place) in places.enumerated() { description += bytes(i, 2) + [UInt8(i), 0] + bytes(place.0, 2) + bytes(place.1, 2) }
    segment(0x16, at: seconds, description)
    var windows: [UInt8] = [UInt8(lines.count)]
    for (i, place) in places.enumerated() {
        windows += [UInt8(i)] + bytes(place.0, 2) + bytes(place.1, 2) + bytes(lines[i].0.width, 2) + bytes(lines[i].0.height, 2)
    }
    if !onlyColours { segment(0x17, at: seconds, windows) }
    if !lines.isEmpty { segment(0x14, at: seconds, palette(strength)) }
    if !onlyColours {
        for (i, line) in lines.enumerated() {
            let data = bytes(line.0.width, 2) + bytes(line.0.height, 2) + line.0.encoded
            // A large picture comes in several pieces.
            let pieces = stride(from: 0, to: data.count, by: 60_000).map { Array(data[$0..<min($0 + 60_000, data.count)]) }
            for (n, piece) in pieces.enumerated() {
                let flags: UInt8 = (n == 0 ? 0x80 : 0) | (n == pieces.count - 1 ? 0x40 : 0)
                segment(0x15, at: seconds, bytes(i, 2) + [0, flags] + (n == 0 ? bytes(data.count, 3) : []) + piece)
            }
        }
    }
    segment(0x80, at: seconds, [])
}

let french = language == "fr"
let low = 0.91, high = 0.08
show(at: 0, []) // (so FFmpeg keeps the times: it starts a file at its first packet)
show(at: 2, [(Drawing(french ? "La première ligne" : "The first line"), low)])
show(at: 5, [(Drawing(french ? "Une autre, juste après" : "Another, straight after"), low)])
show(at: 8, [])
show(at: 10, [(Drawing(french ? "Un panneau en haut" : "A sign at the top"), high), (Drawing(french ? "et quelqu’un parle" : "and someone speaking"), low)])
show(at: 14, [])
let fading = [(Drawing(french ? "Celle-ci apparaît" : "This one fades in"), low)]
show(at: 16, fading, strength: 0.3)
show(at: 16.2, fading, strength: 0.6, onlyColours: true)
show(at: 16.4, fading, strength: 1, onlyColours: true)
show(at: 20, [])
try! out.write(to: URL(fileURLWithPath: arguments[1]))
