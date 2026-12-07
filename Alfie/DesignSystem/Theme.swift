import AppKit
import SwiftUI

/// Colour roles. Views use these, never literal colours (Definition of Done).
///
/// Values are the merged palette from proposal 0003 §4, sampled from the design PDF. The app is dark only for
/// now (D1); each role is a dynamic colour so a light theme later only adds its values here.
enum Theme {
    /// Window, top bar, rail, player bar, panels.
    static let base = role("base", dark: 0x1E1C1C)
    /// Hovered rows, tag chips, the active pill, menus and the search dropdown, dividers.
    static let surface = role("surface", dark: 0x2B2B2B)
    /// Selected row, active rail item, toggled icon button, hovered row inside a menu, control outlines,
    /// progress and volume track.
    static let surfaceStrong = role("surfaceStrong", dark: 0x3E3E3E)
    /// Titles, active icons, progress and volume fill, the focus ring.
    static let text = role("text", dark: 0xFFFFFF)
    /// Subtitles, idle icons, pill labels, counts, times, column headers, placeholders.
    static let textMuted = role("textMuted", dark: 0xA5A4A4)
    /// Video letterbox, text over a thumbnail, and (at `overlayOpacity`) the backing of buttons over thumbnails.
    static let black = role("black", dark: 0x000000)
    /// Thumbnail placeholder.
    static let placeholder = role("placeholder", dark: 0xD9D9D9)

    /// Opacity of `black` behind a button drawn over a thumbnail.
    static let overlayOpacity = 0.35

    /// Every role with its name, for the gallery.
    static let all: [(name: String, color: Color, hex: Int)] = [
        ("base", base, 0x1E1C1C),
        ("surface", surface, 0x2B2B2B),
        ("surfaceStrong", surfaceStrong, 0x3E3E3E),
        ("text", text, 0xFFFFFF),
        ("textMuted", textMuted, 0xA5A4A4),
        ("black", black, 0x000000),
        ("placeholder", placeholder, 0xD9D9D9),
    ]

    /// A colour that resolves per appearance. Only the dark value exists, so light resolves to it as well.
    private static func role(_ name: String, dark: Int) -> Color {
        let value = NSColor(srgb: dark)
        return Color(nsColor: NSColor(name: NSColor.Name(name)) { _ in value })
    }
}

private extension NSColor {
    convenience init(srgb hex: Int) {
        self.init(
            srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: 1
        )
    }
}
