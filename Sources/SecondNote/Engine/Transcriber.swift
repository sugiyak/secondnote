import AVFoundation
import Core
import Speech

/// Speech to text with the model built into macOS. It runs on this Mac.
enum Transcriber {
    static var isAvailable: Bool { SpeechTranscriber.isAvailable }

    static func words(in wav: URL, progress: @escaping @Sendable (Double) -> Void) async throws -> [Word] {
        let file = try AVAudioFile(forReading: wav)
        let duration = max(1, Double(file.length) / file.processingFormat.sampleRate)
        let transcriber = SpeechTranscriber(
            locale: Locale(identifier: "en_US"), transcriptionOptions: [], reportingOptions: [],
            attributeOptions: [.audioTimeRange])

        // The first time, macOS may have to download its English model.
        if let request = try await AssetInventory.assetInstallationRequest(supporting: [transcriber]) {
            try await request.downloadAndInstall()
        }

        let reader = Task {
            var words: [Word] = []
            for try await result in transcriber.results {
                for run in result.text.runs {
                    guard let range = run.audioTimeRange else { continue }
                    words.append(Word(
                        start: range.start.seconds, end: range.end.seconds,
                        text: String(result.text[run.range].characters)))
                }
                progress(min(1, result.range.end.seconds / duration))
            }
            return words
        }
        let analyzer = SpeechAnalyzer(modules: [transcriber])
        return try await withTaskCancellationHandler {
            if let last = try await analyzer.analyzeSequence(from: file) {
                try await analyzer.finalizeAndFinish(through: last)
            } else {
                await analyzer.cancelAndFinishNow()
            }
            return try await reader.value
        } onCancel: {
            reader.cancel()
            Task { await analyzer.cancelAndFinishNow() }
        }
    }
}
