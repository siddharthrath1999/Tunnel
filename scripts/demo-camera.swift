// The camera and the pointer of the website's demos (scripts/make-demos.sh): takes pictures the app drew or that
// were filmed off its window, moves closer to what matters, dims the rest, and draws a pointer that glides there
// and clicks. Tunnel itself is never drawn here, only shown.
//
//   demo-camera <demo.json> <out width> <out height> > raw pictures (RGBA), for ffmpeg
//
// The JSON (times in seconds, places in points of the source, which is `points` wide):
//   frames    a folder of frame-0000.jpg on, or raw RGBA pictures on stdin if it's missing (with width and height)
//   fps, points, length
//   time      [[t, source second], …]: what's shown when, straight lines between (left out: as it was)
//   camera    [[t, x, y, closeness], …]: 1 shows the whole width; it eases from one to the next
//   focus     [[from, to, x, y, width, height, corner, dimming], …]: everything around it goes darker
//   pointer   [[t, x, y], …]: it rests at each and glides on in time for the next; [[t, x, y, glide], …] sets how long,
//             and a 1 after that keeps to the app's own pace, for a pointer the app followed
//   clicks    [t, …]
//   keys      [[t, "W", x, y], …]: a key pressed on the keyboard, as places in the finished picture (0 to 1)
//   size      how big the pointer is (1 for a small film, less for one shown large)
//   dip       [[t, seconds], …]: the picture comes up from black after a jump
import AppKit

let args = CommandLine.arguments
guard args.count == 4, let data = FileManager.default.contents(atPath: args[1]),
      let demo = try JSONSerialization.jsonObject(with: data) as? [String: Any], let outW = Int(args[2]), let outH = Int(args[3])
else { FileHandle.standardError.write(Data("demo-camera <demo.json> <width> <height>\n".utf8)); exit(2) }

func numbers(_ key: String) -> [[Double]] { (demo[key] as? [[Any]] ?? []).map { $0.map { ($0 as? NSNumber)?.doubleValue ?? 0 } } }
func number(_ key: String, _ otherwise: Double) -> Double { (demo[key] as? NSNumber)?.doubleValue ?? otherwise }
let fps = number("fps", 30), points = number("points", 1280), length = number("length", 8)
let time = numbers("time"), camera = numbers("camera"), focus = numbers("focus"), pointer = numbers("pointer"), dips = numbers("dip")
let clicks = (demo["clicks"] as? [NSNumber] ?? []).map(\.doubleValue)
let keys = (demo["keys"] as? [[Any]] ?? []).map { (t: ($0[0] as! NSNumber).doubleValue, name: $0[1] as! String, x: ($0[2] as! NSNumber).doubleValue, y: ($0[3] as! NSNumber).doubleValue) }
let space = CGColorSpace(name: CGColorSpace.sRGB)!

/// Slow to start, slow to stop.
func ease(_ x: Double) -> Double { let t = min(max(x, 0), 1); return t * t * t * (t * (t * 6 - 15) + 10) }
func ramp(_ t: Double, _ a: Double, _ b: Double) -> Double { b > a ? ease((t - a) / (b - a)) : (t >= b ? 1 : 0) }
func mix(_ a: Double, _ b: Double, _ k: Double) -> Double { a + (b - a) * k }

// MARK: The pictures

var width = Int(number("width", 0)), height = Int(number("height", 0)), stdinIndex = -1
var held: CGImage?
func picture(at second: Double) -> CGImage {
    let index = max(0, Int((second * fps).rounded()))
    if let folder = demo["frames"] as? String {
        var i = index
        while i >= 0 {
            if let provider = CGDataProvider(filename: folder + String(format: "/frame-%04d.jpg", i)),
               let image = CGImage(jpegDataProviderSource: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent) { return image }
            i -= 1 // (past the end the last one stays)
        }
        fatalError("no pictures in \(folder)")
    }
    let size = width * height * 4
    while stdinIndex < index { // one after another
        var bytes = Data(); bytes.reserveCapacity(size)
        while bytes.count < size { guard let more = try? FileHandle.standardInput.read(upToCount: size - bytes.count), !more.isEmpty else { break }; bytes.append(more) }
        guard bytes.count == size else { break }
        held = CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4, space: space,
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue), provider: CGDataProvider(data: bytes as CFData)!,
                       decode: nil, shouldInterpolate: true, intent: .defaultIntent)
        stdinIndex += 1
    }
    return held!
}

