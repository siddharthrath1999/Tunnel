// Draws the website's opening picture: a tunnel whose walls are scenes from Blender Studio's open films, with a
// warm light at its end. Every pixel follows a line of sight to the wall it meets, so the same program makes the
// still picture and the slowly drifting film of it.
//   swiftc -O scripts/tunnel-art.swift -o build/home/tunnel-art
//   tunnel-art <scenes folder> <width> <height> <centre x> <centre y> <lens> still <out.png> [how far in]
//   tunnel-art <scenes folder> <width> <height> <centre x> <centre y> <lens> film <pictures> <how far in> | ffmpeg -f rawvideo …
// With TUNNEL_END=1.7 the tunnel ends that far in, in an arch of light (the picture round the last Download button).
import AppKit
import simd

typealias V = SIMD3<Float>

/// A scene, with smaller and smaller copies of itself for the far end of the tunnel.
struct Scene {
    var levels: [(w: Int, h: Int, px: [V])] = []

    init(_ url: URL) {
        let image = NSImage(contentsOf: url)!.cgImage(forProposedRect: nil, context: nil, hints: nil)!
        let w = 1024, h = 512
        var bytes = [UInt8](repeating: 0, count: w * h * 4)
        let context = CGContext(data: &bytes, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        context.interpolationQuality = .high
        let scale = max(CGFloat(w) / CGFloat(image.width), CGFloat(h) / CGFloat(image.height))
        let size = CGSize(width: CGFloat(image.width) * scale, height: CGFloat(image.height) * scale)
        context.draw(image, in: CGRect(x: (CGFloat(w) - size.width) / 2, y: (CGFloat(h) - size.height) / 2, width: size.width, height: size.height))
        var px = [V](repeating: .zero, count: w * h)
        for i in 0..<(w * h) {
            let c = V(Float(bytes[i * 4]), Float(bytes[i * 4 + 1]), Float(bytes[i * 4 + 2])) / 255
            px[i] = c * c // near enough to light itself, so averages look right
        }
        levels.append((w, h, px))
        while let last = levels.last, last.h > 4 {
            let nw = last.w / 2, nh = last.h / 2
            var small = [V](repeating: .zero, count: nw * nh)
            for y in 0..<nh { for x in 0..<nw {
                small[y * nw + x] = (last.px[2 * y * last.w + 2 * x] + last.px[2 * y * last.w + 2 * x + 1]
                    + last.px[(2 * y + 1) * last.w + 2 * x] + last.px[(2 * y + 1) * last.w + 2 * x + 1]) / 4
            } }
            levels.append((nw, nh, small))
        }
    }

    @inline(__always) func at(_ u: Float, _ v: Float, _ level: Float) -> V {
        let l = min(max(level, 0), Float(levels.count - 1)), i = Int(l), t = l - Float(i)
        let a = smooth(u, v, i)
        return t < 0.02 || i + 1 >= levels.count ? a : a * (1 - t) + smooth(u, v, i + 1) * t
    }

    @inline(__always) private func smooth(_ u: Float, _ v: Float, _ i: Int) -> V {
        levels[i].px.withUnsafeBufferPointer { px in
            let w = levels[i].w, h = levels[i].h
            let x = min(max(u * Float(w) - 0.5, 0), Float(w) - 1.001), y = min(max(v * Float(h) - 0.5, 0), Float(h) - 1.001)
            let x0 = Int(x), y0 = Int(y), fx = x - Float(x0), fy = y - Float(y0)
            let x1 = min(x0 + 1, w - 1), y1 = min(y0 + 1, h - 1)
            let top = px[y0 * w + x0] * (1 - fx) + px[y0 * w + x1] * fx
            let low = px[y1 * w + x0] * (1 - fx) + px[y1 * w + x1] * fx
            return top * (1 - fy) + low * fy
        }
    }
}

let args = CommandLine.arguments
let files = try FileManager.default.contentsOfDirectory(at: URL(fileURLWithPath: args[1]), includingPropertiesForKeys: nil)
    .filter { $0.pathExtension == "jpg" }.sorted { $0.lastPathComponent < $1.lastPathComponent }
let scenes = files.map { Scene($0) }
let W = Int(args[2])!, H = Int(args[3])!
let cx = Float(args[4])!, cy = Float(args[5])!, lens = Float(args[6])!

// The tunnel: walls that stand up from the floor, then half a circle over them. One unit is half its width.
let floorY: Float = -0.62, spring: Float = 0.12
let wall = spring - floorY, half = wall + .pi / 2
let rows = 3                                        // rows of scenes up each side, and one more over the arch
let gap: Float = 0.03, tall: Float = 0.475
let long = (tall - gap) * 2 + gap
let above = half - Float(rows) * tall               // what's left for the arch, on each side
let deepAbove = (above - gap) / 2 + gap
let along = 5
let round = Float(along) * long                     // how far it goes before it repeats
let alongAbove = Int((round / deepAbove).rounded()) // the arch keeps the same round, so the film has no seam
let stepAbove = round / Float(alongAbove)
let shift: [Float] = [0.0, 0.46, 0.18, 0.0, 0.7, 0.24, 0.88, 0.5].map { $0 * long }
let lamp = V(1.0, 0.44, 0.075)
let end = Float(ProcessInfo.processInfo.environment["TUNNEL_END"] ?? "") ?? .infinity

/// What's on the wall `z` in and `s` up from the floor, on the left (`side` 0) or right.
@inline(__always) func onWall(_ z: Float, _ s: Float, _ side: Int, _ go: Float, _ pixel: Float) -> V {
    let row = min(Int(s / tall), rows), over = row == rows
    let line = side * (rows + 1) + row
    let deep = z + go + shift[line]
    let step = over ? stepAbove : long, high = over ? above : tall
    let n = Int((deep / step).rounded(.down)), a = deep - Float(n) * step, b = s - Float(row) * tall
    // Inside its frame, with small round corners?
    let hw = (step - gap) / 2, hh = (high - gap) / 2, r: Float = 0.02
    let qx = abs(a - step / 2) - hw + r, qy = abs(b - high / 2) - hh + r
    let edge = (max(qx, 0) * max(qx, 0) + max(qy, 0) * max(qy, 0)).squareRoot() + min(max(qx, qy), 0) - r
    let base = V(0.0014, 0.0011, 0.0014)
    if edge > 0 { return base }
    let into = (a - gap / 2) / (step - gap), up = (b - gap / 2) / (high - gap)
    let many = over ? alongAbove : along
    let place = ((n % many) + many) % many
    // Every place has a scene of its own, and its neighbours come from other films.
    let slot = over ? along * rows * 2 + side * alongAbove + place : (side * rows + row) * along + place
    let which = slot * 13 % scenes.count
    let size = pixel * z / lens * 1024 / (over ? above - gap : long - gap) // scene pixels under one of ours
    let count = min(max(Int(max(z, 0.5)), 1), 6)
    let level = log2(max(size, 1))
    var sum = V.zero
    for k in 0..<count {
        let off = (Float(k) - Float(count - 1) / 2) * size * max(z, 0.5) / Float(count)
        if over { sum += scenes[which].at(side == 0 ? up : 1 - up, into + off / 512, level) }
        else { sum += scenes[which].at((side == 0 ? into : 1 - into) + off / 1024, 1 - up, level) }
    }
    return sum / Float(count) + base
}

/// The line of sight through a point of the picture.
@inline(__always) func look(_ px: Float, _ py: Float, _ go: Float) -> V {
    let dx = (px - cx) / lens, dy = (cy - py) / lens
    let ax = max(abs(dx), 1e-5)
    let side = dx < 0 ? 0 : 1
    func reach(_ ax: Float, _ dy: Float, _ oy: Float) -> (z: Float, s: Float) {
        // The wall, or the arch above it.
        let tw = 1 / ax, yw = oy + dy * tw
        if yw <= spring { return (tw, max(yw - floorY, 0)) }
        let oc = oy - spring, a = ax * ax + dy * dy, b = 2 * oc * dy, c = oc * oc - 1
        let t = (-b + (b * b - 4 * a * c).squareRoot()) / (2 * a)
        let angle = atan2(oy + dy * t - spring, ax * t)
        return (t, wall + min(max(angle, 0), .pi / 2 - 0.0001))
    }
    /// Near scenes are lit, far ones sink into the dark.
    func dim(_ z: Float) -> Float { exp(-pow(max(z - 0.7, 0) / 1.3, 1.6)) * 0.9 }
    /// The day outside, where the tunnel ends: warm paper, brightest low down, as in Tunnel's own mark.
    func day(_ x: Float, _ y: Float) -> V {
        let low = exp(-(x * x * 0.9 + (y + 0.35) * (y + 0.35) * 0.7))
        return V(0.83, 0.70, 0.50) + V(0.15, 0.17, 0.20) * low
    }
    /// How much of it falls on what's `z` in.
    func spill(_ z: Float) -> Float { end.isFinite ? 0.016 / ((end - z) * (end - z) + 0.03) * exp(-(end - z) * 2.2) : 0 }
    var colour: V
    let floorAt = dy < 0 ? floorY / dy : Float.infinity
    let hit = reach(ax, dy, 0)
    if floorAt < hit.z {
        // A polished floor: a soft, dark picture of the walls.
        if floorAt > end { return day(dx * end, dy * end) }
        colour = .zero
        for k in 0..<5 {
            let rough = 1 + (Float(k) - 2) * 0.05
            let r = reach(ax, -dy * rough, floorY + 0.0001 - (-dy * rough) * floorAt)
            if max(r.z, floorAt) > end { colour += day(dx * end, 0.1) * 0.9; continue }
            if r.z.isFinite { colour += onWall(max(r.z, floorAt), r.s, side, go, 2) * dim(max(r.z, floorAt)) }
        }
        let grazing = 0.1 + 0.3 * min(floorAt / 5, 1)
        colour = colour / 5 * grazing
        let across: Float = dx * 4.2, off: Float = max(3.4 - floorAt, 0) / 1.5
        let shine: Float = 0.05 * exp(-across * across) * exp(-off * off)
        colour += end.isFinite ? V(1.0, 0.72, 0.42) * spill(floorAt) * 0.5 : lamp * shine
    } else {
        if hit.z > end { return day(dx * end, dy * end) }
        colour = onWall(hit.z, hit.s, side, go, 1) * (end.isFinite ? 0.42 : dim(hit.z)) + V(1.0, 0.66, 0.34) * spill(hit.z)
    }
    if end.isFinite { return colour }
    // The light at the end.
    let r2 = dx * dx * 1.0 + dy * dy * 1.5
    let near: Float = 0.5 * exp(-r2 / 0.006), wide: Float = 0.085 * exp(-r2 / 0.05), far: Float = 0.012 * exp(-r2 / 0.4)
    colour += lamp * (near + wide + far)
    return colour
}

func draw(_ go: Float, _ fine: Int, into bytes: UnsafeMutablePointer<UInt8>) {
    DispatchQueue.concurrentPerform(iterations: H) { y in
        var seed = UInt32(truncatingIfNeeded: y &* 7919 &+ 17)
        for x in 0..<W {
            var c = V.zero
            for j in 0..<fine { for i in 0..<fine {
                c += look(Float(x) + (Float(i) + 0.5) / Float(fine), Float(y) + (Float(j) + 0.5) / Float(fine), go)
            } }
            c /= Float(fine * fine)
            seed = seed &* 1664525 &+ 1013904223
            let grain = (Float(seed >> 16) / 65535 - 0.5) / 160
            let out = simd_clamp(V(c.x.squareRoot(), c.y.squareRoot(), c.z.squareRoot()) + grain + V(0.012, 0.008, 0.012), .zero, .one) * 255
            let i = (y * W + x) * 4
            bytes[i] = UInt8(out.x); bytes[i + 1] = UInt8(out.y); bytes[i + 2] = UInt8(out.z); bytes[i + 3] = 255
        }
    }
}

let bytes = UnsafeMutablePointer<UInt8>.allocate(capacity: W * H * 4)
if args[7] == "still" {
    draw(args.count > 9 ? Float(args[9])! : 0, 3, into: bytes)
    let context = CGContext(data: bytes, width: W, height: H, bitsPerComponent: 8, bytesPerRow: W * 4,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
    let png = NSBitmapImageRep(cgImage: context.makeImage()!).representation(using: .png, properties: [:])!
    try png.write(to: URL(fileURLWithPath: args[8]))
} else {
    let count = Int(args[8])!
    for n in 0..<count {
        draw((args.count > 9 ? Float(args[9])! : 0) + round * Float(n) / Float(count), 2, into: bytes)
        FileHandle.standardOutput.write(Data(bytesNoCopy: bytes, count: W * H * 4, deallocator: .none))
    }
}
