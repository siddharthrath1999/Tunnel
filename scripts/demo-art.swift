// Draws posters and backdrops for the demo library (scripts/make-demo-library.sh): made-up
// films with art made here, so the website's pictures of Tunnel show no one else's work.
//
//   swift scripts/demo-art.swift <folder>    writes "<Title>-poster.jpg" (1000 x 1500)
//                                            and "<Title>-fanart.jpg" (1920 x 1080) for each,
//                                            "<Title>-clearlogo.png" (its title alone), and
//                                            "people/<Name>.jpg", the made-up cast's portraits
import AppKit

// MARK: Drawing helpers (top-left origin, in pixels)

func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat((hex >> 16) & 255) / 255, green: CGFloat((hex >> 8) & 255) / 255,
            blue: CGFloat(hex & 255) / 255, alpha: alpha)
}

struct Random { // the same pictures every run
    var state: UInt64
    init(_ seed: UInt64) { state = seed &* 6364136223846793005 &+ 1442695040888963407 }
    mutating func next() -> CGFloat {
        state = state &* 6364136223846793005 &+ 1442695040888963407
        return CGFloat((state >> 33) % 1_000_000) / 1_000_000
    }
}

struct Canvas {
    let cg: CGContext
    let w: CGFloat, h: CGFloat
    var wide: Bool { w > h }

    func sky(_ stops: [(UInt32, CGFloat)], from top: CGFloat = 0, to bottom: CGFloat? = nil) {
        let gradient = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                                  colors: stops.map { color($0.0) } as CFArray, locations: stops.map(\.1))!
        cg.saveGState()
        cg.clip(to: CGRect(x: 0, y: top, width: w, height: (bottom ?? h) - top))
        cg.drawLinearGradient(gradient, start: CGPoint(x: 0, y: top), end: CGPoint(x: 0, y: bottom ?? h),
                              options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        cg.restoreGState()
    }
    func disc(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ c: CGColor) {
        cg.setFillColor(c); cg.fillEllipse(in: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r))
    }
    func ring(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ c: CGColor, width: CGFloat) {
        cg.setStrokeColor(c); cg.setLineWidth(width)
        cg.strokeEllipse(in: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r))
    }
    func glow(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ hex: UInt32, _ alpha: CGFloat) {
        let gradient = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                                  colors: [color(hex, alpha), color(hex, 0)] as CFArray, locations: [0, 1])!
        cg.drawRadialGradient(gradient, startCenter: CGPoint(x: x, y: y), startRadius: 0,
                              endCenter: CGPoint(x: x, y: y), endRadius: r, options: [])
    }
    /// A silhouette from the bottom up to a wandering line: hills, dunes, waves or mountains.
    func ridge(_ base: CGFloat, _ amplitude: CGFloat, _ c: CGColor, waves: CGFloat = 2, seed: UInt64, peaks: Bool = false) {
        var r = Random(seed)
        let p = (r.next() * 6.3, r.next() * 6.3, r.next() * 6.3)
        let path = CGMutablePath()
        path.move(to: CGPoint(x: 0, y: h))
        for i in 0...200 {
            let x = w * CGFloat(i) / 200, t = CGFloat(i) / 200 * 2 * .pi * waves
            var v = 0.6 * sin(t + p.0) + 0.3 * sin(2.3 * t + p.1) + 0.1 * sin(5.7 * t + p.2)
            if peaks { v = 1 - 2 * abs(sin(t * 0.8 + p.0)) * (0.7 + 0.3 * sin(3.1 * t + p.1)) }
            path.addLine(to: CGPoint(x: x, y: base - amplitude * v))
        }
        path.addLine(to: CGPoint(x: w, y: h))
        path.closeSubpath()
        cg.addPath(path); cg.setFillColor(c); cg.fillPath()
    }
    func polygon(_ points: [(CGFloat, CGFloat)], _ c: CGColor) {
        let path = CGMutablePath()
        path.addLines(between: points.map { CGPoint(x: $0.0, y: $0.1) })
        path.closeSubpath()
        cg.addPath(path); cg.setFillColor(c); cg.fillPath()
    }
    func rect(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat, _ c: CGColor) {
        cg.setFillColor(c); cg.fill(CGRect(x: x, y: y, width: width, height: height))
    }
    func stars(_ count: Int, below: CGFloat, seed: UInt64, _ hex: UInt32 = 0xFFFFFF) {
        var r = Random(seed)
        for _ in 0..<count {
            let x = r.next() * w, y = r.next() * below, size = (0.4 + r.next() * 1.6) * w / 1000
            disc(x, y, size, color(hex, 0.25 + r.next() * 0.65))
        }
    }
    /// Film grain, so flat colour looks photographed.
    func grain(_ amount: CGFloat, seed: UInt64) {
        var r = Random(seed)
        let count = Int(w * h / 90)
        for _ in 0..<count {
            let light = r.next() > 0.5
            cg.setFillColor(color(light ? 0xFFFFFF : 0x000000, amount * r.next()))
            cg.fill(CGRect(x: r.next() * w, y: r.next() * h, width: 1.5, height: 1.5))
        }
    }
    func vignette(_ strength: CGFloat) {
        let gradient = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                                  colors: [color(0, 0), color(0, strength)] as CFArray, locations: [0.55, 1])!
        cg.drawRadialGradient(gradient, startCenter: CGPoint(x: w / 2, y: h / 2), startRadius: 0,
                              endCenter: CGPoint(x: w / 2, y: h / 2), endRadius: max(w, h) * 0.75, options: [.drawsAfterEndLocation])
    }
    func title(_ text: String, font: NSFont, _ hex: UInt32, centreY: CGFloat, tracking: CGFloat = 0, alpha: CGFloat = 1) {
        let style = NSMutableParagraphStyle(); style.alignment = .center
        let attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: NSColor(cgColor: color(hex, alpha))!,
                                                         .kern: tracking, .paragraphStyle: style]
        let size = (text as NSString).size(withAttributes: attributes)
        (text as NSString).draw(in: CGRect(x: 0, y: centreY - size.height / 2, width: w, height: size.height + 4), withAttributes: attributes)
    }
}

