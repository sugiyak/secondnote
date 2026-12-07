import AVFoundation

struct UserError: LocalizedError {
    let errorDescription: String?
    init(_ message: String) { errorDescription = message }
}

/// A piece of audio and when it starts within the meeting.
struct Clip: Sendable {
    let url: URL
    var offset: TimeInterval = 0
}

enum Audio {
    /// Mixes clips (or the sound of one imported file) into what the speech models need:
    /// a 16,000 samples per second, single channel WAV file. Returns its length in seconds.
    static func render(_ clips: [Clip], to wav: URL) async throws -> TimeInterval {
        let composition = AVMutableComposition()
        for clip in clips {
            let asset = AVURLAsset(url: clip.url)
            let tracks: [AVAssetTrack]
            do { tracks = try await asset.loadTracks(withMediaType: .audio) } catch {
                throw UserError("“\(clip.url.lastPathComponent)” can't be opened. Try an MP3, M4A, WAV, MP4 or MOV file.")
            }
            for track in tracks {
                let range = try await track.load(.timeRange)
                guard range.duration > .zero else { continue }
                let target = composition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid)
                try target?.insertTimeRange(range, of: track, at: CMTime(seconds: clip.offset, preferredTimescale: 48_000))
            }
        }
        let tracks = composition.tracks
        guard !tracks.isEmpty else { throw UserError("There is no sound in this file.") }

        let reader = try AVAssetReader(asset: composition)
        let output = AVAssetReaderAudioMixOutput(audioTracks: tracks, audioSettings: [
            AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: 16_000, AVNumberOfChannelsKey: 1,
            AVLinearPCMBitDepthKey: 16, AVLinearPCMIsFloatKey: false,
            AVLinearPCMIsBigEndianKey: false, AVLinearPCMIsNonInterleaved: false,
        ])
        reader.add(output)
        let format = AVAudioFormat(commonFormat: .pcmFormatInt16, sampleRate: 16_000, channels: 1, interleaved: true)!
        let file = try AVAudioFile(
            forWriting: wav, settings: format.settings, commonFormat: .pcmFormatInt16, interleaved: true)

        guard reader.startReading() else { throw reader.error ?? UserError("The sound couldn't be read.") }
        while let sample = output.copyNextSampleBuffer() {
            try Task.checkCancellation()
            let frames = AVAudioFrameCount(CMSampleBufferGetNumSamples(sample))
            guard frames > 0, let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames) else { continue }
            buffer.frameLength = frames
            CMSampleBufferCopyPCMDataIntoAudioBufferList(
                sample, at: 0, frameCount: Int32(frames), into: buffer.mutableAudioBufferList)
            try file.write(from: buffer)
        }
        if let error = reader.error { throw error }
        return Double(file.length) / 16_000
    }

    /// Makes the small file that's kept for playback, about 20 MB per hour.
    static func compress(_ wav: URL, to m4a: URL) throws {
        let source = try AVAudioFile(forReading: wav)
        let target = try AVAudioFile(forWriting: m4a, settings: [
            AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 16_000,
            AVNumberOfChannelsKey: 1, AVEncoderBitRateKey: 48_000,
        ])
        let buffer = AVAudioPCMBuffer(pcmFormat: source.processingFormat, frameCapacity: 65_536)!
        while source.framePosition < source.length {
            try source.read(into: buffer)
            try target.write(from: buffer)
        }
    }
}
