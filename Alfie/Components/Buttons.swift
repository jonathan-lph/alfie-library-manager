import SwiftUI

/// A square button showing one icon (design page 1). Every icon button in the app is one of these.
struct IconButton: View {
    enum Style {
        /// Muted icon; `surface` behind it on hover, `surfaceStrong` when toggled on.
        case plain
        /// Over a thumbnail: white icon on translucent black.
        case overlay
    }

    let icon: Icon
    let label: String
    var size: IconButtonSize = .medium
    var style: Style = .plain
    var isToggled = false
    let action: () -> Void

    init(
        _ icon: Icon, label: String, size: IconButtonSize = .medium, style: Style = .plain,
        isToggled: Bool = false, action: @escaping () -> Void
    ) {
        self.icon = icon
        self.label = label
        self.size = size
        self.style = style
        self.isToggled = isToggled
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            IconView(icon, size: size.glyph)
                .frame(width: size.rawValue, height: size.rawValue)
                .contentShape(Rectangle())
        }
        .buttonStyle(InteractiveButtonStyle(isSelected: isToggled) { label, state in
            label
                .foregroundStyle(iconColor(state))
                .interactiveBackground(colors, state: state, in: RoundedRectangle(cornerRadius: size.radius))
        })
        .help(label)
        .accessibilityLabel(label)
        .accessibilityAddTraits(isToggled ? .isSelected : [])
    }

    private var colors: StateColors {
        switch style {
        case .plain: return .row
        case .overlay: return .overlay
        }
    }

    private func iconColor(_ state: InteractionState) -> Color {
        switch style {
        case .plain: return state.isHovered || state.isSelected || state.isPressed ? Theme.text : Theme.textMuted
        case .overlay: return Theme.text
        }
    }
}

/// A rounded pill: idle is outlined ("Group", "Sort"); active is filled and shows its value
/// ("Grouped by: **Publisher**"). Design pages 8 and 15.
struct PillButton: View {
    let icon: Icon
    let label: String
    /// The active value. `nil` draws the idle, outlined pill.
    var value: String?
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: Spacing.sm) {
                IconView(icon, size: .small)
                if let value {
                    Text("\(label): \(Text(value).font(FontFace.semibold.font(size: TextStyle.body.size)))")
                } else {
                    Text(label)
                }
            }
            .textStyle(.body)
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, Spacing.md)
            .frame(height: Metrics.pillHeight)
            .contentShape(Capsule())
        }
        .buttonStyle(InteractiveButtonStyle(isSelected: value != nil) { label, state in
            label
                .foregroundStyle(value != nil || state.isHovered ? Theme.text : Theme.textMuted)
                .overlay {
                    if value == nil {
                        Capsule().strokeBorder(Theme.surfaceStrong, lineWidth: Metrics.outline)
                    }
                }
                .interactiveBackground(
                    StateColors(idle: nil, hover: Theme.surface, selected: Theme.surface), state: state, in: Capsule()
                )
        })
        .accessibilityLabel(value.map { "\(label): \($0)" } ?? label)
    }
}

/// An outlined button with rounded corners, for actions such as Import Media… or Stop. Capsule pills are kept
/// for the Group and Sort controls only.
struct OutlineButton: View {
    let icon: Icon
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: Spacing.sm) {
                IconView(icon, size: .small)
                Text(label)
            }
            .textStyle(.body)
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, Spacing.md)
            .frame(height: Metrics.pillHeight)
            .contentShape(RoundedRectangle(cornerRadius: Radius.button))
        }
        .buttonStyle(InteractiveButtonStyle { label, state in
            label
                .foregroundStyle(state.isHovered ? Theme.text : Theme.textMuted)
                .overlay {
                    RoundedRectangle(cornerRadius: Radius.button)
                        .strokeBorder(Theme.surfaceStrong, lineWidth: Metrics.outline)
                }
                .interactiveBackground(
                    StateColors(idle: nil, hover: Theme.surface, selected: Theme.surface), state: state,
                    in: RoundedRectangle(cornerRadius: Radius.button)
                )
        })
        .accessibilityLabel(label)
    }
}

/// A row of icon buttons of which exactly one is on (grid / list switch, pages 8 and 12).
struct IconToggleGroup<Value: Hashable>: View {
    struct Option {
        let value: Value
        let icon: Icon
        let label: String
        var identifier: String?
    }

    let options: [Option]
    @Binding var selection: Value
    var size: IconButtonSize = .medium

    var body: some View {
        HStack(spacing: Spacing.xs) {
            ForEach(options, id: \.value) { option in
                IconButton(option.icon, label: option.label, size: size, isToggled: option.value == selection) {
                    selection = option.value
                }
                .accessibilityIdentifier(option.identifier ?? option.label)
            }
        }
    }
}
