import Foundation

/// A meeting as a simple list of blocks, which become Markdown or a Word document.
public enum Block: Equatable, Sendable {
    case title(String)
    case heading(String)
    case subheading(String)
    case text(String)
    case bullet(String)
    case turn(speaker: String, time: String, text: String)
}

extension Meeting {
    public var tasks: [Todo] { sections.flatMap(\.tasks) }
    public var decisions: [Decision] { sections.flatMap(\.decisions) }

    public func blocks() -> [Block] {
        var blocks: [Block] = [
            .title(title),
            .text("\(createdAt.formatted(date: .long, time: .shortened)), \(clock(duration))"),
        ]
        if !speakers.isEmpty { blocks.append(.text("With " + speakers.map(name(of:)).joined(separator: ", "))) }
        if !summary.isEmpty { blocks += [.heading("Summary"), .text(withNames(summary))] }
        if !tasks.isEmpty {
            blocks.append(.heading("Action items"))
            blocks += tasks.map { task in
                let details = [withNames(task.who), task.due.isEmpty ? "" : "due \(task.due)", task.done ? "done" : ""]
                    .filter { !$0.isEmpty }.joined(separator: ", ")
                return .bullet(withNames(task.text) + (details.isEmpty ? "" : " (\(details))"))
            }
        }
        if !decisions.isEmpty {
            blocks.append(.heading("Decisions"))
            blocks += decisions.map { .bullet(withNames($0.text)) }
        }
        let topics = sections.filter { !$0.summary.isEmpty }
        if !topics.isEmpty {
            blocks.append(.heading("Topics"))
            for topic in topics { blocks += [.subheading(topic.title), .text(withNames(topic.summary))] }
        }
        if !turns.isEmpty {
            blocks.append(.heading("Transcript"))
            blocks += turns.map { .turn(speaker: name(of: $0.speaker), time: clock($0.start), text: $0.text) }
        }
        return blocks
    }

    public func markdown() -> String {
        var lines: [String] = []
        var previousWasBullet = false
        for block in blocks() {
            var isBullet = false
            let line = switch block {
            case .title(let t): "# \(t)"
            case .heading(let t): "## \(t)"
            case .subheading(let t): "### \(t)"
            case .text(let t): t
            case .bullet(let t): { isBullet = true; return "- \(t)" }()
            case .turn(let speaker, let time, let t): "**\(speaker)** (\(time)): \(t)"
            }
            if !lines.isEmpty, !(isBullet && previousWasBullet) { lines.append("") }
            lines.append(line)
            previousWasBullet = isBullet
        }
        return lines.joined(separator: "\n") + "\n"
    }
}
