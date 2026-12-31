// A film's sound on its way to a TV (AirPlay, D129). AAC, Dolby Digital and Dolby Digital Plus (Dolby
// Atmos with it) go as they are. Everything else, and anything Dialogue Boost or Night Mode changes, is
// decoded and made into Dolby Digital Plus 5.1 where it has more than two speakers, and AAC where it
// hasn't: the formats every TV that takes AirPlay can play.
import AVFoundation
import CTunnel

final class TVSound {
    /// What goes into the header.
    private(set) var track: TVBoxes.Track
    /// What the list of streams calls it.
    let name: String
    /// What happens to it, for the report.
    let words: String
    /// Ready for a piece, in order.
    var ready: [TVSample] = []
    /// How far the sound has got, in the film's seconds as it's heard.
    private(set) var reached = -Double.infinity

    private let demuxer: OpaquePointer, info: TNStreamInfo
    private let choice: SoundChoice
    /// How much later than in the film it's heard (Lip Sync).
    let move: Double
    private let asItIs: Bool, frames: Int64
    private var next: Int64? // when the next packet begins, in samples: files round their times

    // Converted sound:
    private var decoder: OpaquePointer?
    private var format: CMFormatDescription?
    private var stage: SoundStage?
    private var maker: Maker?

    /// `first`: the sound's first packet, whose head says what a format's name doesn't.
    init?(_ demuxer: OpaquePointer, _ info: TNStreamInfo, first: Data, choice: SoundChoice, move: Double) {
        (self.demuxer, self.info, self.choice, self.move) = (demuxer, info, choice, move)
        let setup = info.extradata_size > 0 && info.extradata != nil ? Data(bytes: info.extradata!, count: Int(info.extradata_size)) : Data()
        func track(_ ticks: Int32, _ entry: Data) -> TVBoxes.Track { TVBoxes.Track(id: 2, ticks: ticks, isPicture: false, entry: entry) }
        if !choice.isOn {
            if info.codec == fourCC("aac "), info.channels <= 6, let config = AACConfig(setup), config.sampleRate > 0, config.objectType == 2, config.channelConfig > 0 {
                let rate = Int32(config.sbr ? config.outputRate : config.sampleRate)
                (asItIs, frames) = (true, Int64(config.frameLength * (config.sbr ? 2 : 1)))
                self.track = track(rate, TVBoxes.entry(for: "mp4a", channels: Int(info.channels), rate: rate, setup: TVBoxes.esds(setup)))
                name = "mp4a.40.\(config.ps ? 29 : config.sbr ? 5 : 2)"
                words = "AAC, as it is"
                return
            }
            if info.codec == fourCC("ac-3"), let dolby = TVBoxes.dac3(first) {
                (asItIs, frames) = (true, 1536)
                self.track = track(dolby.rate, TVBoxes.entry(for: "ac-3", channels: dolby.channels, rate: dolby.rate, setup: dolby.box))
                (name, words) = ("ac-3", "Dolby Digital, as it is")
                return
            }
            var dolby = TNEac3Info()
            if info.codec == fourCC("ec-3"), first.withUnsafeBytes({ tn_eac3_describe($0.bindMemory(to: UInt8.self).baseAddress, Int32($0.count), &dolby) }) == 1 {
                (asItIs, frames) = (true, 1536)
                let box = TVBoxes.box("dec3", [withUnsafeBytes(of: dolby.dec3) { Data($0.prefix(Int(dolby.dec3_size))) }])
                self.track = track(dolby.sample_rate, TVBoxes.entry(for: "ec-3", channels: Int(dolby.channels), rate: dolby.sample_rate, setup: box))
                (name, words) = ("ec-3", dolby.atmos ? "Dolby Digital Plus with Dolby Atmos, as it is" : "Dolby Digital Plus, as it is")
                return
            }
        }
        (asItIs, frames) = (false, 0)
        let surround = info.channels > 2
        guard let maker = Maker(surround: surround) else { return nil }
        self.maker = maker
        self.track = track(Maker.rate, maker.entry)
        name = surround ? "ec-3" : "mp4a.40.2"
        words = "made into " + (surround ? "Dolby Digital Plus 5.1" : "AAC") + (choice.isOn ? ", with Dialogue Boost or Night Mode" : "")
        if needsDecoding(info) {
            guard tn_audio_decoder_open(demuxer, info.index, &decoder) == 0 else { return nil }
        } else {
            guard let format = try? makeAudioFormat(info) else { return nil }
            self.format = format
            if info.codec == fourCC("ec-3") { describe(first) }
        }
    }

