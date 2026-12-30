// Between the film's own sound and Apple's renderer while Dialogue Boost or Night Mode is on (D120):
// decodes what Apple would have decoded itself, has it shaped (SoundShaper.swift), and hands it on as
// PCM with the same speakers. With both off there's no stage at all, and the film's sound goes to
// Apple untouched, as it always did (Dolby Atmos is only whole that way).
//
// Shaping takes a tenth of a second, to hear what's coming. That's taken off the times again, so
// voices stay with lips: a piece of sound goes in with its time, and comes out later with the same one.
//
// It's also how the sound moves a little earlier or later while a film plays (Lip Sync, D121): what's
// playing fades into the same sound at its new place (`opening`), without a gap or a click.
import AudioToolbox
import CoreMedia

final class SoundStage {
    /// What it's to do from `cut` on; before that, what the renderer has already been given with `before`.
    private let choice: SoundChoice
    private let before: SoundChoice
    private let cut: CMTime?
    /// Both are off from here on, so what follows goes to Apple untouched again (nil until it has got there).
    private(set) var leftAt: CMTime?
    private var leavesAt: CMTime?

    // The sound coming in, as it was described last.
    private var format: CMFormatDescription?
    private var decoder: Decoder?
    private var shaper: SoundShaper?
    private var output: CMAudioFormatDescription?
    private var channels = 0, rate: Int32 = 0
    private var learnt: (usual: Float, seconds: Float)?
    private var separator: VoiceIsolator? // the last stage's, to use again
    /// How long after both are switched off the film's own sound goes to Apple again. Not at once:
    /// Apple decodes that two seconds ahead, so somebody going back and forth to hear the difference
    /// would wait that long each time. (Dolby Atmos is worth going back to at once.)
    private let stays: Double
    static var usualStay = 20.0

    private var waiting: [[Float]] = [] // decoded, less than a block of it
    private var block: [[Float]] = []
    private var done: [Float] = [] // shaped, a channel after the other in every frame
    /// The time of the next sample to come out, and of the first and last that count.
    private var next: Int64 = 0, first: Int64 = 0
    private var expected: CMTime = .invalid // when the next piece should start
    private(set) var isFinished = false

    /// The first moment of a sound from its cut on: the one that's leaving, faded out in here.
    struct Opening { var samples: [Float], channels: Int, rate: Int32 }
    private var opening: Opening?
    static let fade = 0.02

    /// `before` and `cut`: for a change while the film plays. Sound from a moment earlier goes in
    /// first, so all is as it was when the change comes. `old`: the one it takes over from, which knows
    /// how loud the film usually is; it mustn't be used again. `from`: what was to be heard at the cut, if
    /// that's another place in the sound.
    init(_ choice: SoundChoice, before: SoundChoice? = nil, cut: CMTime? = nil, stays: Double = SoundStage.usualStay, after old: SoundStage? = nil,
         from opening: Opening? = nil) {
        self.opening = opening
        self.choice = choice
        self.before = before ?? choice
        self.cut = cut
        self.stays = max(stays, SoundShaper.glide * 1.3)
        learnt = old?.shaper?.learnt ?? old?.learnt
        separator = old?.shaper?.isolator ?? old?.separator
    }

    /// A piece of the film's sound in; what's ready by then out.
    func process(_ sample: CMSampleBuffer) -> [CMSampleBuffer] {
        guard let described = sample.formatDescription else { return [] }
        let start = sample.presentationTimeStamp
        var out: [CMSampleBuffer] = []
        if format.map({ !CMFormatDescriptionEqual($0, otherFormatDescription: described) }) ?? true {
            out += rest()
            format = described
            configure(described)
            begin(at: start)
        } else if !expected.isValid || abs((start - expected).seconds) > 0.0005 { // a real gap
            out += rest()
            decoder?.reset()
            begin(at: start)
        }
        expected = start + sample.duration
        guard shaper != nil else { return out + (cut.map { start < $0 } ?? false ? [] : [sample]) } // as it is, rather than not at all
        if let cut, !choice.isOn, leavesAt == nil, start.seconds >= cut.seconds + stays {
            leavesAt = start
        }
        take(sample)
        shape()
        if let piece = piece() { out.append(piece) }
        if let leavesAt, next >= frames(leavesAt) { leftAt = leavesAt }
        return out
    }

    /// The film is over: what was still on its way.
    func finish() -> [CMSampleBuffer] {
        guard !isFinished else { return [] }
        isFinished = true
        return rest()
    }

