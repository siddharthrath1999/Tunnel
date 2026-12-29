// Colour from the film's artwork (decision D86): the page behind a title takes on the colour its picture is made of,
// very dark, so that the picture runs into the page. A black-and-white picture, or one of many colours that come to
// nothing, leaves the page as dark as the rest of the library. Tunnel's amber stays the only bright colour.
import SwiftUI

struct ArtTone: Equatable {
    /// The colour of a title's page, of something lying on one, and of the light around that.
    var page = Color.night, card = Color(white: 0.105), glow = Color(white: 0.34)

    static let none = ArtTone()

    init() {}

    /// `hue` in radians and `strength`, the picture's colourfulness, in OKLab's measure.
    init(hue: Double, strength: Double) {
        // (Yellow this dark is mustard or olive: it gets less of it, and reads as a warm brown.)
        let fromYellow = abs(remainder(hue - 1.7, 2 * .pi)), calm = 1 - 0.45 * exp(-pow(fromYellow / 0.6, 2))
        let chroma = 0.05 * (1 - exp(-strength / 0.045)) * calm
        page = Self.colour(lightness: 0.185, chroma: chroma * 0.92, hue: hue)
        card = Self.colour(lightness: 0.25, chroma: chroma, hue: hue)
        glow = Self.colour(lightness: 0.5, chroma: chroma * 2.2, hue: hue)
    }

    init(_ picture: CGImage) {
        let found = Self.look(at: picture)
        self.init(hue: found.hue, strength: found.strength)
    }

