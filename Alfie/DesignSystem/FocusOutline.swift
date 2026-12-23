import AppKit
import SwiftUI

/// Whether Keyboard navigation is on in System Settings, when Tab reaches every control and not only text fields.
/// Only then does Alfie outline what has the focus.
@MainActor
@Observable
final class KeyboardNavigation {
    private(set) var isOn = false

    @ObservationIgnored private var observer: (any NSObjectProtocol)?

    init() {
        let process = ProcessInfo.processInfo
        // UI tests choose it, so they don't depend on the Mac's setting.
        guard !process.arguments.contains("-ui-testing") else {
            isOn = process.environment["UITEST_KEYBOARD_NAVIGATION"] == "on"
            return
        }
        isOn = NSApplication.shared.isFullKeyboardAccessEnabled
        // macOS doesn't announce a change; the user comes back from System Settings after making one.
        observer = NotificationCenter.default.addObserver(
            forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.isOn = NSApplication.shared.isFullKeyboardAccessEnabled }
        }
    }
}

private struct ShowsFocusOutlinesKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    /// Set on each window from `KeyboardNavigation`; the design gallery always shows them.
    var showsFocusOutlines: Bool {
        get { self[ShowsFocusOutlinesKey.self] }
        set { self[ShowsFocusOutlinesKey.self] = newValue }
    }
}

private struct FocusOutline<S: InsettableShape>: ViewModifier {
    let isFocused: Bool
    let shape: S
    let outset: CGFloat
    @Environment(\.showsFocusOutlines) private var isShown

    func body(content: Content) -> some View {
        content.overlay {
            if isFocused && isShown {
                shape.inset(by: -outset)
                    .strokeBorder(StateStyle.focusRingColor, lineWidth: StateStyle.focusRingWidth)
                    .allowsHitTesting(false)
            }
        }
    }
}

/// Outlines the label of a focused button that has no style of its own.
private struct LabelFocusOutline: ViewModifier {
    let outset: CGFloat
    let cornerRadius: CGFloat
    @Environment(\.isFocused) private var isFocused

    func body(content: Content) -> some View {
        content.focusOutline(isFocused, in: RoundedRectangle(cornerRadius: cornerRadius), outset: outset)
    }
}

extension View {
    /// The app's one focus outline, shown only while Keyboard navigation is on. It lies outside `shape`, or
    /// inside it with an `outset` of 0.
    func focusOutline<S: InsettableShape>(
        _ isFocused: Bool, in shape: S, outset: CGFloat = StateStyle.focusRingWidth
    ) -> some View {
        modifier(FocusOutline(isFocused: isFocused, shape: shape, outset: outset))
    }

    /// For the label of a plain button or a text link. Text gets a little room around it.
    func labelFocusOutline(
        outset: CGFloat = Spacing.xxs + StateStyle.focusRingWidth, cornerRadius: CGFloat = Radius.chip
    ) -> some View {
        modifier(LabelFocusOutline(outset: outset, cornerRadius: cornerRadius))
    }
}
