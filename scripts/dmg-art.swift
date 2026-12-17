// Draws the disk image's window background: Tunnel's name, "drag into Applications",
// and where to read how to open Tunnel the first time. One PNG at the window's own size:
// Finder on macOS 27 draws a window background by its pixels and ignores the resolution a
// Retina copy carries (Apple's tiffutil -cathidpicheck TIFF included; a PDF shows nothing),
// so a 2x picture would show at double size, over the icons. On a Retina screen this one is
// a little soft; Finder's own icons and names stay sharp.
//
//   swift scripts/dmg-art.swift <lettering.svg> <out.png>
//
// The layout matches scripts/dmg-window.swift (window size, icon places).
import AppKit

// Everything that matters sits in the top 400 points, so it shows even when Finder adds its
// tab bar and path bar; the rest is room for when it doesn't.
let size = NSSize(width: 660, height: 470)
let tunnelIcon = NSPoint(x: 170, y: 222)      // icon centres, as in dmg-window.swift
let applications = NSPoint(x: 490, y: 222)

let cream = NSColor(srgbRed: 0xF2 / 255, green: 0xE8 / 255, blue: 0xD8 / 255, alpha: 1)
let lamp = NSColor(srgbRed: 1, green: 0xB5 / 255, blue: 0x4A / 255, alpha: 1)
// Finder writes icon names in black in light mode and white in dark mode, so each name
// sits on a warm mid-grey tag that both read well on (about 4.5:1 either way).
let tag = NSColor(srgbRed: 0x7A / 255, green: 0x70 / 255, blue: 0x66 / 255, alpha: 1)

let args = CommandLine.arguments
guard args.count == 3, let lettering = NSImage(contentsOf: URL(fileURLWithPath: args[1])) else {
    FileHandle.standardError.write("usage: swift dmg-art.swift <lettering.svg> <out.png>\n".data(using: .utf8)!)
    exit(1)
}

func text(_ string: String, points: CGFloat, weight: NSFont.Weight, color: NSColor, centredAt y: CGFloat) {
    let style = NSMutableParagraphStyle()
    style.alignment = .center
    let attributes: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: points, weight: weight),
                                                     .foregroundColor: color, .paragraphStyle: style]
    let height = (string as NSString).size(withAttributes: attributes).height
    (string as NSString).draw(in: NSRect(x: 0, y: y - height / 2, width: size.width, height: height + 2), withAttributes: attributes)
}

func draw() {
    // The room: an even, dark night like the library's, a little lighter at the top, with a faint
    // warm light in the middle, behind the arrow (centred, so the picture sits evenly in its window).
    let room = NSGradient(colors: [NSColor(srgbRed: 0x1B / 255, green: 0x17 / 255, blue: 0x1A / 255, alpha: 1),
                                   NSColor(srgbRed: 0x0C / 255, green: 0x0B / 255, blue: 0x0E / 255, alpha: 1)],
                          atLocations: [0, 1], colorSpace: .sRGB)!
    room.draw(in: NSRect(origin: .zero, size: size), angle: 90)
    let middle = NSPoint(x: size.width / 2, y: tunnelIcon.y)
    NSGradient(colors: [lamp.withAlphaComponent(0.09), lamp.withAlphaComponent(0)], atLocations: [0, 1], colorSpace: .sRGB)!
        .draw(fromCenter: middle, radius: 0, toCenter: middle, radius: 300, options: [])

    // Tunnel's name, as drawn for the brand.
    let letteringHeight: CGFloat = 44
    let letteringWidth = letteringHeight * lettering.size.width / lettering.size.height
    lettering.draw(in: NSRect(x: (size.width - letteringWidth) / 2, y: 36, width: letteringWidth, height: letteringHeight),
                   from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)

    text("Drag Tunnel into Applications", points: 15, weight: .semibold, color: cream, centredAt: 114)

    // An arrow from Tunnel to Applications, drawn by hand like the logo.
    let arrow = NSBezierPath()
    arrow.move(to: NSPoint(x: 262, y: 226))
    arrow.curve(to: NSPoint(x: 394, y: 220), controlPoint1: NSPoint(x: 300, y: 198), controlPoint2: NSPoint(x: 352, y: 194))
    arrow.move(to: NSPoint(x: 381, y: 206))
    arrow.line(to: NSPoint(x: 396, y: 221))
    arrow.line(to: NSPoint(x: 376, y: 226))
    arrow.lineWidth = 3
    arrow.lineCapStyle = .round
    arrow.lineJoinStyle = .round
    NSGraphicsContext.saveGraphicsState()
    let glow = NSShadow()
    glow.shadowColor = lamp.withAlphaComponent(0.55)
    glow.shadowBlurRadius = 10
    glow.set()
    lamp.setStroke()
    arrow.stroke()
    NSGraphicsContext.restoreGraphicsState()

    // Tags behind the two names.
    for (centre, width) in [(tunnelIcon, CGFloat(84)), (applications, CGFloat(112))] {
        let rect = NSRect(x: centre.x - width / 2, y: centre.y + 72, width: width, height: 22)
        tag.setFill()
        NSBezierPath(roundedRect: rect, xRadius: 11, yRadius: 11).fill()
    }

    // How to open it the first time.
    cream.withAlphaComponent(0.12).setFill()
    NSRect(x: 40, y: 344, width: 580, height: 1).fill()
    text("First time opening Tunnel? macOS stops it once, as Tunnel isn’t notarized by Apple.",
         points: 12, weight: .regular, color: cream.withAlphaComponent(0.72), centredAt: 364)
    text("How to open it: siddharthrath1999.github.io/Tunnel/install",
         points: 12, weight: .medium, color: lamp, centredAt: 384)
}

func picture(scale: CGFloat) -> NSBitmapImageRep {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size.width * scale), pixelsHigh: Int(size.height * scale),
                               bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    rep.size = size // 72 dpi for 1x, 144 dpi for 2x
    let context = NSGraphicsContext(bitmapImageRep: rep)!
    let cg = context.cgContext
    cg.translateBy(x: 0, y: size.height * scale)
    cg.scaleBy(x: scale, y: -scale)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(cgContext: cg, flipped: true)
    draw()
    NSGraphicsContext.restoreGraphicsState()
    return rep
}

let png = picture(scale: 1).representation(using: .png, properties: [:])!
try! png.write(to: URL(fileURLWithPath: args[2]))
print("drew \(args[2])")
