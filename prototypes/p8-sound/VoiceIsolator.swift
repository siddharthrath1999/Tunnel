// Apple's own voice separator (AUSoundIsolation, part of macOS since 13),
// used on blocks of plain samples: sound in, only the voices out, a little later.
import AudioToolbox
import Foundation

final class VoiceIsolator {
    enum Model: Float { case best = 0, standard = 1 } // kAUSoundIsolationSoundType_…
    let channels: Int
    let sampleRate: Double
    let maxFrames: Int
    private var unit: AudioUnit?
    private var time = AudioTimeStamp()
    private var source: [UnsafePointer<Float>] = []
    private let list: UnsafeMutableAudioBufferListPointer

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
        guard AudioUnitSetProperty(unit, kAudioUnitProperty_StreamFormat, kAudioUnitScope_Input, 0, &format, size) == noErr,
              AudioUnitSetProperty(unit, kAudioUnitProperty_StreamFormat, kAudioUnitScope_Output, 0, &format, size) == noErr,
              AudioUnitSetProperty(unit, kAudioUnitProperty_MaximumFramesPerSlice, kAudioUnitScope_Global, 0, &most, 4) == noErr,
              AudioUnitSetProperty(unit, kAudioUnitProperty_SetRenderCallback, kAudioUnitScope_Input, 0, &callback,
                                   UInt32(MemoryLayout<AURenderCallbackStruct>.size)) == noErr,
              AudioUnitSetParameter(unit, 1, kAudioUnitScope_Global, 0, model.rawValue, 0) == noErr,
              AudioUnitSetParameter(unit, 0, kAudioUnitScope_Global, 0, 100, 0) == noErr,
              AudioUnitInitialize(unit) == noErr else { return nil }
        time.mFlags = .sampleTimeValid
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
