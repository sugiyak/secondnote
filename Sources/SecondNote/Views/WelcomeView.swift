import AVFoundation
import SwiftUI

struct WelcomeView: View {
    let record: () -> Void
    let chooseFile: () -> Void
    @Environment(Recorder.self) private var recorder
    @AppStorage("microphone") private var microphone = ""
    @State private var microphones: [AVCaptureDevice] = []

    var body: some View {
        VStack(spacing: 28) {
            VStack(spacing: 8) {
                Text("2\(Text("nd").font(.system(size: 20, weight: .bold)))Note").font(.system(size: 44, weight: .bold))
                    .accessibilityLabel("SecondNote")
                Text("Meeting notes that never leave your Mac").font(.title3).foregroundStyle(.secondary)
            }

            HStack(alignment: .top, spacing: 16) {
                card("Record a meeting", "waveform", "Records the sound your Mac plays, plus a microphone if you like.") {
                    Picker("Microphone", selection: $microphone) {
                        Text("No microphone").tag("")
                        ForEach(microphones, id: \.uniqueID) { Text($0.localizedName).tag($0.uniqueID) }
                    }
                    .labelsHidden().buttonSizing(.flexible)
                    Button(action: record) { Text(recorder.isStarting ? "Starting…" : "Start recording").frame(maxWidth: .infinity) }
                        .buttonStyle(.borderedProminent).controlSize(.large)
                        .disabled(recorder.isStarting)
                }
                card("Use a recording", "doc.badge.plus", "Drop an audio or video file anywhere in this window, or choose one.") {
                    Button(action: chooseFile) { Text("Choose a file…").frame(maxWidth: .infinity) }.controlSize(.large)
                }
            }
            .fixedSize(horizontal: false, vertical: true)

            VStack(spacing: 4) {
                if let problem = NoteWriter.problem { Label(problem, systemImage: "info.circle") }
                Text("English only. Ask everyone before you record them.")
            }
            .font(.callout).foregroundStyle(.secondary)
        }
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .navigationTitle("SecondNote")
        .onAppear {
            microphones = Microphone.all
            if !microphones.contains(where: { $0.uniqueID == microphone }) { microphone = "" }
        }
    }

    private func card(_ title: String, _ symbol: String, _ text: String, @ViewBuilder actions: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Image(systemName: symbol).font(.title).foregroundStyle(Color.brand).frame(height: 30)
            Text(title).font(.headline)
            Text(text).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 6)
            actions()
        }
        .padding(18)
        .frame(width: 270, alignment: .leading)
        .frame(maxHeight: .infinity)
        .background(.background.secondary, in: .rect(cornerRadius: 14))
        .overlay { RoundedRectangle(cornerRadius: 14).strokeBorder(.separator) }
    }
}
