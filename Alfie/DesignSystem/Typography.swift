import CoreText
import SwiftUI

/// Text styles in PP Mori (D2). Sizes are scaled from the 10 pt subtitle (proposal 0003 §4, A1).
enum TextStyle: CaseIterable {
    /// Page title ("Library", "Tags", "Queue").
    case display
    /// Detail-panel title.
    case title
    /// Group and category headings.
    case heading
    /// "Publisher", "Actor", "Playing next".
    case subheading
    /// Row and card titles, pills, tag rows.
    case body
    /// Subtitles, times, counts, chips, menu items, column headers.
    case caption

    var size: CGFloat {
        switch self {
        case .display: return 40
        case .title: return 24
        case .heading: return 20
        case .subheading: return 14
        case .body: return 12
        case .caption: return 10
        }
    }

    var weight: FontFace {
        switch self {
        case .display, .title, .heading, .subheading: return .semibold
        case .body, .caption: return .regular
        }
    }

    var font: Font { weight.font(size: size) }

    /// The name shown in the gallery.
    var name: String { "\(self)" }
}

/// The bundled PP Mori faces. Only these two are shipped; the design uses no others.
enum FontFace: String, CaseIterable {
    case regular = "PPMori-Regular"
    case semibold = "PPMori-Semibold"

    func font(size: CGFloat) -> Font { .custom(rawValue, fixedSize: size) }

    /// Numbers that line up in columns (times, counts).
    func monospacedDigitFont(size: CGFloat) -> Font { font(size: size).monospacedDigit() }
}

extension View {
    /// Sets the font of a design text style.
    func textStyle(_ style: TextStyle) -> some View { font(style.font) }
}

enum FontRegistration {
    /// Registers the bundled fonts for this process. Called once at launch.
    static func registerBundledFonts() {
        let urls = Bundle.main.urls(forResourcesWithExtension: "otf", subdirectory: nil) ?? []
        for url in urls {
            CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
        }
    }

    /// Faces that did not load, for the launch check and the gallery.
    static func missingFaces() -> [FontFace] {
        FontFace.allCases.filter { NSFont(name: $0.rawValue, size: 12) == nil }
    }
}
