// Dialogue Boost and Night Mode, on decoded sound, a block at a time.
//
// Dialogue Boost: finds the voices (the centre speaker's sound in 5.1 and 7.1, Apple's voice
// separator in stereo), and holds everything else back only while somebody is speaking and only
// as far as it takes for the voices to stand clear of it. Where they already do, nothing changes.
//
// Night Mode: quiet talk comes up, bangs come down, and the deepest bass, which goes through
// walls, is taken back.
//
// Every channel stays where it was, so 5.1 stays 5.1.
import Foundation

final class SoundShaper {
    enum Dialogue: String { case off, medium, high }
    struct Channels { // where the channels are in the input, by their place
        let count: Int
        let centre: Int?
        let bass: Int?
        /// `mask`: which speakers there are, in bit order (0x3 stereo, 0x3F and 0x60F 5.1…).
        init(count: Int, mask: UInt64) {
            self.count = count
            func place(_ bit: UInt64) -> Int? { mask & bit == 0 ? nil : (mask & (bit - 1)).nonzeroBitCount }
            centre = count > 2 ? place(0x4) : nil
            bass = count > 2 ? place(0x8) : nil
        }
    }

    let channels: Channels
    let rate: Double
    let dialogue: Dialogue
    let night: Bool
    let block = 256 // the gains are worked out this often: 5 ms at 48 kHz
    /// How much later the sound comes out than it went in, in samples.
    private(set) var delay = 0

    // What the last blocks did, for looking at: how far the rest was held back, the voices lifted, and Night Mode's gain (dB).
    private(set) var trace: [(rest: Float, voice: Float, night: Float)] = []

    private let isolator: VoiceIsolator?
    private var late: [[Float]] // each channel, waiting for the voices to catch up
    private var lateAt = 0
    private var voices: [[Float]]
    private var voiceMeter, restMeter, wholeMeter: Meter
    private var restGain: Float = 0, voiceGain: Float = 0 // dB, now
    private var speaking: Float = 0
    private var hold = 0
    private var voiceLevel: Float = -80, restLevel: Float = -80
    // Night Mode
    private var usual: Float = -27, usualWeight: Float = 0
    private var fast: Float = -80, slow: Float = -80
    private var nightGain: Float = 0
    private var ahead: [[Float]] // a little more waiting, so a bang is seen coming
    private var aheadAt = 0
    private let aheadLength: Int
    private var shelf: [Shelf]
    private var limiter: Float = 0
    private var limiterHold = 0

    init(channels: Channels, rate: Double, dialogue: Dialogue, night: Bool) {
        self.channels = channels
        self.rate = rate
        self.dialogue = dialogue
        self.night = night
        isolator = dialogue == .off ? nil : VoiceIsolator(channels: 1, sampleRate: rate, model: .best, maxFrames: 256)
        let wait = isolator.map { Int(($0.latency * rate).rounded()) } ?? 0
        late = Array(repeating: Array(repeating: 0, count: max(wait, 1)), count: channels.count)
        voices = [Array(repeating: 0, count: 256)]
        aheadLength = Int(rate * 0.012)
        ahead = Array(repeating: Array(repeating: 0, count: aheadLength), count: channels.count)
        voiceMeter = Meter(rate); restMeter = Meter(rate); wholeMeter = Meter(rate)
        shelf = (0..<channels.count).map { _ in Shelf(rate: rate, at: 110, gain: -7) }
        delay = wait + aheadLength
    }

    /// One block of `block` samples a channel, changed where it is.
    func process(_ x: inout [[Float]]) {
        if let isolator {
            // In stereo, people speak in the middle: what both sides share, apart from what they don't.
            let stereo = channels.centre == nil && channels.count == 2
            if stereo { middleAndSides(&x, 0.5) }
            // The voices, and the untouched sound held back until they arrive.
            x[channels.centre ?? 0].withUnsafeBufferPointer { sound in
                voices[0].withUnsafeMutableBufferPointer { _ = isolator.process([sound.baseAddress!], into: [$0.baseAddress!], frames: block) }
            }
            let n = late[0].count
            for c in 0..<channels.count {
                for i in 0..<block {
                    let k = (lateAt + i) % n
                    (x[c][i], late[c][k]) = (late[c][k], x[c][i])
                }
            }
            lateAt = (lateAt + block) % n
            boost(&x)
            if stereo { middleAndSides(&x, 1) }
        }
        nightAndLimit(&x)
    }

    // MARK: Dialogue Boost

