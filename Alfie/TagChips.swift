import AppKit
import MediaCatalogueKit
import SwiftUI

/// Up to `limit` chips (the Settings ▸ General limit; 0 for all), then "+N" for the rest (the Library's list and
/// grid). The caller reads the limit once, rather than every row keeping its own `@AppStorage`.
struct LimitedTagChips: View {
    let chips: [MediaRow.Chip]
    let limit: Int

    var body: some View {
        let shown = limit > 0 ? limit : chips.count
        HStack(spacing: 4) {
            TagChips(chips: Array(chips.prefix(shown)))
            if chips.count > shown {
                Text("+\(chips.count - shown)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .help(chips.dropFirst(shown).map(\.name).joined(separator: ", "))
                    .accessibilityIdentifier("more-tags")
            }
        }
    }
}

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

enum TagAssignment {
    enum State: String { case on, off, mixed }

    /// on: every item has the tag; off: none; mixed: some.
    @MainActor
    static func state(of tag: Tag, on items: [MediaItem]) -> State {
        let count = items.filter { $0.tagIDs.contains(tag.id) }.count
        if count == 0 || items.isEmpty { return .off }
        return count == items.count ? .on : .mixed
    }

    /// On when every item carries the tag; switching assigns or removes it for all of them.
    @MainActor
    static func binding(for tag: Tag, on items: [MediaItem], store: CatalogueStore) -> Binding<Bool> {
        Binding(
            get: { state(of: tag, on: items) == .on },
            set: { store.setTag(tag, assigned: $0, on: items) }
        )
    }
}