func font(_ names: [String], _ size: CGFloat, fallback weight: NSFont.Weight = .regular) -> NSFont {
    for name in names { if let f = NSFont(name: name, size: size) { return f } }
    return NSFont.systemFont(ofSize: size, weight: weight)
}
func serif(_ size: CGFloat, _ weight: NSFont.Weight) -> NSFont {
    let base = NSFont.systemFont(ofSize: size, weight: weight)
    return NSFont(descriptor: base.fontDescriptor.withDesign(.serif) ?? base.fontDescriptor, size: size) ?? base
}

// MARK: The films and the show

/// False for the website's moving lighthouse, whose beam the page animates itself.
var drawBeam = true


struct Item { let name: String; let scene: (Canvas) -> Void; let poster: (Canvas) -> Void }

let items: [Item] = [
    Item(name: "The Last Lighthouse (2025)", scene: { c in
        c.sky([(0x070E1C, 0), (0x16304D, 0.5), (0x3B6A88, 1)], to: c.h * 0.7)
        c.stars(260, below: c.h * 0.55, seed: 11)
        let moon = (c.wide ? c.w * 0.74 : c.w * 0.72, c.h * 0.2)
        c.glow(moon.0, moon.1, c.w * 0.22, 0xF3E9D2, 0.25)
        c.disc(moon.0, moon.1, c.w * (c.wide ? 0.035 : 0.06), color(0xF3E9D2))
        c.rect(0, c.h * 0.7, c.w, c.h * 0.3, color(0x0B1A2B))
        c.ridge(c.h * 0.72, c.h * 0.006, color(0x10263C), waves: 14, seed: 12)
        c.ridge(c.h * 0.8, c.h * 0.01, color(0x0A1726), waves: 9, seed: 13)
        let x = c.wide ? c.w * 0.2 : c.w * 0.26, top = c.h * 0.38, base = c.h * 0.64, bw = c.w * (c.wide ? 0.03 : 0.055)
        // the beam, then the cliff and the lighthouse on it
        if drawBeam {
            c.polygon([(x, top + bw * 0.4), (c.w * 1.1, top - c.h * 0.12), (c.w * 1.1, top + c.h * 0.1)], color(0xFFE2A0, 0.10))
            c.glow(x, top + bw * 0.4, c.w * 0.16, 0xFFD27A, 0.55)
        }
        c.polygon([(0, c.h * 0.6), (x + bw * 2.2, c.h * 0.63), (x + bw * 4.2, c.h * 0.76), (x + bw * 4.6, c.h), (0, c.h)], color(0x050A13))
        c.polygon([(x - bw / 2, base), (x - bw * 0.34, top + bw), (x + bw * 0.34, top + bw), (x + bw / 2, base)], color(0xDCD3C2))
        for i in 1...3 { c.rect(x - bw / 2, top + bw + (base - top - bw) * CGFloat(i) / 4, bw, bw * 0.28, color(0x9C3B2E, 0.9)) }
        c.rect(x - bw * 0.42, top, bw * 0.84, bw, color(0x1B2633))
        c.rect(x - bw * 0.3, top + bw * 0.18, bw * 0.6, bw * 0.62, color(0xFFE6A6))
        c.polygon([(x - bw * 0.5, top), (x, top - bw * 0.7), (x + bw * 0.5, top)], color(0x1B2633))
        c.vignette(0.55); c.grain(0.08, seed: 14)
    }, poster: { c in
        c.title("THE LAST", font: font(["Didot"], c.w * 0.05), 0xF3E9D2, centreY: c.h * 0.83, tracking: c.w * 0.012, alpha: 0.85)
        c.title("LIGHTHOUSE", font: font(["Didot-Bold", "Didot"], c.w * 0.105), 0xF3E9D2, centreY: c.h * 0.885, tracking: c.w * 0.008)
    }),
    Item(name: "Paper Moons (2024)", scene: { c in
        c.sky([(0xF9D3A8, 0), (0xF2A08A, 0.55), (0xD9767A, 1)])
        c.glow(c.w * 0.4, c.h * 0.32, c.w * 0.45, 0xFFF3E2, 0.35)
        c.disc(c.w * (c.wide ? 0.42 : 0.36), c.h * 0.3, c.w * (c.wide ? 0.08 : 0.13), color(0xFFF3E2, 0.95))
        c.disc(c.w * (c.wide ? 0.56 : 0.66), c.h * 0.38, c.w * (c.wide ? 0.05 : 0.08), color(0xFFF3E2, 0.7))
        for (i, (kx, ky)) in [(0.2, 0.18), (0.78, 0.14), (0.86, 0.5)].enumerated() {
            let x = c.w * kx, y = c.h * ky, s = c.w * (c.wide ? 0.018 : 0.03)
            c.polygon([(x, y - s), (x + s * 0.7, y), (x, y + s * 1.3), (x - s * 0.7, y)], color(i == 1 ? 0x2E4057 : 0xFFFFFF, 0.9))
            c.cg.setStrokeColor(color(0x2E4057, 0.5)); c.cg.setLineWidth(c.w / 700)
            c.cg.move(to: CGPoint(x: x, y: y + s * 1.3))
            c.cg.addCurve(to: CGPoint(x: x - s * 2, y: y + s * 7), control1: CGPoint(x: x + s * 2, y: y + s * 3), control2: CGPoint(x: x - s * 3, y: y + s * 4))
            c.cg.strokePath()
        }
        c.ridge(c.h * 0.72, c.h * 0.04, color(0xD07A66), waves: 1.5, seed: 21)
        c.ridge(c.h * 0.8, c.h * 0.035, color(0xB25A55), waves: 1.2, seed: 22)
        c.ridge(c.h * 0.9, c.h * 0.03, color(0x8E4249), waves: 1, seed: 23)
        c.grain(0.06, seed: 24)
    }, poster: { c in
        c.title("paper moons", font: font(["Futura-Medium"], c.w * 0.105), 0xFFF6EA, centreY: c.h * 0.875, tracking: -c.w * 0.002)
    }),
    Item(name: "Northbound (2026)", scene: { c in
        c.sky([(0xE4EDF4, 0), (0xB7CAD9, 0.6), (0x8DA6BC, 1)], to: c.h * 0.75)
        c.disc(c.w * 0.62, c.h * 0.42, c.w * (c.wide ? 0.05 : 0.08), color(0xFBF8F0, 0.9))
        c.ridge(c.h * 0.56, c.h * 0.14, color(0x9FB3C6), waves: 1.6, seed: 31, peaks: true)
        c.ridge(c.h * 0.66, c.h * 0.1, color(0x6F889F), waves: 2.2, seed: 32, peaks: true)
        c.rect(0, c.h * 0.78, c.w, c.h * 0.22, color(0xEEF3F7))
        var r = Random(33)
        var x: CGFloat = -10
        while x < c.w + 10 { // pines
            let s = c.h * (0.05 + r.next() * 0.05), y = c.h * (0.77 + r.next() * 0.02)
            c.polygon([(x - s * 0.32, y), (x, y - s), (x + s * 0.32, y)], color(0x1F3346))
            x += s * (0.35 + r.next() * 0.4)
        }
        let trainY = c.h * 0.815, carriage = c.w * 0.09
        for i in 0..<7 {
            let left = c.w * 0.05 + CGFloat(i) * carriage * 1.06
            c.rect(left, trainY, carriage, c.h * 0.03, color(0x1A2633))
            for j in 0..<5 { c.rect(left + carriage * (0.08 + CGFloat(j) * 0.18), trainY + c.h * 0.008, carriage * 0.1, c.h * 0.01, color(0xFFC76B)) }
        }
        c.glow(c.w * 0.05 + 7 * carriage * 1.06, trainY + c.h * 0.012, c.w * 0.08, 0xFFE3A1, 0.6)
        c.grain(0.05, seed: 34)
    }, poster: { c in
        c.title("NORTHBOUND", font: font(["AvenirNextCondensed-Heavy"], c.w * 0.12, fallback: .heavy), 0x1A2633, centreY: c.h * 0.11, tracking: c.w * 0.01)
        c.title("ONE LAST TRAIN. ONE STOLEN VIOLIN.", font: font(["AvenirNextCondensed-DemiBold"], c.w * 0.028), 0x1A2633, centreY: c.h * 0.175, tracking: c.w * 0.006, alpha: 0.7)
    }),
    Item(name: "Salt and Copper (2023)", scene: { c in
        c.sky([(0x120D0A, 0), (0x3A1E12, 0.55), (0x8C4A22, 1)], to: c.h * 0.72)
        let sun = (c.w * (c.wide ? 0.66 : 0.5), c.h * 0.42), r = c.w * (c.wide ? 0.16 : 0.26)
        c.glow(sun.0, sun.1, r * 1.8, 0xE0843B, 0.35)
        c.disc(sun.0, sun.1, r, color(0xC46A2D))
        c.ring(sun.0, sun.1, r * 0.86, color(0x8C3F17, 0.6), width: r * 0.02)
        // a harbour bell
        let b = r * 0.55
        let bell = CGMutablePath()
        bell.move(to: CGPoint(x: sun.0 - b * 0.9, y: sun.1 + b * 0.75))
        bell.addCurve(to: CGPoint(x: sun.0 - b * 0.42, y: sun.1 - b * 0.55), control1: CGPoint(x: sun.0 - b * 0.55, y: sun.1 + b * 0.45), control2: CGPoint(x: sun.0 - b * 0.55, y: sun.1 - b * 0.1))
        bell.addCurve(to: CGPoint(x: sun.0 + b * 0.42, y: sun.1 - b * 0.55), control1: CGPoint(x: sun.0 - b * 0.3, y: sun.1 - b * 0.95), control2: CGPoint(x: sun.0 + b * 0.3, y: sun.1 - b * 0.95))
        bell.addCurve(to: CGPoint(x: sun.0 + b * 0.9, y: sun.1 + b * 0.75), control1: CGPoint(x: sun.0 + b * 0.55, y: sun.1 - b * 0.1), control2: CGPoint(x: sun.0 + b * 0.55, y: sun.1 + b * 0.45))
        bell.closeSubpath()
        c.cg.addPath(bell); c.cg.setFillColor(color(0x0E0A08)); c.cg.fillPath()
        c.disc(sun.0, sun.1 + b * 0.86, b * 0.16, color(0x0E0A08))
        c.rect(sun.0 - b * 0.06, sun.1 - b * 1.3, b * 0.12, b * 0.6, color(0x0E0A08))
        c.rect(0, c.h * 0.72, c.w, c.h * 0.28, color(0x1C120D))
        c.ridge(c.h * 0.74, c.h * 0.008, color(0x25160F), waves: 16, seed: 41)
        c.ridge(c.h * 0.84, c.h * 0.01, color(0x140D0A), waves: 10, seed: 42)
        for i in 0..<9 { c.rect(sun.0 - r * 0.5 + CGFloat(i) * r * 0.11, c.h * (0.75 + 0.012 * CGFloat(i % 3)), r * 0.08, c.h * 0.004, color(0xE0843B, 0.35)) }
        c.vignette(0.5); c.grain(0.07, seed: 43)
    }, poster: { c in
        c.title("Salt & Copper", font: font(["Baskerville-SemiBoldItalic", "Baskerville-Italic"], c.w * 0.11), 0xF0C9A0, centreY: c.h * 0.88)
    }),
    Item(name: "Signal Fires (2022)", scene: { c in
        c.sky([(0x020309, 0), (0x0A0F2C, 0.55), (0x15224D, 1)], to: c.h * 0.8)
        c.stars(420, below: c.h * 0.7, seed: 51, 0xDDEBFF)
        for i in 0..<5 { // the aurora
            let band = CGMutablePath(), y0 = c.h * (0.16 + 0.05 * CGFloat(i))
            band.move(to: CGPoint(x: -20, y: y0))
            band.addCurve(to: CGPoint(x: c.w + 20, y: y0 - c.h * 0.06), control1: CGPoint(x: c.w * 0.3, y: y0 - c.h * 0.12), control2: CGPoint(x: c.w * 0.6, y: y0 + c.h * 0.1))
            c.cg.setStrokeColor(color(i % 2 == 0 ? 0x5CF2B0 : 0x3FC7D9, 0.16)); c.cg.setLineWidth(c.h * (0.03 + 0.012 * CGFloat(i)))
            c.cg.addPath(band); c.cg.strokePath()
        }
        c.ridge(c.h * 0.8, c.h * 0.02, color(0xC9D8EA), waves: 2, seed: 52)
        c.ridge(c.wide ? c.h * 0.9 : c.h * 0.85, c.h * 0.015, color(0x0A0F1F), waves: 1.5, seed: 53)
        let x = c.w * (c.wide ? 0.72 : 0.68), top = c.h * 0.4, base = c.h * 0.8, half = c.w * (c.wide ? 0.03 : 0.05)
        c.cg.setStrokeColor(color(0x05070F)); c.cg.setLineWidth(c.w / 300)
        c.cg.move(to: CGPoint(x: x - half, y: base)); c.cg.addLine(to: CGPoint(x: x, y: top)); c.cg.addLine(to: CGPoint(x: x + half, y: base))
        for i in 1..<8 {
            let y = top + (base - top) * CGFloat(i) / 8, s = half * CGFloat(i) / 8
            c.cg.move(to: CGPoint(x: x - s, y: y)); c.cg.addLine(to: CGPoint(x: x + s, y: y + (base - top) / 8))
            c.cg.move(to: CGPoint(x: x + s, y: y)); c.cg.addLine(to: CGPoint(x: x - s, y: y + (base - top) / 8))
        }
        c.cg.strokePath()
        c.glow(x, top, c.w * 0.05, 0xFF4A3D, 0.8)
        c.disc(x, top, c.w * 0.006, color(0xFF7A6E))
        c.grain(0.06, seed: 54)
    }, poster: { c in
        let mono = NSFont.monospacedSystemFont(ofSize: c.w * 0.082, weight: .semibold)
        c.title("SIGNAL FIRES", font: mono, 0xCFFAE8, centreY: c.h * 0.915, tracking: c.w * 0.004)
    }),
    Item(name: "The Glass Garden (2024)", scene: { c in
        c.sky([(0x0B2622, 0), (0x1E5A4E, 0.6), (0x7CC2A6, 1)])
        for i in 0..<4 { // light through the glass
            let x = c.w * (0.1 + 0.18 * CGFloat(i))
            c.polygon([(x, 0), (x + c.w * 0.07, 0), (x + c.w * 0.4, c.h), (x + c.w * 0.25, c.h)], color(0xEFFFF7, 0.05))
        }
        var r = Random(61)
        for _ in 0..<(c.wide ? 16 : 12) {
            let x = r.next() * c.w, y = c.h * (0.15 + r.next() * 0.6), s = c.w * (0.03 + r.next() * (c.wide ? 0.06 : 0.1))
            c.glow(x - s * 0.3, y - s * 0.3, s, 0xFFFFFF, 0.18)
            c.ring(x, y, s, color(0xEAFBF3, 0.55), width: c.w / 500)
            c.disc(x - s * 0.35, y - s * 0.4, s * 0.12, color(0xFFFFFF, 0.6))
            c.polygon([(x, y + s * 0.6), (x - s * 0.3, y + s * 0.1), (x, y - s * 0.2), (x + s * 0.2, y + s * 0.2)], color(0x2F8F6B, 0.8))
        }
        c.ridge(c.h * 0.86, c.h * 0.03, color(0x0C2521), waves: 2, seed: 62)
        c.vignette(0.4); c.grain(0.05, seed: 63)
    }, poster: { c in
        c.title("The Glass Garden", font: font(["Optima-Bold", "Optima-Regular"], c.w * 0.095), 0xEAFBF3, centreY: c.h * 0.9)
    }),
    Item(name: "Midnight Ferry (2026)", scene: { c in
        c.sky([(0x040D10, 0), (0x0C262C, 0.7), (0x173F45, 1)], to: c.h * 0.6)
        c.stars(90, below: c.h * 0.35, seed: 71)
        var r = Random(72)
        var x: CGFloat = 0
        var windows: [(CGFloat, CGFloat)] = []
        while x < c.w {
            let width = c.w * (0.03 + r.next() * 0.05), height = c.h * (0.05 + r.next() * 0.2)
            c.rect(x, c.h * 0.6 - height, width, height + 2, color(0x03080A))
            for _ in 0..<Int(r.next() * 6) { windows.append((x + r.next() * width * 0.8, c.h * 0.6 - r.next() * height * 0.9)) }
            x += width + c.w * 0.004
        }
        for (wx, wy) in windows { c.rect(wx, wy, c.w * 0.006, c.h * 0.008, color(0xFFB25C, 0.9)) }
        c.rect(0, c.h * 0.6, c.w, c.h * 0.4, color(0x061518))
        for (wx, _) in windows { c.rect(wx, c.h * 0.6 + r.next() * c.h * 0.05, c.w * 0.004, c.h * (0.05 + r.next() * 0.15), color(0xFFB25C, 0.12)) }
        let fx = c.w * (c.wide ? 0.32 : 0.22), fy = c.h * 0.7, fw = c.w * (c.wide ? 0.34 : 0.56)
        c.polygon([(fx, fy), (fx + fw, fy), (fx + fw * 0.94, fy + c.h * 0.05), (fx + fw * 0.06, fy + c.h * 0.05)], color(0x020607))
        c.rect(fx + fw * 0.15, fy - c.h * 0.04, fw * 0.6, c.h * 0.04, color(0x020607))
        c.rect(fx + fw * 0.35, fy - c.h * 0.07, fw * 0.08, c.h * 0.03, color(0x020607))
        for i in 0..<9 { c.rect(fx + fw * (0.18 + 0.062 * CGFloat(i)), fy - c.h * 0.028, fw * 0.03, c.h * 0.012, color(0xFFC77A)) }
        c.glow(fx + fw * 0.5, fy - c.h * 0.02, fw * 0.5, 0xFFB25C, 0.18)
        c.vignette(0.5); c.grain(0.07, seed: 73)
    }, poster: { c in
        c.title("MIDNIGHT", font: font(["GillSans-SemiBold", "GillSans"], c.w * 0.11), 0xFFB25C, centreY: c.h * 0.1, tracking: c.w * 0.02)
        c.title("FERRY", font: font(["GillSans-Light", "GillSans"], c.w * 0.11), 0xFFE3BD, centreY: c.h * 0.175, tracking: c.w * 0.05)
    }),
    Item(name: "Golden Hour Diner (2023)", scene: { c in
        c.sky([(0xF8D66D, 0), (0xFCA884, 0.65), (0xF08080, 1)], to: c.h * 0.78)
        let sun = (c.w * 0.5, c.h * 0.6), r = c.w * (c.wide ? 0.2 : 0.32)
        c.disc(sun.0, sun.1, r, color(0xFFE9A8))
        for i in 0..<6 { c.rect(sun.0 - r, sun.1 + r * (0.05 + 0.16 * CGFloat(i)), 2 * r, r * 0.035 * CGFloat(i + 1), color(0xF79C82)) }
        c.rect(0, c.h * 0.78, c.w, c.h * 0.22, color(0x2B2D42))
        c.rect(0, c.h * 0.88, c.w, c.h * 0.006, color(0xFFE9A8, 0.7))
        let dx = c.w * (c.wide ? 0.26 : 0.12), dw = c.w * (c.wide ? 0.48 : 0.76), dy = c.h * 0.66
        c.cg.setFillColor(color(0x1E9AA0))
        c.cg.addPath(CGPath(roundedRect: CGRect(x: dx, y: dy, width: dw, height: c.h * 0.13), cornerWidth: c.h * 0.03, cornerHeight: c.h * 0.03, transform: nil)); c.cg.fillPath()
        for i in 0..<6 { c.rect(dx + dw * (0.06 + 0.15 * CGFloat(i)), dy + c.h * 0.03, dw * 0.11, c.h * 0.045, color(0xFFF2C6)) }
        c.rect(dx, dy + c.h * 0.1, dw, c.h * 0.03, color(0xD9D9D9))
        c.glow(dx + dw * 0.82, dy - c.h * 0.06, c.w * 0.12, 0xFF5E78, 0.5)
        c.cg.setFillColor(color(0x2B2D42))
        c.cg.addPath(CGPath(roundedRect: CGRect(x: dx + dw * 0.7, y: dy - c.h * 0.09, width: dw * 0.24, height: c.h * 0.06), cornerWidth: 12, cornerHeight: 12, transform: nil)); c.cg.fillPath()
        let sign = NSFont.systemFont(ofSize: c.h * 0.035, weight: .heavy)
        let style = NSMutableParagraphStyle(); style.alignment = .center
        ("OPEN" as NSString).draw(in: CGRect(x: dx + dw * 0.7, y: dy - c.h * 0.084, width: dw * 0.24, height: c.h * 0.05),
                                  withAttributes: [.font: sign, .foregroundColor: NSColor(cgColor: color(0xFF7A90))!, .paragraphStyle: style, .kern: c.h * 0.004])
        c.grain(0.06, seed: 81)
    }, poster: { c in
        c.title("Golden Hour", font: font(["Rockwell-Bold", "Rockwell"], c.w * 0.11, fallback: .black), 0x2B2D42, centreY: c.h * 0.1)
        c.title("DINER", font: font(["Rockwell-Bold", "Rockwell"], c.w * 0.07, fallback: .black), 0xFFF8E1, centreY: c.h * 0.175, tracking: c.w * 0.03)
    }),
    Item(name: "The Cartographers", scene: { c in
        c.sky([(0xEFE4CC, 0), (0xDCCAA5, 1)])
        var r = Random(91)
        for centre in [(0.3, 0.35), (0.72, 0.62), (0.15, 0.8)] { // contour lines
            let cx = c.w * centre.0, cy = c.h * centre.1
            for ring in 1...9 {
                let base = c.w * 0.025 * CGFloat(ring), path = CGMutablePath()
                let p1 = r.next() * 6.3, p2 = r.next() * 6.3
                for i in 0...90 {
                    let a = CGFloat(i) / 90 * 2 * .pi
                    let rr = base * (1 + 0.18 * sin(3 * a + p1) + 0.08 * sin(5 * a + p2))
                    let pt = CGPoint(x: cx + rr * cos(a) * 1.3, y: cy + rr * sin(a))
                    if i == 0 { path.move(to: pt) } else { path.addLine(to: pt) }
                }
                path.closeSubpath()
                c.cg.addPath(path); c.cg.setStrokeColor(color(0x8A6A44, 0.45)); c.cg.setLineWidth(c.w / 600); c.cg.strokePath()
            }
        }
        c.cg.setStrokeColor(color(0x7A2E1F, 0.85)); c.cg.setLineWidth(c.w / 260); c.cg.setLineDash(phase: 0, lengths: [c.w / 60, c.w / 90])
        c.cg.move(to: CGPoint(x: c.w * 0.08, y: c.h * 0.7))
        c.cg.addCurve(to: CGPoint(x: c.w * 0.86, y: c.h * 0.3), control1: CGPoint(x: c.w * 0.35, y: c.h * 0.4), control2: CGPoint(x: c.w * 0.55, y: c.h * 0.75))
        c.cg.strokePath(); c.cg.setLineDash(phase: 0, lengths: [])
        let x = c.w * 0.86, y = c.h * 0.3, s = c.w * (c.wide ? 0.012 : 0.02)
        c.cg.setStrokeColor(color(0x7A2E1F)); c.cg.setLineWidth(c.w / 220)
        c.cg.move(to: CGPoint(x: x - s, y: y - s)); c.cg.addLine(to: CGPoint(x: x + s, y: y + s))
        c.cg.move(to: CGPoint(x: x + s, y: y - s)); c.cg.addLine(to: CGPoint(x: x - s, y: y + s)); c.cg.strokePath()
        let rose = (c.w * (c.wide ? 0.12 : 0.2), c.h * 0.16), rs = c.w * (c.wide ? 0.04 : 0.07)
        c.ring(rose.0, rose.1, rs, color(0x3B2A1A, 0.7), width: c.w / 500)
        c.polygon([(rose.0, rose.1 - rs * 1.25), (rose.0 + rs * 0.18, rose.1), (rose.0, rose.1 + rs * 1.25), (rose.0 - rs * 0.18, rose.1)], color(0x7A2E1F))
        c.polygon([(rose.0 - rs * 1.25, rose.1), (rose.0, rose.1 - rs * 0.18), (rose.0 + rs * 1.25, rose.1), (rose.0, rose.1 + rs * 0.18)], color(0x3B2A1A))
        c.vignette(0.35); c.grain(0.08, seed: 92)
    }, poster: { c in
        c.title("THE", font: font(["HoeflerText-Regular"], c.w * 0.045), 0x3B2A1A, centreY: c.h * 0.83, tracking: c.w * 0.02)
        c.title("CARTOGRAPHERS", font: font(["HoeflerText-Black", "HoeflerText-Regular"], c.w * 0.085), 0x3B2A1A, centreY: c.h * 0.885, tracking: c.w * 0.006)
    }),
]

