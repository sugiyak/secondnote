import Core
import Foundation

/// Finds out who speaks when. macOS can't do this, so the app ships with NVIDIA's
/// Nemotron 3 Diarization model and the NeMo-Speech.cpp program that runs it.
enum SpeakerFinder {
    private struct Output: Decodable { let segments: [SpeakerRange] }

    static func ranges(in wav: URL) async throws -> [SpeakerRange] {
        guard let folder = Bundle.main.resourceURL?.appending(path: "speakers") else { return [] }
        let result = wav.deletingPathExtension().appendingPathExtension("speakers.json")
        defer { try? FileManager.default.removeItem(at: result) }

        let process = Process()
        process.executableURL = folder.appending(path: "bin/nemo-speech")
        process.arguments = [
            "diarize", wav.path, "--model", folder.appending(path: "Nemotron-3-Diarization.q8_0.gguf").path,
            "--format", "json", "--output", result.path, "--force",
        ]
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        process.qualityOfService = .userInitiated

        let status = try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (done: CheckedContinuation<Int32, Error>) in
                process.terminationHandler = { done.resume(returning: $0.terminationStatus) }
                do { try process.run() } catch {
                    process.terminationHandler = nil
                    done.resume(throwing: error)
                }
            }
        } onCancel: {
            if process.isRunning { process.terminate() }
        }
        try Task.checkCancellation()
        guard status == 0 else { throw UserError("The speaker model stopped with error \(status).") }
        return try JSONDecoder().decode(Output.self, from: Data(contentsOf: result)).segments
    }
}
