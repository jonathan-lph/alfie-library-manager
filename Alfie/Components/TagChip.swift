import SwiftUI

/// An applied tag in the detail panel: its name and a cross that removes it (page 8). The outlined variant
/// marks a tag that only some of the selected items have (A12): clicking the chip adds it to all of them.
struct TagChip: View {
    enum Variant {
        /// Every selected item has the tag.
        case applied
        /// Only some of them do.
        case partial
    }

    let name: String
    var variant: Variant = .applied
    /// Clicking the chip itself. For `partial` this adds the tag to the whole selection.
    var onTap: (() -> Void)?
    let onRemove: () -> Void
    /// Prefix for identifiers: `<prefix>-<name>` and `<prefix>-remove-<name>`.
    var identifierPrefix = "chip"

    @State private var isHovered = false
    @State private var isCrossHovered = false
    @Environment(\.forcedInteractionState) private var forced

    var body: some View {
        // An applied chip does nothing when clicked, so only its cross reacts to the pointer. An outlined
        // chip adds its tag to everything selected, so the whole chip does.
        let hovered = variant == .partial && (forced?.isHovered ?? isHovered)
        let crossHovered = forced?.isHovered ?? (variant == .partial ? isHovered : isCrossHovered)
        HStack(spacing: Spacing.xs) {
            Group {
                if let onTap {
                    Button(action: onTap) { nameText(hovered: hovered) }
                        .buttonStyle(.plain)
                } else {
                    nameText(hovered: hovered)
                }
            }
            .accessibilityIdentifier("\(identifierPrefix)-\(name)")
            .accessibilityLabel(variant == .partial ? "\(name), on some selected items" : name)

            Button(action: onRemove) {
                IconView(.x, size: .xsmall)
                    .foregroundStyle(crossHovered ? Theme.text : Theme.textMuted)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .onHover { isCrossHovered = $0 }
            .help("Remove \(name)")
            .accessibilityLabel("Remove \(name)")
            .accessibilityIdentifier("\(identifierPrefix)-remove-\(name)")
        }
        .padding(.horizontal, Spacing.sm)
        .frame(height: Metrics.chipHeight)
        .background {
            let shape = RoundedRectangle(cornerRadius: Radius.chip)
            switch variant {
            case .applied:
                shape.fill(Theme.surface)
            case .partial:
                shape.fill(hovered ? Theme.surface : .clear)
                    .overlay { shape.strokeBorder(Theme.surfaceStrong, lineWidth: Metrics.outline) }
            }
        }
        .opacity(forced?.isEnabled == false ? StateStyle.disabledOpacity : 1)
        .trackingHover($isHovered)
        .accessibilityElement(children: .contain)
    }

    private func nameText(hovered: Bool) -> some View {
        Text(name)
            .textStyle(.caption)
            .lineLimit(1)
            .foregroundStyle(variant == .partial && !hovered ? Theme.textMuted : Theme.text)
    }
}
