import Core
import SwiftUI
import UniformTypeIdentifiers

struct ContentView: View {
    @Environment(Library.self) private var library
    @Environment(Recorder.self) private var recorder
    @AppStorage("microphone") private var microphone = ""
    @State private var selection: UUID?
    @State private var recording: Meeting?
    @State private var isImporting = false
    @State private var isDropTarget = false
    @State private var deleting: Meeting?
    @State private var problem: String?

    var body: some View {
        NavigationSplitView {
            sidebar.navigationSplitViewColumnWidth(min: 220, ideal: 270, max: 360)
        } detail: {
            if recorder.isRecording {
                RecordingView(stop: stopRecording)
            } else if let meeting = library.meeting(selection) {
                MeetingView(meeting: meeting).id(meeting.id)
            } else {
                WelcomeView(record: startRecording, chooseFile: { isImporting = true })
            }
        }
        .overlay {
            if isDropTarget {
                RoundedRectangle(cornerRadius: 12).strokeBorder(Color.brand, lineWidth: 3).padding(6).allowsHitTesting(false)
            }
        }
        .dropDestination(for: URL.self) { urls, _ in add(urls); return true } isTargeted: { isDropTarget = $0 }
        .onOpenURL { add([$0]) } // “Open With” in Finder
        .fileImporter(isPresented: $isImporting, allowedContentTypes: [.audio, .movie], allowsMultipleSelection: true) { result in
            if case .success(let urls) = result { add(urls) }
        }
        .alert("That didn't work", isPresented: Binding(get: { problem != nil }, set: { if !$0 { problem = nil } })) {
            Button("OK") {}
        } message: { Text(problem ?? "") }
        .confirmationDialog(
            "Delete “\(deleting?.title ?? "")”?",
            isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }), presenting: deleting
        ) { meeting in
            Button("Move to Trash", role: .destructive) {
                if selection == meeting.id { selection = nil }
                library.delete(meeting.id)
            }
        } message: { _ in Text("The recording, transcript and notes go to the Trash.") }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)) { _ in recorder.stop() }
    }

    private var sidebar: some View {
        List(selection: $selection) {
            ForEach(library.meetings) { meeting in
                VStack(alignment: .leading, spacing: 3) {
                    Text(meeting.title).lineLimit(2)
                    MeetingStatus(meeting: meeting, progress: library.progress[meeting.id])
                        .font(.caption).foregroundStyle(.secondary)
                }
                .padding(.vertical, 3)
                .contextMenu { Button("Delete…", role: .destructive) { deleting = meeting } }
            }
        }
        .onDeleteCommand { deleting = library.meeting(selection) }
        .toolbar {
            ToolbarItemGroup {
                Button("New", systemImage: "square.and.pencil") { selection = nil }
                    .help("Record or add a meeting")
                    .disabled(recorder.isRecording)
            }
        }
        .safeAreaInset(edge: .bottom) {
            Label("Everything stays on this Mac", systemImage: "lock")
                .font(.caption).foregroundStyle(.secondary).padding(10)
        }
    }

    private func add(_ urls: [URL]) {
        for url in urls {
            do { selection = try library.add(file: url) } catch { problem = error.localizedDescription }
        }
    }

    private func startRecording() {
        guard !recorder.isRecording, !recorder.isStarting else { return }
        Task {
            do {
                let meeting = try library.prepareRecording()
                do {
                    try await recorder.start(
                        meeting: meeting.id, folder: library.folder(meeting.id),
                        microphone: microphone.isEmpty ? nil : microphone)
                    recording = meeting
                } catch {
                    library.discard(meeting)
                    throw error
                }
            } catch { problem = error.localizedDescription }
        }
    }

    private func stopRecording() {
        recorder.stop()
        guard let meeting = recording else { return }
        recording = nil
        library.addRecording(meeting)
        selection = meeting.id
    }
}

/// The small line under a meeting's title.
struct MeetingStatus: View {
    let meeting: Meeting
    let progress: Library.Progress?

    var body: some View {
        switch meeting.state {
        case .processing:
            HStack(spacing: 6) {
                ProgressView().controlSize(.mini)
                Text(progress?.step ?? "Waiting…")
            }
        case .failed: Label("Didn't work", systemImage: "exclamationmark.triangle")
        case .ready: Text("\(meeting.createdAt.formatted(date: .abbreviated, time: .omitted))  ·  \(clock(meeting.duration))")
        }
    }
}
