import Core
import Foundation
import Observation

/// All meetings. Each has its own folder in Application Support, with "meeting.json" and "audio.m4a".
/// While a meeting is being worked on, the folder also holds the original recording or file.
@MainActor @Observable final class Library {
    struct Progress: Equatable {
        var step: String
        var fraction: Double?
    }

    private(set) var meetings: [Meeting] = []
    private(set) var progress: [UUID: Progress] = [:]

    @ObservationIgnored private let root: URL
    @ObservationIgnored private var work: [UUID: Task<Void, Never>] = [:]
    @ObservationIgnored private var lastWork: Task<Void, Never>?

    init(root: URL = .applicationSupportDirectory.appending(path: "SecondNote/Meetings")) {
        self.root = root
        try? FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let folders = (try? FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)) ?? []
        meetings = folders.compactMap { folder in
            guard let data = try? Data(contentsOf: folder.appending(path: "meeting.json")) else { return nil }
            return try? JSONDecoder().decode(Meeting.self, from: data)
        }.sorted { $0.createdAt > $1.createdAt }
        // Finish what was interrupted, for example by a crash or a restart.
        for meeting in meetings where meeting.state == .processing { process(meeting.id) }
    }

    func folder(_ id: UUID) -> URL { root.appending(path: id.uuidString) }
    func audio(_ id: UUID) -> URL { folder(id).appending(path: "audio.m4a") }
    func meeting(_ id: UUID?) -> Meeting? { meetings.first { $0.id == id } }

    func update(_ id: UUID, _ change: (inout Meeting) -> Void) {
        guard let i = meetings.firstIndex(where: { $0.id == id }) else { return }
        change(&meetings[i])
        save(meetings[i])
    }

    private func save(_ meeting: Meeting) {
        let data = try? JSONEncoder().encode(meeting)
        try? data?.write(to: folder(meeting.id).appending(path: "meeting.json"), options: .atomic)
    }

    // MARK: Adding and removing

    func add(file: URL) throws -> UUID {
        let meeting = Meeting(title: file.deletingPathExtension().lastPathComponent)
        try FileManager.default.createDirectory(at: folder(meeting.id), withIntermediateDirectories: true)
        try FileManager.default.copyItem(at: file, to: folder(meeting.id).appending(path: "original.\(file.pathExtension)"))
        meetings.insert(meeting, at: 0)
        save(meeting)
        process(meeting.id)
        return meeting.id
    }

    /// Makes the folder a new recording is written to. The meeting joins the list when recording stops.
    func prepareRecording() throws -> Meeting {
        let title = "Meeting on " + Date.now.formatted(.dateTime.month(.wide).day().hour().minute())
        let meeting = Meeting(title: title)
        try FileManager.default.createDirectory(at: folder(meeting.id), withIntermediateDirectories: true)
        save(meeting)
        return meeting
    }

    func addRecording(_ meeting: Meeting) {
        meetings.insert(meeting, at: 0)
        process(meeting.id)
    }

    /// For a recording that couldn't start.
    func discard(_ meeting: Meeting) { try? FileManager.default.removeItem(at: folder(meeting.id)) }

    /// Moves the meeting to the Trash, so it can be brought back.
    func delete(_ id: UUID) {
        work[id]?.cancel()
        meetings.removeAll { $0.id == id }
        progress[id] = nil
        try? FileManager.default.trashItem(at: folder(id), resultingItemURL: nil)
    }

    // MARK: Turning sound into notes

    /// Meetings are handled one after the other, because the models need a lot of memory.
    func process(_ id: UUID) {
        guard work[id] == nil else { return }
        update(id) { $0.state = .processing }
        progress[id] = Progress(step: "Waiting…")
        let previous = lastWork
        let task = Task {
            await previous?.value
            if !Task.isCancelled { await run(id) }
            progress[id] = nil
            work[id] = nil
        }
        work[id] = task
        lastWork = task
    }

    private func run(_ id: UUID) async {
        let folder = folder(id)
        let wav = folder.appending(path: "speech.wav")
        defer { try? FileManager.default.removeItem(at: wav) }
        do {
            progress[id] = Progress(step: "Preparing the sound…")
            let originals = Self.originals(in: folder)
            let clips = originals.isEmpty ? [Clip(url: audio(id))] : originals
            let duration = try await Task.detached { try await Audio.render(clips, to: wav) }.value
            update(id) { $0.duration = duration }
            if !originals.isEmpty {
                let m4a = audio(id)
                try? FileManager.default.removeItem(at: m4a)
                try await Task.detached { try Audio.compress(wav, to: m4a) }.value
            }

            progress[id] = Progress(step: "Writing the transcript…", fraction: 0)
            async let speakers = SpeakerFinder.ranges(in: wav) // at the same time, as it takes longest
            let words = try await Transcriber.words(in: wav) { done in
                Task { @MainActor in self.show(id, "Writing the transcript…", done) }
            }
            guard !words.isEmpty else { throw UserError("No speech was found in this recording.") }
            progress[id] = Progress(step: "Finding out who said what…")
            let turns = Transcript.build(words: words, speakers: try await speakers)
            update(id) { $0.turns = turns }

            if let problem = NoteWriter.problem {
                update(id) { $0.notesProblem = problem }
            } else {
                progress[id] = Progress(step: "Writing the notes…", fraction: 0)
                do {
                    let notes = try await NoteWriter.notes(for: turns) { done in
                        Task { @MainActor in self.show(id, "Writing the notes…", done) }
                    }
                    let recorded = originals.contains { $0.url.pathExtension == "caf" }
                    update(id) {
                        $0.sections = notes.sections
                        $0.summary = notes.summary
                        $0.notesProblem = nil
                        if recorded, !notes.title.isEmpty { $0.title = notes.title }
                    }
                } catch {
                    try Task.checkCancellation()
                    update(id) { $0.notesProblem = "The notes couldn't be written: \(error.localizedDescription)" }
                }
            }
            update(id) { $0.state = .ready }
            for clip in originals { try? FileManager.default.removeItem(at: clip.url) }
        } catch {
            if !Task.isCancelled { update(id) { $0.state = .failed(error.localizedDescription) } }
        }
    }

    private func show(_ id: UUID, _ step: String, _ fraction: Double) {
        if progress[id]?.step == step { progress[id]?.fraction = fraction }
    }

    private static func originals(in folder: URL) -> [Clip] {
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        let imported = files.filter { $0.deletingPathExtension().lastPathComponent == "original" }.map { Clip(url: $0) }
        return imported.isEmpty ? ClipWriter.clips(in: folder) : imported
    }
}
