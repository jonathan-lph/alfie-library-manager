import CoreText
import SwiftUI

/// Text styles in Inter. Sizes are scaled from the 10 pt subtitle.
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

    var name: String { "\(self)" }
}

/// The weights used of Inter, one bundled variable font file. The design uses no others. Large sizes get the
/// file's tighter display cut by themselves (its optical size axis).
enum FontFace: Int, CaseIterable {
    case regular = 400
    case semibold = 600

    /// Read from the app's own copy, so an Inter installed on the Mac is neither needed nor used.
    nonisolated(unsafe) private static let bundled: CTFontDescriptor? = {
        guard let url = Bundle.main.url(forResource: "InterVariable", withExtension: "ttf") else { return nil }
        return (CTFontManagerCreateFontDescriptorsFromURL(url as CFURL) as? [CTFontDescriptor])?.first
    }()

    /// For the launch check and the gallery. Without its file the app falls back to the system font.
    static var isLoaded: Bool { bundled != nil }

    func font(size: CGFloat) -> Font { Font(nsFont(size: size)) }

    /// Numbers that line up in columns (times, counts).
    func monospacedDigitFont(size: CGFloat) -> Font { Font(nsFont(size: size, monospacedDigits: true)) }

    /// For measuring text.
    func nsFont(size: CGFloat, monospacedDigits: Bool = false) -> NSFont {
        guard let bundled = Self.bundled else {
            let weight: NSFont.Weight = self == .semibold ? .semibold : .regular
            return monospacedDigits ? .monospacedDigitSystemFont(ofSize: size, weight: weight)
                : .systemFont(ofSize: size, weight: weight)
        }
        var attributes: [CFString: Any] = [kCTFontVariationAttribute: [Self.weightAxis: rawValue]]
        if monospacedDigits {
            attributes[kCTFontFeatureSettingsAttribute] = [[
                kCTFontFeatureTypeIdentifierKey: kNumberSpacingType,
                kCTFontFeatureSelectorIdentifierKey: kMonospacedNumbersSelector,
            ]]
        }
        let descriptor = CTFontDescriptorCreateCopyWithAttributes(bundled, attributes as CFDictionary)
        return CTFontCreateWithFontDescriptor(descriptor, size, nil)
    }

    /// The `wght` axis: its four letters as one number.
    private static let weightAxis = 0x7767_6874
}

extension View {
    func textStyle(_ style: TextStyle) -> some View { font(style.font) }
}
