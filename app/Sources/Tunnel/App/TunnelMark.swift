import SwiftUI

/// Tunnel's mark (decision D29): one hand-drawn line making three arches, a
/// tunnel getting deeper, with a warm light inside.
///
/// - `.draw`: the pen draws the line, then the light comes on (when Tunnel opens).
/// - `.breathe`: the line stays still and the light breathes (while something loads).
/// - `.still`: just the mark.
///
/// With Reduce Motion on, every mode shows the finished mark.
struct TunnelMark: View {
    enum Motion { case still, draw, breathe }
    var motion: Motion = .still

    @State private var drawn: CGFloat = 0
    @State private var lit = false
    @State private var breathing = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let ink = SVGPath.parse(TunnelMarkPaths.ink)
    private static let inkSmall = SVGPath.parse(TunnelMarkPaths.inkSmall)
    private static let pen = SVGPath.parse(TunnelMarkPaths.pen)

    var body: some View {
        GeometryReader { proxy in
            let side = min(proxy.size.width, proxy.size.height)
            let unit = side / 100
            let small = side <= 40
            let animated = !reduceMotion && motion != .still
            ZStack {
                light(unit: unit, small: small, animated: animated)
                UnitShape(path: small ? Self.inkSmall : Self.ink)
                    .fill(Color.markInk)
                    .mask {
                        if motion == .draw && animated {
                            UnitShape(path: Self.pen)
                                .trim(from: 0, to: drawn)
                                .stroke(.white, style: StrokeStyle(lineWidth: 8 * unit, lineCap: .round, lineJoin: .round))
                        } else {
                            Rectangle()
                        }
                    }
            }
            .frame(width: side, height: side)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .aspectRatio(1, contentMode: .fit)
        .onAppear(perform: start)
        .accessibilityHidden(true)
    }

    private func light(unit: CGFloat, small: Bool, animated: Bool) -> some View {
        let radius = (small ? 17 : 11) * unit
        let off = animated && motion == .draw && !lit
        let scale: CGFloat = off ? 0.3 : (motion == .breathe && animated ? (breathing ? 1.06 : 0.88) : 1)
        let opacity: Double = off ? 0 : (motion == .breathe && animated ? (breathing ? 1 : 0.5) : 1)
        return Circle()
            .fill(RadialGradient(stops: [.init(color: Color(red: 1, green: 0.957, blue: 0.867), location: 0),
                                         .init(color: Color.lamp.opacity(0.95), location: 0.38),
                                         .init(color: Color.lamp.opacity(0), location: 1)],
                                 center: .center, startRadius: 0, endRadius: radius))
            .frame(width: radius * 2, height: radius * 2)
            .scaleEffect(scale)
            .opacity(opacity)
            .position(x: 50 * unit, y: (small ? 74 : 71) * unit)
    }

    private func start() {
        guard !reduceMotion else { return }
        switch motion {
        case .still: break
        case .draw:
            drawn = 0; lit = false
            withAnimation(.timingCurve(0.45, 0.05, 0.3, 1, duration: 2.6)) { drawn = 1 }
            withAnimation(.spring(response: 0.6, dampingFraction: 0.5).delay(2.35)) { lit = true }
        case .breathe:
            withAnimation(.easeInOut(duration: 1.4).repeatForever(autoreverses: true)) { breathing = true }
        }
    }
}

extension Color {
    /// The mark's line: a warm cream.
    static let markInk = Color(red: 242 / 255, green: 232 / 255, blue: 216 / 255)
}

/// A path drawn in a 100 x 100 box, scaled to whatever frame it gets.
private struct UnitShape: Shape {
    let path: Path
    func path(in rect: CGRect) -> Path {
        path.applying(CGAffineTransform(translationX: rect.minX, y: rect.minY).scaledBy(x: rect.width / 100, y: rect.height / 100))
    }
}

/// Reads the absolute M, L, C, Q and Z commands of an SVG path, which is all the mark's lines use.
enum SVGPath {
    static func parse(_ d: String) -> Path {
        var tokens: [String] = []
        var number = ""
        func end() { if !number.isEmpty { tokens.append(number); number = "" } }
        for ch in d {
            if ch.isLetter { end(); tokens.append(String(ch)) }
            else if ch == " " || ch == "," || ch == "\n" { end() }
            else if ch == "-", !number.isEmpty { end(); number = "-" }
            else { number.append(ch) }
        }
        end()
        var path = Path()
        var i = 0
        var command = "M"
        func value() -> CGFloat { defer { i += 1 }; return CGFloat(Double(tokens[i]) ?? 0) }
        func point() -> CGPoint { let x = value(); return CGPoint(x: x, y: value()) }
        while i < tokens.count {
            if tokens[i].first!.isLetter { command = tokens[i]; i += 1; if command == "Z" { path.closeSubpath(); continue } }
            switch command {
            case "M": path.move(to: point()); command = "L"
            case "L": path.addLine(to: point())
            case "C": let c1 = point(), c2 = point(); path.addCurve(to: point(), control1: c1, control2: c2)
            case "Q": let c = point(); path.addQuadCurve(to: point(), control: c)
            default: i += 1
            }
        }
        return path
    }
}
