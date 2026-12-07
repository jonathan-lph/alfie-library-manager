import SwiftUI

private struct ForcedInteractionStateKey: EnvironmentKey {
    static let defaultValue: InteractionState? = nil
}

extension EnvironmentValues {
    /// When set, components draw this state instead of tracking the pointer. The design gallery uses it to
    /// show every state side by side; the app never sets it.
    var forcedInteractionState: InteractionState? {
        get { self[ForcedInteractionStateKey.self] }
        set { self[ForcedInteractionStateKey.self] = newValue }
    }
}

/// A button style that hands its content the full `InteractionState` (hover, pressed, focus, enabled), so
/// every button component resolves its look the same way.
struct InteractiveButtonStyle<Styled: View>: ButtonStyle {
    var isSelected = false
    let style: (ButtonStyleConfiguration.Label, InteractionState) -> Styled

    func makeBody(configuration: Configuration) -> some View {
        StyledBody(configuration: configuration, isSelected: isSelected, style: style)
    }

    private struct StyledBody: View {
        let configuration: ButtonStyleConfiguration
        let isSelected: Bool
        let style: (ButtonStyleConfiguration.Label, InteractionState) -> Styled

        @State private var isHovered = false
        @Environment(\.isEnabled) private var isEnabled
        @Environment(\.isFocused) private var isFocused
        @Environment(\.forcedInteractionState) private var forced

        var body: some View {
            let state = forced ?? InteractionState(
                isHovered: isHovered && isEnabled,
                isPressed: configuration.isPressed,
                isSelected: isSelected,
                isFocused: isFocused,
                isEnabled: isEnabled
            )
            style(configuration.label, state)
                .onHover { isHovered = $0 }
        }
    }
}

/// Hover tracking for containers that are not buttons (cards, rows). The forced state wins when set.
struct HoverState: ViewModifier {
    @Binding var isHovered: Bool
    @Environment(\.forcedInteractionState) private var forced

    func body(content: Content) -> some View {
        content
            .onHover { hovering in
                withAnimation(Motion.hover) { isHovered = hovering }
            }
            .onChange(of: forced) { _, state in isHovered = state?.isHovered ?? false }
            .onAppear { if let forced { isHovered = forced.isHovered } }
    }
}

extension View {
    func trackingHover(_ isHovered: Binding<Bool>) -> some View {
        modifier(HoverState(isHovered: isHovered))
    }
}

extension View {
    /// Stops a forced state reaching the buttons inside a card or row: they stay dimmed until the pointer is
    /// on them, as in the app.
    func unforcedInteractionState() -> some View {
        environment(\.forcedInteractionState, nil)
    }
}
