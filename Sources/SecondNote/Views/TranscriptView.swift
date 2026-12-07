import Core
import SwiftUI

struct TranscriptView: View {
    let meeting: Meeting
    let player: Player
    @State private var search = ""

    var body: some View {
        LazyVStack(alignment: .leading, spacing: 14) {
            TextField("Search the transcript", text: $search).textFieldStyle(.roundedBorder).frame(maxWidth: 280)
            let found = meeting.turns.filter { search.isEmpty || $0.text.localizedCaseInsensitiveContains(search) }
            ForEach(found, id: \.start) { turn in
                let isCurrent = player.isPlaying && player.time >= turn.start && player.time < turn.end
                VStack(alignment: .leading, spacing: 3) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(meeting.name(of: turn.speaker)).font(.callout.bold()).foregroundStyle(Color.speaker(turn.speaker))
                        TimeButton(time: turn.start, player: player)
                    }
                    Text(highlighted(turn.text)).lineSpacing(3).textSelection(.enabled)
                }
                .padding(8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(isCurrent ? Color.brand.opacity(0.12) : .clear, in: .rect(cornerRadius: 8))
            }
            if found.isEmpty { Text("Nothing found.").foregroundStyle(.secondary) }
        }
    }

    private func highlighted(_ text: String) -> AttributedString {
        var result = AttributedString(text)
        guard !search.isEmpty else { return result }
        var from = result.startIndex
        while let range = result[from...].range(of: search, options: [.caseInsensitive, .diacriticInsensitive]) {
            result[range].backgroundColor = .yellow.opacity(0.4)
            from = range.upperBound
        }
        return result
    }
}
