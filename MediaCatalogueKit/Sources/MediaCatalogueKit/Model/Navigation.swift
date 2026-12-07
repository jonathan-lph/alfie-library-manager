import Foundation

/// A page in the window's content area.
public enum Route: Hashable, Sendable {
    case library
    case tags
    /// One tag's items.
    case tag(UUID)

    /// The rail item highlighted on this page. A tag page keeps Library highlighted (A15 in proposal 0003).
    public var railItem: RailItem {
        switch self {
        case .library, .tag: return .library
        case .tags: return .tags
        }
    }
}

/// The items in the navigation rail.
public enum RailItem: Hashable, Sendable, CaseIterable {
    case library, tags

    public var route: Route { self == .library ? .library : .tags }
}

/// Where the user is and how they got there: the rail starts afresh, pages opened from a page stack up, and
/// Back returns to the page before.
public struct NavigationHistory: Equatable, Sendable {
    public private(set) var stack: [Route] = [.library]

    public init() {}

    public var current: Route { stack[stack.count - 1] }
    public var canGoBack: Bool { stack.count > 1 }

    /// A rail item: its page, with nothing to go back to.
    public mutating func select(_ item: RailItem) {
        stack = [item.route]
    }

    /// Opens a page from the current one. Opening the page already showing changes nothing.
    public mutating func open(_ route: Route) {
        guard route != current else { return }
        stack.append(route)
    }

    public mutating func goBack() {
        guard canGoBack else { return }
        stack.removeLast()
    }

    /// Forgets the pages of a deleted tag. Pages that end up next to a copy of themselves are merged, and an
    /// empty history falls back to the Library.
    public mutating func removeTag(_ id: UUID) {
        let remaining = stack.filter { $0 != .tag(id) }
        let merged = remaining.reduce(into: [Route]()) { result, route in
            if result.last != route { result.append(route) }
        }
        stack = merged.isEmpty ? [.library] : merged
    }
}