    private func boost(_ x: inout [[Float]]) {
        // How loud the voices are, and everything else, as ears hear them.
        let centre = channels.centre ?? 0
        let v = voiceMeter.power(voices[0])
        var r = restMeter.power(difference(x[centre], voices[0]), centre) // what else is in the centre
        for c in 0..<channels.count where c != centre && c != channels.bass { r += restMeter.power(x[c], c) }
        let dt = Float(Double(block) / rate)
        voiceLevel = follow(voiceLevel, decibels(v), up: 0.03, down: 0.35, dt)
        restLevel = follow(restLevel, decibels(r), up: 0.08, down: 0.35, dt)

        // Somebody is speaking when the voices are loud enough to be meant to be heard.
        let speech = voiceLevel > -50 && voiceLevel > restLevel - 22
        hold = speech ? Int(0.45 / dt) : max(0, hold - 1)
        speaking += ((hold > 0 ? 1 : 0) - speaking) * (1 - exp(-dt / (hold > 0 ? 0.06 : 0.5)))

        // How far the voices should stand clear of the rest, and how far each may move.
        let (clear, most, lift): (Float, Float, Float) = dialogue == .high ? (17, 15, 4) : (11, 9, 2)
        let short = max(0, clear - (voiceLevel - restLevel))
        let up = min(lift, short * 0.3)
        let down = -min(most, short - up)
        restGain = glide(restGain, down * speaking, falling: 0.05, rising: 0.45, dt)
        voiceGain = glide(voiceGain, up * speaking, falling: 0.45, rising: 0.12, dt)

        let g = ramp(\.restWas, restGain), h = ramp(\.voiceWas, voiceGain)
        for c in 0..<channels.count {
            for i in 0..<block {
                let t = Float(i + 1) / Float(block)
                let rest = g.0 + (g.1 - g.0) * t
                if c != centre { x[c][i] *= rest; continue }
                let lifted = h.0 + (h.1 - h.0) * t, said = voices[0][i]
                // What the separator leaves out of the centre is partly voice too, so it's
                // held back only half as far: the words stay whole.
                x[c][i] = said * lifted + (x[c][i] - said) * pow(rest, Self.centreShare)
            }
        }
    }
    private var restWas: Float = 1, voiceWas: Float = 1

    // MARK: Night Mode, and never too loud

    private func nightAndLimit(_ x: inout [[Float]]) {
        var gain: Float = 0
        let dt = Float(Double(block) / rate)
        if night {
            var p: Float = 0
            for c in 0..<channels.count where c != channels.bass { p += wholeMeter.power(x[c], c) }
            let now = decibels(p)
            fast = follow(fast, now, up: 0.012, down: 0.16, dt)
            slow = follow(slow, now, up: 0.4, down: 1.6, dt)
            // How loud this film usually is, learnt as it plays: two minutes' memory, with the
            // pauses and the quietest moments left out, as the loudness standard does it.
            if now > usual - 10, now > -55 {
                usualWeight = min(usualWeight + dt, 120)
                let power = pow(10, usual / 10) + (p - pow(10, usual / 10)) * dt / (usualWeight + 8)
                usual = min(-14, max(-34, decibels(power)))
            } else if now > -55 { usual -= 0.05 * dt } // a film much quieter than thought
            // Quiet talk up, by up to 10 dB, but not silence or a room's hum.
            var up = min(10, max(0, usual - 4 - slow) * 0.7)
            up *= min(1, max(0, (slow + 56) / 14))
            // Loud moments down, 4 to 1.
            let over = max(0, max(fast, slow) + up - (usual + 2))
            gain = up - over * 0.75
            nightGain = glide(nightGain, gain, falling: 0.008, rising: 0.35, dt)
            for c in 0..<channels.count { shelf[c].run(&x[c]) }
            if let bass = channels.bass { for i in 0..<block { x[bass][i] *= 0.4 } }
        }
        let g = ramp(\.nightWas, nightGain)
        // Look 12 ms ahead, so gains are down before a bang arrives, and peaks never clip.
        var peak: Float = 0
        for c in 0..<channels.count { for i in 0..<block { peak = max(peak, abs(x[c][i])) } }
        let ceiling: Float = 0.89 // -1 dB
        let wanted = min(0, 20 * log10(ceiling / max(peak * max(g.0, g.1), 1e-6)))
        if wanted <= limiter { (limiter, limiterHold) = (wanted, 4) } // held until the peak itself has gone by
        else if limiterHold > 0 { limiterHold -= 1 }
        else { limiter += (wanted - limiter) * (1 - exp(-dt / 0.12)) }
        let l = ramp(\.limiterWas, limiter)
        for c in 0..<channels.count {
            for i in 0..<block {
                let t = Float(i + 1) / Float(block), k = (aheadAt + i) % aheadLength
                let held = ahead[c][k]
                ahead[c][k] = x[c][i]
                x[c][i] = held * (g.0 + (g.1 - g.0) * t) * (l.0 + (l.1 - l.0) * t)
            }
        }
        aheadAt = (aheadAt + block) % aheadLength
        trace.append((restGain, voiceGain, nightGain + limiter))
    }
    private var nightWas: Float = 1, limiterWas: Float = 1

