import AppKit
import Core

/// macOS can write Word files itself, so this only has to describe how the text looks.
enum WordExport {
    static func data(for meeting: Meeting) throws -> Data {
        let document = NSMutableAttributedString()
        func add(_ text: String, size: CGFloat = 11, weight: NSFont.Weight = .regular, before: CGFloat = 0, after: CGFloat = 6, indent: CGFloat = 0) {
            let style = NSMutableParagraphStyle()
            style.paragraphSpacingBefore = before
            style.paragraphSpacing = after
            style.headIndent = indent
            style.tabStops = [NSTextTab(textAlignment: .left, location: indent)]
            document.append(NSAttributedString(string: text + "\n", attributes: [
                .font: NSFont(name: weight == .bold ? "Helvetica-Bold" : "Helvetica", size: size) ?? .systemFont(ofSize: size, weight: weight),
                .paragraphStyle: style,
            ]))
        }
        for block in meeting.blocks() {
            switch block {
            case .title(let t): add(t, size: 22, weight: .bold)
            case .heading(let t): add(t, size: 15, weight: .bold, before: 14)
            case .subheading(let t): add(t, size: 12, weight: .bold, before: 6, after: 2)
            case .text(let t): add(t)
            case .bullet(let t): add("•\t" + t, after: 3, indent: 14)
            case .turn(let speaker, let time, let t):
                add("\(speaker)  \(time)", size: 10, weight: .bold, before: 4, after: 1)
                add(t)
            }
        }
        return try document.data(
            from: NSRange(location: 0, length: document.length),
            documentAttributes: [.documentType: NSAttributedString.DocumentType.officeOpenXML, .title: meeting.title])
    }
}
