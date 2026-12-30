// Apple's own voice separator (AUSoundIsolation, part of macOS since 13), used on blocks of plain
// samples: sound in, only the voices out, a little later. From prototype 8.
import AudioToolbox

final class VoiceIsolator {
    enum Model: Float { case best = 0, standard = 1 } // kAUSoundIsolationSoundType_…
    let channels: Int
    let sampleRate: Double
    let maxFrames: Int
    private var unit: AudioUnit?
    private var time = AudioTimeStamp()
    private var source: [UnsafePointer<Float>] = []
    private let list: UnsafeMutableAudioBufferListPointer

    /// macOS loads the separator when the first one is made, which takes a quarter of a second; the
    /// next ones take a few milliseconds. So whoever needs one soon asks for this first, away from
    /// the film's own queue.
    static let loaded: Bool = VoiceIsolator(channels: 1, sampleRate: 48_000, model: .best, maxFrames: 256) != nil

    /// nil when this Mac's macOS doesn't take the format.
    init?(channels: Int, sampleRate: Double, model: Model, maxFrames: Int = 1024) {
        self.channels = channels
        self.sampleRate = sampleRate
        self.maxFrames = maxFrames
        list = AudioBufferList.allocate(maximumBuffers: channels)
        var what = AudioComponentDescription(componentType: kAudioUnitType_Effect, componentSubType: kAudioUnitSubType_AUSoundIsolation,
                                             componentManufacturer: kAudioUnitManufacturer_Apple, componentFlags: 0, componentFlagsMask: 0)
        guard let component = AudioComponentFindNext(nil, &what), AudioComponentInstanceNew(component, &unit) == noErr, let unit else { return nil }
        var format = AudioStreamBasicDescription(
            mSampleRate: sampleRate, mFormatID: kAudioFormatLinearPCM,
            mFormatFlags: kAudioFormatFlagIsFloat | kAudioFormatFlagIsPacked | kAudioFormatFlagIsNonInterleaved,
            mBytesPerPacket: 4, mFramesPerPacket: 1, mBytesPerFrame: 4, mChannelsPerFrame: UInt32(channels), mBitsPerChannel: 32, mReserved: 0)
        let size = UInt32(MemoryLayout<AudioStreamBasicDescription>.size)
        var most = UInt32(maxFrames)
        var callback = AURenderCallbackStruct(inputProc: { me, _, _, _, frames, data in
            let me = Unmanaged<VoiceIsolator>.fromOpaque(me).takeUnretainedValue()
            guard let data = UnsafeMutableAudioBufferListPointer(data) else { return -1 }
            for (c, buffer) in data.enumerated() where c < me.source.count {
                buffer.mData?.copyMemory(from: me.source[c], byteCount: Int(frames) * 4)
            }
            return noErr
        }, inputProcRefCon: Unmanaged.passUnretained(self).toOpaque())
        var started: OSStatus = -1
        guard AudioUnitSetProperty(unit, kAudioUnitProperty_StreamFormat, kAudioUnitScope_Input, 0, &format, size) == noErr,
              AudioUnitSetProperty(unit, kAudioUnitProperty_StreamFormat, kAudioUnitScope_Output, 0, &format, size) == noErr,
              AudioUnitSetProperty(unit, kAudioUnitProperty_MaximumFramesPerSlice, kAudioUnitScope_Global, 0, &most, 4) == noErr,
              AudioUnitSetProperty(unit, kAudioUnitProperty_SetRenderCallback, kAudioUnitScope_Input, 0, &callback,
                                   UInt32(MemoryLayout<AURenderCallbackStruct>.size)) == noErr,
              AudioUnitSetParameter(unit, 1, kAudioUnitScope_Global, 0, model.rawValue, 0) == noErr,
              AudioUnitSetParameter(unit, 0, kAudioUnitScope_Global, 0, 100, 0) == noErr,
              { started = AudioUnitInitialize(unit); return started == noErr }() else { log("sound: the voice separator didn't start (\(started))"); return nil }
        time.mFlags = .sampleTimeValid
    }

    /// One for `sampleRate`: `old`, emptied, if it's for the same, or a new one. (One in hundreds of
    /// new ones didn't start, in a film that was changed eight times in a second: so it's tried again.)
    static func ready(sampleRate: Double, maxFrames: Int, old: VoiceIsolator?) -> VoiceIsolator? {
        if let old, old.sampleRate == sampleRate, old.maxFrames == maxFrames { old.reset(); return old }
        for _ in 0..<3 {
            if let new = VoiceIsolator(channels: 1, sampleRate: sampleRate, model: .best, maxFrames: maxFrames) { return new }
            usleep(3000)
        }
        return nil
    }

    deinit {
        if let unit { AudioUnitUninitialize(unit); AudioComponentInstanceDispose(unit) }
        free(list.unsafeMutablePointer)
    }

    /// How late the voices come, as the unit itself says it, in seconds.
    var latency: Double {
        var value = 0.0, size = UInt32(8)
        guard let unit, AudioUnitGetProperty(unit, kAudioUnitProperty_Latency, kAudioUnitScope_Global, 0, &value, &size) == noErr else { return 0 }
        return value
    }

    func reset() {
        if let unit { AudioUnitReset(unit, kAudioUnitScope_Global, 0) }
    }

    /// `frames` samples of every channel in, as many out.
    @discardableResult
    func process(_ input: [UnsafePointer<Float>], into output: [UnsafeMutablePointer<Float>], frames: Int) -> OSStatus {
        guard let unit, frames <= maxFrames else { return -1 }
        source = input
        for c in 0..<channels {
            list[c] = AudioBuffer(mNumberChannels: 1, mDataByteSize: UInt32(frames * 4), mData: output[c])
        }
        var flags = AudioUnitRenderActionFlags()
        let status = AudioUnitRender(unit, &flags, &time, 0, UInt32(frames), list.unsafeMutablePointer)
        // The unit may answer from a buffer of its own.
        if status == noErr {
            for c in 0..<channels where list[c].mData != UnsafeMutableRawPointer(output[c]) {
                output[c].update(from: list[c].mData!.assumingMemoryBound(to: Float.self), count: frames)
            }
        }
        time.mSampleTime += Double(frames)
        return status
    }
}
