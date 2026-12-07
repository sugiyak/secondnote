import AVFoundation

/// Records one microphone, such as the built-in one, a headset or a nearby iPhone.
final class Microphone: NSObject, AVCaptureAudioDataOutputSampleBufferDelegate, @unchecked Sendable {
    private let writer: ClipWriter
    private let queue = DispatchQueue(label: "secondnote.microphone", qos: .userInitiated)
    private let session = AVCaptureSession()

    init(writer: ClipWriter) { self.writer = writer }

    static var all: [AVCaptureDevice] {
        AVCaptureDevice.DiscoverySession(deviceTypes: [.microphone], mediaType: .audio, position: .unspecified).devices
    }

    func start(id: String) async throws {
        guard await AVCaptureDevice.requestAccess(for: .audio) else {
            throw UserError("SecondNote isn't allowed to use the microphone. You can change that in System Settings → Privacy & Security → Microphone, or choose “No microphone”.")
        }
        guard let device = AVCaptureDevice(uniqueID: id) else { throw UserError("That microphone is no longer connected.") }
        let input = try AVCaptureDeviceInput(device: device)
        let output = AVCaptureAudioDataOutput()
        output.setSampleBufferDelegate(self, queue: queue)
        guard session.canAddInput(input), session.canAddOutput(output) else {
            throw UserError("“\(device.localizedName)” can't be used for recording.")
        }
        session.addInput(input)
        session.addOutput(output)
        // Starting can take a second or two, so it must not block the window.
        await withCheckedContinuation { done in
            queue.async { self.session.startRunning(); done.resume() }
        }
        guard session.isRunning else { throw UserError("“\(device.localizedName)” didn't start.") }
    }

    func stop() {
        queue.sync { session.stopRunning(); writer.startNewFile() }
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput sample: CMSampleBuffer, from connection: AVCaptureConnection) {
        guard let description = sample.formatDescription else { return }
        let format = AVAudioFormat(cmAudioFormatDescription: description)
        try? sample.withAudioBufferList { list, _ in
            guard let buffer = AVAudioPCMBuffer(pcmFormat: format, bufferListNoCopy: list.unsafePointer) else { return }
            writer.write(buffer)
        }
    }
}
