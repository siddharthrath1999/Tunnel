// shape <in.f32> <channels> <mask, hex> <off|medium|high> <night 0|1> <out.f32>: raw interleaved 48 kHz floats in and out,
// the delay taken off again, and a line saying what was done.
import Foundation
let a = CommandLine.arguments
let n = Int(a[2])!, data = try! Data(contentsOf: URL(fileURLWithPath: a[1]))
var x = data.withUnsafeBytes { Array($0.bindMemory(to: Float.self)) }
let frames = x.count / n
let shaper = SoundShaper(channels: .init(count: n, mask: UInt64(a[3], radix: 16)!), rate: 48000, dialogue: .init(rawValue: a[4])!, night: a[5] == "1")
var y = [Float](repeating: 0, count: x.count), b = Array(repeating: [Float](repeating: 0, count: shaper.block), count: n)
let began = Date()
var at = 0
while at < frames + shaper.delay {
    for i in 0..<shaper.block { for c in 0..<n { b[c][i] = at + i < frames ? x[(at + i) * n + c] : 0 } }
    shaper.process(&b)
    for i in 0..<shaper.block {
        let to = at + i - shaper.delay
        if to >= 0, to < frames { for c in 0..<n { y[to * n + c] = b[c][i] } }
    }
    at += shaper.block
}
let took = Date().timeIntervalSince(began)
y.withUnsafeBytes { try! Data($0).write(to: URL(fileURLWithPath: a[6])) }
func mean(_ v: [Float]) -> Float { v.isEmpty ? 0 : v.reduce(0, +) / Float(v.count) }
print(String(format: "%@ night %@: %.1f%% of a core, %.0f ms late; the rest held back %.1f dB on average, %.1f at most; voices up %.1f at most; night %+.1f to %+.1f dB",
             a[4], a[5], took / (Double(frames) / 48000) * 100, Double(shaper.delay) / 48, mean(shaper.trace.map(\.rest)), shaper.trace.map(\.rest).min()!,
             shaper.trace.map(\.voice).max()!, shaper.trace.map(\.night).min()!, shaper.trace.map(\.night).max()!))
if let file = ProcessInfo.processInfo.environment["TRACE"] { // what was done, every 5 ms
    try! shaper.trace.map { String(format: "%.1f %.1f %.1f", $0.rest, $0.voice, $0.night) }.joined(separator: "\n").write(toFile: file, atomically: true, encoding: .utf8)
}
