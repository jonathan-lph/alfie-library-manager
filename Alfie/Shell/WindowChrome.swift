import AppKit
import SwiftUI

/// Makes the window's title bar as tall as the top bar, so the close, minimise and zoom buttons sit centred
/// in it (page 2) and the whole bar drags and zooms the window as a title bar does. The window hides its
/// title (`.hiddenTitleBar`); AppKit lays the title bar out again on every resize and full-screen change, so
/// the height is applied again each time.
struct WindowChrome: NSViewRepresentable {
    func makeNSView(context: Context) -> ChromeView { ChromeView() }
    func updateNSView(_ view: ChromeView, context: Context) { view.apply() }

    final class ChromeView: NSView {
        private var observers: [NSObjectProtocol] = []

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            observers.forEach(NotificationCenter.default.removeObserver)
            observers = []
            guard let window else { return }
            let names: [Notification.Name] = [
                NSWindow.didResizeNotification, NSWindow.didEndLiveResizeNotification,
                NSWindow.didEnterFullScreenNotification, NSWindow.didExitFullScreenNotification,
                NSWindow.didBecomeKeyNotification,
            ]
            observers = names.map { name in
                NotificationCenter.default.addObserver(forName: name, object: window, queue: .main) { [weak self] _ in
                    MainActor.assumeIsolated { self?.apply() }
                }
            }
            Self.placeForUITesting(window)
            apply()
        }

        /// Under UI tests the window ignores the saved frame, which it shares with the user's own copy (same
        /// bundle id) and which may hang off the screen: it opens at the default size, centred, and saves
        /// nothing back.
        private static func placeForUITesting(_ window: NSWindow) {
            guard ProcessInfo.processInfo.arguments.contains("-ui-testing") else { return }
            window.setFrameAutosaveName("")
            // SwiftUI restores the saved frame after the view joins the window, so place it after that.
            DispatchQueue.main.async {
                window.setFrameAutosaveName("")
                window.setContentSize(NSSize(width: 1100, height: 700))
                window.center()
            }
        }

        override func layout() {
            super.layout()
            apply()
        }

        func apply() {
            guard let window, !window.styleMask.contains(.fullScreen),
                  let close = window.standardWindowButton(.closeButton),
                  let titlebar = close.superview, let container = titlebar.superview
            else { return }
            let height = Metrics.topBarHeight
            let frame = NSRect(x: 0, y: window.frame.height - height, width: window.frame.width, height: height)
            if container.frame != frame { container.frame = frame }
            if titlebar.frame != container.bounds { titlebar.frame = container.bounds }
            let buttons: [NSWindow.ButtonType] = [.closeButton, .miniaturizeButton, .zoomButton]
            for (index, type) in buttons.enumerated() {
                guard let button = window.standardWindowButton(type) else { continue }
                let origin = NSPoint(
                    x: Metrics.trafficLightInset + CGFloat(index) * Metrics.trafficLightSpacing,
                    y: (height - button.frame.height) / 2
                )
                if button.frame.origin != origin { button.setFrameOrigin(origin) }
            }
        }
    }
}

/// Behind the top bar: dragging moves the window, and a double-click does what the user chose for title bars
/// in System Settings (zoom by default, or minimise, or nothing).
struct WindowDragArea: NSViewRepresentable {
    func makeNSView(context: Context) -> DragView { DragView() }
    func updateNSView(_ view: DragView, context: Context) {}

    final class DragView: NSView {
        override var mouseDownCanMoveWindow: Bool { true }

        override func mouseDown(with event: NSEvent) {
            guard let window else { return }
            if event.clickCount == 2 {
                switch UserDefaults.standard.string(forKey: "AppleActionOnDoubleClick") {
                case "Minimize": window.performMiniaturize(nil)
                case "None": break
                default: window.performZoom(nil)
                }
            } else {
                window.performDrag(with: event)
            }
        }
    }
}
