import SwiftUI

/// A text field with a search icon. `large` sits in the top bar; `small` adds a tag inside
/// the detail panel; `medium`, as tall as a tag row, names a new tag on the Tags page. Arrow keys, Return
/// and Esc are passed to the owner so it can drive a dropdown. The caret and the brighter icon show focus,
/// with an outline only while Keyboard navigation is on.
struct SearchField: View {
    enum Size {
        case large
        /// A row's height and text: the Tags page's new-tag field.
        case medium
        /// A chip's height: the details panel's add-tag field.
        case small

        var height: CGFloat {
            switch self {
            case .large: return Metrics.searchFieldLargeHeight
            case .medium: return Metrics.searchFieldMediumHeight
            case .small: return Metrics.searchFieldSmallHeight
            }
        }
        var width: CGFloat { self == .large ? Metrics.searchFieldLargeWidth : Metrics.searchFieldSmallWidth }
        var icon: IconSize { self == .large ? .medium : self == .medium ? .small : .xsmall }
        var textStyle: TextStyle { self == .small ? .caption : .body }
        var radius: CGFloat { self == .small ? Radius.chip : Radius.row }
        /// Large: the icon as far from the left edge as from the top and bottom.
        var padding: CGFloat { self == .large ? (height - icon.rawValue) / 2 : Spacing.sm }
    }

    enum Key {
        case up, down, submit, escape
    }

    let placeholder: String
    @Binding var text: String
    var size: Size = .large
    var isFocused: FocusState<Bool>.Binding
    /// A key the owner may act on. Return `true` if it was handled (↑ and ↓ always are, so the caret
    /// does not jump).
    var onKey: (Key) -> Bool = { _ in false }
    var identifier = "search-field"
    /// The leading icon: a magnifier, or the tag-plus of a new-tag field.
    var icon: Icon = .search
    /// Fill the width offered (a column) instead of the size's own width.
    var fillsWidth = false

    @State private var isHovered = false
    @Environment(\.forcedInteractionState) private var forced

    var body: some View {
        let focused = forced?.isFocused ?? isFocused.wrappedValue
        let hovered = forced?.isHovered ?? isHovered
        HStack(spacing: Spacing.sm) {
            IconView(icon, size: size.icon)
                .foregroundStyle(focused || !text.isEmpty ? Theme.text : Theme.textMuted)
            TextField("", text: $text, prompt: Text(placeholder).foregroundStyle(Theme.textMuted))
                .textFieldStyle(.plain)
                .textStyle(size.textStyle)
                .foregroundStyle(Theme.text)
                .focused(isFocused)
                .accessibilityIdentifier(identifier)
                .accessibilityLabel(placeholder)
                .onSubmit { _ = onKey(.submit) }
                .onKeyPress(.upArrow) { onKey(.up) ? .handled : .ignored }
                .onKeyPress(.downArrow) { onKey(.down) ? .handled : .ignored }
                .onKeyPress(.escape) { onKey(.escape) ? .handled : .ignored }
        }
        .padding(.horizontal, size.padding)
        .frame(height: size.height)
        // The small field keeps its width as text is typed, so it never jumps between lines of chips.
        .frame(width: !fillsWidth && size == .small ? size.width : nil)
        .frame(maxWidth: fillsWidth ? .infinity : size.width)
        .background {
            RoundedRectangle(cornerRadius: size.radius)
                .fill(hovered && !focused ? Theme.surface : .clear)
        }
        .overlay {
            RoundedRectangle(cornerRadius: size.radius)
                .strokeBorder(Theme.surfaceStrong, lineWidth: Metrics.outline)
        }
        .focusOutline(focused, in: RoundedRectangle(cornerRadius: size.radius), outset: 0)
        .opacity(forced?.isEnabled == false ? StateStyle.disabledOpacity : 1)
        .contentShape(RoundedRectangle(cornerRadius: size.radius))
        .onTapGesture { isFocused.wrappedValue = true }
        .trackingHover($isHovered)
    }
}