    deinit { if let decoder { tn_audio_decoder_close(decoder) } }

    /// The film jumped: what follows has nothing to do with what came before.
    func jump() {
        ready.removeAll()
        (next, reached) = (nil, -.infinity)
        if let decoder { tn_audio_decoder_flush(decoder) }
        stage = nil
        maker?.reset()
    }

    /// The packet just read.
    func take(_ packet: TNPacket) {
        guard packet.size > 0, let bytes = packet.data else { return }
        let time = streamTime(packet.pts, info)
        if asItIs {
            let begins = exact(time, frames, track.ticks)
            let sample = TVSample(data: Data(bytes: bytes, count: Int(packet.size)), time: begins + Int64((move * Double(track.ticks)).rounded()), length: frames)
            ready.append(sample)
            reached = Double(sample.time + frames) / Double(track.ticks)
            return
        }
        for sound in decoded(packet, time) {
            if choice.isOn || decoder == nil {
                // (Apple's formats are decoded there too: with both switched off it changes nothing.)
                if stage == nil { stage = SoundStage(choice) }
                for shaped in stage!.process(sound) { make(shaped) }
            } else { make(sound) }
        }
    }

    /// The film is over.
    func finish() {
        for shaped in stage?.finish() ?? [] { make(shaped) }
        stage = nil
        maker?.finish()
        collect()
    }

    // MARK: Steps

    /// Files round their times: counted in samples instead, unless the file really moved.
    private func exact(_ time: CMTime, _ frames: Int64, _ rate: Int32) -> Int64 {
        let said = time.isValid ? time.convertScale(rate, method: .roundHalfAwayFromZero).value : next ?? 0
        let begins = next.flatMap { abs(said - $0) <= Int64(rate) * 15 / 1000 ? $0 : nil } ?? said
        next = begins + frames
        return begins
    }

    private func decoded(_ packet: TNPacket, _ time: CMTime) -> [CMSampleBuffer] {
        if let decoder {
            guard tn_audio_decoder_send(decoder, demuxer) >= 0 else { return [] }
            var out: [CMSampleBuffer] = [], frame = TNAudioFrame()
            while tn_audio_decoder_receive(decoder, &frame) == 0 {
                guard frame.frames > 0, frame.channels > 0, let samples = frame.samples else { continue }
                let rate = frame.sample_rate, begins = exact(frame.pts != Int64.min ? streamTime(frame.pts, info) : .invalid, Int64(frame.frames), rate)
                let mask = frame.channel_mask != 0 ? frame.channel_mask : defaultChannelMask(Int(frame.channels))
                if format.map({ CMAudioFormatDescriptionGetStreamBasicDescription($0).map { $0.pointee.mChannelsPerFrame != UInt32(frame.channels) || Int32($0.pointee.mSampleRate) != rate } ?? true }) ?? true {
                    format = try? makePCMFormat(channels: frame.channels, sampleRate: rate, mask: mask)
                }
                let size = Int(frame.frames) * Int(frame.channels) * 4
                guard let block = samples.withMemoryRebound(to: UInt8.self, capacity: size, { makeBlockBuffer($0, size) }) else { continue }
                if let sound = sample(block, Int(frame.frames), CMTime(value: begins, timescale: rate), packet: nil) { out.append(sound) }
            }
            return out
        }
        guard let format, let asbd = CMAudioFormatDescriptionGetStreamBasicDescription(format)?.pointee, asbd.mFramesPerPacket > 0, let bytes = packet.data,
              let block = makeBlockBuffer(bytes, Int(packet.size)) else { return [] }
        let rate = Int32(asbd.mSampleRate.rounded())
        return sample(block, 1, CMTime(value: exact(time, Int64(asbd.mFramesPerPacket), rate), timescale: rate), packet: packet.size).map { [$0] } ?? []
    }

