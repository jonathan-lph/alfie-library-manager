import SwiftUI

/// The state of an interactive component. Every component resolves its colours from this through
/// `StateColors`, so hover, pressed, selected, focus and disabled look the same everywhere.
///
/// The design draws idle, hover and selected only; pressed, focused and disabled are derived here.
struct InteractionState: Equatable {
    var isHovered = false
    var isPressed = false
    var isSelected = false
    var isFocused = false
    var isEnabled = true

    static let idle = InteractionState()
}

enum StateStyle {
    /// A pressed component shows its hover (or selected) colour at this opacity.
    static let pressedOpacity = 0.7
    /// A disabled component is drawn at this opacity and does not react to hover.
    static let disabledOpacity = 0.4
    /// The keyboard focus ring: `Theme.text`, this wide, outside the component's shape.
    static let focusRingWidth: CGFloat = 1.5
    static let focusRingColor = Theme.text
}

/// The background (or fill) a component uses in each state. `nil` means transparent.
struct StateColors {
    var idle: Color?
    var hover: Color?
    var selected: Color?

    /// Rows and plain icon buttons: nothing at rest, `surface` on hover, `surfaceStrong` when selected.
    static let row = StateColors(idle: nil, hover: Theme.surface, selected: Theme.surfaceStrong)
    /// Rows inside a menu or dropdown, which already sits on `surface`.
    static let menuRow = StateColors(idle: nil, hover: Theme.surfaceStrong, selected: Theme.surfaceStrong)
    /// Outlined buttons and pills: `surface` on hover, or while selected.
    static let outlined = StateColors(idle: nil, hover: Theme.surface, selected: Theme.surface)
    /// Icon buttons drawn over a thumbnail.
    static let overlay = StateColors(
        idle: Theme.black.opacity(Theme.overlayOpacity),
        hover: Theme.black.opacity(Theme.overlayOpacity * 1.6),
        selected: Theme.black.opacity(Theme.overlayOpacity * 1.6)
    )

    func color(for state: InteractionState) -> Color? {
        if !state.isEnabled { return state.isSelected ? selected : idle }
        if state.isPressed {
            return (state.isSelected ? selected : hover ?? selected)?.opacity(StateStyle.pressedOpacity)
        }
        if state.isSelected { return selected }
        if state.isHovered { return hover ?? idle }
        return idle
    }
}

extension View {
    /// Fills `shape` with the state's colour, draws the focus ring when focused, and dims when disabled.
    func interactiveBackground<S: InsettableShape>(
        _ colors: StateColors, state: InteractionState, in shape: S
    ) -> some View {
        background { shape.fill(colors.color(for: state) ?? .clear) }
            .overlay {
                if state.isFocused {
                    shape.inset(by: -StateStyle.focusRingWidth)
                        .strokeBorder(StateStyle.focusRingColor, lineWidth: StateStyle.focusRingWidth)
                }
            }
            .opacity(state.isEnabled ? 1 : StateStyle.disabledOpacity)
            .animation(Motion.hover, value: state)
    }
}
