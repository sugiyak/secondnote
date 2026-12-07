import Foundation
import Observation

/// Records this Mac's sound and, if wanted, a microphone.
@MainActor @Observable final class Recorder {
    private(set) var meetingID: UUID?
    private(set) var startedAt = Date.now
    private(set) var usesMicrophone = false
    private(set) var isStarting = false

    @ObservationIgnored private var system: SystemAudio?
    @ObservationIgnored private var microphone: Microphone?
    @ObservationIgnored private var systemWriter: ClipWriter?
    @ObservationIgnored private var microphoneWriter: ClipWriter?
    @ObservationIgnored private var activity: (any NSObjectProtocol)?

    var isRecording: Bool { meetingID != nil }
    var systemLevel: Float { systemWriter?.level ?? 0 }
    var microphoneLevel: Float { microphoneWriter?.level ?? 0 }
    var problem: String? { systemWriter?.error ?? microphoneWriter?.error }

    func start(meeting id: UUID, folder: URL, microphone microphoneID: String?) async throws {
        isStarting = true
        defer { isStarting = false }
        let began = ContinuousClock.now
        if let microphoneID {
            let writer = ClipWriter(folder: folder, kind: "microphone", began: began)
            let microphone = Microphone(writer: writer)
            try await microphone.start(id: microphoneID)
            self.microphone = microphone
            microphoneWriter = writer
        }
        do {
            let writer = ClipWriter(folder: folder, kind: "system", began: began)
            let system = SystemAudio(writer: writer)
            // The first time, this waits for the answer to macOS's permission question.
            try await Task.detached { try system.start() }.value
            self.system = system
            systemWriter = writer
        } catch {
            stop()
            throw error
        }
        usesMicrophone = microphoneID != nil
        startedAt = .now
        meetingID = id
        activity = ProcessInfo.processInfo.beginActivity(
            options: [.userInitiated, .idleSystemSleepDisabled], reason: "Recording a meeting")
    }

    func stop() {
        system?.stop()
        microphone?.stop()
        system = nil
        microphone = nil
        systemWriter = nil
        microphoneWriter = nil
        meetingID = nil
        if let activity { ProcessInfo.processInfo.endActivity(activity) }
        activity = nil
    }
}