    private func sample(_ block: CMBlockBuffer, _ count: Int, _ time: CMTime, packet size: Int32?) -> CMSampleBuffer? {
        guard let format else { return nil }
        var sample: CMSampleBuffer?
        let packets = size.map { [AudioStreamPacketDescription(mStartOffset: 0, mVariableFramesInPacket: 0, mDataByteSize: UInt32($0))] }
        CMAudioSampleBufferCreateReadyWithPacketDescriptions(allocator: nil, dataBuffer: block, formatDescription: format, sampleCount: count,
                                                             presentationTimeStamp: time, packetDescriptions: packets, sampleBufferOut: &sample)
        return sample
    }

    private func describe(_ first: Data) {
        var dolby = TNEac3Info()
        guard first.withUnsafeBytes({ tn_eac3_describe($0.bindMemory(to: UInt8.self).baseAddress, Int32($0.count), &dolby) }) == 1 else { return }
        format = (try? makeEAC3Format(sampleRate: dolby.sample_rate, channels: Int32(dolby.channels), mask: dolby.channel_mask, dec3: withUnsafeBytes(of: dolby.dec3) { Data($0.prefix(Int(dolby.dec3_size))) })) ?? format
    }

    private func make(_ sound: CMSampleBuffer) {
        guard let described = sound.formatDescription, let asbd = CMAudioFormatDescriptionGetStreamBasicDescription(described)?.pointee, asbd.mFormatID == kAudioFormatLinearPCM,
              let data = try? sound.dataBuffer?.dataBytes() else { return }
        var size = 0, mask = defaultChannelMask(Int(asbd.mChannelsPerFrame))
        if let layout = CMAudioFormatDescriptionGetChannelLayout(described, sizeOut: &size), size >= 12, layout.pointee.mChannelLayoutTag == kAudioChannelLayoutTag_UseChannelBitmap {
            mask = UInt64(layout.pointee.mChannelBitmap.rawValue)
        }
        data.withUnsafeBytes { maker?.take($0.bindMemory(to: Float.self), channels: Int(asbd.mChannelsPerFrame), mask: mask, rate: asbd.mSampleRate, at: sound.presentationTimeStamp.seconds) }
        collect()
    }

    private func collect() {
        guard let maker else { return }
        let moved = Int64((move * Double(Maker.rate)).rounded())
        ready += maker.made.map { TVSample(data: $0.data, time: $0.time + moved, length: $0.length) }
        maker.made.removeAll()
        if let last = ready.last { reached = Double(last.time + last.length) / Double(Maker.rate) }
    }

    // MARK: Making it

    /// Puts sound into packets on a grid that begins with the film, so that a piece made after a jump holds
    /// the very same packets as one made on the way.
    private final class Maker {
        static let rate: Int32 = 48_000
        let entry: Data
        var made: [TVSample] = []

        private let surround: Bool, frames: Int, padding: Int64
        private var dolby: OpaquePointer?
        private var aac: AVAudioConverter?
        private let input: AVAudioFormat, output: AVAudioFormat
        private var resampler: AVAudioConverter?
        private var waiting: [Float] = [] // in the order the packet wants, less than a packet of it
        private var due: Double? // when the sound that follows is expected, by what has come so far
        private var packets = 0, begins: Int64 = 0