func source(_ t: Double) -> Double {
    guard let last = time.last else { return t }
    if t <= time[0][0] { return time[0][1] }
    for (a, b) in zip(time, time.dropFirst()) where t < b[0] { return mix(a[1], b[1], (t - a[0]) / (b[0] - a[0])) }
    return last[1] + t - last[0]
}

// MARK: The camera

func view(_ t: Double) -> (x: Double, y: Double, near: Double) {
    guard let first = camera.first, let last = camera.last else { return (points / 2, 0, 1) }
    if t <= first[0] { return (first[1], first[2], first[3]) }
    for (a, b) in zip(camera, camera.dropFirst()) where t < b[0] {
        let k = ease((t - a[0]) / (b[0] - a[0]))
        // Nearness grows evenly to the eye, and the place moves with it, so what it goes to never slides about.
        let near = a[3] * pow(b[3] / a[3], k), shift = abs(b[3] - a[3]) < 0.001 ? k : (1 / a[3] - 1 / near) / (1 / a[3] - 1 / b[3])
        return (mix(a[1], b[1], shift), mix(a[2], b[2], shift), near)
    }
    return (last[1], last[2], last[3])
}

// MARK: The pointer

/// Where it is, how fast (points a second), and how visible.
func hand(_ t: Double) -> (at: CGPoint, visible: Double)? {
    guard let first = pointer.first, let last = pointer.last, t >= first[0] - 0.35, t <= last[0] + 0.5 else { return nil }
    let visible = ramp(t, first[0] - 0.35, first[0]) * (1 - ramp(t, last[0] + 0.05, last[0] + 0.45))
    if t <= first[0] { return (CGPoint(x: first[1], y: first[2]), visible) }
    for (a, b) in zip(pointer, pointer.dropFirst()) where t < b[0] {
        let far = hypot(b[1] - a[1], b[2] - a[2])
        let glide = min(b.count > 3 ? b[3] : min(1.15, 0.45 + far / 900), b[0] - a[0])
        let way = min(max((t - (b[0] - glide)) / glide, 0), 1)
        let k = b.count > 4 ? way * way * (3 - 2 * way) : ease(way) // (the app's own way of easing, to stay on what it drew)
        let bow = sin(.pi * k) * far * (b.count > 3 ? 0 : 0.07) // a hand moves in a slight curve
        let (nx, ny) = far > 0 ? (-(b[2] - a[2]) / far, (b[1] - a[1]) / far) : (0, 0)
        return (CGPoint(x: mix(a[1], b[1], k) + nx * bow, y: mix(a[2], b[2], k) + ny * bow), visible)
    }
    return (CGPoint(x: last[1], y: last[2]), visible)
}

/// An arrow with soft corners, its tip at 0,0, about 21 by 25 (y goes down).
let arrow: CGPath = {
    let p = CGMutablePath()
    let points = [CGPoint(x: 0, y: 0), CGPoint(x: 6.6, y: 23.4), CGPoint(x: 11.2, y: 13.9), CGPoint(x: 21, y: 10.4)]
    let radius = [1.9, 1.7, 1.5, 1.7]
    p.move(to: CGPoint(x: (points[3].x + points[0].x) / 2, y: (points[3].y + points[0].y) / 2))
    for i in 0..<4 { p.addArc(tangent1End: points[i], tangent2End: points[(i + 1) % 4], radius: radius[i]) }
    p.closeSubpath()
    return p
}()

// MARK: One finished picture

