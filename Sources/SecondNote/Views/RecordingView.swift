import Core
import SwiftUI

struct RecordingView: View {
    let stop: () -> Void
    @Environment(Recorder.self) private var recorder

    var body: some View {
        VStack(spacing: 26) {
            TimelineView(.periodic(from: .now, by: 0.1)) { context in
                VStack(spacing: 26) {
                    Label("Recording", systemImage: "record.circle").foregroundStyle(.red).font(.headline)
                    Text(clock(context.date.timeIntervalSince(recorder.startedAt)))
                        .font(.system(size: 56, weight: .light).monospacedDigit())
                    VStack(spacing: 12) {
                        meter("Mac sound", "speaker.wave.2", recorder.systemLevel)
                        if recorder.usesMicrophone { meter("Microphone", "mic", recorder.microphoneLevel) }
                    }
                    if let problem = recorder.problem { Text(problem).foregroundStyle(.red) }
                }
            }
            Button(action: stop) { Text("Stop and write notes").padding(.horizontal, 12) }
                .buttonStyle(.borderedProminent).controlSize(.large)
                .keyboardShortcut(.return)
            Text("If a bar stays empty while you hear sound, allow SecondNote under System Settings → Privacy & Security → Screen & System Audio Recording. Headphones keep the two sounds apart.")
                .font(.callout).foregroundStyle(.secondary).multilineTextAlignment(.center).frame(maxWidth: 440)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .navigationTitle("Recording")
    }

    private func meter(_ name: String, _ symbol: String, _ level: Float) -> some View {
        HStack {
            Label(name, systemImage: symbol).frame(width: 120, alignment: .leading)
            Capsule().fill(.quaternary).frame(width: 240, height: 8).overlay(alignment: .leading) {
                Capsule().fill(Color.brand).frame(width: 240 * CGFloat(level), height: 8)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(name).accessibilityValue("\(Int(level * 100)) percent")
    }
}
