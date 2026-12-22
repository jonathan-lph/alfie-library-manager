import AppKit

/// The system's About window, with the notices of the font and icons the app ships: their licences ask for them
/// to go wherever the files go.
@MainActor
enum AboutPanel {
    /// Each file in `Acknowledgements/`, and what it covers.
    static let notices = [("Inter typeface", "inter"), ("Lucide icons", "lucide")]

    static func show() {
        NSApp.orderFrontStandardAboutPanel(options: [.credits: credits()])
        NSApp.activate()
    }

    private static func credits() -> NSAttributedString {
        let text = NSMutableAttributedString()
        func add(_ string: String, _ font: NSFont) {
            text.append(NSAttributedString(string: string, attributes: [.font: font, .foregroundColor: NSColor.labelColor]))
        }
        for (name, file) in notices {
            guard let url = Bundle.main.url(forResource: file, withExtension: "txt"),
                  let notice = try? String(contentsOf: url, encoding: .utf8) else {
                assertionFailure("\(file).txt is not in the app")
                continue
            }
            add("\(name)\n\n", .boldSystemFont(ofSize: NSFont.smallSystemFontSize))
            add("\(notice.trimmingCharacters(in: .whitespacesAndNewlines))\n\n\n", .systemFont(ofSize: NSFont.smallSystemFontSize))
        }
        return text
    }
}
