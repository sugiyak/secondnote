import AVFoundation
import CoreAudio

/// Records what this Mac plays, such as the other people in a video call. It uses a Core Audio "tap",
/// which needs the System Audio Recording permission but never sees the screen.
final class SystemAudio: @unchecked Sendable {
    private let writer: ClipWriter
    private let queue = DispatchQueue(label: "secondnote.system-audio", qos: .userInitiated)
    private var tap = AudioObjectID(kAudioObjectUnknown)
    private var device = AudioObjectID(kAudioObjectUnknown)
    private var callback: AudioDeviceIOProcID?
    private var listener: AudioObjectPropertyListenerBlock?

    init(writer: ClipWriter) { self.writer = writer }

    func start() throws {
        try queue.sync { try open() }
        // Plugging in headphones changes the output device, and the tap has to follow.
        let listener: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
            guard let self else { return }
            close()
            writer.startNewFile()
            try? open()
        }
        self.listener = listener
        var address = Self.defaultOutput
        AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &address, queue, listener)
    }

    func stop() {
        var address = Self.defaultOutput
        if let listener {
            AudioObjectRemovePropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &address, queue, listener)
        }
        listener = nil
        queue.sync { close(); writer.startNewFile() }
    }

    private func open() throws {
        let description = CATapDescription(monoGlobalTapButExcludeProcesses: [])
        description.name = "SecondNote"
        description.isPrivate = true
        description.muteBehavior = .unmuted
        try check(AudioHardwareCreateProcessTap(description, &tap))

        // A tap can't be read directly. It has to be part of a (hidden) audio device.
        let output = try Self.outputDeviceUID()
        try check(AudioHardwareCreateAggregateDevice([
            kAudioAggregateDeviceNameKey: "SecondNote",
            kAudioAggregateDeviceUIDKey: UUID().uuidString,
            kAudioAggregateDeviceMainSubDeviceKey: output,
            kAudioAggregateDeviceIsPrivateKey: true,
            kAudioAggregateDeviceIsStackedKey: false,
            kAudioAggregateDeviceTapAutoStartKey: true,
            kAudioAggregateDeviceSubDeviceListKey: [[kAudioSubDeviceUIDKey: output]],
            kAudioAggregateDeviceTapListKey: [[
                kAudioSubTapUIDKey: description.uuid.uuidString, kAudioSubTapDriftCompensationKey: true,
            ]],
        ] as CFDictionary, &device))

        var address = Self.address(kAudioTapPropertyFormat)
        var stream = AudioStreamBasicDescription()
        var size = UInt32(MemoryLayout.size(ofValue: stream))
        try check(AudioObjectGetPropertyData(tap, &address, 0, nil, &size, &stream))
        guard let format = AVAudioFormat(streamDescription: &stream) else { throw UserError("This Mac's sound format isn't supported.") }

        let writer = writer
        try check(AudioDeviceCreateIOProcIDWithBlock(&callback, device, queue) { _, input, _, _, _ in
            guard let buffer = AVAudioPCMBuffer(pcmFormat: format, bufferListNoCopy: input) else { return }
            writer.write(buffer)
        })
        try check(AudioDeviceStart(device, callback))
    }

    private func close() {
        if let callback {
            AudioDeviceStop(device, callback)
            AudioDeviceDestroyIOProcID(device, callback)
        }
        callback = nil
        if device != kAudioObjectUnknown { AudioHardwareDestroyAggregateDevice(device) }
        if tap != kAudioObjectUnknown { AudioHardwareDestroyProcessTap(tap) }
        device = AudioObjectID(kAudioObjectUnknown)
        tap = AudioObjectID(kAudioObjectUnknown)
    }

    private func check(_ status: OSStatus) throws {
        guard status != noErr else { return }
        close()
        throw UserError("This Mac's sound can't be recorded (error \(status)).")
    }

    private static func address(_ selector: AudioObjectPropertySelector) -> AudioObjectPropertyAddress {
        .init(mSelector: selector, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
    }
    private static var defaultOutput: AudioObjectPropertyAddress { address(kAudioHardwarePropertyDefaultOutputDevice) }

    private static func outputDeviceUID() throws -> String {
        var id = AudioObjectID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout.size(ofValue: id))
        var address = defaultOutput
        AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &id)

        var uid: Unmanaged<CFString>?
        size = UInt32(MemoryLayout.size(ofValue: uid))
        address = self.address(kAudioDevicePropertyDeviceUID)
        guard AudioObjectGetPropertyData(id, &address, 0, nil, &size, &uid) == noErr, let uid else {
            throw UserError("This Mac has no sound output to record.")
        }
        return uid.takeRetainedValue() as String
    }
}
