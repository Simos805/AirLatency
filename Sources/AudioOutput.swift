import CoreAudio
import Foundation

struct AudioOutput: Equatable {
    var id: AudioDeviceID
    var name: String
    var isBluetooth: Bool
    /// Ακουστικά Bluetooth της Apple: το μοντέλο είναι «προϊόν κατασκευαστής» και 4c = Apple.
    /// Έτσι αναγνωρίζονται ακόμα και αν έχουν μετονομαστεί (πιάνει και τα Beats).
    var isAirPods: Bool

    /// Εικονική συσκευή, π.χ. του Zoom. Δεν έχει νόημα να μένει ξύπνια.
    var isVirtual: Bool
    /// Σταθερό αναγνωριστικό για τις ρυθμίσεις: το μοντέλο δεν αλλάζει σε άλλη θύρα, το UID μπορεί.
    var key: String

    private static let systemObject = AudioObjectID(kAudioObjectSystemObject)
    private static let observed = [kAudioHardwarePropertyDefaultOutputDevice, kAudioHardwarePropertyDevices]

    static func current() -> AudioOutput? {
        var device = AudioDeviceID(0)
        guard read(systemObject, kAudioHardwarePropertyDefaultOutputDevice, &device), device != 0 else { return nil }
        return AudioOutput(device: device)
    }

    /// Όλες οι συνδεδεμένες έξοδοι ήχου.
    static func all() -> [AudioOutput] {
        var address = Self.address(kAudioHardwarePropertyDevices)
        var size = UInt32(0)
        guard AudioObjectGetPropertyDataSize(systemObject, &address, 0, nil, &size) == noErr else { return [] }
        var devices = [AudioDeviceID](repeating: 0, count: Int(size) / MemoryLayout<AudioDeviceID>.size)
        guard AudioObjectGetPropertyData(systemObject, &address, 0, nil, &size, &devices) == noErr else { return [] }
        return devices.prefix(Int(size) / MemoryLayout<AudioDeviceID>.size).filter { device in
            var streams = Self.address(kAudioDevicePropertyStreams, scope: kAudioObjectPropertyScopeOutput)
            var size = UInt32(0), hidden = UInt32(0)
            _ = read(device, kAudioDevicePropertyIsHidden, &hidden)
            return AudioObjectGetPropertyDataSize(device, &streams, 0, nil, &size) == noErr && size > 0 && hidden == 0
        }.map(AudioOutput.init(device:))
    }

    /// Ειδοποιεί όταν αλλάζει η έξοδος ή συνδέεται και αποσυνδέεται συσκευή.
    static func observe(_ block: @escaping AudioObjectPropertyListenerBlock) {
        for selector in observed {
            var address = Self.address(selector)
            AudioObjectAddPropertyListenerBlock(systemObject, &address, .main, block)
        }
    }

    static func stopObserving(_ block: @escaping AudioObjectPropertyListenerBlock) {
        for selector in observed {
            var address = Self.address(selector)
            AudioObjectRemovePropertyListenerBlock(systemObject, &address, .main, block)
        }
    }

    private static func string(_ device: AudioDeviceID, _ selector: AudioObjectPropertySelector) -> String? {
        var value: Unmanaged<CFString>?
        _ = read(device, selector, &value)
        return value.map { $0.takeRetainedValue() as String }
    }

    private static func address(_ selector: AudioObjectPropertySelector,
                                scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }

    private static func read<T>(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector, _ value: inout T) -> Bool {
        var address = Self.address(selector)
        var size = UInt32(MemoryLayout<T>.size)
        return withUnsafeMutablePointer(to: &value) {
            AudioObjectGetPropertyData(object, &address, 0, nil, &size, $0) == noErr
        }
    }
}

extension AudioOutput {
    init(device: AudioDeviceID) {
        let model = Self.string(device, kAudioDevicePropertyModelUID) ?? ""
        var transport = UInt32(0)
        _ = Self.read(device, kAudioDevicePropertyTransportType, &transport)
        id = device
        name = Self.string(device, kAudioObjectPropertyName) ?? L("unknown")
        isBluetooth = transport == kAudioDeviceTransportTypeBluetooth
        isAirPods = isBluetooth && (model.lowercased().hasSuffix(" 4c") || name.contains("AirPods"))
        isVirtual = transport == kAudioDeviceTransportTypeVirtual
        key = isAirPods ? Self.airPodsKey : model.isEmpty ? Self.string(device, kAudioDevicePropertyDeviceUID) ?? name : model
    }

    /// Όλα τα AirPods και τα Beats μαζί.
    static let airPodsKey = "airpods"
}
