// The speakers the Mac plays its sound on: which they are, and how late.
import CoreAudio
import Foundation

enum Speakers {
    /// Posted on the main thread when it's another pair.
    static let changed = Notification.Name("app.tunnel.speakersChanged")
    /// Self-tests plug in what they like.
    nonisolated(unsafe) static var pretend: String?

    /// Always the same for the same speakers. Nil: there are none.
    static var current: String? {
        if let pretend { return pretend }
        guard let device else { return nil }
        var uid: Unmanaged<CFString>?
        var address = property(kAudioDevicePropertyDeviceUID), size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        guard AudioObjectGetPropertyData(device, &address, 0, nil, &size, &uid) == noErr else { return nil }
        return uid?.takeRetainedValue() as String?
    }

    /// Whether they're on Bluetooth, and so go to sleep between sounds (WirelessSpeakers.swift). Asks the Mac's sound:
    /// not on the main thread.
    static var areWireless: Bool {
        if let pretendWireless { return pretendWireless }
        guard let device else { return false }
        var kind: UInt32 = 0, size = UInt32(MemoryLayout<UInt32>.size), address = property(kAudioDevicePropertyTransportType)
        guard AudioObjectGetPropertyData(device, &address, 0, nil, &size, &kind) == noErr else { return false }
        return kind == kAudioDeviceTransportTypeBluetooth || kind == kAudioDeviceTransportTypeBluetoothLE
    }
    nonisolated(unsafe) static var pretendWireless: Bool?

    /// Whether this app has the speakers running right now (for tests).
    static var areRunning: Bool {
        var runs: UInt32 = 0, size = UInt32(MemoryLayout<UInt32>.size), address = property(kAudioDevicePropertyDeviceIsRunning)
        guard let device, AudioObjectGetPropertyData(device, &address, 0, nil, &size, &runs) == noErr else { return false }
        return runs != 0
    }

    /// How much later than macOS hands it over the sound comes out, in seconds, as they say themselves:
    /// macOS makes up for that by using up the sound so much earlier. Wireless ones take their time, and
    /// AirPlay two seconds. (0 until `watch` has asked them.)
    static var delay: Double { lock.withLock { known } }
    nonisolated(unsafe) private static var known = 0.0
    private static let lock = NSLock()

    /// Starts telling (once). The first call waits for the Mac's sound to answer, so not on the caller's thread.
    static func watch() { _ = watching }
    private static let watching: Void = {
        DispatchQueue.global(qos: .userInitiated).async {
            ask()
            var address = property(kAudioHardwarePropertyDefaultOutputDevice)
            AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &address, .global(qos: .userInitiated)) { _, _ in
                ask()
                DispatchQueue.main.async { NotificationCenter.default.post(name: changed, object: nil) }
            }
        }
    }()

    /// For tests: another pair of speakers, which only this app sees and which plays on the Mac's own.
    static func madeForTest() -> (uid: String, remove: () -> Void)? {
        guard let under = current else { return nil }
        let uid = "app.tunnel.test.\(ProcessInfo.processInfo.processIdentifier)"
        var made = AudioObjectID(kAudioObjectUnknown)
        let about: [String: Any] = [kAudioAggregateDeviceUIDKey: uid, kAudioAggregateDeviceNameKey: "Tunnel's test", kAudioAggregateDeviceIsPrivateKey: 1,
                                    kAudioAggregateDeviceSubDeviceListKey: [[kAudioSubDeviceUIDKey: under]]]
        guard AudioHardwareCreateAggregateDevice(about as CFDictionary, &made) == noErr else { return nil }
        return (uid, { AudioHardwareDestroyAggregateDevice(made) })
    }

    private static func ask() {
        let late = device.map(delay(of:)) ?? 0
        lock.withLock { known = late }
    }

    private static func delay(of device: AudioObjectID) -> Double {
        func number(_ selector: AudioObjectPropertySelector) -> UInt32 {
            var value: UInt32 = 0, size = UInt32(MemoryLayout<UInt32>.size), address = property(selector, kAudioObjectPropertyScopeOutput)
            return AudioObjectGetPropertyData(device, &address, 0, nil, &size, &value) == noErr ? value : 0
        }
        if number(kAudioDevicePropertyTransportType) == kAudioDeviceTransportTypeAirPlay { return 3 }
        var rate = 0.0, size = UInt32(MemoryLayout<Double>.size), address = property(kAudioDevicePropertyNominalSampleRate)
        guard AudioObjectGetPropertyData(device, &address, 0, nil, &size, &rate) == noErr, rate > 0 else { return 0 }
        let frames = number(kAudioDevicePropertyLatency) + number(kAudioDevicePropertySafetyOffset) + number(kAudioDevicePropertyBufferFrameSize)
        return min(3, Double(frames) / rate)
    }

    private static var device: AudioObjectID? {
        var device = AudioObjectID(kAudioObjectUnknown), size = UInt32(MemoryLayout<AudioObjectID>.size), address = property(kAudioHardwarePropertyDefaultOutputDevice)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &device) == noErr, device != kAudioObjectUnknown else { return nil }
        return device
    }

    private static func property(_ selector: AudioObjectPropertySelector, _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }
}
