import AppKit

/// AppKit gives points on screen, or in the window with the origin at the bottom left. SwiftUI's global space
/// (what `frame(in: .global)` reports) is the window's content with the origin at the top left.
extension NSWindow {
    func globalPoint(fromScreen point: NSPoint) -> CGPoint {
        globalPoint(fromWindow: convertPoint(fromScreen: point))
    }

    /// `point` as in `NSEvent.locationInWindow`.
    func globalPoint(fromWindow point: NSPoint) -> CGPoint {
        CGPoint(x: point.x, y: (contentView?.frame.height ?? 0) - point.y)
    }
}
