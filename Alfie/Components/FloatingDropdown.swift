import AppKit
import SwiftUI

/// A dropdown under a text field, drawn in its own borderless panel above the window, so nothing in the window
/// (the player bar, a scroll view's edge) covers or clips it. It opens below the field, aligned to its leading
/// edge; where that would cross the window's right edge it aligns to the field's trailing edge, and where there
/// is no room below, it opens above. It never takes the keyboard, so typing stays in the field.
///
/// Attach it as the field's background; it follows the view it is attached to.
struct FloatingDropdown<Content: View>: NSViewRepresentable {
    let isPresented: Bool
    /// Where the field is (any space): a change moves the dropdown with it.
    let fieldFrame: CGRect
    /// The dropdown's frame on screen while it shows, `.null` when it closes.
    var onFrame: (NSRect) -> Void = { _ in }
    @ViewBuilder let content: () -> Content

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> NSView { NSView() }

    func updateNSView(_ view: NSView, context: Context) {
        context.coordinator.onFrame = onFrame
        if isPresented {
            context.coordinator.show(AnyView(content()), below: view)
        } else {
            context.coordinator.hide()
        }
    }

    static func dismantleNSView(_ view: NSView, coordinator: Coordinator) {
        coordinator.hide()
    }

    @MainActor
    final class Coordinator {
        private var window: DropdownWindow?
        private var host: NSHostingView<AnyView>?
        var onFrame: (NSRect) -> Void = { _ in }

        func show(_ content: AnyView, below view: NSView) {
            guard let parent = view.window else { return hide() }
            let margin = MenuWindow.margin
            let root = AnyView(content.padding(margin).environment(\.colorScheme, .dark))
            let window = self.window ?? DropdownWindow()
            if let host {
                host.rootView = root
            } else {
                let host = NSHostingView(rootView: root)
                window.contentView = host
                self.host = host
            }
            self.window = window
            guard let host else { return }
            let fitting = host.fittingSize
            let size = NSSize(width: fitting.width - 2 * margin, height: fitting.height - 2 * margin)
            let field = parent.convertToScreen(view.convert(view.bounds, to: nil))
            let origin = MenuPresenter.place(
                size, x: field.minX, orX: field.maxX - size.width,
                y: field.minY - Spacing.xs - size.height, orY: field.maxY + Spacing.xs, in: parent.frame
            )
            let frame = NSRect(origin: origin, size: size)
            // It updates on every keystroke and hover: move the window only when it has to.
            let windowFrame = frame.insetBy(dx: -margin, dy: -margin)
            if window.frame != windowFrame { window.setFrame(windowFrame, display: true) }
            if window.parent !== parent {
                window.parent?.removeChildWindow(window)
                parent.addChildWindow(window, ordered: .above)
            }
            if !window.isVisible { window.orderFront(nil) }
            onFrame(frame)
        }

        func hide() {
            guard let window else { return }
            window.parent?.removeChildWindow(window)
            window.orderOut(nil)
            self.window = nil
            host = nil
            onFrame(.null)
        }
    }
}

/// The panel a `FloatingDropdown` is drawn in: above the window and its menus' level, transparent round the
/// dropdown (which draws its own shadow), and never key, so the field keeps the keyboard.
final class DropdownWindow: NSPanel {
    init() {
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        level = .popUpMenu
        isReleasedWhenClosed = false
        hidesOnDeactivate = true
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}
