// Draws a long page of film credits (made-up names, white on black) for scripts/make-credits-clips.sh.
//   swift scripts/credits-text.swift <out.png> <width> <height>
import AppKit

let width = Int(CommandLine.arguments[2])!, height = Int(CommandLine.arguments[3])!
let jobs = ["Directed by", "Written by", "Produced by", "Photography", "Edited by", "Music by", "Production Design", "Costumes",
            "First Assistant Director", "Script Supervisor", "Sound Mixer", "Boom Operator", "Gaffer", "Key Grip", "Set Decorator",
            "Props", "Make-up", "Hair", "Location Manager", "Colourist", "Foley Artist", "Stunts", "Catering", "Drivers"]
let first = ["Mara", "Tobias", "Ines", "Callum", "Priya", "Henrik", "Noor", "Elsa", "Jonah", "Wren", "Marcus", "Odile"]
let last = ["Vance", "Lindqvist", "Okafor", "Reyes", "Hartley", "Moreau", "Sandhu", "Brandt", "Falk", "Whitlock"]
let image = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height, bitsPerSample: 8, samplesPerPixel: 4,
                             hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: image)
NSColor.black.setFill()
NSRect(x: 0, y: 0, width: width, height: height).fill()
func line(_ text: String, x: CGFloat, y: CGFloat, right: Bool, _ grey: CGFloat) {
    let words = NSAttributedString(string: text, attributes: [.font: NSFont.systemFont(ofSize: 26, weight: .medium),
                                                              .foregroundColor: NSColor(white: grey, alpha: 1)])
    words.draw(at: NSPoint(x: right ? x - words.size().width : x, y: CGFloat(height) - y))
}
for (n, y) in stride(from: 60, to: height - 40, by: 52).enumerated() {
    line(jobs[n % jobs.count], x: CGFloat(width) / 2 - 20, y: CGFloat(y), right: true, 0.7)
    line("\(first[n * 5 % first.count]) \(last[n * 3 % last.count])", x: CGFloat(width) / 2 + 20, y: CGFloat(y), right: false, 1)
}
try! image.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
