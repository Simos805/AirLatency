import CoreAudio
import Foundation

struct AudioOutput: Equatable {
    var id: AudioDeviceID
    var name: String
    var isBluetooth: Bool
    /// Ακουστικά Bluetooth της Apple: το μοντέλο είναι «προϊόν κατασκευαστής» και 4c = Apple.
    /// Έτσι αναγνωρίζονται ακόμα και αν έχουν μετονομαστεί (πιάνει και τα Beats).
    var isAirPods: Bool

    private static var defaultDeviceAddress = AudioObjectPropertyAddress(
        mSelector: kAudioHardwarePropertyDefaultOutputDevice,
        mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)

    static func current() -> AudioOutput? {
        var device = AudioDeviceID(0)
        guard read(AudioObjectID(kAudioObjectSystemObject),
                   kAudioHardwarePropertyDefaultOutputDevice, &device), device != 0 else { return nil }
        var name: Unmanaged<CFString>?
        _ = read(device, kAudioObjectPropertyName, &name)
        var model: Unmanaged<CFString>?
        _ = read(device, kAudioDevicePropertyModelUID, &model)
        let modelID = model.map { $0.takeRetainedValue() as String } ?? ""
        var transport = UInt32(0)
        _ = read(device, kAudioDevicePropertyTransportType, &transport)
        let title = name.map { $0.takeRetainedValue() as String } ?? L("unknown")
        let isBluetooth = transport == kAudioDeviceTransportTypeBluetooth
        return AudioOutput(id: device, name: title, isBluetooth: isBluetooth,
                           isAirPods: isBluetooth && (modelID.lowercased().hasSuffix(" 4c") || title.contains("AirPods")))
    }

    static func observe(_ block: @escaping AudioObjectPropertyListenerBlock) {
        AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &defaultDeviceAddress, .main, block)
    }

    static func stopObserving(_ block: @escaping AudioObjectPropertyListenerBlock) {
        AudioObjectRemovePropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &defaultDeviceAddress, .main, block)
    }

    private static func read<T>(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector, _ value: inout T) -> Bool {
        var address = AudioObjectPropertyAddress(
            mSelector: selector, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        var size = UInt32(MemoryLayout<T>.size)
        return withUnsafeMutablePointer(to: &value) {
            AudioObjectGetPropertyData(object, &address, 0, nil, &size, $0) == noErr
        }
    }
}