    /// A picture's main colour: which one covers it most strongly, and how strongly.
    static func look(at picture: CGImage) -> (hue: Double, strength: Double) {
        let width = 48, height = 28
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        let drawn = pixels.withUnsafeMutableBytes { bytes in
            guard let space = CGColorSpace(name: CGColorSpace.sRGB),
                  let context = CGContext(data: bytes.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                                          space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            context.interpolationQuality = .medium
            context.draw(picture, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        guard drawn else { return (0, 0) }
        // Colours by hue, a tenth of a turn's quarter at a time, the foot of the picture counting for more: that's
        // where it meets the page.
        let bins = 36
        var around = [Double](repeating: 0, count: bins), sums = [(a: Double, b: Double)](repeating: (0, 0), count: bins), total = 0.0
        for y in 0..<height {
            let share = 0.7 + 0.6 * Double(y) / Double(height - 1)
            for x in 0..<width {
                let at = (y * width + x) * 4
                let lab = oklab(pixels[at], pixels[at + 1], pixels[at + 2])
                let chroma = (lab.a * lab.a + lab.b * lab.b).squareRoot()
                total += share
                guard chroma > 0.012, lab.l > 0.1 else { continue }
                let bin = Int((atan2(lab.b, lab.a) + .pi) / (2 * .pi) * Double(bins)) % bins
                around[bin] += chroma * share
                sums[bin].a += lab.a * share
                sums[bin].b += lab.b * share
            }
        }
        // The strongest stretch of neighbouring hues, 70 degrees wide.
        func stretch(_ middle: Int) -> [Int] { (-3...3).map { (middle + $0 + bins) % bins } }
        guard total > 0, let best = (0..<bins).max(by: { a, b in stretch(a).reduce(0) { $0 + around[$1] } < stretch(b).reduce(0) { $0 + around[$1] } }) else { return (0, 0) }
        let a = stretch(best).reduce(0) { $0 + sums[$1].a }, b = stretch(best).reduce(0) { $0 + sums[$1].b }
        return (atan2(b, a), (a * a + b * b).squareRoot() / total)
    }

    private static func oklab(_ red: UInt8, _ green: UInt8, _ blue: UInt8) -> (l: Double, a: Double, b: Double) {
        func linear(_ value: UInt8) -> Double { let v = Double(value) / 255; return v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
        let r = linear(red), g = linear(green), b = linear(blue)
        let l = cbrt(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b)
        let m = cbrt(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b)
        let s = cbrt(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b)
        return (0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s, 1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s,
                0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s)
    }

    private static func colour(lightness: Double, chroma: Double, hue: Double) -> Color {
        let a = chroma * cos(hue), b = chroma * sin(hue)
        let l = pow(lightness + 0.3963377774 * a + 0.2158037573 * b, 3), m = pow(lightness - 0.1055613458 * a - 0.0638541728 * b, 3)
        let s = pow(lightness - 0.0894841775 * a - 1.2914855480 * b, 3)
        func within(_ value: Double) -> Double { min(max(value, 0), 1) }
        return Color(.sRGBLinear, red: within(4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s),
                     green: within(-1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s),
                     blue: within(-0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s))
    }
}

extension CardPictures {
    private static func toneKey(_ entry: LibraryEntry) -> String {
        let art = Backdrop.art(for: entry)
        return art.key + "|" + (art.source?.path ?? "-")
    }

    func cachedTone(of entry: LibraryEntry) -> ArtTone? { tones[Self.toneKey(entry)] }

    /// The colour of a title's page: its backdrop's, else its poster's, else that of a frame of the film.
    func tone(of entry: LibraryEntry) async -> ArtTone? {
        let key = Self.toneKey(entry)
        if let known = tones[key] { return known }
        guard let picture = await mainPicture(of: entry) else { return nil }
        let tone = await Task.detached(priority: .userInitiated) { ArtTone(picture) }.value
        tones[key] = tone
        return tone
    }

    func cachedGlow(of entry: LibraryEntry) -> NSImage? { glows[Self.toneKey(entry)] }

    /// The light its picture throws on Home (HomeGlow.swift).
    func glow(of entry: LibraryEntry) async -> NSImage? {
        let key = Self.toneKey(entry)
        if let known = glows[key] { return known }
        guard let picture = await mainPicture(of: entry), let made = await Task.detached(priority: .userInitiated, operation: { Glow.make(picture) }).value else { return nil }
        let glow = NSImage(cgImage: made, size: NSSize(width: made.width, height: made.height))
        glows[key] = glow
        return glow
    }

    private func mainPicture(of entry: LibraryEntry) async -> CGImage? {
        let backdrop = Backdrop.art(for: entry), poster = entry.episode != nil ? entry.showPoster : entry.poster
        var image = await art(backdrop.key + "-backdrop", from: backdrop.source, longestSide: 1800)
        if image == nil { image = await art(backdrop.key + "-poster", from: poster, longestSide: 720) }
        if image == nil { image = await frame(for: entry) }
        return image?.cgImage(forProposedRect: nil, context: nil, hints: nil)
    }
}

extension EnvironmentValues {
    /// The colour of the page, for whatever fades into it.
    @Entry var pageTone = Color.night
}

/// A page in the colour of a title's artwork; it flows from one to the next.
private struct Toned: ViewModifier {
    let model: LibraryModel
    let entry: LibraryEntry?
    @Environment(\.colorSchemeContrast) private var contrast
    @State private var tone: Color

    init(model: LibraryModel, entry: LibraryEntry?) {
        self.model = model
        self.entry = entry
        _tone = State(initialValue: entry.flatMap { model.pictures.cachedTone(of: $0) }?.page ?? .night)
    }

    func body(content: Content) -> some View {
        let shown = contrast == .increased ? Color.night : tone
        content
            .environment(\.pageTone, shown)
            .background(shown)
            .task(id: entry.map { "\($0.id)|\(Backdrop.art(for: $0).source?.path ?? "")" }) {
                let found = if let entry { await model.pictures.tone(of: entry)?.page ?? .night } else { Color.night }
                if !Task.isCancelled, found != tone { withAnimation(.easeInOut(duration: 0.6)) { tone = found } }
            }
    }
}

extension View {
    func toned(_ model: LibraryModel, by entry: LibraryEntry?) -> some View { modifier(Toned(model: model, entry: entry)) }
}
