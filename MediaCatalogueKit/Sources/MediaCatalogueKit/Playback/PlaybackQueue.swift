import Foundation

public enum RepeatMode: String, CaseIterable, Sendable {
    case off
    case all
    case one
}

/// The order in which items play. Pure value type: no I/O, no player.
public struct PlaybackQueue: Equatable, Sendable {
    /// Items in play order (shuffled when `isShuffled`).
    public private(set) var order: [UUID]
    /// Items in the order they were queued.
    public private(set) var original: [UUID]
    public private(set) var index: Int?
    public private(set) var isShuffled = false
    public var repeatMode: RepeatMode

    public init(ids: [UUID] = [], startAt: UUID? = nil, repeatMode: RepeatMode = .off) {
        self.order = ids
        self.original = ids
        self.repeatMode = repeatMode
        if let startAt, let start = ids.firstIndex(of: startAt) {
            self.index = start
        } else {
            self.index = ids.isEmpty ? nil : 0
        }
    }

    public var count: Int { order.count }
    public var isEmpty: Bool { order.isEmpty }

    public var current: UUID? {
        guard let index, order.indices.contains(index) else { return nil }
        return order[index]
    }

    /// Moves to the next item. When an item ends by itself (`userInitiated == false`),
    /// repeat-one replays it. Returns `nil` when the queue has run out.
    @discardableResult
    public mutating func advance(userInitiated: Bool) -> UUID? {
        guard let index, !order.isEmpty else { return nil }
        if !userInitiated, repeatMode == .one {
            return current
        }
        if index + 1 < order.count {
            self.index = index + 1
        } else if repeatMode == .all {
            self.index = 0
        } else {
            return nil
        }
        return current
    }

    /// Moves to the previous item; at the start it stays put (or wraps with repeat-all).
    @discardableResult
    public mutating func goBack() -> UUID? {
        guard let index, !order.isEmpty else { return nil }
        if index > 0 {
            self.index = index - 1
        } else if repeatMode == .all {
            self.index = order.count - 1
        }
        return current
    }

    /// Shuffling keeps the current item playing and puts it first; unshuffling restores the queued order.
    public mutating func setShuffled(_ shuffled: Bool, using generator: inout some RandomNumberGenerator) {
        guard shuffled != isShuffled else { return }
        isShuffled = shuffled
        let playing = current
        if shuffled {
            var rest = original
            if let playing, let position = rest.firstIndex(of: playing) {
                rest.remove(at: position)
            }
            rest.shuffle(using: &generator)
            order = (playing.map { [$0] } ?? []) + rest
            index = order.isEmpty ? nil : 0
        } else {
            order = original
            index = playing.flatMap { order.firstIndex(of: $0) } ?? (order.isEmpty ? nil : 0)
        }
    }

    public mutating func setShuffled(_ shuffled: Bool) {
        var generator = SystemRandomNumberGenerator()
        setShuffled(shuffled, using: &generator)
    }

    /// Makes `id` current. Returns false if it is not in the queue.
    @discardableResult
    public mutating func select(_ id: UUID) -> Bool {
        guard let position = order.firstIndex(of: id) else { return false }
        index = position
        return true
    }

    /// Forgets the current item without changing the order.
    public mutating func deselect() {
        index = nil
    }

    /// Follows an edited queue (`ids` in queued order), keeping shuffle and repeat. The current item stays
    /// current; if it was removed, the item that followed it becomes current, or none if nothing did.
    /// While shuffled, kept items keep their play order and new items are shuffled in after them.
    public mutating func sync(ids: [UUID], using generator: inout some RandomNumberGenerator) {
        let oldOrder = order
        let oldIndex = index
        let playing = current
        let kept = Set(ids)
        original = ids
        if isShuffled {
            let known = Set(oldOrder)
            order = oldOrder.filter(kept.contains) + ids.filter { !known.contains($0) }.shuffled(using: &generator)
        } else {
            order = ids
        }
        if let playing, let position = order.firstIndex(of: playing) {
            index = position
        } else if let oldIndex, oldIndex + 1 < oldOrder.count,
                  let following = oldOrder[(oldIndex + 1)...].first(where: kept.contains) {
            index = order.firstIndex(of: following)
        } else {
            index = nil
        }
    }

    public mutating func sync(ids: [UUID]) {
        var generator = SystemRandomNumberGenerator()
        sync(ids: ids, using: &generator)
    }

    /// Removes every occurrence of `id`. If it was current, the following item becomes current.
    public mutating func remove(_ id: UUID) {
        original.removeAll { $0 == id }
        guard let index else {
            order.removeAll { $0 == id }
            return
        }
        let removedBefore = order[..<index].filter { $0 == id }.count
        order.removeAll { $0 == id }
        let newIndex = index - removedBefore
        self.index = order.indices.contains(newIndex) ? newIndex : nil
    }
}
