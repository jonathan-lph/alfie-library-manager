import AppKit
import MediaCatalogueKit
import SwiftUI

struct TagChips: View {
    let chips: [MediaRow.Chip]

    var body: some View {
        HStack(spacing: 4) {
            ForEach(chips) { tag in
                Text(tag.name)
                    .font(.caption)
                    .lineLimit(1)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 1)
                    .background(tag.color.color.opacity(0.22), in: Capsule())
                    .overlay(Capsule().strokeBorder(tag.color.color.opacity(0.5), lineWidth: 0.5))
            }
        }
    }
}

extension TagColor {
    /// System colours, so chips adapt to light and dark mode.
    var color: Color {
        switch self {
        case .red: return .red
        case .orange: return .orange
        case .yellow: return .yellow
        case .green: return .green
        case .mint: return .mint
        case .blue: return .blue
        case .purple: return .purple
        case .pink: return .pink
        case .gray: return .gray
        }
    }
}

extension TagColor {
    /// A filled circle in this colour for menus. Menus draw symbol images in one colour, so the swatch is a
    /// non-template image.
    @MainActor
    var swatch: NSImage {
        let size = NSSize(width: 12, height: 12)
        let image = NSImage(size: size, flipped: false) { rect in
            nsColor.setFill()
            NSBezierPath(ovalIn: rect.insetBy(dx: 0.5, dy: 0.5)).fill()
            return true
        }
        image.isTemplate = false
        return image
    }

    private var nsColor: NSColor {
        switch self {
        case .red: return .systemRed
        case .orange: return .systemOrange
        case .yellow: return .systemYellow
        case .green: return .systemGreen
        case .mint: return .systemMint
        case .blue: return .systemBlue
        case .purple: return .systemPurple
        case .pink: return .systemPink
        case .gray: return .systemGray
        }
    }
}