    // MARK: Small things

    private func ramp(_ was: ReferenceWritableKeyPath<SoundShaper, Float>, _ decibels: Float) -> (Float, Float) {
        let to = pow(10, decibels / 20), from = self[keyPath: was]
        self[keyPath: was] = to
        return (from, to)
    }
    private func decibels(_ power: Float) -> Float { 10 * log10(max(power, 1e-10)) }
    private func follow(_ now: Float, _ to: Float, up: Float, down: Float, _ dt: Float) -> Float {
        now + (to - now) * (1 - exp(-dt / (to > now ? up : down)))
    }
    private func glide(_ now: Float, _ to: Float, falling: Float, rising: Float, _ dt: Float) -> Float {
        now + (to - now) * (1 - exp(-dt / (to < now ? falling : rising)))
    }
    private func difference(_ a: [Float], _ b: [Float]) -> [Float] { (0..<block).map { a[$0] - b[$0] } }
    private func middleAndSides(_ x: inout [[Float]], _ scale: Float) {
        for i in 0..<block { (x[0][i], x[1][i]) = ((x[0][i] + x[1][i]) * scale, (x[0][i] - x[1][i]) * scale) }
    }
    nonisolated(unsafe) static var centreShare = Float(ProcessInfo.processInfo.environment["SHARE"] ?? "0.5")!
}

/// How loud a block is to the ear (ITU-R BS.1770's weighting), as power; each channel keeps its own filters.
struct Meter {
    private let a: Biquad, b: Biquad
    private var state: [(Double, Double, Double, Double)] = []
    init(_ rate: Double) {
        // The standard's two filters, worked out for any sample rate.
        func design(_ f0: Double, _ q: Double, _ gain: Double?) -> Biquad {
            let k = tan(.pi * f0 / rate)
            if let gain {
                let vh = pow(10, gain / 20), vb = pow(vh, 0.4996667741545416), a0 = 1 + k / q + k * k
                return Biquad(b0: (vh + vb * k / q + k * k) / a0, b1: 2 * (k * k - vh) / a0, b2: (vh - vb * k / q + k * k) / a0,
                              a1: 2 * (k * k - 1) / a0, a2: (1 - k / q + k * k) / a0)
            }
            let a0 = 1 + k / q + k * k
            return Biquad(b0: 1, b1: -2, b2: 1, a1: 2 * (k * k - 1) / a0, a2: (1 - k / q + k * k) / a0)
        }
        a = design(1681.974450955533, 0.7071752369554196, 3.999843853973347)
        b = design(38.13547087602444, 0.5003270373238773, nil)
    }
    mutating func power(_ x: [Float], _ channel: Int = 0) -> Float {
        while state.count <= channel { state.append((0, 0, 0, 0)) }
        var (p, q, r, s) = state[channel], sum = 0.0
        for v in x {
            let z = b.run(a.run(Double(v), &p, &q), &r, &s)
            sum += z * z
        }
        state[channel] = (p, q, r, s)
        return Float(sum / Double(x.count) * 0.8511380382) // -0.691 dB, as the standard has it
    }
}
struct Biquad {
    let b0, b1, b2, a1, a2: Double
    @inline(__always) func run(_ x: Double, _ s1: inout Double, _ s2: inout Double) -> Double {
        let y = b0 * x + s1
        s1 = b1 * x - a1 * y + s2
        s2 = b2 * x - a2 * y
        return y
    }
}
/// Less bass below a pitch.
struct Shelf {
    private let q: Biquad
    private var s1 = 0.0, s2 = 0.0
    init(rate: Double, at f: Double, gain: Double) {
        let A = pow(10, gain / 40), w = 2 * .pi * f / rate, c = cos(w), al = sin(w) / 2 * 2.0.squareRoot(), r = 2 * A.squareRoot() * al
        let a0 = (A + 1) + (A - 1) * c + r
        q = Biquad(b0: A * ((A + 1) - (A - 1) * c + r) / a0, b1: 2 * A * ((A - 1) - (A + 1) * c) / a0, b2: A * ((A + 1) - (A - 1) * c - r) / a0,
                   a1: -2 * ((A - 1) + (A + 1) * c) / a0, a2: ((A + 1) + (A - 1) * c - r) / a0)
    }
    mutating func run(_ x: inout [Float]) { for i in x.indices { x[i] = Float(q.run(Double(x[i]), &s1, &s2)) } }
}
