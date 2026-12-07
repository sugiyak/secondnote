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
    private var rateListener: AudioObjectPropertyListenerBlock?

    init(writer: ClipWriter) { self.writer = writer }

    func start() throws {
        try queue.sync {
            do { try open() } catch { close(); throw error }
        }
        // Plugging in headphones changes the output device, and the tap has to follow.
        let listener: AudioObjectPropertyListenerBlock = { [weak self] _, _ in self?.reopen() }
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

    private func reopen() {
        close()
        writer.startNewFile()
        do { try open() } catch {
            close()
            writer.report("The Mac's sound is no longer being recorded. Stop and start again. \(error.localizedDescription)")
        }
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
        // The tap may say 48,000 samples per second while the speakers, and so the sound that arrives,
        // run at 44,100. Believing the tap would make the recording too fast.
        let rate = try sampleRate()
        stream.mSampleRate = rate
        guard let format = AVAudioFormat(streamDescription: &stream) else { throw UserError("This Mac's sound format isn't supported.") }

        let writer = writer
        try check(AudioDeviceCreateIOProcIDWithBlock(&callback, device, queue) { _, input, _, _, _ in
            guard let buffer = AVAudioPCMBuffer(pcmFormat: format, bufferListNoCopy: input) else { return }
            writer.write(buffer)
        })
        try check(AudioDeviceStart(device, callback))

        let rateListener: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
            guard let self, let new = try? sampleRate(), new != rate else { return }
            reopen()
        }
        self.rateListener = rateListener
        address = Self.address(kAudioDevicePropertyNominalSampleRate)
        AudioObjectAddPropertyListenerBlock(device, &address, queue, rateListener)
    }

    private func sampleRate() throws -> Double {
        var rate = 0.0
        var size = UInt32(MemoryLayout.size(ofValue: rate))
        var address = Self.address(kAudioDevicePropertyNominalSampleRate)
        let status = AudioObjectGetPropertyData(device, &address, 0, nil, &size, &rate)
        guard status == noErr, rate > 0 else { throw UserError("This Mac's sound format isn't supported.") }
        return rate
    }

    private func close() {
        if let rateListener {
            var address = Self.address(kAudioDevicePropertyNominalSampleRate)
            AudioObjectRemovePropertyListenerBlock(device, &address, queue, rateListener)
        }
        rateListener = nil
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