// MARK: The cast, as flat portraits

enum Hair { case short, long, bun, curls, bald, swept, bob }
struct Player { let name: String; let skin, hair, top, back: UInt32; let style: Hair; var beard = false; var glasses = false }

let players: [Player] = [
    Player(name: "Ada Quill", skin: 0xE8B898, hair: 0x5A2E1E, top: 0x24435C, back: 0x9DB9C7, style: .long),
    Player(name: "Tomas Verrane", skin: 0xC98F6B, hair: 0x1E1A1A, top: 0x3B3F46, back: 0xD9C6A5, style: .short, beard: true),
    Player(name: "Imani Okoro-Hale", skin: 0x7A4B32, hair: 0x17110F, top: 0xC8743A, back: 0xE7D3B4, style: .curls),
    Player(name: "Wren Castellane", skin: 0xF0C9AE, hair: 0xC98B3D, top: 0x5B6E4F, back: 0xB9C9B0, style: .bob),
    Player(name: "Joss Hartigan", skin: 0xE2AE8C, hair: 0x8C8C8C, top: 0x2A3240, back: 0xA7B0BC, style: .swept, beard: true),
    Player(name: "Mei-Lin Sorensen", skin: 0xEBC29C, hair: 0x14131A, top: 0x8E3B46, back: 0xE6B9A6, style: .bun),
    Player(name: "Caspian Rowe", skin: 0xF1CDB4, hair: 0x7A3B20, top: 0x3E5A4B, back: 0xD8D2C0, style: .swept),
    Player(name: "Nadia Bellweather", skin: 0xB97B55, hair: 0x2A1B16, top: 0xE0B04A, back: 0x8FB3B0, style: .long, glasses: true),
    Player(name: "Otis Penhallow", skin: 0x5E3A28, hair: 0x0F0C0B, top: 0x6C7A89, back: 0xCBB9D0, style: .bald, beard: true),
    Player(name: "Elspeth Moor", skin: 0xF3D3BF, hair: 0xD9D4CC, top: 0x4A3B57, back: 0xB7A9C4, style: .bun, glasses: true),
    Player(name: "Rafi Zaman", skin: 0xA66A45, hair: 0x1B1412, top: 0x275A66, back: 0xE3C7A1, style: .curls, beard: true),
    Player(name: "Linnea Voss", skin: 0xF2CDB2, hair: 0xE0B66C, top: 0x30343F, back: 0x9CC0D6, style: .bob),
    Player(name: "Henrik Dale", skin: 0xE6B795, hair: 0x4B3A2C, top: 0x7A5C43, back: 0xC4CDB8, style: .short, glasses: true),
    Player(name: "Sunniva Achterberg", skin: 0xEDC3A6, hair: 0x9C4A2A, top: 0x1F2A38, back: 0xD7B7A0, style: .curls),
]

