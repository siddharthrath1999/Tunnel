// The light behind Home (decision D110): the banner's picture, so soft that only its colours are left, falls on the
// page around the banner and fades towards the foot. It's worked out once for each title, as a small picture that's
// then only stretched, so scrolling over it costs nothing.
import SwiftUI

enum Glow {
    /// The size it's worked out at, and the size it's kept at.
    private static let small = (width: 64, height: 40), kept = (width: 360, height: 225)
    /// How light it may get, of 1: white words pass over it as the page scrolls.
    static let brightest = 0.5

    static func make(_ picture: CGImage) -> CGImage? {
        let (width, height) = small
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        let drawn = bytes.withUnsafeMutableBytes { bytes in
            guard let space = CGColorSpace(name: CGColorSpace.sRGB),
                  let context = CGContext(data: bytes.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                                          space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            context.interpolationQuality = .medium
            context.draw(picture, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        guard drawn else { return nil }
        var colours = [[Float]](repeating: [Float](repeating: 0, count: width * height), count: 3)
        for at in 0..<width * height { for part in 0..<3 { colours[part][at] = Float(bytes[at * 4 + part]) / 255 } }
        for part in 0..<3 { for _ in 0..<3 { colours[part] = softened(colours[part], width, height, by: 5) } }
        // Fuller colours, and no lighter than the words over them allow.
        var lightest: Float = 0
        for at in 0..<width * height {
            let light = 0.2126 * colours[0][at] + 0.7152 * colours[1][at] + 0.0722 * colours[2][at]
            for part in 0..<3 { colours[part][at] = min(max(light + (colours[part][at] - light) * 1.5, 0), 1) }
            // (Yellow this dark looks olive: it goes towards amber.)
            let (red, green, blue) = (colours[0][at], colours[1][at], colours[2][at])
            if red > blue, green > blue { colours[1][at] = green - min(green - blue, red - blue) * 0.24 }
            lightest = max(lightest, 0.2126 * colours[0][at] + 0.7152 * colours[1][at] + 0.0722 * colours[2][at])
        }
        let dimmed = min(1, Float(brightest) / max(lightest, 0.001))
        // Stretched, with a grain too fine to see: without it so slow a fade shows as steps.
        let (wide, high) = kept
        var random = SystemRandomNumberGenerator()
        var out = [UInt8](repeating: 0, count: wide * high * 4)
        for y in 0..<high {
            let down = (Float(y) + 0.5) / Float(high), fromTop = Float(height) * down - 0.5
            let row = min(max(Int(fromTop), 0), height - 2), v = min(max(fromTop - Float(row), 0), 1)
            let left = 1 - min(max((down - 0.1) / 0.68, 0), 1), alpha = left * left * (3 - 2 * left)
            for x in 0..<wide {
                let across = Float(width) * (Float(x) + 0.5) / Float(wide) - 0.5
                let column = min(max(Int(across), 0), width - 2), u = min(max(across - Float(column), 0), 1)
                let grain = Float(Int.random(in: -128...127, using: &random)) / 100
                let at = row * width + column, to = (y * wide + x) * 4
                for part in 0..<3 {
                    let c = colours[part]
                    let top = c[at] * (1 - u) + c[at + 1] * u, foot = c[at + width] * (1 - u) + c[at + width + 1] * u
                    out[to + part] = UInt8(min(max((top * (1 - v) + foot * v) * dimmed * alpha * 255 + 0.5 + grain, 0), alpha * 255))
                }
                out[to + 3] = UInt8(alpha * 255)
            }
        }
        return out.withUnsafeMutableBytes { bytes in
            CGColorSpace(name: CGColorSpace.sRGB).flatMap {
                CGContext(data: bytes.baseAddress, width: wide, height: high, bitsPerComponent: 8, bytesPerRow: wide * 4,
                          space: $0, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)?.makeImage()
            }
        }
    }

    /// Each point becomes the middle of its neighbours, across and down.
    private static func softened(_ values: [Float], _ width: Int, _ height: Int, by reach: Int) -> [Float] {
        var across = values, both = values
        let share = 1 / Float(reach * 2 + 1)
        for y in 0..<height {
            for x in 0..<width {
                var sum: Float = 0
                for near in -reach...reach { sum += values[y * width + min(max(x + near, 0), width - 1)] }
                across[y * width + x] = sum * share
            }
        }
        for y in 0..<height {
            for x in 0..<width {
                var sum: Float = 0
                for near in -reach...reach { sum += across[min(max(y + near, 0), height - 1) * width + x] }
                both[y * width + x] = sum * share
            }
        }
        return both
    }
}

/// The light around an opened card (LivePosters.swift), in whatever colour it's given: soft from the card's edge out,
/// and with a grain like Home's. (A blur drawn by macOS shows as fine stripes when it's this wide and this dark.)
@MainActor
enum Halo {
    /// How far it reaches past the card.
    static let reach: CGFloat = 120

    static let image: NSImage = {
        let width = 680, height = 660, reach = Float(Self.reach), corner: Float = 26
        var random = SystemRandomNumberGenerator()
        var out = [UInt8](repeating: 0, count: width * height * 4)
        for y in 0..<height {
            for x in 0..<width {
                // How far this point is from the card's edge.
                let across = abs(Float(x) + 0.5 - Float(width) / 2) - (Float(width) / 2 - reach - corner), down = abs(Float(y) + 0.5 - Float(height) / 2) - (Float(height) / 2 - reach - corner)
                let away = (max(across, 0) * max(across, 0) + max(down, 0) * max(down, 0)).squareRoot() - corner
                let near = min(max(1 - away / reach, 0), 1), light = near * near * near
                guard light > 0 else { continue }
                out[(y * width + x) * 4 + 3] = UInt8(min(max(light * 250 + Float(Int.random(in: -128...127, using: &random)) / 45, 0), 255))
            }
        }
        let made = out.withUnsafeMutableBytes { bytes in
            CGColorSpace(name: CGColorSpace.sRGB).flatMap {
                CGContext(data: bytes.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                          space: $0, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)?.makeImage()
            }
        }
        return made.map { NSImage(cgImage: $0, size: NSSize(width: width, height: height)) } ?? NSImage()
    }()
}

/// How far Home is scrolled, 0 at its top to 1: only its light looks at it.
@MainActor @Observable
final class HomeScroll { var depth = 0.0 }

/// Behind Home, and fainter behind Films and Shows: still while the page moves over it; it steps back as the banner scrolls away.
struct HomeGlow: View {
    let model: LibraryModel
    let entry: LibraryEntry?
    let scroll: HomeScroll
    /// At the page's top.
    let strength: Double
    @Environment(\.colorSchemeContrast) private var contrast
    @State private var light: NSImage?

    init(model: LibraryModel, entry: LibraryEntry?, scroll: HomeScroll, strength: Double = 0.72) {
        (self.model, self.entry, self.scroll, self.strength) = (model, entry, scroll, strength)
        _light = State(initialValue: entry.flatMap(model.pictures.cachedGlow))
    }

    var body: some View {
        ZStack {
            Color.clear
            if let light, contrast != .increased { Image(nsImage: light).resizable().interpolation(.high).id(ObjectIdentifier(light)).transition(.opacity) }
        }
        .opacity(strength * (1 - 0.58 * scroll.depth))
        .animation(.easeOut(duration: 0.2), value: scroll.depth)
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .task(id: entry.map { "\($0.id)|\(Backdrop.art(for: $0).source?.path ?? "")" }) {
            var found: NSImage?
            if let entry { found = await model.pictures.glow(of: entry) }
            if !Task.isCancelled, found !== light { withAnimation(.easeInOut(duration: 0.8)) { light = found } }
        }
    }
}
