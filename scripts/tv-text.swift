// Draws the moving ticker and the still badge for scripts/make-tv-clips.sh, as PNG files.
// Usage: swift scripts/tv-text.swift TICKER.png BADGE.png
import AppKit

func draw(_ text: String, size: CGFloat, height: Int, back: NSColor, padding: CGFloat, to path: String) {
    let words = NSAttributedString(string: text, attributes: [.font: NSFont.boldSystemFont(ofSize: size), .foregroundColor: NSColor.white])
    let width = Int(words.size().width + 2 * padding) / 2 * 2
    let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height, bitsPerSample: 8, samplesPerPixel: 4,
                                  hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
    back.setFill()
    NSRect(x: 0, y: 0, width: width, height: height).fill()
    words.draw(at: NSPoint(x: padding, y: (CGFloat(height) - words.size().height) / 2))
    NSGraphicsContext.current?.flushGraphics()
    try! bitmap.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: path))
}

let line = "TUNNEL TV  ·  the evening news, the weather and the sport  ·  "
draw(line + line, size: 58, height: 110, back: NSColor(red: 0.12, green: 0.12, blue: 0.16, alpha: 1), padding: 0, to: CommandLine.arguments[1])
draw("LIVE", size: 64, height: 100, back: .systemRed, padding: 18, to: CommandLine.arguments[2])