    /// The film's sound from the cut on, for as long as a fade takes; silence where there's no more of it.
    func opening(of sound: some Sequence<CMSampleBuffer>) -> Opening? {
        var samples: [Float] = []
        func enough() -> Bool { channels > 0 && samples.count >= Int(Self.fade * Double(rate)) * channels }
        func add(_ pieces: [CMSampleBuffer]) {
            for piece in pieces { (try? piece.dataBuffer?.dataBytes())?.withUnsafeBytes { samples += $0.bindMemory(to: Float.self) } }
        }
        for piece in sound {
            let made = process(piece)
            guard shaper != nil else { return nil }
            add(made)
            if enough() { break }
        }
        if !enough() { add(finish()) }
        guard channels > 0 else { return nil }
        let whole = Int(Self.fade * Double(rate)) * channels
        samples = Array(samples.prefix(whole)) + Array(repeating: 0, count: max(0, whole - samples.count))
        return Opening(samples: samples, channels: channels, rate: rate)
    }

    // MARK: Steps

    private func configure(_ described: CMFormatDescription) {
        if let shaper { (learnt, separator) = (shaper.learnt, shaper.isolator ?? separator) }
        (decoder, shaper, output) = (nil, nil, nil)
        guard let asbd = CMAudioFormatDescriptionGetStreamBasicDescription(described)?.pointee, asbd.mSampleRate > 0 else { return }
        channels = Int(asbd.mChannelsPerFrame)
        rate = Int32(asbd.mSampleRate.rounded())
        var size = 0
        var mask: UInt64 = 0
        if let layout = CMAudioFormatDescriptionGetChannelLayout(described, sizeOut: &size), size >= 12,
           layout.pointee.mChannelLayoutTag == kAudioChannelLayoutTag_UseChannelBitmap {
            mask = UInt64(layout.pointee.mChannelBitmap.rawValue)
        }
        if mask.nonzeroBitCount != channels { mask = defaultChannelMask(channels) }
        guard channels > 0, channels <= 8, mask != 0 else { return log("sound: \(channels) channels can't be shaped") }
        if asbd.mFormatID != kAudioFormatLinearPCM {
            decoder = Decoder(described, channels: channels, rate: asbd.mSampleRate, mask: mask, packet: Int(asbd.mFramesPerPacket))
            guard decoder != nil else { return log("sound: no decoder for \(fourCCText(asbd.mFormatID))") }
        }
        output = try? makePCMFormat(channels: Int32(channels), sampleRate: rate, mask: mask)
        guard output != nil else { return }
        shaper = SoundShaper(channels: .init(count: channels, mask: mask), rate: asbd.mSampleRate, choice: before,
                             boosts: choice.dialogue != .off || before.dialogue != .off, old: separator)
        separator = nil
        if shaper == nil { log("sound: no voice separator for \(rate) Hz") }
        if let learnt { shaper?.learnt = learnt }
    }

    private func frames(_ time: CMTime) -> Int64 { time.convertScale(rate, method: .roundHalfAwayFromZero).value }

    private func begin(at start: CMTime) {
        waiting = Array(repeating: [], count: channels)
        block = Array(repeating: Array(repeating: 0, count: 256), count: channels)
        done.removeAll(keepingCapacity: true)
        first = frames(start)
        next = first - Int64(shaper?.delay ?? 0)
        if let cut { first = max(first, frames(cut)) }
    }

    private func take(_ sample: CMSampleBuffer) {
        let count = CMSampleBufferGetNumSamples(sample)
        guard let data = sample.dataBuffer else { return }
        if let decoder { return decoder.decode(data, into: &waiting) }
        var length = 0
        var bytes: UnsafeMutablePointer<CChar>?
        guard CMBlockBufferIsRangeContiguous(data, atOffset: 0, length: 0),
              CMBlockBufferGetDataPointer(data, atOffset: 0, lengthAtOffsetOut: nil, totalLengthOut: &length, dataPointerOut: &bytes) == noErr,
              let bytes, length >= count * channels * 4 else { return }
        bytes.withMemoryRebound(to: Float.self, capacity: count * channels) { samples in
            for c in 0..<channels {
                waiting[c].reserveCapacity(waiting[c].count + count)
                for i in 0..<count { waiting[c].append(samples[i * channels + c]) }
            }
        }
    }

