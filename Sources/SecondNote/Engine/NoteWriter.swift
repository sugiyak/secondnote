import Core
import Foundation
import FoundationModels

/// Writes meeting notes with the language model that is part of Apple Intelligence. It runs on this Mac.
enum NoteWriter {
    /// Nil when notes can be written, otherwise what the user can do about it.
    static var problem: String? {
        switch SystemLanguageModel.default.availability {
        case .available: nil
        case .unavailable(.appleIntelligenceNotEnabled):
            "Turn on Apple Intelligence in System Settings to get notes as well as a transcript."
        case .unavailable(.modelNotReady):
            "macOS is still downloading Apple Intelligence. Try again later to get notes as well as a transcript."
        case .unavailable: "This Mac doesn't support Apple Intelligence, so there is a transcript but no notes."
        }
    }

    // The model holds about 4,000 tokens: instructions, transcript and answer together. So it reads
    // the meeting in parts, and looks for tasks in even shorter stretches, where it misses fewer.
    private static let sectionWords = 1100
    private static let stretchWords = 450

    struct Result { var title = "", summary = "", sections: [Section] = [] }

    static func notes(for turns: [Turn], progress: @Sendable (Double) -> Void) async throws -> Result {
        var result = Result()
        let parts = Transcript.grouped(turns, maxWords: sectionWords)
        var lastError: Error?
        for (i, part) in parts.enumerated() {
            try Task.checkCancellation()
            var draft = DraftNotes()
            // One part the model can't handle shouldn't cost the user the rest of the notes.
            do {
                let answer = try await ask(
                    writer, "Write notes for this part of a meeting.\n\n" + text(part), as: PartNotes.self)
                draft.title = answer.title
                draft.summary = answer.summary
                draft.decisions = answer.decisions.map { .init(quote: $0.quote, text: $0.decision) }
            } catch { lastError = error }
            for stretch in Transcript.grouped(part, maxWords: stretchWords) {
                let answer = try? await ask(taskFinder, text(stretch), as: TaskList.self)
                draft.tasks += (answer?.tasks ?? []).map { .init(quote: $0.quote, text: $0.task, who: $0.who, due: $0.due) }
            }
            let section = NoteCheck.section(from: draft, turns: part)
            if !section.summary.isEmpty || !section.tasks.isEmpty { result.sections.append(section) }
            progress(Double(i + 1) / Double(parts.count + 1))
        }
        try Task.checkCancellation()
        if result.sections.isEmpty, let lastError { throw lastError }

        let summaries = result.sections.enumerated().map { "Part \($0 + 1): \($1.summary)" }.joined(separator: "\n")
        let prompt = "These are notes on each part of one meeting, in order. Sum up the whole meeting.\n\n" + summaries
        if let whole = try? await ask(writer, prompt, as: WholeMeeting.self) {
            result.title = whole.title
            result.summary = whole.summary
        }
        return result
    }

    private static func text(_ turns: [Turn]) -> String {
        turns.map { "Speaker \($0.speaker): \($0.text)" }.joined(separator: "\n")
    }

    private static func ask<T: Generable>(_ instructions: String, _ prompt: String, as type: T.Type) async throws -> T {
        // A new session each time, so earlier parts don't fill up the model's small memory.
        let session = LanguageModelSession(instructions: instructions)
        let options = GenerationOptions(temperature: 0.1, maximumResponseTokens: 800)
        return try await session.respond(to: prompt, generating: type, options: options).content
    }

    // Examples of tasks would help, but the model repeats them as if somebody in the meeting had said them.
    private static let writer = """
        You write accurate meeting notes. Use only what is said in the text you are given. \
        Never invent people, tasks or dates. Ignore jokes and small talk.
        """
    private static let taskFinder = """
        You find follow-up tasks in a short stretch of a meeting transcript. A task is work that somebody promises \
        to do, or is asked to do, once the meeting is over. Opinions, ideas nobody took up, things already done, \
        jokes and small talk are not tasks. Most stretches contain no task or one. Copy each quote word for word.
        """
}

// The shapes the model has to answer in. It can't return anything else.

@Generable private struct PartNotes {
    @Guide(description: "Topic of this part, two to six words") var title: String
    @Guide(description: "What was discussed and why it matters, two or three sentences") var summary: String
    @Guide(description: "Things the group agreed on, not every idea that came up. Empty if nothing was agreed.", .maximumCount(4))
    var decisions: [Agreed]

    @Generable struct Agreed {
        @Guide(description: "The exact words from the transcript that settle it") var quote: String
        @Guide(description: "What was agreed, as one short sentence") var decision: String
    }
}

@Generable private struct TaskList {
    @Guide(description: "Work somebody has to do after the meeting. Empty if there is none.", .maximumCount(5))
    var tasks: [Item]

    @Generable struct Item {
        @Guide(description: "The exact words from the transcript that create this task") var quote: String
        @Guide(description: "The task as a short instruction starting with a verb") var task: String
        @Guide(description: "Speaker label or name of the person who will do it, or an empty string") var who: String
        @Guide(description: "Deadline that was said for this task, or an empty string") var due: String
    }
}

@Generable private struct WholeMeeting {
    @Guide(description: "A specific title for the meeting, three to seven words") var title: String
    @Guide(description: "The whole meeting in three to five sentences, most important outcome first") var summary: String
}
