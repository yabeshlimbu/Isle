import AudioToolbox
import Combine
import CoreAudio
import Foundation

/// Changes the output volume when the user scrolls on the island.
final class VolumeModel: ObservableObject {
    /// 0...1 while the level line is showing, otherwise nil.
    @Published private(set) var level: Double?
    private var hideWork: DispatchWorkItem?

    /// Does nothing for outputs without a software volume (many HDMI screens).
    func change(by delta: Double) {
        guard let device = Self.outputDevice(), let current = Self.volume(of: device) else { return }
        let new = min(max(current + delta, 0), 1)
        guard Self.set(Float32(new), for: device) else { return }
        if delta > 0 { Self.unmute(device) }
        level = new
        hideWork?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.level = nil }
        hideWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2, execute: work)
    }

    // MARK: CoreAudio

    private static func address(_ selector: AudioObjectPropertySelector,
                                scope: AudioObjectPropertyScope = kAudioDevicePropertyScopeOutput) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }

    private static func outputDevice() -> AudioDeviceID? {
        var a = address(kAudioHardwarePropertyDefaultOutputDevice, scope: kAudioObjectPropertyScopeGlobal)
        var device = AudioDeviceID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        let status = AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &a, 0, nil, &size, &device)
        return status == noErr && device != kAudioObjectUnknown ? device : nil
    }

    private static func volume(of device: AudioDeviceID) -> Double? {
        var a = address(kAudioHardwareServiceDeviceProperty_VirtualMainVolume)
        var value = Float32(0)
        var size = UInt32(MemoryLayout<Float32>.size)
        guard AudioObjectGetPropertyData(device, &a, 0, nil, &size, &value) == noErr else { return nil }
        return Double(value)
    }

    private static func set(_ value: Float32, for device: AudioDeviceID) -> Bool {
        var a = address(kAudioHardwareServiceDeviceProperty_VirtualMainVolume)
        var value = value
        return AudioObjectSetPropertyData(device, &a, 0, nil, UInt32(MemoryLayout<Float32>.size), &value) == noErr
    }

    private static func unmute(_ device: AudioDeviceID) {
        var a = address(kAudioDevicePropertyMute)
        var off = UInt32(0)
        _ = AudioObjectSetPropertyData(device, &a, 0, nil, UInt32(MemoryLayout<UInt32>.size), &off)
    }
}