    /// Every whole block there is.
    private func shape() {
        guard let shaper else { return }
        let size = shaper.block, blocks = (waiting.first?.count ?? 0) / size
        guard blocks > 0 else { return }
        done.reserveCapacity(done.count + blocks * size * channels)
        for b in 0..<blocks {
            if let cut, shaper.choice != choice, next + Int64(size) > frames(cut) { shaper.change(to: choice) }
            for c in 0..<channels {
                waiting[c].withUnsafeBufferPointer { from in
                    block[c].withUnsafeMutableBufferPointer { _ = $0.update(from: from[(b * size)..<((b + 1) * size)]) }
                }
            }
            shaper.process(&block)
            // (Only what counts: not the silence from before the sound, nor what was handed over before a change.)
            let from = Int(min(Int64(size), max(0, first - next)))
            let to = Int(min(Int64(size), max(0, leavesAt.map { frames($0) - next } ?? Int64(size))))
            if from < to { for i in from..<to { for c in 0..<channels { done.append(block[c][i]) } } }
            next += Int64(size)
        }
        for c in 0..<channels { waiting[c].removeFirst(blocks * size) }
    }

    /// What's shaped so far, as one sample buffer.
    private func piece() -> CMSampleBuffer? {
        defer { done.removeAll(keepingCapacity: true) }
        let count = channels > 0 ? done.count / channels : 0
        guard count > 0, let output else { return nil }
        let end = leavesAt.map { min(next, frames($0)) } ?? next
        fadeIn(from: end - Int64(count), count)
        guard let data = done.withUnsafeBytes({ makeBlockBuffer($0.baseAddress!.assumingMemoryBound(to: UInt8.self), $0.count) }) else { return nil }
        var sample: CMSampleBuffer?
        CMAudioSampleBufferCreateReadyWithPacketDescriptions(
            allocator: kCFAllocatorDefault, dataBuffer: data, formatDescription: output, sampleCount: count,
            presentationTimeStamp: CMTime(value: end - Int64(count), timescale: rate), packetDescriptions: nil, sampleBufferOut: &sample)
        return sample
    }

    /// The sound that was playing gives way to this one, in the first moment after the cut.
    private func fadeIn(from start: Int64, _ count: Int) {
        guard let leaving = opening, let cut else { return }
        let at = Int(start - frames(cut)), length = leaving.samples.count / max(1, leaving.channels)
        guard leaving.channels == channels, leaving.rate == rate, at >= 0, at < length else { opening = nil; return }
        for i in 0..<min(count, length - at) {
            let turn = Float(i + at) / Float(length) * .pi / 2
            for c in 0..<channels {
                done[i * channels + c] = done[i * channels + c] * sin(turn) + leaving.samples[(i + at) * channels + c] * cos(turn)
            }
        }
    }

    /// What's still inside, followed by silence, up to where the sound stopped.
    private func rest() -> [CMSampleBuffer] {
        guard let shaper, expected.isValid, let had = waiting.first?.count else { return [] }
        let last = frames(expected)
        let more = shaper.delay + shaper.block
        for c in 0..<channels { waiting[c].append(contentsOf: repeatElement(0, count: more + (shaper.block - (had + more) % shaper.block) % shaper.block)) }
        let leaves = leavesAt
        leavesAt = leaves.map { min($0, expected) } ?? expected
        shape()
        next = min(next, last)
        let piece = piece()
        leavesAt = leaves
        expected = .invalid
        self.shaper = SoundShaper(channels: shaper.channels, rate: shaper.rate, choice: shaper.choice, boosts: shaper.isolator != nil, old: shaper.isolator)
        self.shaper?.learnt = shaper.learnt
        return piece.map { [$0] } ?? []
    }

    // MARK: Decoding

    /// Apple's decoder for the sounds it would otherwise have been handed: AAC, Dolby Digital and
    /// Dolby Digital Plus, MP3 and MP2, a packet at a time.
    private final class Decoder {
        private var converter: AudioConverterRef?
        private let channels: Int, packet: Int
        private var bytes = [UInt8](), size = 0, given = false
        private var description = AudioStreamPacketDescription()
        private let list: UnsafeMutableAudioBufferListPointer
        private let room: UnsafeMutablePointer<Float>
        /// Frames that should have come out so far, less those that did.
        private var owed = 0
        /// The next packet is the first: decoders swallow a little of what comes out of that one.
        private var first = true, swallowsMore = 0
        /// The decoder's channels, in the order of the speakers' bits.
        private var order: [Int]
        private static let dry: OSStatus = 0x64727921 // "dry!": there's no more for now

