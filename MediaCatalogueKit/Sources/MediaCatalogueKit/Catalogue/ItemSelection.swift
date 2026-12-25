import Foundation

/// The items selected on a page, and how clicks and arrow keys with ⇧ extend them, as in Finder.
public struct ItemSelection: Equatable, Sendable {
    public private(set) var ids: Set<UUID>
    /// The item ⇧ extends from; `nil` when the last click deselected one, or nothing is selected.
    public private(set) var anchor: UUID?
    /// The item last clicked or reached, which the arrow keys go on from. Kept when the selection is cleared.
    public private(set) var lead: UUID?
    /// What was selected apart from the range being extended, so the range can shrink again.
    private var kept: Set<UUID> = []

    public init(_ ids: Set<UUID> = []) {
        self.ids = ids
        anchor = ids.count == 1 ? ids.first : nil
        lead = anchor
    }

    public mutating func select(_ id: UUID) {
        self = ItemSelection([id])
    }

    public mutating func toggle(_ id: UUID) {
        lead = id
        if ids.remove(id) != nil {
            anchor = nil
            kept = []
        } else {
            start(at: id)
        }
    }

    /// Replaces the range selected so far. With no anchor on the page, adds `id`, and the next range starts there.
    public mutating func extend(to id: UUID, in order: [UUID]) {
        lead = id
        if let anchor, let from = order.firstIndex(of: anchor), let to = order.firstIndex(of: id) {
            ids = kept.union(order[min(from, to)...max(from, to)])
        } else {
            start(at: id)
        }
    }

    public mutating func clear() {
        let place = lead
        self = ItemSelection()
        lead = place
    }

    public mutating func remove(_ gone: Set<UUID>) {
        ids.subtract(gone)
        if let anchor, !gone.contains(anchor) {
            kept.subtract(gone)
        } else {
            anchor = nil
            kept = []
        }
        if let lead, gone.contains(lead) { self.lead = nil }
    }

    /// The item `step` places from `lead`, kept in range; with no lead, the first (or the last, going back).
    public func item(_ step: Int, in order: [UUID]) -> UUID? {
        guard !order.isEmpty else { return nil }
        guard let index = lead.flatMap(order.firstIndex(of:)) else { return step < 0 ? order.last : order.first }
        return order[min(max(index + step, 0), order.count - 1)]
    }

    private mutating func start(at id: UUID) {
        kept = ids
        ids.insert(id)
        anchor = id
    }
}
