import AVFoundation
import Synchronization

/// Writes sound to disk while it's being recorded, so a crash loses nothing.
/// Each file name holds its start time in milliseconds, e.g. "microphone-120.caf".
/// `write` and `startNewFile` must always be called on the same queue.
final class ClipWriter: @unchecked Sendable {
    private let folder: URL
    private let kind: String
    private let began: ContinuousClock.Instant
    private var file: AVAudioFile?
    private let shared = Mutex<(level: Float, error: String?)>((0, nil))

    init(folder: URL, kind: String, began: ContinuousClock.Instant) {
        self.folder = folder
        self.kind = kind
        self.began = began
    }

    /// Loudness of the latest sound, 0 to 1.
    var level: Float { shared.withLock { $0.level } }
    var error: String? { shared.withLock { $0.error } }

    func write(_ buffer: AVAudioPCMBuffer) {
        guard buffer.frameLength > 0 else { return }
        do {
            // Another microphone or speaker can have another format, which needs another file.
            if file == nil || file?.processingFormat != buffer.format {
                let length = Double(buffer.frameLength) / buffer.format.sampleRate
                let passed = (ContinuousClock.now - began) / .seconds(1)
                let name = "\(kind)-\(Int(max(0, passed - length) * 1000)).caf"
                file = try AVAudioFile(
                    forWriting: folder.appending(path: name), settings: buffer.format.settings,
                    commonFormat: buffer.format.commonFormat, interleaved: buffer.format.isInterleaved)
            }
            try file?.write(from: buffer)
        } catch {
            report(error.localizedDescription)
        }
        let level = Self.loudness(of: buffer)
        shared.withLock { $0.level = level }
    }

    func startNewFile() { file = nil }
    func report(_ message: String) { shared.withLock { $0.error = message; $0.level = 0 } }

    private static func loudness(of buffer: AVAudioPCMBuffer) -> Float {
        let count = Int(buffer.frameLength) * (buffer.format.isInterleaved ? Int(buffer.format.channelCount) : 1)
        var sum: Float = 0
        if let samples = buffer.floatChannelData?[0] {
            for i in 0..<count { sum += samples[i] * samples[i] }
        } else if let samples = buffer.int16ChannelData?[0] {
            for i in 0..<count { let s = Float(samples[i]) / 32_768; sum += s * s }
        }
        let decibels = 10 * log10(max(sum / Float(max(count, 1)), 1e-10))
        return min(1, max(0, (decibels + 60) / 55)) // -60 dB shows as silence, -5 dB as full
    }

    /// The clips in a meeting's folder, with the start times from their names.
    /// The meeting begins with the first sound, not with the wait before it.
    static func clips(in folder: URL) -> [Clip] {
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        let clips: [Clip] = files.filter { $0.pathExtension == "caf" }.compactMap { url in
            let name = url.deletingPathExtension().lastPathComponent
            guard let ms = name.split(separator: "-").last.flatMap({ Double($0) }) else { return nil }
            return Clip(url: url, offset: ms / 1000)
        }
        let first = clips.map(\.offset).min() ?? 0
        return clips.map { Clip(url: $0.url, offset: $0.offset - first) }
    }
}