        init?(_ described: CMFormatDescription, channels: Int, rate: Double, mask: UInt64, packet: Int) {
            (self.channels, self.packet) = (channels, packet)
            order = Array(0..<channels)
            list = AudioBufferList.allocate(maximumBuffers: channels)
            room = .allocate(capacity: max(packet, 1) * channels)
            guard packet > 0, var from = CMAudioFormatDescriptionGetStreamBasicDescription(described)?.pointee else { return nil }
            var to = AudioStreamBasicDescription(
                mSampleRate: rate, mFormatID: kAudioFormatLinearPCM,
                mFormatFlags: kAudioFormatFlagIsFloat | kAudioFormatFlagIsPacked | kAudioFormatFlagIsNonInterleaved,
                mBytesPerPacket: 4, mFramesPerPacket: 1, mBytesPerFrame: 4, mChannelsPerFrame: UInt32(channels), mBitsPerChannel: 32, mReserved: 0)
            guard AudioConverterNew(&from, &to, &converter) == noErr, let converter else { return nil }
            var length = 0
            if let cookie = CMAudioFormatDescriptionGetMagicCookie(described, sizeOut: &length), length > 0 {
                AudioConverterSetProperty(converter, kAudioConverterDecompressionMagicCookie, UInt32(length), cookie)
            }
            // (Dolby's: it drops 32 frames more than are missing.)
            if from.mFormatID == kAudioFormatAC3 || from.mFormatID == kAudioFormatEnhancedAC3 { swallowsMore = 32 }
            guard channels > 2 else { return }
            if let order = Self.places(of: naturalLabels(), mask: mask) {
                self.order = order
            } else if var layout = channelLayoutData(mask, channels), layout.withUnsafeMutableBytes({
                AudioConverterSetProperty(converter, kAudioConverterOutputChannelLayout, UInt32($0.count), $0.baseAddress!)
            }) == noErr { // (names unknown here: Apple puts them in order)
            } else {
                log("sound: the decoder can't put \(layoutName(mask, channels)) in order")
                return nil
            }
        }

        /// Which of the decoder's channels belongs to each speaker of the mask. Tunnel puts them in order
        /// itself: Apple's channel bits can't say "behind" as well as "beside", and it would leave out a pair of 7.1.
        private static func places(of labels: [AudioChannelLabel], mask: UInt64) -> [Int]? {
            let beside: [AudioChannelLabel] = [kAudioChannelLabel_LeftSurround, kAudioChannelLabel_LeftSurroundDirect, kAudioChannelLabel_LeftSideSurround]
            let behind: [AudioChannelLabel] = [kAudioChannelLabel_RearSurroundLeft, kAudioChannelLabel_LeftBackSurround]
            let pairs = mask & 0x600 != 0 && mask & 0x30 != 0 // both beside and behind
            // AAC's older 7.1 has its extra pair in front, beside the centre, on paper. Files that say so mean 7.1
            // as everybody has it, with the first pair for the front (FFmpeg takes them for it too). Said the
            // long way, in a list of its own, Apple names those channels wrongly: this is how they really come.
            if pairs, labels.count == 8 {
                if labels.contains(kAudioChannelLabel_LeftCenter) { return [1, 2, 0, 7, 5, 6, 3, 4] }
                if labels.contains(kAudioChannelLabel_VerticalHeightLeft) { return [3, 4, 0, 7, 5, 6, 1, 2] }
            }
            var places: [Int?] = []
            for bit in 0..<11 where mask & (1 << bit) != 0 {
                let right: (AudioChannelLabel) -> AudioChannelLabel = { $0 + (bit % 2 == (bit >= 9 ? 0 : 1) ? 1 : 0) } // (a right one's label follows its left one's)
                let wanted: [AudioChannelLabel] = switch bit {
                case 0, 1: [right(kAudioChannelLabel_Left)]
                case 2: [kAudioChannelLabel_Center]
                case 3: [kAudioChannelLabel_LFEScreen]
                case 4, 5: (pairs ? behind : beside + behind).map(right)
                case 6, 7: [right(kAudioChannelLabel_LeftCenter)]
                case 8: [kAudioChannelLabel_CenterSurround]
                default: (pairs ? beside : beside + behind).map(right)
                }
                places.append(labels.firstIndex(where: wanted.contains))
            }
            guard places.count == labels.count, Set(places.compactMap { $0 }).count == places.compactMap({ $0 }).count else { return nil }
            // (A pair by another name still, above the screen say, goes where nothing else does: it's heard, rather than lost.)
            var left = labels.indices.filter { !places.contains($0) }
            return places.map { $0 ?? left.removeFirst() }
        }

