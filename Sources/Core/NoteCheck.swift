import Foundation

/// What the notes model answered for one part of the meeting, before checking.
public struct DraftNotes: Sendable {
    public struct Item: Sendable {
        public var quote: String
        public var text: String
        public var who: String
        public var due: String

        public init(quote: String, text: String, who: String = "", due: String = "") {
            self.quote = quote
            self.text = text
            self.who = who
            self.due = due
        }
    }

    public var title = ""
    public var summary = ""
    public var decisions: [Item] = []
    public var tasks: [Item] = []

    public init() {}
}

/// The model sometimes invents things. Every decision and task therefore has to come with a quote,
/// and anything whose quote was never said is thrown away.
public enum NoteCheck {
    public static func section(from draft: DraftNotes, turns: [Turn]) -> Section {
        let everything = turns.flatMap { words($0.text) }

        let decisions = draft.decisions.compactMap { item -> Decision? in
            let text = tidy(item.text)
            guard let turn = find(item.quote, in: turns), !text.isEmpty else { return nil }
            return Decision(text: text, time: turn.start)
        }

        let tasks = draft.tasks.compactMap { item -> Todo? in
            let text = tidy(item.text)
            guard let turn = find(item.quote, in: turns), words(text).count > 2 else { return nil }
            let promised = item.quote.contains(promise)
            guard promised || item.quote.contains(request), !item.quote.contains(notATask) else { return nil }
            // "I'll look for…" belongs to whoever said it, even when the model left the name out.
            let who = blankIfNone(item.who)
            let due = blankIfNone(item.due)
            return Todo(
                text: text,
                who: who.isEmpty && promised ? "Speaker \(turn.speaker)" : who,
                due: contains(everything, words(due)) ? due : "", // a deadline only counts if it was said
                time: turn.start)
        }

        return Section(
            start: turns.first?.start ?? 0, title: blankIfNone(draft.title), summary: blankIfNone(draft.summary),
            decisions: withoutRepeats(decisions, \.text), tasks: withoutRepeats(tasks, \.text))
    }

    /// Drops items that say almost the same as an earlier one.
    private static func withoutRepeats<T>(_ items: [T], _ text: (T) -> String) -> [T] {
        var kept: [(item: T, words: Set<String>)] = []
        for item in items {
            let new = Set(words(text(item)))
            let isRepeat = kept.contains { old in
                Double(new.intersection(old.words).count) >= 0.8 * Double(min(new.count, old.words.count))
            }
            if !isRepeat { kept.append((item, new)) }
        }
        return kept.map(\.item)
    }

    /// Finds the turn a quote comes from: four words in a row (or the whole quote, if shorter) must match.
    static func find(_ quote: String, in turns: [Turn]) -> Turn? {
        let q = words(quote.replacing(/^\s*Speaker \d+:/, with: ""))
        guard q.count > 1 else { return nil }
        let size = min(4, q.count)
        var best: (turn: Turn, score: Int)?
        for turn in turns {
            let said = words(turn.text)
            let score = (0...(q.count - size)).count { contains(said, Array(q[$0..<($0 + size)])) }
            if score > best?.score ?? 0 { best = (turn, score) }
        }
        return best?.turn
    }

    // The model calls almost anything a task. Real ones nearly always contain a promise or a request.
    nonisolated(unsafe) private static let promise =
        /\b(I(['’]ll| will| can| need to| have to| should)|I(['’]m| am) (going to|gonna)|let me)\b/.ignoresCase()
    nonisolated(unsafe) private static let request =
        /\b((can|could|would|will) you|please|you (need|have) to|we (should|need to|have to)|we['’]ll|need to|make sure|ping (you|him|her|them)|the ask|due|homework)\b/.ignoresCase()
    nonisolated(unsafe) private static let notATask =
        /\b(I can(['’]t|not)|I can (see|show|record|just)|let me ask|you can say|I (should|need to|have to) (say|admit))\b/.ignoresCase()

    static func words(_ text: String) -> [String] {
        text.lowercased().replacing(/['’]/, with: "")
            .split { !$0.isLetter && !$0.isNumber }.map(String.init)
    }

    private static func contains(_ haystack: [String], _ needle: [String]) -> Bool {
        guard !needle.isEmpty, haystack.count >= needle.count else { return false }
        return (0...(haystack.count - needle.count)).contains { haystack[$0..<($0 + needle.count)].elementsEqual(needle) }
    }

    private static func blankIfNone(_ text: String) -> String {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let none = /(none|n\/a|not (stated|specified|mentioned)|unknown|empty( string)?|null)\.?/.ignoresCase()
        return text.wholeMatch(of: none) == nil ? text : ""
    }

    private static func tidy(_ text: String) -> String {
        var text = blankIfNone(text)
        if text.hasSuffix(".") { text.removeLast() }
        return text.prefix(1).uppercased() + text.dropFirst()
    }
}