func drawPlayer(_ p: Player, _ c: Canvas) {
    let w = c.w, x = w / 2, y = w * 0.47, face = (w * 0.155, w * 0.2) // half its width and height
    func oval(_ cx: CGFloat, _ cy: CGFloat, _ rx: CGFloat, _ ry: CGFloat, _ colour: CGColor) {
        c.cg.setFillColor(colour); c.cg.fillEllipse(in: CGRect(x: cx - rx, y: cy - ry, width: 2 * rx, height: 2 * ry))
    }
    c.sky([(p.back, 0), (p.back, 1)])
    c.glow(w * 0.3, w * 0.25, w * 0.8, 0xFFFFFF, 0.28)
    let hair = color(p.hair)
    switch p.style { // what falls behind the head
    case .long: c.cg.addPath(CGPath(roundedRect: CGRect(x: x - w * 0.215, y: y - w * 0.22, width: w * 0.43, height: w * 0.56), cornerWidth: w * 0.19, cornerHeight: w * 0.2, transform: nil)); c.cg.setFillColor(hair); c.cg.fillPath()
    case .bob: c.cg.addPath(CGPath(roundedRect: CGRect(x: x - w * 0.225, y: y - w * 0.23, width: w * 0.45, height: w * 0.4), cornerWidth: w * 0.17, cornerHeight: w * 0.17, transform: nil)); c.cg.setFillColor(hair); c.cg.fillPath()
    case .bun: oval(x, y - w * 0.27, w * 0.085, w * 0.08, hair)
    case .curls: for i in 0..<11 { let a = CGFloat.pi * (0.95 + 1.1 * CGFloat(i) / 10); oval(x + cos(a) * w * 0.17, y - w * 0.05 + sin(a) * w * 0.19, w * 0.075, w * 0.075, hair) }
    default: break
    }
    // shoulders and neck, then the face with its shaded side
    c.cg.addPath(CGPath(roundedRect: CGRect(x: x - w * 0.36, y: y + w * 0.31, width: w * 0.72, height: c.h), cornerWidth: w * 0.2, cornerHeight: w * 0.17, transform: nil)); c.cg.setFillColor(color(p.top)); c.cg.fillPath()
    c.cg.addPath(CGPath(roundedRect: CGRect(x: x - w * 0.075, y: y + w * 0.1, width: w * 0.15, height: w * 0.27), cornerWidth: w * 0.07, cornerHeight: w * 0.07, transform: nil)); c.cg.setFillColor(color(p.skin)); c.cg.fillPath()
    oval(x, y + w * 0.17, w * 0.1, w * 0.06, color(0x000000, 0.14))
    oval(x, y, face.0, face.1, color(p.skin))
    c.cg.saveGState()
    c.cg.addEllipse(in: CGRect(x: x - face.0, y: y - face.1, width: 2 * face.0, height: 2 * face.1)); c.cg.clip()
    if p.beard { oval(x, y + face.1 * 1.02, face.0 * 1.15, face.1 * 0.68, hair); oval(x, y + face.1 * 0.36, face.0 * 0.62, face.1 * 0.3, color(p.skin)) }
    oval(x + face.0 * 1.35, y, face.0 * 0.95, face.1 * 1.2, color(0x000000, 0.1))
    c.cg.restoreGState()
    for side in [-1.0, 1.0] as [CGFloat] {
        oval(x + side * w * 0.057, y + w * 0.012, w * 0.0105, w * 0.013, color(0x1C1512))
        c.cg.setStrokeColor(p.style == .bald ? color(0x1C1512, 0.8) : color(p.hair)); c.cg.setLineWidth(w * 0.011); c.cg.setLineCap(.round)
        c.cg.move(to: CGPoint(x: x + side * w * 0.034, y: y - w * 0.034)); c.cg.addLine(to: CGPoint(x: x + side * w * 0.084, y: y - w * 0.03)); c.cg.strokePath()
        if p.glasses { c.ring(x + side * w * 0.057, y + w * 0.014, w * 0.042, color(0x1C1512, 0.85), width: w * 0.008) }
    }
    if p.glasses { c.rect(x - w * 0.016, y + w * 0.008, w * 0.032, w * 0.007, color(0x1C1512, 0.85)) }
    c.cg.setStrokeColor(color(0x7A3428, 0.75)); c.cg.setLineWidth(w * 0.009)
    c.cg.addArc(center: CGPoint(x: x, y: y + w * 0.075), radius: w * 0.04, startAngle: 0.5, endAngle: .pi - 0.5, clockwise: false); c.cg.strokePath()
    // the hair over the forehead
    c.cg.saveGState()
    if p.style != .bald {
        let fringe = CGMutablePath()
        let parting = p.style == .swept || p.style == .short ? w * 0.09 : p.style == .bob ? -w * 0.06 : 0
        fringe.move(to: CGPoint(x: x - w * 0.172, y: y + w * 0.02))
        fringe.addCurve(to: CGPoint(x: x + w * 0.172, y: y + w * 0.02), control1: CGPoint(x: x - w * 0.23, y: y - w * 0.32), control2: CGPoint(x: x + w * 0.23, y: y - w * 0.32))
        fringe.addCurve(to: CGPoint(x: x + parting, y: y - w * 0.115), control1: CGPoint(x: x + w * 0.16, y: y - w * 0.06), control2: CGPoint(x: x + w * 0.12, y: y - w * 0.1))
        fringe.addCurve(to: CGPoint(x: x - w * 0.172, y: y + w * 0.02), control1: CGPoint(x: x - w * 0.08, y: y - w * 0.1), control2: CGPoint(x: x - w * 0.15, y: y - w * 0.06))
        c.cg.addPath(fringe); c.cg.setFillColor(hair); c.cg.fillPath()
    }
    c.cg.restoreGState()
    c.grain(0.05, seed: UInt64(p.name.count * 7))
}