        init?(surround: Bool) {
            self.surround = surround
            frames = surround ? 1536 : 1024
            padding = surround ? 256 : 2112
            var description = AudioStreamBasicDescription(mSampleRate: Float64(Self.rate), mFormatID: kAudioFormatMPEG4AAC, mFormatFlags: 0, mBytesPerPacket: 0, mFramesPerPacket: 1024, mBytesPerFrame: 0, mChannelsPerFrame: 2, mBitsPerChannel: 0, mReserved: 0)
            guard let input = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: Double(Self.rate), channels: 2, interleaved: true), let output = AVAudioFormat(streamDescription: &description) else { return nil }
            (self.input, self.output) = (input, output)
            if surround {
                dolby = tn_surround_encoder_open(640_000)
                // The box that describes it comes from a first packet, of silence.
                var size: Int32 = 0, info = TNEac3Info()
                guard dolby != nil, let packet = tn_surround_encoder_encode(dolby, Array(repeating: 0, count: 1536 * 6), &size), tn_eac3_describe(packet, size, &info) == 1 else { return nil }
                entry = TVBoxes.entry(for: "ec-3", channels: 6, rate: Self.rate, setup: TVBoxes.box("dec3", [withUnsafeBytes(of: info.dec3) { Data($0.prefix(Int(info.dec3_size))) }]))
            } else {
                entry = TVBoxes.entry(for: "mp4a", channels: 2, rate: Self.rate, setup: TVBoxes.esds(Data([0x11, 0x90]))) // (AAC LC, 48 kHz, stereo)
            }
            reset()
        }

        deinit { tn_surround_encoder_close(dolby) }

        func reset() {
            waiting.removeAll()
            made.removeAll()
            due = nil
            packets = 0
            resampler?.reset()
            if surround {
                tn_surround_encoder_close(dolby)
                dolby = tn_surround_encoder_open(640_000)
            } else {
                aac = AVAudioConverter(from: input, to: output)
                aac?.bitRate = 256_000
            }
        }

        func take(_ samples: UnsafeBufferPointer<Float>, channels: Int, mask: UInt64, rate: Double, at time: Double) {
            guard channels > 0, !samples.isEmpty else { return }
            var mixed = mix(samples, channels, mask)
            let size = surround ? 6 : 2
            // (Before it's resampled: that gives its sound back a little later than it takes it.)
            if let due {
                let gap = time - due, count = Int((abs(gap) * rate).rounded()) * size
                if gap > 20 { finish(); reset() } // (a long silence isn't worth filling)
                else if gap > 0.015 { mixed.insert(contentsOf: repeatElement(0, count: count), at: 0) }
                else if gap < -0.015 { mixed.removeFirst(min(mixed.count, count)) }
            }
            if due == nil {
                let starts = Int64((time * Double(Self.rate)).rounded())
                begins = Int64((Double(starts) / Double(frames)).rounded(.down)) * Int64(frames)
                waiting = Array(repeating: 0, count: Int(starts - begins) * size)
                due = time
            }
            due! += Double(mixed.count / size) / rate
            waiting += Int32(rate) == Self.rate ? mixed : resample(mixed, from: rate)
            var used = 0
            while waiting.count - used >= frames * size {
                waiting.withUnsafeBufferPointer { encode($0.baseAddress! + used) }
                used += frames * size
            }
            waiting.removeFirst(used)
        }

        /// What's left, followed by silence, until all of it has come out.
        func finish() {
            guard due != nil else { return }
            let size = surround ? 6 : 2
            waiting += repeatElement(0, count: frames * size - waiting.count)
            waiting.withUnsafeBufferPointer { encode($0.baseAddress!) }
            let silence = Array(repeating: Float(0), count: frames * size)
            for _ in 0..<(surround ? 1 : 2) { silence.withUnsafeBufferPointer { encode($0.baseAddress!) } }
            waiting.removeAll()
        }

        private func add(_ data: Data) {
            let time = begins + Int64(packets * frames) - padding
            packets += 1
            // (The encoder's own run-up, from before there was any sound.)
            if time + Int64(frames) > begins || packets > 3 { made.append(TVSample(data: data, time: time, length: Int64(frames))) }
        }

