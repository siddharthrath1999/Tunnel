// A title as its own posters write it, over a dark picture (decision D75): cut to its letters, and made
// white when it's drawn in black, which many are. One that would be hard to read is left out, and the
// title is written in words instead.
import AppKit
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

enum LogoArt {
    /// Reads and prepares one, off the main thread. `kept`: a copy for when the viewer's drive is away.
    static func read(_ source: URL, kept: URL?) async -> NSImage? {
        guard source.isFileURL else { // on a server: the same, but it's brought in whole
            if let kept, let picture = load(kept), ServerDrive.item(at: source).map({ ServerFiles.carries(kept, $0) }) ?? true { return NSImage(cgImage: picture, size: .zero) }
            guard let data = await ServerFiles.picture(source), let made = CGImageSourceCreateWithData(data as CFData, nil), let picture = decode(made).flatMap(prepare) else {
                return kept.flatMap(load).map { NSImage(cgImage: $0, size: .zero) }
            }
            if let kept {
                keep(picture, at: kept)
                if let item = ServerDrive.item(at: source) { ServerFiles.mark(kept, as: item) }
            }
            return NSImage(cgImage: picture, size: .zero)
        }
        if CloudFile.isAway(source.path) { // (the kept copy is as good; else it's brought in)
            if let kept, let picture = load(kept) { return NSImage(cgImage: picture, size: .zero) }
            guard await CloudFile.bring(source.path) else { return nil }
        }
        if let picture = load(source).flatMap(prepare) {
            if let kept, !FileManager.default.fileExists(atPath: kept.path) { keep(picture, at: kept) }
            return NSImage(cgImage: picture, size: .zero)
        }
        guard let kept, !FileManager.default.fileExists(atPath: source.path) else { return nil }
        return load(kept).map { NSImage(cgImage: $0, size: .zero) }
    }

    private static func keep(_ picture: CGImage, at kept: URL) {
        try? FileManager.default.createDirectory(at: kept.deletingLastPathComponent(), withIntermediateDirectories: true)
        if let file = CGImageDestinationCreateWithURL(kept as CFURL, UTType.png.identifier as CFString, 1, nil) {
            CGImageDestinationAddImage(file, picture, nil)
            CGImageDestinationFinalize(file)
        }
    }

    /// Whether artwork just fetched would do.
    static func isReadable(_ data: Data) -> Bool {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil), let picture = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return false }
        return prepare(picture) != nil
    }

    private static func load(_ url: URL) -> CGImage? {
        guard FileManager.default.fileExists(atPath: url.path), let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        return decode(source)
    }

    private static func decode(_ source: CGImageSource) -> CGImage? {
        CGImageSourceCreateThumbnailAtIndex(source, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: 1000,
                                                               kCGImageSourceShouldCacheImmediately: true] as CFDictionary)
    }

    static func prepare(_ picture: CGImage) -> CGImage? {
        let width = picture.width, height = picture.height
        guard width > 8, height > 8,
              let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue) else { return nil }
        context.draw(picture, in: CGRect(x: 0, y: 0, width: width, height: height))
        guard let data = context.data else { return nil }
        let pixels = data.bindMemory(to: UInt8.self, capacity: width * height * 4)
        var left = width, right = -1, top = height, bottom = -1
        var solid = 0, light = 0.0, colour = 0.0
        for y in 0..<height {
            for x in 0..<width {
                let p = pixels + (y * width + x) * 4, alpha = Int(p[3])
                guard alpha > 24 else { continue }
                (left, right, top, bottom) = (min(left, x), max(right, x), min(top, y), max(bottom, y))
                guard alpha > 128 else { continue }
                // (Colours are stored multiplied by how solid they are.)
                let r = Double(p[0]) / Double(alpha), g = Double(p[1]) / Double(alpha), b = Double(p[2]) / Double(alpha)
                solid += 1
                light += 0.2126 * r + 0.7152 * g + 0.0722 * b
                colour += max(r, g, b) - min(r, g, b)
            }
        }
        guard solid > 0, right > left, bottom > top else { return nil }
        // A picture with no see-through parts is a box, not a title.
        let box = (right - left + 1) * (bottom - top + 1)
        guard Double(solid) / Double(box) < 0.92 else { return nil }
        light /= Double(solid)
        colour /= Double(solid)
        if light < 0.32 {
            guard colour < 0.2 else { return nil } // dark and coloured: words are easier to read
            for i in 0..<(width * height) { // black letters turn white
                let p = pixels + i * 4
                (p[0], p[1], p[2]) = (p[3], p[3], p[3])
            }
        }
        // (The picture's rows run from the top, as `cropping` counts them.)
        return context.makeImage()?.cropping(to: CGRect(x: left, y: top, width: right - left + 1, height: bottom - top + 1))
    }
}
