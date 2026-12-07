import Foundation

/// One recorded or imported meeting. Saved as a JSON file next to its audio.
public struct Meeting: Codable, Identifiable, Equatable, Sendable {
    public enum State: Codable, Equatable, Sendable {
        case processing
        case ready
        case failed(String)
    }

    public var id = UUID()
    public var title: String
    public var createdAt: Date
    public var duration: TimeInterval = 0
    public var state = State.processing
    public var turns: [Turn] = []
    /// Names the user gave to speakers, by speaker number.
    public var speakerNames: [Int: String] = [:]
    public var summary = ""
    public var sections: [Section] = []
    /// Why there are no notes, when only the transcript could be made.
    public var notesProblem: String?

    public init(title: String, createdAt: Date = .now) {
        self.title = title
        self.createdAt = createdAt
    }

    public var speakers: [Int] { Set(turns.map(\.speaker)).sorted() }

    public func name(of speaker: Int) -> String {
        let name = speakerNames[speaker]?.trimmingCharacters(in: .whitespaces) ?? ""
        return name.isEmpty ? "Speaker \(speaker)" : name
    }

    /// Notes say "Speaker 2"; this shows the name the user gave them instead.
    public func withNames(_ text: String) -> String {
        text.replacing(/\bSpeaker (\d+)\b/) { match in
            Int(match.1).map { name(of: $0) } ?? String(match.0)
        }
    }
}

/// Something one person said without being interrupted.
public struct Turn: Codable, Equatable, Sendable {
    public var start: TimeInterval
    public var end: TimeInterval
    public var speaker: Int
    public var text: String

    public init(start: TimeInterval, end: TimeInterval, speaker: Int, text: String) {
        self.start = start
        self.end = end
        self.speaker = speaker
        self.text = text
    }
}

/// Notes on one part of the meeting.
public struct Section: Codable, Equatable, Identifiable, Sendable {
    public var id = UUID()
    public var start: TimeInterval
    public var title: String
    public var summary: String
    public var decisions: [Decision] = []
    public var tasks: [Todo] = []
}

public struct Decision: Codable, Equatable, Identifiable, Sendable {
    public var id = UUID()
    public var text: String
    /// When it was said, so the user can listen and check.
    public var time: TimeInterval
}

public struct Todo: Codable, Equatable, Identifiable, Sendable {
    public var id = UUID()
    public var text: String
    public var who = ""
    public var due = ""
    public var time: TimeInterval
    public var done = false
}

/// 75 → "1:15", 3675 → "1:01:15"
public func clock(_ seconds: TimeInterval) -> String {
    let s = max(0, Int(seconds))
    let tail = String(format: "%02d", s % 60)
    return s >= 3600 ? "\(s / 3600):" + String(format: "%02d", s / 60 % 60) + ":\(tail)" : "\(s / 60):\(tail)"
}
