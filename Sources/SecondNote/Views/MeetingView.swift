import Core
import SwiftUI
import UniformTypeIdentifiers

struct MeetingView: View {
    enum Page: String, CaseIterable { case notes = "Notes", transcript = "Transcript" }

    let meeting: Meeting
    @Environment(Library.self) private var library
    @State private var page = Page.notes
    @State private var player: Player?
    @State private var confirmsRewrite = false
    @State private var problem: String?

    var body: some View {
        // Not a Group: one without content never runs its task, so the player below wouldn't be made.
        ZStack {
            switch meeting.state {
            case .ready: if let player { ready(player) }
            case .processing: processing
            case .failed(let message): failed(message)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .navigationTitle(meeting.title)
        .task(id: meeting.state) {
            if meeting.state == .ready, player == nil { player = Player(url: library.audio(meeting.id)) }
        }
        .onDisappear { player?.stop() }
        .alert("That didn't work", isPresented: Binding(get: { problem != nil }, set: { if !$0 { problem = nil } })) {
            Button("OK") {}
        } message: { Text(problem ?? "") }
    }

    private func ready(_ player: Player) -> some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    header
                    switch page {
                    case .notes: NotesView(meeting: meeting, player: player)
                    case .transcript: TranscriptView(meeting: meeting, player: player)
                    }
                }
                .frame(maxWidth: 760, alignment: .leading)
                .padding(28)
                .frame(maxWidth: .infinity)
            }
            Divider()
            PlayerBar(player: player, duration: meeting.duration)
        }
        .toolbar {
            ToolbarItem(placement: .principal) {
                Picker("Page", selection: $page) { ForEach(Page.allCases, id: \.self) { Text($0.rawValue) } }
                    .pickerStyle(.segmented).labelsHidden()
            }
            ToolbarItem {
                Menu("Export", systemImage: "square.and.arrow.up") {
                    Button("Save as Word document…", action: saveWord)
                    Button("Copy as Markdown") {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(meeting.markdown(), forType: .string)
                    }
                    Divider()
                    Button("Write everything again…") { confirmsRewrite = true }
                }
            }
        }
        .confirmationDialog("Write the transcript and notes again?", isPresented: $confirmsRewrite) {
            Button("Write again", role: .destructive) { library.process(meeting.id) }
        } message: { Text("Your changes to the notes will be replaced.") }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            TextField("Title", text: Binding(
                get: { meeting.title }, set: { new in library.update(meeting.id) { $0.title = new } }), axis: .vertical)
                .textFieldStyle(.plain).font(.largeTitle.bold())
            Text("\(meeting.createdAt.formatted(date: .long, time: .shortened))  ·  \(clock(meeting.duration))")
                .foregroundStyle(.secondary)
            FlowLayout(spacing: 6) {
                ForEach(meeting.speakers, id: \.self) { SpeakerChip(meeting: meeting, speaker: $0) }
            }
        }
    }

    private var processing: some View {
        let progress = library.progress[meeting.id]
        return VStack(spacing: 14) {
            if let fraction = progress?.fraction { ProgressView(value: fraction).frame(width: 260) } else { ProgressView() }
            Text(progress?.step ?? "Waiting…").font(.headline)
            Text("An hour of meeting takes several minutes. You can keep using your Mac.").foregroundStyle(.secondary)
        }
    }

    private func failed(_ message: String) -> some View {
        ContentUnavailableView {
            Label("This meeting didn't work", systemImage: "exclamationmark.triangle")
        } description: { Text(message) } actions: {
            Button("Try again") { library.process(meeting.id) }
        }
    }

    private func saveWord() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [UTType("org.openxmlformats.wordprocessingml.document") ?? .data]
        panel.nameFieldStringValue = meeting.title.replacing(/[\/:]/, with: "-") + ".docx"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do { try WordExport.data(for: meeting).write(to: url) } catch { problem = error.localizedDescription }
    }
}

/// Shows a speaker and lets the user type their real name.
struct SpeakerChip: View {
    let meeting: Meeting
    let speaker: Int
    @Environment(Library.self) private var library
    @State private var isEditing = false

    var body: some View {
        Button { isEditing = true } label: {
            HStack(spacing: 6) {
                Circle().fill(Color.speaker(speaker)).frame(width: 8, height: 8)
                Text(meeting.name(of: speaker))
            }
            .font(.callout).padding(.horizontal, 10).padding(.vertical, 4)
            .background(.quaternary.opacity(0.6), in: .capsule)
        }
        .buttonStyle(.plain).help("Change name")
        .popover(isPresented: $isEditing, arrowEdge: .bottom) {
            TextField("Speaker \(speaker)", text: Binding(
                get: { meeting.speakerNames[speaker] ?? "" },
                set: { new in library.update(meeting.id) { $0.speakerNames[speaker] = new } }))
                .textFieldStyle(.roundedBorder).frame(width: 200).padding(12)
                .onSubmit { isEditing = false }
        }
    }
}

/// Puts items next to each other and continues on the next line when the row is full.
struct FlowLayout: Layout {
    var spacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let frames = frames(subviews, width: proposal.width ?? .infinity)
        return CGSize(width: frames.map(\.maxX).max() ?? 0, height: frames.map(\.maxY).max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (view, frame) in zip(subviews, frames(subviews, width: bounds.width)) {
            view.place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY), proposal: .unspecified)
        }
    }

    private func frames(_ subviews: Subviews, width: CGFloat) -> [CGRect] {
        var x: CGFloat = 0, y: CGFloat = 0, rowHeight: CGFloat = 0
        return subviews.map { view in
            let size = view.sizeThatFits(.unspecified)
            if x > 0, x + size.width > width { x = 0; y += rowHeight + spacing; rowHeight = 0 }
            defer { x += size.width + spacing; rowHeight = max(rowHeight, size.height) }
            return CGRect(origin: CGPoint(x: x, y: y), size: size)
        }
    }
}