let context = CGContext(data: nil, width: outW, height: outH, bitsPerComponent: 8, bytesPerRow: outW * 4, space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
context.interpolationQuality = .high
let unit = Double(outW) / 900 // so that the pointer and the keys have the same size in films of every size
let pointerSize = number("size", 1)

func draw(_ t: Double) {
    let image = picture(at: source(t)), size = (w: Double(outW), h: Double(outH))
    let tall = points * Double(image.height) / Double(image.width)
    var (x, y, near) = view(t)
    let scale = size.w / points * near, seen = (w: size.w / scale, h: size.h / scale)
    x = min(max(x, seen.w / 2), points - seen.w / 2); y = min(max(y, seen.h / 2), tall - seen.h / 2)
    func place(_ px: Double, _ py: Double) -> CGPoint { CGPoint(x: (px - x) * scale + size.w / 2, y: (py - y) * scale + size.h / 2) }

    context.saveGState()
    context.setFillColor(CGColor(gray: 0, alpha: 1)); context.fill([CGRect(x: 0, y: 0, width: size.w, height: size.h)])
    context.translateBy(x: 0, y: size.h); context.scaleBy(x: 1, y: -1) // y goes down, as the app counts
    // The picture (upright again within its own box)
    let corner = place(0, 0)
    context.saveGState()
    context.translateBy(x: corner.x, y: corner.y + tall * scale); context.scaleBy(x: 1, y: -1)
    context.draw(image, in: CGRect(x: 0, y: 0, width: points * scale, height: tall * scale))
    context.restoreGState()

    for f in focus where t > f[0] && t < f[1] { // the rest goes darker, softly around the edge
        let k = ramp(t, f[0], f[0] + 0.7) * (1 - ramp(t, f[1] - 0.45, f[1]))
        let from = place(f[2], f[3]), box = CGRect(x: from.x, y: from.y, width: f[4] * scale, height: f[5] * scale)
        context.beginTransparencyLayer(auxiliaryInfo: nil)
        context.setFillColor(CGColor(srgbRed: 0.03, green: 0.02, blue: 0.03, alpha: f[7] * k)); context.fill([CGRect(x: 0, y: 0, width: size.w, height: size.h)])
        context.setBlendMode(.destinationOut)
        let away = 4 * size.w // only its shadow falls into the picture (shadows go by the finished picture, where y goes up)
        context.setShadow(offset: CGSize(width: away, height: 0), blur: 26 * unit, color: CGColor(gray: 0, alpha: 1))
        context.setFillColor(CGColor(gray: 0, alpha: 1))
        context.addPath(CGPath(roundedRect: box.offsetBy(dx: -away, dy: 0), cornerWidth: min(f[6] * scale, box.width / 2, box.height / 2), cornerHeight: min(f[6] * scale, box.width / 2, box.height / 2), transform: nil))
        context.fillPath()
        context.endTransparencyLayer()
    }
    for d in dips where t >= d[0] && t < d[0] + d[1] {
        context.setFillColor(CGColor(gray: 0, alpha: 0.85 * (1 - ramp(t, d[0], d[0] + d[1])))); context.fill([CGRect(x: 0, y: 0, width: size.w, height: size.h)])
    }

    for key in keys where t > key.t - 0.75 && t < key.t + 1.1 { // a key of the keyboard, going down
        let shown = ramp(t, key.t - 0.75, key.t - 0.4) * (1 - ramp(t, key.t + 0.65, key.t + 1.1))
        let down = ramp(t, key.t - 0.12, key.t) * (1 - ramp(t, key.t + 0.12, key.t + 0.32))
        let side = 62 * unit, font = NSFont.systemFont(ofSize: (key.name.count > 1 ? 17 : 27) * unit, weight: .medium)
        let label = NSAttributedString(string: key.name, attributes: [.font: font, .foregroundColor: NSColor(white: 0.12, alpha: 1)]), text = label.size()
        let wide = key.name == "space" ? 250 * unit : max(side, text.width + 40 * unit)
        let box = CGRect(x: key.x * size.w - wide / 2, y: key.y * size.h - side / 2 + 4 * unit * down, width: wide, height: side)
        context.saveGState(); context.setAlpha(shown)
        context.beginTransparencyLayer(auxiliaryInfo: nil)
        context.setShadow(offset: CGSize(width: 0, height: -(9 - 7 * down) * unit), blur: (20 - 10 * down) * unit, color: CGColor(gray: 0, alpha: 0.55))
        context.setFillColor(CGColor(srgbRed: 0.72, green: 0.69, blue: 0.64, alpha: 1)) // its side
        context.addPath(CGPath(roundedRect: box.offsetBy(dx: 0, dy: 5 * unit * (1 - down)), cornerWidth: 14 * unit, cornerHeight: 14 * unit, transform: nil)); context.fillPath()
        context.setShadow(offset: .zero, blur: 0, color: nil)
        context.setFillColor(CGColor(srgbRed: 0.975 - 0.05 * down, green: 0.955 - 0.05 * down, blue: 0.92 - 0.05 * down, alpha: 1))
        context.addPath(CGPath(roundedRect: box, cornerWidth: 14 * unit, cornerHeight: 14 * unit, transform: nil)); context.fillPath()
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: true)
        label.draw(at: CGPoint(x: box.midX - text.width / 2, y: box.midY - text.height / 2))
        NSGraphicsContext.restoreGraphicsState()
        context.endTransparencyLayer(); context.restoreGState()
    }

    if let (at, visible) = hand(t) {
        let tip = place(at.x, at.y)
        // A click: the arrow gives a little, and a soft ring opens.
        var press = 0.0
        for c in clicks {
            press = max(press, ramp(t, c - 0.13, c) * (1 - ramp(t, c + 0.05, c + 0.28)))
            if t > c, t < c + 0.62 {
                let k = (t - c) / 0.62, out = 1 - pow(1 - k, 3), r = (6 + 30 * out) * pointerSize * unit
                context.setStrokeColor(CGColor(srgbRed: 1, green: 0.8, blue: 0.5, alpha: 0.85 * (1 - k) * visible)); context.setLineWidth((3.4 - 2.2 * k) * unit)
                context.strokeEllipse(in: CGRect(x: tip.x - r, y: tip.y - r, width: 2 * r, height: 2 * r))
                context.setFillColor(CGColor(srgbRed: 1, green: 0.8, blue: 0.5, alpha: 0.2 * (1 - k) * visible))
                context.fillEllipse(in: CGRect(x: tip.x - r, y: tip.y - r, width: 2 * r, height: 2 * r))
            }
        }
        // It leans a little into its way.
        let before = hand(t - 0.05)?.at ?? at, after = hand(t + 0.05)?.at ?? at
        let speed = Double(after.x - before.x) / 0.1 * scale / unit, lean = max(-0.2, min(0.2, speed / 5200))
        context.saveGState()
        context.translateBy(x: tip.x, y: tip.y); context.rotate(by: lean)
        let big = 1.7 * pointerSize * unit * (1 - 0.14 * press); context.scaleBy(x: big, y: big)
        context.setAlpha(visible); context.beginTransparencyLayer(auxiliaryInfo: nil)
        context.setShadow(offset: CGSize(width: 0, height: -4 * unit), blur: 9 * unit, color: CGColor(gray: 0, alpha: 0.5))
        context.setLineJoin(.round); context.setLineWidth(4.2)
        context.setStrokeColor(CGColor(gray: 1, alpha: 1)); context.addPath(arrow); context.strokePath()
        context.setShadow(offset: .zero, blur: 0, color: nil)
        context.setFillColor(CGColor(srgbRed: 0.075, green: 0.065, blue: 0.065, alpha: 1)); context.addPath(arrow); context.fillPath()
        context.endTransparencyLayer()
        context.restoreGState()
    }
    context.restoreGState()
}

for i in 0..<Int((length * fps).rounded()) {
    autoreleasepool {
        draw(Double(i) / fps)
        FileHandle.standardOutput.write(Data(bytes: context.data!, count: outW * outH * 4))
    }
}
