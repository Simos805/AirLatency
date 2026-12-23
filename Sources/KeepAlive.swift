import CoreAudio

/// Κρατάει ανοιχτή τη σύνδεση ήχου με έναν μη ακουστό ήχο (περίπου -100 dBFS).
/// Μιλάει κατευθείαν στη συσκευή με το μεγαλύτερο buffer, για όσο γίνεται λιγότερα ξυπνήματα της CPU.
final class KeepAlive {
    private(set) var device: AudioDeviceID?
    private var procID: AudioDeviceIOProcID?

    private static let render: AudioDeviceIOProc = { _, _, _, _, output, _, _ in
        for buffer in UnsafeMutableAudioBufferListPointer(output) {
            guard let data = buffer.mData else { continue }
            let samples = data.assumingMemoryBound(to: Float32.self)
            var noise: UInt32 = 0x9E37_79B9
            for i in 0..<Int(buffer.mDataByteSize) / MemoryLayout<Float32>.size {
                noise = noise &* 1_664_525 &+ 1_013_904_223
                samples[i] = noise & 0x8000_0000 == 0 ? 1e-5 : -1e-5
            }
        }
        return noErr
    }

    init() {
        // Χωρίς αυτό, ο ήχος που παίζει θα εμπόδιζε τον Mac να κοιμηθεί.
        Self.set(AudioObjectID(kAudioObjectSystemObject), kAudioHardwarePropertySleepingIsAllowed, UInt32(1))
    }

    /// nil για σταμάτημα.
    func run(on target: AudioDeviceID?) {
        guard target != device else { return }
        if let device, let procID {
            AudioDeviceStop(device, procID)
            AudioDeviceDestroyIOProcID(device, procID)
        }
        device = nil
        procID = nil
        guard let target else { return }

        Self.useLargestBuffer(target)
        var proc: AudioDeviceIOProcID?
        guard AudioDeviceCreateIOProcID(target, Self.render, nil, &proc) == noErr, let proc else { return }
        guard AudioDeviceStart(target, proc) == noErr else {
            AudioDeviceDestroyIOProcID(target, proc)
            return
        }
        device = target
        procID = proc
    }

    private static func useLargestBuffer(_ device: AudioDeviceID) {
        var address = AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyBufferFrameSizeRange,
                                                 mScope: kAudioObjectPropertyScopeOutput, mElement: kAudioObjectPropertyElementMain)
        var range = AudioValueRange()
        var size = UInt32(MemoryLayout<AudioValueRange>.size)
        guard AudioObjectGetPropertyData(device, &address, 0, nil, &size, &range) == noErr else { return }
        set(device, kAudioDevicePropertyBufferFrameSize, UInt32(min(range.mMaximum, 4096)))
    }

    private static func set(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector, _ value: UInt32) {
        var address = AudioObjectPropertyAddress(mSelector: selector, mScope: kAudioObjectPropertyScopeGlobal,
                                                 mElement: kAudioObjectPropertyElementMain)
        var value = value
        AudioObjectSetPropertyData(object, &address, 0, nil, UInt32(MemoryLayout<UInt32>.size), &value)
    }
}
