// Reads a file's first audio track as mono 32-bit float at a chosen rate.
// Apple decodes what it can (AAC, AC-3, E-AC-3); the engine decodes the rest
// (TrueHD, DTS, FLAC, Opus...). One AVAudioConverter then downmixes and
// resamples.
import AVFAudio
import CoreMedia
import CTunnel
import Foundation

final class AudioReader {
    let duration: Double
    let info: TNStreamInfo
    private let demuxer: OpaquePointer
    private var decoder: OpaquePointer? // the engine's, for audio Apple can't take
    private let input: AVAudioFormat
    private let output: AVAudioFormat
    private let converter: AVAudioConverter
    private var finished = false
    private var stopAt: Double?
    /// Where the first packet read since opening or seeking starts, in seconds.
    private(set) var startTime: Double?

    init(path: String, rate: Double) throws {
        var handle: OpaquePointer?
        let rc = tn_demuxer_open(path, &handle)
        guard rc == 0, let handle else { throw PlayerError.open(rc) }
        demuxer = handle
        duration = tn_demuxer_duration(handle)
        var found: TNStreamInfo?
        for index in 0..<tn_demuxer_stream_count(handle) {
            var stream = TNStreamInfo()
            if tn_demuxer_stream_info(handle, index, &stream) == 0, stream.kind == 2 { found = stream; break }
        }
        guard let found else {
            tn_demuxer_close(handle)
            throw PlayerError.unsupported("file: it has no audio")
        }
        info = found
        output = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: rate, channels: 1, interleaved: false)!
        if needsDecoding(found) {
            var engineDecoder: OpaquePointer?
            let rc = tn_audio_decoder_open(handle, found.index, &engineDecoder)
            guard rc == 0, let engineDecoder else {
                tn_demuxer_close(handle)
                throw PlayerError.open(rc)
            }
            decoder = engineDecoder
            let channels = Int(found.channels)
            let mask = found.channel_mask != 0 ? found.channel_mask : defaultChannelMask(channels)
            var layout: AVAudioChannelLayout?
            if let data = channelLayoutData(mask, channels) {
                layout = data.withUnsafeBytes { AVAudioChannelLayout(layout: $0.baseAddress!.assumingMemoryBound(to: AudioChannelLayout.self)) }
            }
            if let layout {
                input = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: Double(found.sample_rate), interleaved: true, channelLayout: layout)
            } else {
                input = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: Double(found.sample_rate),
                                      channels: AVAudioChannelCount(max(1, min(channels, 2))), interleaved: true)!
            }
        } else {
            input = AVAudioFormat(cmAudioFormatDescription: try makeAudioFormat(found))
        }
        guard let converter = AVAudioConverter(from: input, to: output) else {
            tn_demuxer_close(handle)
            throw PlayerError.unsupported("audio conversion from \(input)")
        }
        converter.downmix = true
        self.converter = converter
    }

    deinit {
        if let decoder { tn_audio_decoder_close(decoder) }
        tn_demuxer_close(demuxer)
    }

    /// Starts reading again from `seconds` (from the packet at or before it),
    /// stopping after `until`.
    func seek(to seconds: Double, until: Double? = nil) {
        tn_demuxer_seek(demuxer, seconds)
        stopAt = until
        finished = false
        startTime = nil
        converter.reset()
        if let decoder { tn_audio_decoder_flush(decoder) }
    }

    func stop(after seconds: Double?) { stopAt = seconds }

    /// The next block of mono audio, or nil at the end.
    func next(frames: AVAudioFrameCount = 32_768) throws -> AVAudioPCMBuffer? {
        guard !finished else { return nil }
        let block = AVAudioPCMBuffer(pcmFormat: output, frameCapacity: frames)!
        var error: NSError?
        let status = converter.convert(to: block, error: &error) { [self] _, inputStatus in
            if let buffer = nextInput() {
                inputStatus.pointee = .haveData
                return buffer
            }
            inputStatus.pointee = .endOfStream
            return nil
        }
        if status == .error { throw error ?? PlayerError.unsupported("audio conversion") }
        if status == .endOfStream { finished = true }
        return block.frameLength > 0 ? block : nil
    }

    /// Everything from here to the end (or the stop point), as one array.
    func readAll() throws -> [Float] {
        var samples: [Float] = []
        while let block = try next() {
            samples.append(contentsOf: UnsafeBufferPointer(start: block.floatChannelData![0], count: Int(block.frameLength)))
        }
        return samples
    }

    /// The next packet of our stream, as Apple wants it or decoded by the engine.
    private func nextInput() -> AVAudioBuffer? {
        var packet = TNPacket()
        while true {
            if let decoder {
                var frame = TNAudioFrame()
                if tn_audio_decoder_receive(decoder, &frame) == 0, frame.frames > 0 {
                    return pcmBuffer(frame)
                }
            }
            guard tn_demuxer_read(demuxer, &packet) == 0 else { return nil }
            guard packet.stream_index == info.index, packet.size > 0 else { continue }
            let time = streamTime(packet.pts, info).seconds
            if startTime == nil, time.isFinite { startTime = time }
            if let stopAt, time > stopAt { return nil }
            if let decoder {
                tn_audio_decoder_send(decoder, demuxer)
                continue
            }
            let buffer = AVAudioCompressedBuffer(format: input, packetCapacity: 1, maximumPacketSize: Int(packet.size))
            buffer.data.copyMemory(from: packet.data, byteCount: Int(packet.size))
            buffer.packetDescriptions!.pointee = AudioStreamPacketDescription(mStartOffset: 0, mVariableFramesInPacket: 0, mDataByteSize: UInt32(packet.size))
            buffer.packetCount = 1
            buffer.byteLength = UInt32(packet.size)
            return buffer
        }
    }

    private func pcmBuffer(_ frame: TNAudioFrame) -> AVAudioPCMBuffer? {
        guard let buffer = AVAudioPCMBuffer(pcmFormat: input, frameCapacity: AVAudioFrameCount(frame.frames)) else { return nil }
        let count = Int(frame.frames) * Int(input.channelCount)
        buffer.floatChannelData![0].update(from: frame.samples, count: min(count, Int(frame.frames) * Int(frame.channels)))
        buffer.frameLength = AVAudioFrameCount(frame.frames)
        return buffer
    }
}