        private func encode(_ samples: UnsafePointer<Float>) {
            if surround {
                var size: Int32 = 0
                if let packet = tn_surround_encoder_encode(dolby, samples, &size) { add(Data(bytes: packet, count: Int(size))) }
                return
            }
            guard let aac, let sound = AVAudioPCMBuffer(pcmFormat: input, frameCapacity: 1024) else { return }
            sound.frameLength = 1024
            sound.floatChannelData![0].update(from: samples, count: 2048)
            var given = false
            while true {
                let packet = AVAudioCompressedBuffer(format: output, packetCapacity: 1, maximumPacketSize: aac.maximumOutputPacketSize)
                let status = aac.convert(to: packet, error: nil) { _, state in
                    defer { given = true }
                    state.pointee = given ? .noDataNow : .haveData
                    return given ? nil : sound
                }
                guard status == .haveData || packet.packetCount > 0 else { return }
                add(Data(bytes: packet.data, count: Int(packet.byteLength)))
            }
        }

        /// Into 5.1 or stereo, as the speakers' places say. More than the format has are shared out.
        private func mix(_ samples: UnsafeBufferPointer<Float>, _ channels: Int, _ mask: UInt64) -> [Float] {
            let size = surround ? 6 : 2, count = samples.count / channels
            if !surround, channels == 2 { return Array(samples) }
            let places = (0..<64).filter { mask >> $0 & 1 == 1 }, half: Float = 0.7071
            let backs = mask & 0x30 != 0, sides = mask & 0x600 != 0, share = backs && sides ? half : 1
            var parts: [(from: Int, to: Int, much: Float)] = []
            for from in 0..<channels {
                let place = from < places.count ? places[from] : -1
                switch place {
                case 0, 1: parts.append((from, place, 1))
                case 2: parts += surround ? [(from, 2, 1)] : [(from, 0, half), (from, 1, half)]
                case 3 where surround: parts.append((from, 3, 1))
                case 4, 5: parts.append((from, place, share))
                case 9, 10: parts.append((from, place - 5, share))
                case 6, 7: parts.append((from, place - 6, half)) // between the middle and the front
                case 8: parts += [(from, 4, half), (from, 5, half)]
                case 12, 14: parts.append((from, place == 12 ? 0 : 1, half)) // above
                case 13: parts.append((from, 2, half))
                case 15, 17: parts.append((from, place == 15 ? 4 : 5, half))
                default: break
                }
            }
            parts.removeAll { $0.to >= size }
            var out = Array(repeating: Float(0), count: count * size)
            for part in parts { for i in 0..<count { out[i * size + part.to] += samples[i * channels + part.from] * part.much } }
            if parts.count > size { for i in out.indices { out[i] = max(-1, min(1, out[i])) } }
            return out
        }

        private func resample(_ samples: [Float], from rate: Double) -> [Float] {
            let size = AVAudioChannelCount(surround ? 6 : 2)
            let layout = AVAudioChannelLayout(layoutTag: surround ? kAudioChannelLayoutTag_MPEG_5_1_A : kAudioChannelLayoutTag_Stereo)!
            let from = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: rate, interleaved: true, channelLayout: layout)
            if resampler?.inputFormat != from {
                resampler = AVAudioConverter(from: from, to: AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: Double(Self.rate), interleaved: true, channelLayout: layout))
                resampler?.primeMethod = .none
            }
            let count = samples.count / Int(size)
            guard let resampler, let sound = AVAudioPCMBuffer(pcmFormat: from, frameCapacity: AVAudioFrameCount(count)),
                  let out = AVAudioPCMBuffer(pcmFormat: resampler.outputFormat, frameCapacity: AVAudioFrameCount(Double(count) * Double(Self.rate) / rate) + 64) else { return [] }
            sound.frameLength = AVAudioFrameCount(count)
            samples.withUnsafeBufferPointer { sound.floatChannelData![0].update(from: $0.baseAddress!, count: samples.count) }
            var given = false
            resampler.convert(to: out, error: nil) { _, state in
                defer { given = true }
                state.pointee = given ? .noDataNow : .haveData
                return given ? nil : sound
            }
            return Array(UnsafeBufferPointer(start: out.floatChannelData![0], count: Int(out.frameLength) * Int(size)))
        }
    }
}
