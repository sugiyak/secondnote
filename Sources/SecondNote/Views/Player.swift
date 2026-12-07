import AVFoundation
import Core
import Observation
import SwiftUI

/// Plays a meeting's sound, so anything in the notes can be checked by listening.
@MainActor @Observable final class Player {
    private(set) var isPlaying = false
    private(set) var time: TimeInterval = 0
    @ObservationIgnored private let player: AVPlayer
    @ObservationIgnored private var observer: Any?

    init(url: URL) {
        player = AVPlayer(url: url)
        observer = player.addPeriodicTimeObserver(forInterval: CMTime(value: 1, timescale: 5), queue: .main) { [weak self] time in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.time = time.seconds
                self.isPlaying = self.player.timeControlStatus != .paused
            }
        }
    }

    func toggle() {
        if isPlaying { player.pause() } else { player.play() }
        isPlaying.toggle()
    }

    func move(to seconds: TimeInterval) {
        time = seconds
        player.seek(to: CMTime(seconds: seconds, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
    }

    func play(from seconds: TimeInterval) {
        move(to: seconds)
        player.play()
        isPlaying = true
    }

    func stop() {
        player.pause()
        if let observer { player.removeTimeObserver(observer) }
        observer = nil
    }
}

struct PlayerBar: View {
    let player: Player
    let duration: TimeInterval

    var body: some View {
        HStack(spacing: 12) {
            Button(player.isPlaying ? "Pause" : "Play", systemImage: player.isPlaying ? "pause.fill" : "play.fill") { player.toggle() }
                .labelStyle(.iconOnly).buttonStyle(.plain).font(.title2).frame(width: 24)
                .keyboardShortcut("p", modifiers: .command)
            Text(clock(player.time)).monospacedDigit()
            Slider(value: Binding(get: { min(player.time, duration) }, set: { player.move(to: $0) }), in: 0...max(duration, 1))
                .controlSize(.small).accessibilityLabel("Position")
            Text(clock(duration)).monospacedDigit().foregroundStyle(.secondary)
        }
        .padding(.horizontal, 20).padding(.vertical, 10)
        .background(.bar)
    }
}

/// A time that plays the recording from there.
struct TimeButton: View {
    let time: TimeInterval
    let player: Player

    var body: some View {
        Button(clock(time)) { player.play(from: time) }
            .buttonStyle(.plain).font(.caption.monospacedDigit()).foregroundStyle(Color.brand)
            .help("Listen from here")
            .accessibilityLabel("Listen from \(clock(time))")
    }
}
