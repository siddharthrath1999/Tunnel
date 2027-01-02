// Wireless headphones and speakers stay awake while a film is paused for a while (D138). macOS lets go of them three to
// eight seconds after the sound stops, and they need a moment to wake: the first seconds after a pause were missing.
// So for two minutes after a pause, and again whenever the viewer touches the film, they're given a sound nobody can
// hear. Not for longer: they have a battery, and a phone that shares them wants its turn.
import AudioToolbox
import CoreAudio
import Foundation

@MainActor
final class WirelessSpeakers {
    static let shared = WirelessSpeakers()
    /// How long after a pause, or the viewer's last touch.
    static var patience = 120.0

    private var wanting: Set<ObjectIdentifier> = []
    private var wakes = 0
    private let player = QuietPlayer()
    private var observer: NSObjectProtocol?

    private init() {
        observer = NotificationCenter.default.addObserver(forName: Speakers.changed, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { // the sound goes somewhere else now
                guard let self, self.isWanted else { return }
                self.player.set(false)
                self.player.set(true)
            }
        }
    }

    private var isWanted: Bool { !wanting.isEmpty || wakes > 0 }

    /// A film says whether it needs them awake (again and again: only a change does anything).
    func film(_ film: AnyObject, needs: Bool) {
        let before = isWanted
        if needs { wanting.insert(ObjectIdentifier(film)) } else { wanting.remove(ObjectIdentifier(film)) }
        if isWanted != before { player.set(isWanted) }
    }

    /// A film is about to open: they wake up meanwhile.
    func wake(for seconds: Double = 5) {
        let before = isWanted
        wakes += 1
        if !before { player.set(true) }
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { [weak self] in
            guard let self else { return }
            wakes -= 1
            if !isWanted { player.set(false) }
        }
    }
}

/// Plays what nobody can hear: noise a thirty-thousandth as loud as a film can be. (Not silence: some headphones turn
/// themselves off when they hear nothing at all.)
private final class QuietPlayer: @unchecked Sendable {
    private let queue = DispatchQueue(label: "app.tunnel.wireless", qos: .userInitiated)
    private var unit: AudioUnit? // on `queue`, as starting and stopping them can take a while

    func set(_ plays: Bool) { queue.async { [self] in plays ? start() : stop() } }

    private func start() {
        guard unit == nil, Speakers.areWireless else { return }
        var kind = AudioComponentDescription(componentType: kAudioUnitType_Output, componentSubType: kAudioUnitSubType_DefaultOutput,
                                             componentManufacturer: kAudioUnitManufacturer_Apple, componentFlags: 0, componentFlagsMask: 0)
        var made: AudioUnit?
        guard let component = AudioComponentFindNext(nil, &kind), AudioComponentInstanceNew(component, &made) == noErr, let made else { return }
        var callback = AURenderCallbackStruct(inputProc: { _, _, _, _, frames, buffers in
            guard let buffers = UnsafeMutableAudioBufferListPointer(buffers) else { return noErr }
            for buffer in buffers {
                guard let samples = buffer.mData?.assumingMemoryBound(to: Float.self) else { continue }
                var random = UInt32(truncatingIfNeeded: mach_absolute_time()) | 1
                for index in 0..<Int(buffer.mDataByteSize) / MemoryLayout<Float>.size {
                    random ^= random << 13; random ^= random >> 17; random ^= random << 5
                    samples[index] = (Float(random >> 8) / Float(1 << 24) - 0.5) / 16384
                }
            }
            return noErr
        }, inputProcRefCon: nil)
        let size = UInt32(MemoryLayout<AURenderCallbackStruct>.size)
        guard AudioUnitSetProperty(made, kAudioUnitProperty_SetRenderCallback, kAudioUnitScope_Input, 0, &callback, size) == noErr,
              AudioUnitInitialize(made) == noErr, AudioOutputUnitStart(made) == noErr else {
            AudioComponentInstanceDispose(made)
            return
        }
        unit = made
        Trace.note("wireless speakers: kept awake")
    }

    private func stop() {
        guard let unit else { return }
        self.unit = nil
        AudioOutputUnitStop(unit)
        AudioUnitUninitialize(unit)
        AudioComponentInstanceDispose(unit)
        Trace.note("wireless speakers: may sleep")
    }
}
