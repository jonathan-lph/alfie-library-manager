import MediaCatalogueKit
import SwiftUI

/// A side panel's title row with a close button.
struct PanelHeader<Actions: View>: View {
    let title: String
    let subtitle: String
    let close: () -> Void
    @ViewBuilder var actions: Actions

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.headline)
                    .lineLimit(1)
                    .accessibilityIdentifier("panel-title")
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            actions
            Button(action: close) {
                Image(systemName: "xmark")
            }
            .buttonStyle(.borderless)
            .help("Close")
            .accessibilityLabel("Close")
            .accessibilityIdentifier("panel-close")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }
}

/// A card on the Tags or Playlists page: title, a count line, and an optional trailing control.
/// A click opens it in the side panel; the open card is outlined.
struct PageCard<Trailing: View>: View {
    let title: String
    let subtitle: String
    let isOpen: Bool
    var isTargeted = false
    let open: () -> Void
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.headline)
                    .lineLimit(1)
                Text(subtitle)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
            trailing
        }
        .padding(14)
        .frame(maxWidth: .infinity, minHeight: 72, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 10).fill(
                isTargeted || isOpen ? AnyShapeStyle(Color.accentColor.opacity(0.15)) : AnyShapeStyle(.quinary)
            )
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10).strokeBorder(isOpen ? Color.accentColor : .clear, lineWidth: 2)
        )
        .contentShape(RoundedRectangle(cornerRadius: 10))
        .onTapGesture(perform: open)
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(isOpen ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction(.default, open)
    }
}

/// The adaptive grid both card pages use.
struct CardGrid<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        ScrollView {
            // Fixed-width cards: a narrower page shows fewer columns instead of resizing the cards.
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 240, maximum: 240), spacing: 14)],
                      alignment: .leading, spacing: 14) {
                content
            }
            .padding(20)
        }
    }
}

/// A trash button for a panel row, visible while the row is hovered.
struct RowTrashButton: View {
    let isVisible: Bool
    let label: String
    let identifier: String
    let action: () -> Void

    var body: some View {
        // Always present, so VoiceOver can reach it (list cells do not pick up buttons added later), but drawn
        // only while the row is hovered. A pointer on the button is on the row, so it is never clicked unseen.
        Button(action: action) {
            Image(systemName: "trash")
                .foregroundStyle(isVisible ? AnyShapeStyle(.secondary) : AnyShapeStyle(.clear))
        }
        .buttonStyle(.borderless)
        .help(label)
        .accessibilityLabel(label)
        .accessibilityIdentifier(identifier)
    }
}
