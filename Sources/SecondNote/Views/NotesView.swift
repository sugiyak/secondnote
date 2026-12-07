import Core
import SwiftUI

struct NotesView: View {
    let meeting: Meeting
    let player: Player
    @Environment(Library.self) private var library

    var body: some View {
        VStack(alignment: .leading, spacing: 26) {
            if let problem = meeting.notesProblem {
                Label(problem, systemImage: "info.circle").foregroundStyle(.secondary)
            } else {
                Label("A draft written by AI. It can miss things or get them wrong, so click a time to listen and check.", systemImage: "sparkles")
                    .font(.callout).foregroundStyle(.secondary)
            }

            if !meeting.summary.isEmpty {
                part("Summary") { editor(meeting.summary) { new in library.update(meeting.id) { $0.summary = new } } }
            }
            if !meeting.tasks.isEmpty {
                part("Action items") {
                    ForEach(meeting.tasks) { task in row(task) }
                }
            }
            if !meeting.decisions.isEmpty {
                part("Decisions") {
                    ForEach(meeting.decisions) { decision in
                        HStack(alignment: .firstTextBaseline, spacing: 10) {
                            Image(systemName: "checkmark.seal").foregroundStyle(Color.brand)
                            editor(decision.text) { new in changeDecision(decision.id) { $0.text = new } }
                            TimeButton(time: decision.time, player: player)
                        }
                        .contextMenu {
                            Button("Remove", role: .destructive) { changeSections { $0.decisions.removeAll { $0.id == decision.id } } }
                        }
                    }
                }
            }
            let topics = meeting.sections.filter { !$0.summary.isEmpty }
            if !topics.isEmpty {
                part("Topics") {
                    ForEach(topics) { topic in
                        VStack(alignment: .leading, spacing: 3) {
                            HStack(alignment: .firstTextBaseline) {
                                Text(topic.title).font(.headline)
                                TimeButton(time: topic.start, player: player)
                            }
                            editor(topic.summary) { new in changeSections { if $0.id == topic.id { $0.summary = new } } }
                        }
                        .padding(.bottom, 6)
                    }
                }
            }
        }
    }

    private func row(_ task: Todo) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Toggle("Done", isOn: Binding(get: { task.done }, set: { new in changeTask(task.id) { $0.done = new } }))
                .labelsHidden().toggleStyle(.checkbox).accessibilityLabel(task.text)
            VStack(alignment: .leading, spacing: 2) {
                editor(task.text) { new in changeTask(task.id) { $0.text = new } }
                    .strikethrough(task.done).foregroundStyle(task.done ? .secondary : .primary)
                let details = [meeting.withNames(task.who), task.due.isEmpty ? "" : "due \(task.due)"].filter { !$0.isEmpty }
                if !details.isEmpty { Text(details.joined(separator: "  ·  ")).font(.callout).foregroundStyle(.secondary) }
            }
            TimeButton(time: task.time, player: player)
        }
        .contextMenu {
            Button("Remove", role: .destructive) { changeSections { $0.tasks.removeAll { $0.id == task.id } } }
        }
    }

    private func part(_ title: String, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.title2.bold())
            content()
        }
    }

    /// Text that can be changed by clicking into it.
    private func editor(_ text: String, save: @escaping (String) -> Void) -> some View {
        TextField("", text: Binding(get: { meeting.withNames(text) }, set: { if $0 != meeting.withNames(text) { save($0) } }), axis: .vertical)
            .textFieldStyle(.plain).lineSpacing(3)
    }

    private func changeSections(_ change: (inout Core.Section) -> Void) {
        library.update(meeting.id) { for i in $0.sections.indices { change(&$0.sections[i]) } }
    }
    private func changeTask(_ id: UUID, _ change: (inout Todo) -> Void) {
        changeSections { for i in $0.tasks.indices where $0.tasks[i].id == id { change(&$0.tasks[i]) } }
    }
    private func changeDecision(_ id: UUID, _ change: (inout Decision) -> Void) {
        changeSections { for i in $0.decisions.indices where $0.decisions[i].id == id { change(&$0.decisions[i]) } }
    }
}