// MARK: Output

/// A title on nothing, its dark letters made light: what "clearlogo.png" is beside a film.
func drawLogo(_ item: Item) -> Data {
    let width = 1000, height = 1500
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height, bitsPerSample: 8, samplesPerPixel: 4,
                               hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    let cg = NSGraphicsContext(bitmapImageRep: rep)!.cgContext
    cg.translateBy(x: 0, y: CGFloat(height)); cg.scaleBy(x: 1, y: -1)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(cgContext: cg, flipped: true)
    item.poster(Canvas(cg: cg, w: CGFloat(width), h: CGFloat(height)))
    NSGraphicsContext.restoreGraphicsState()
    let pixels = rep.bitmapData!, row = rep.bytesPerRow
    var box = (left: width, right: 0, top: height, bottom: 0)
    for y in 0..<height {
        for x in 0..<width {
            let p = pixels + y * row + x * 4, alpha = Int(p[3])
            guard alpha > 8 else { continue }
            box = (min(box.left, x), max(box.right, x), min(box.top, y), max(box.bottom, y))
            if Int(p[0]) + Int(p[1]) + Int(p[2]) < alpha * 3 / 2 { (p[0], p[1], p[2]) = (UInt8(alpha * 246 / 255), UInt8(alpha * 236 / 255), UInt8(alpha * 220 / 255)) }
        }
    }
    let cut = rep.cgImage!.cropping(to: CGRect(x: box.left, y: box.top, width: box.right - box.left + 1, height: box.bottom - box.top + 1))!
    return NSBitmapImageRep(cgImage: cut).representation(using: .png, properties: [:])!
}

