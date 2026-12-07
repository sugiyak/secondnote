import Foundation

// Joins "what was said" (words with times, from Apple's transcriber) with
// "who was speaking" (time ranges, from the speaker model).

public struct Word: Equatable, Sendable {
    public var start: TimeInterval
    public var end: TimeInterval
    /// Includes the space in front of the word, as the transcriber delivers it.
    public var text: String

    public init(start: TimeInterval, end: TimeInterval, text: String) {
        self.start = start
        self.end = end
        self.text = text
    }
}

public struct SpeakerRange: Codable, Equatable, Sendable {
    public var start: TimeInterval
    public var end: TimeInterval
    public var speaker: Int

    public init(start: TimeInterval, end: TimeInterval, speaker: Int) {
        self.start = start
        self.end = end
        self.speaker = speaker
    }
}

public enum Transcript {
    /// A silence this long ends a sentence even without a full stop.
    static let pause = 1.5
    /// Inside a sentence, a change of speaker must last this long to count.
    static let takeoverWords = 4
    static let takeoverSeconds = 1.2
    /// A long speech is split into paragraphs of about this many words.
    static let paragraphWords = 110

    public static func build(words: [Word], speakers: [SpeakerRange]) -> [Turn] {
        var turns: [Turn] = []
        var length = 0
        for part in sentences(words).flatMap({ split($0, by: speakers) }) {
            let text = part.words.map(\.text).joined()
                .split(whereSeparator: \.isWhitespace).joined(separator: " ")
            guard !text.isEmpty else { continue }
            let speaker = part.speaker ?? turns.last?.speaker ?? 1
            if let last = turns.last, last.speaker == speaker, length < paragraphWords {
                turns[turns.count - 1].text += " " + text
                turns[turns.count - 1].end = part.words.last!.end
                length += part.words.count
            } else {
                turns.append(Turn(start: part.words[0].start, end: part.words.last!.end, speaker: speaker, text: text))
                length = part.words.count
            }
        }
        return renumbered(turns)
    }

    /// Groups turns into parts of at most `maxWords` words. A single longer turn becomes its own part.
    public static func grouped(_ turns: [Turn], maxWords: Int) -> [[Turn]] {
        var groups: [[Turn]] = []
        var words = 0
        for turn in turns {
            let count = turn.text.split(separator: " ").count
            if groups.isEmpty || words + count > maxWords {
                groups.append([])
                words = 0
            }
            groups[groups.count - 1].append(turn)
            words += count
        }
        return groups
    }

    /// Who talks most between these times? Nil when nobody does.
    static func speaker(in ranges: [SpeakerRange], from start: TimeInterval, to end: TimeInterval) -> Int? {
        var seconds: [Int: TimeInterval] = [:]
        for r in ranges {
            let overlap = min(end, r.end) - max(start, r.start)
            if overlap > 0 { seconds[r.speaker, default: 0] += overlap }
        }
        return seconds.max { ($0.value, $1.key) < ($1.value, $0.key) }?.key
    }

    static func sentences(_ words: [Word]) -> [[Word]] {
        var result: [[Word]] = []
        var current: [Word] = []
        for word in words {
            if let last = current.last, word.start - last.end > pause {
                result.append(current)
                current = []
            }
            current.append(word)
            if word.text.contains(/[.?!]["”')]?\s*$/) {
                result.append(current)
                current = []
            }
        }
        if !current.isEmpty { result.append(current) }
        return result
    }

    /// Speaker times are a little off around handovers, so a few stray words often land on the wrong
    /// person. A sentence therefore stays whole unless somebody else clearly takes over in it.
    private static func split(_ sentence: [Word], by ranges: [SpeakerRange]) -> [(speaker: Int?, words: [Word])] {
        var runs: [(speaker: Int?, from: Int, to: Int)] = []
        for (i, word) in sentence.enumerated() {
            let who = speaker(in: ranges, from: word.start, to: word.end)
            if let last = runs.last, who == nil || last.speaker == nil || last.speaker == who {
                runs[runs.count - 1].speaker = last.speaker ?? who
                runs[runs.count - 1].to = i
            } else {
                runs.append((who, i, i))
            }
        }
        var changes: [(speaker: Int?, from: Int)] = []
        for run in runs {
            let seconds = sentence[run.to].end - sentence[run.from].start
            guard run.to - run.from + 1 >= takeoverWords, seconds >= takeoverSeconds else { continue }
            if changes.last?.speaker != run.speaker { changes.append((run.speaker, run.from)) }
        }
        guard changes.count > 1 else {
            return [(speaker(in: ranges, from: sentence[0].start, to: sentence.last!.end), sentence)]
        }
        changes[0].from = 0
        return changes.indices.map { i in
            let end = i + 1 < changes.count ? changes[i + 1].from : sentence.count
            return (changes[i].speaker, Array(sentence[changes[i].from..<end]))
        }
    }

    /// Numbers speakers 1, 2, 3… in the order they first talk.
    private static func renumbered(_ turns: [Turn]) -> [Turn] {
        var numbers: [Int: Int] = [:]
        return turns.map { turn in
            var turn = turn
            let number = numbers[turn.speaker] ?? numbers.count + 1
            numbers[turn.speaker] = number
            turn.speaker = number
            return turn
        }
    }
}