        /// Where the decoder's channels belong, if it's left to itself.
        private func naturalLabels() -> [AudioChannelLabel] {
            var size: UInt32 = 0
            guard let converter, AudioConverterGetPropertyInfo(converter, kAudioConverterOutputChannelLayout, &size, nil) == noErr, size >= 12 else { return [] }
            var data = Data(count: Int(size))
            guard data.withUnsafeMutableBytes({ AudioConverterGetProperty(converter, kAudioConverterOutputChannelLayout, &size, $0.baseAddress!) }) == noErr else { return [] }
            func labels(_ data: Data) -> [AudioChannelLabel] {
                data.withUnsafeBytes { raw in
                    let layout = raw.baseAddress!.assumingMemoryBound(to: AudioChannelLayout.self)
                    let first = MemoryLayout<AudioChannelLayout>.offset(of: \.mChannelDescriptions)!
                    return (0..<Int(layout.pointee.mNumberChannelDescriptions)).map {
                        raw.loadUnaligned(fromByteOffset: first + $0 * MemoryLayout<AudioChannelDescription>.stride, as: AudioChannelDescription.self).mChannelLabel
                    }
                }
            }
            var tag = data.withUnsafeBytes { $0.loadUnaligned(as: AudioChannelLayoutTag.self) }
            if tag == kAudioChannelLayoutTag_UseChannelDescriptions { return labels(data) }
            var spelt: UInt32 = 0
            guard AudioFormatGetPropertyInfo(kAudioFormatProperty_ChannelLayoutForTag, 4, &tag, &spelt) == noErr, spelt >= 12 else { return [] }
            var whole = Data(count: Int(spelt))
            guard whole.withUnsafeMutableBytes({ AudioFormatGetProperty(kAudioFormatProperty_ChannelLayoutForTag, 4, &tag, &spelt, $0.baseAddress!) }) == noErr else { return [] }
            return labels(whole)
        }

        deinit {
            if let converter { AudioConverterDispose(converter) }
            free(list.unsafeMutablePointer)
            room.deallocate()
        }

        func reset() {
            if let converter { AudioConverterReset(converter) }
            (owed, first) = (0, true)
        }

        func decode(_ data: CMBlockBuffer, into planes: inout [[Float]]) {
            guard let converter else { return }
            size = CMBlockBufferGetDataLength(data)
            if bytes.count < size { bytes = [UInt8](repeating: 0, count: size * 2) }
            CMBlockBufferCopyDataBytes(data, atOffset: 0, dataLength: size, destination: &bytes)
            given = false
            var count = 0
            var status = noErr
            let had = planes.first?.count ?? 0
            while status == noErr {
                for c in 0..<channels { list[c] = AudioBuffer(mNumberChannels: 1, mDataByteSize: UInt32(packet * 4), mData: room + c * packet) }
                var frames = UInt32(packet)
                status = AudioConverterFillComplexBuffer(converter, { _, packets, buffers, descriptions, me in
                    let me = Unmanaged<Decoder>.fromOpaque(me!).takeUnretainedValue()
                    guard !me.given, me.size > 0 else { packets.pointee = 0; return Decoder.dry }
                    me.given = true
                    packets.pointee = 1
                    me.bytes.withUnsafeMutableBytes { buffers.pointee.mBuffers = AudioBuffer(mNumberChannels: 0, mDataByteSize: UInt32(me.size), mData: $0.baseAddress) }
                    me.description = AudioStreamPacketDescription(mStartOffset: 0, mVariableFramesInPacket: 0, mDataByteSize: UInt32(me.size))
                    descriptions?.pointee = withUnsafeMutablePointer(to: &me.description) { $0 }
                    return noErr
                }, Unmanaged.passUnretained(self).toOpaque(), &frames, list.unsafeMutablePointer, nil)
                for c in planes.indices { planes[c].append(contentsOf: UnsafeBufferPointer(start: room + order[c] * packet, count: Int(frames))) }
                count += Int(frames)
                if frames == 0 { break }
            }
            if first, count > 0 { // what it swallowed, as silence: or all the sound would come a little early
                first = false
                let missing = max(0, packet - count - swallowsMore)
                for c in planes.indices { planes[c].insert(contentsOf: repeatElement(0, count: missing), at: had) }
                count = packet
            }
            owed += packet - count
            // A damaged packet: silence in its place, or all that follows would come too early.
            let damaged = status != noErr && status != Self.dry
            if damaged { AudioConverterReset(converter) }
            if damaged || owed > packet * 2 {
                for c in planes.indices { planes[c].append(contentsOf: repeatElement(0, count: max(0, owed))) }
                owed = 0
            }
        }
    }
}
