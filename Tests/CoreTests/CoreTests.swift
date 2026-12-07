import Foundation
import Testing
@testable import Core

/// Makes one word every half second.
private func say(_ text: String, from start: TimeInterval = 0) -> [Word] {
    text.split(separator: " ").enumerated().map { i, w in
        Word(start: start + Double(i) * 0.5, end: start + Double(i) * 0.5 + 0.5, text: " " + w)
    }
}

@Suite struct TranscriptTests {
    @Test func givesEachSentenceToItsSpeaker() {
        let turns = Transcript.build(
            words: say("How are you? I am fine."),
            speakers: [.init(start: 0, end: 1.5, speaker: 7), .init(start: 1.5, end: 3, speaker: 3)])
        #expect(turns.map(\.text) == ["How are you?", "I am fine."])
        #expect(turns.map(\.speaker) == [1, 2]) // numbered in the order they talk
    }

    @Test func keepsASentenceWholeWhenTheHandoverIsSlightlyLate() {
        let turns = Transcript.build(
            words: say("That is all. It might also be the cold weather."),
            speakers: [.init(start: 0, end: 2, speaker: 1), .init(start: 2, end: 6, speaker: 2)])
        #expect(turns.map(\.text) == ["That is all.", "It might also be the cold weather."])
    }

    @Test func splitsASentenceWhenSomebodyClearlyTakesOver() {
        let turns = Transcript.build(
            words: say("so I think what we so what is the difference between them?"),
            speakers: [.init(start: 0, end: 2.5, speaker: 1), .init(start: 2.5, end: 7, speaker: 2)])
        #expect(turns.map(\.text) == ["so I think what we", "so what is the difference between them?"])
    }

    @Test func worksWithoutAnySpeakers() {
        let turns = Transcript.build(words: say("Hello there."), speakers: [])
        #expect(turns == [Turn(start: 0, end: 1, speaker: 1, text: "Hello there.")])
        #expect(Transcript.build(words: [], speakers: []).isEmpty)
    }

    @Test func groupsTurnsWithoutLosingAny() {
        let turns = (0..<10).map { Turn(start: Double($0), end: Double($0) + 1, speaker: 1, text: "one two three") }
        let groups = Transcript.grouped(turns, maxWords: 7)
        #expect(groups.map(\.count) == [2, 2, 2, 2, 2])
        #expect(groups.flatMap { $0 } == turns)
    }
}

@Suite struct NoteCheckTests {
    let turns = [
        Turn(start: 10, end: 20, speaker: 1, text: "Do we have VS Code listed? This is due Tuesday."),
        Turn(start: 20, end: 30, speaker: 6, text: "I didn't add it, but I can add that in. I've got good notes on that."),
    ]

    private func tasks(_ item: DraftNotes.Item) -> [Todo] {
        var draft = DraftNotes()
        draft.tasks = [item]
        return NoteCheck.section(from: draft, turns: turns).tasks
    }

    @Test func keepsARealTaskAndFillsInWhoPromisedIt() {
        let found = tasks(.init(quote: "but I can add that in", text: "add VS Code to the list.", who: "none", due: "Tuesday"))
        #expect(found.count == 1)
        #expect(found.first?.text == "Add VS Code to the list")
        #expect(found.first?.who == "Speaker 6")
        #expect(found.first?.due == "Tuesday")
        #expect(found.first?.time == 20)
    }

    @Test func dropsATaskNobodyMentioned() {
        #expect(tasks(.init(quote: "can you send me the list", text: "Send me the list")).isEmpty)
    }

    @Test func dropsAnObservationDressedUpAsATask() {
        #expect(tasks(.init(quote: "Do we have VS Code listed?", text: "Check the VS Code listing")).isEmpty)
    }

    @Test func dropsADeadlineNobodyMentioned() {
        #expect(tasks(.init(quote: "but I can add that in", text: "Add it to the list", due: "Friday")).first?.due == "")
    }

    @Test func dropsADecisionThatRepeatsAnother() {
        var draft = DraftNotes()
        draft.decisions = ["Use tier one competitors for current stage analysis", "Agree to use tier one competitors for current stage", "Use green for the chart"]
            .map { .init(quote: "This is due Tuesday", text: $0) }
        #expect(NoteCheck.section(from: draft, turns: turns).decisions.map(\.text) == ["Use tier one competitors for current stage analysis", "Use green for the chart"])
    }

    @Test func dropsDecisionsWithoutARealQuote() {
        var draft = DraftNotes()
        draft.decisions = [.init(quote: "we all agreed to go home", text: "Go home"), .init(quote: "This is due Tuesday", text: "Finish by Tuesday")]
        #expect(NoteCheck.section(from: draft, turns: turns).decisions.map(\.text) == ["Finish by Tuesday"])
    }
}

@Suite struct MeetingTests {
    @Test func usesTheNamesTheUserGave() {
        var m = Meeting(title: "Weekly")
        m.speakerNames = [1: "Kei", 2: " "]
        #expect(m.withNames("Speaker 1 asked Speaker 2 and Speaker 12.") == "Kei asked Speaker 2 and Speaker 12.")
    }

    @Test func showsTimes() {
        #expect(clock(75) == "1:15")
        #expect(clock(3675) == "1:01:15")
    }

    @Test func survivesSaving() throws {
        var m = Meeting(title: "Weekly")
        m.state = .failed("No speech")
        m.speakerNames = [1: "Kei"]
        #expect(try JSONDecoder().decode(Meeting.self, from: JSONEncoder().encode(m)) == m)
    }
}

@Suite struct ExportTests {
    @Test func writesMarkdownWithNames() {
        var m = Meeting(title: "Weekly")
        m.turns = [Turn(start: 5, end: 9, speaker: 1, text: "I'll call John.")]
        m.speakerNames = [1: "Kei"]
        m.summary = "Speaker 1 will call John."
        m.sections = [Section(
            start: 0, title: "Calls", summary: "About calls.",
            tasks: [Todo(text: "Call John", who: "Speaker 1", due: "Friday", time: 5), Todo(text: "Rest", time: 6)])]
        let text = m.markdown()
        #expect(text.hasPrefix("# Weekly\n\n"))
        #expect(text.contains("## Summary\n\nKei will call John.\n"))
        #expect(text.contains("- Call John (Kei, due Friday)\n- Rest\n"))
        #expect(text.hasSuffix("**Kei** (0:05): I'll call John.\n"))
        #expect(!text.contains("Decisions"))
    }
}