func draw(_ item: Item, width: Int, height: Int, poster: Bool) -> Data {
    draw(width: width, height: height) { canvas in
        item.scene(canvas)
        if poster { item.poster(canvas) }
    }
}

func draw(width: Int, height: Int, _ paint: (Canvas) -> Void) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height, bitsPerSample: 8, samplesPerPixel: 4,
                               hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    let cg = NSGraphicsContext(bitmapImageRep: rep)!.cgContext
    cg.translateBy(x: 0, y: CGFloat(height)); cg.scaleBy(x: 1, y: -1)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(cgContext: cg, flipped: true)
    paint(Canvas(cg: cg, w: CGFloat(width), h: CGFloat(height)))
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .jpeg, properties: [.compressionFactor: 0.9])!
}

let folder = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : ".")
let people = folder.appendingPathComponent("people")
try FileManager.default.createDirectory(at: people, withIntermediateDirectories: true)
for player in players {
    try draw(width: 400, height: 600) { drawPlayer(player, $0) }
        .write(to: people.appendingPathComponent(player.name.replacingOccurrences(of: " ", with: "_") + ".jpg"))
}
for item in items {
    try draw(item, width: 1000, height: 1500, poster: true).write(to: folder.appendingPathComponent("\(item.name)-poster.jpg"))
    try drawLogo(item).write(to: folder.appendingPathComponent("\(item.name)-clearlogo.png"))
    try draw(item, width: 1920, height: 1080, poster: false).write(to: folder.appendingPathComponent("\(item.name)-fanart.jpg"))
}
// The website's hero: the lighthouse without its beam, larger.
drawBeam = false
try draw(items[0], width: 2400, height: 1350, poster: false).write(to: folder.appendingPathComponent("\(items[0].name)-plate.jpg"))
drawBeam = true
print("drew \(items.count) posters, titles and backdrops and \(players.count) portraits in \(folder.path), and the lighthouse plate")
