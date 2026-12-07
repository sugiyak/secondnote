import SwiftUI

@main struct SecondNoteApp: App {
    @State private var library = Library()
    @State private var recorder = Recorder()

    var body: some Scene {
        Window("SecondNote", id: "main") {
            ContentView()
                .environment(library)
                .environment(recorder)
                .frame(minWidth: 820, minHeight: 520)
                .tint(.brand)
        }
        .defaultSize(width: 1120, height: 740)
    }
}

extension Color {
    /// The green of the original SecondNote.
    static let brand = Color(light: .init(red: 0.14, green: 0.52, blue: 0.26), dark: .init(red: 0.36, green: 0.76, blue: 0.48))

    init(light: Color, dark: Color) {
        self.init(nsColor: NSColor(name: nil) { appearance in
            NSColor(appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light)
        })
    }

    static func speaker(_ number: Int) -> Color {
        let colors: [Color] = [.brand, .orange, .blue, .pink, .purple, .teal, .brown, .indigo]
        return colors[(number - 1) % colors.count]
    }
}
