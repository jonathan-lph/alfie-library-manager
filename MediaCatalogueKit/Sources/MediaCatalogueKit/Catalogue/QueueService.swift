import Foundation
import Observation

/// The one persistent queue: what is playing and what comes next.
///
/// Every edit returns what changed and then tells `onChange` the queue's new item order, so the player can
/// follow. `replace(with:)` (playing from the Library) and `clear()` are the only edits that take items out
/// other than removing them.
@MainActor
@Observable
public final class QueueService {
    @ObservationIgnored public let store: CatalogueStore
    /// Called after every change with the queue's item IDs in order. The playback controller listens here.
    @ObservationIgnored public var onChange: (([UUID]) -> Void)?

    /// Bumped on every change, so views observing the service refresh.
    public private(set) var revision = 0

    public init(store: CatalogueStore) {
        self.store = store
    }

    public var playlist: Playlist { store.queue() }

    public var items: [MediaItem] {
        _ = revision
        return playlist.orderedItems
    }

    public var entries: [PlaylistEntry] {
        _ = revision
        return playlist.orderedEntries
    }

    public var itemIDs: [UUID] { items.map(\.id) }
    public var count: Int { items.count }
    public var isEmpty: Bool { count == 0 }

    public func contains(_ item: MediaItem) -> Bool { playlist.contains(item) }

    public func contains(itemID: UUID) -> Bool {
        playlist.entries.contains { $0.item?.id == itemID }
    }

    public func item(withID id: UUID) -> MediaItem? {
        playlist.entries.first { $0.item?.id == id }?.item
    }

    // MARK: Adding

    /// Appends `items` in order, skipping those already queued.
    @discardableResult
    public func enqueue(items: [MediaItem]) -> AddResult {
        let result = store.add(items, to: playlist)
        if !result.added.isEmpty { changed() }
        return result
    }

    /// Appends the tag's items as they are now, in title order. A snapshot: later tagging changes nothing.
    @discardableResult
    public func enqueue(tag: Tag) -> AddResult {
        enqueue(items: Self.titleOrder(tag.items))
    }

    /// Appends a saved playlist's items in its order.
    @discardableResult
    public func enqueue(playlist saved: Playlist) -> AddResult {
        enqueue(items: saved.orderedItems)
    }

    /// Inserts `item` right after `anchor`, or at the end when `anchor` is nil or not queued.
    /// Returns false (and changes nothing) if it was already queued.
    @discardableResult
    public func insert(_ item: MediaItem, after anchor: MediaItem?) -> Bool {
        let inserted = store.insert(item, after: anchor, in: playlist)
        if inserted { changed() }
        return inserted
    }

    /// Makes the queue exactly `items`, in their order (repeats dropped). Items already queued keep their
    /// resume markers; the current item stays current only if it is still queued.
    public func replace(with items: [MediaItem]) {
        let ids = Set(items.map(\.id))
        let leaving = playlist.entries.filter { $0.item.map { !ids.contains($0.id) } ?? true }
        if let current = playlist.currentItemID, !ids.contains(current) {
            playlist.currentItemID = nil
        }
        if !leaving.isEmpty { store.remove(leaving, from: playlist) }
        store.add(items, to: playlist)
        let position = Dictionary(items.enumerated().map { ($1.id, $0) }, uniquingKeysWith: { first, _ in first })
        let rank = { (entry: PlaylistEntry) in entry.item.flatMap { position[$0.id] } ?? .max }
        store.setOrder(playlist.orderedEntries.sorted { rank($0) < rank($1) }, in: playlist)
        changed()
    }

    // MARK: Editing

    public func remove(entries: [PlaylistEntry]) {
        guard !entries.isEmpty else { return }
        let removedIDs = Set(entries.compactMap { $0.item?.id })
        if let current = playlist.currentItemID, removedIDs.contains(current) {
            playlist.currentItemID = nil
        }
        store.remove(entries, from: playlist)
        changed()
    }

    public func remove(items: [MediaItem]) {
        let ids = Set(items.map(\.id))
        remove(entries: playlist.entries.filter { $0.item.map { ids.contains($0.id) } ?? false })
    }

    /// Same semantics as `Array.move(fromOffsets:toOffset:)`.
    public func move(fromOffsets offsets: IndexSet, toOffset destination: Int) {
        store.moveEntries(in: playlist, fromOffsets: offsets, toOffset: destination)
        changed()
    }

    /// Puts `items` together at `offset` (counted in the queue as it was), in their given order: those already
    /// queued move there, the rest are added there. For a drop on the Queue panel.
    @discardableResult
    public func place(_ items: [MediaItem], at offset: Int) -> AddResult {
        let before = playlist.orderedEntries
        let result = store.add(items, to: playlist)
        let entries = playlist.orderedEntries
        var seen = Set<UUID>()
        let moving = items.compactMap { item in
            seen.insert(item.id).inserted ? entries.first { $0.item?.id == item.id } : nil
        }
        let movingIDs = Set(moving.map(\.id))
        let insertion = before.prefix(max(0, min(offset, before.count))).filter { !movingIDs.contains($0.id) }.count
        var ordered = entries.filter { !movingIDs.contains($0.id) }
        ordered.insert(contentsOf: moving, at: insertion)
        store.setOrder(ordered, in: playlist)
        changed()
        return result
    }

    /// Moves `item` to just after the current item, or to the top when nothing is current. The current
    /// item itself, and an item not queued, stay where they are.
    public func playNext(_ item: MediaItem) {
        let ordered = playlist.orderedEntries
        guard let from = ordered.firstIndex(where: { $0.item?.id == item.id }),
              item.id != playlist.currentItemID else { return }
        let current = playlist.currentItemID.flatMap { id in ordered.firstIndex { $0.item?.id == id } }
        move(fromOffsets: [from], toOffset: current.map { $0 + 1 } ?? 0)
    }

    public func clear() {
        let all = playlist.entries
        playlist.currentItemID = nil
        store.remove(all, from: playlist)
        changed()
    }

    /// Copies the queue into a new saved playlist. The two are independent afterwards.
    @discardableResult
    public func saveAsPlaylist(named name: String) throws -> Playlist {
        let saved = try store.createPlaylist(named: name)
        store.add(playlist.orderedItems, to: saved)
        return saved
    }

    /// Call after media left the catalogue (their entries go with them), so listeners re-sync.
    public func catalogueDidChange() {
        if let current = playlist.currentItemID, !contains(itemID: current) {
            playlist.currentItemID = nil
        }
        changed()
    }

    // MARK: Playback state (persisted with the queue)

    /// The item playback is on, or resumes at after a stop or relaunch.
    public var currentItemID: UUID? {
        get {
            _ = revision
            return playlist.currentItemID
        }
        set {
            guard playlist.currentItemID != newValue else { return }
            playlist.currentItemID = newValue
            store.save()
        }
    }

    /// Where playback of `itemID` was stopped; 0 if never, or if the item is not queued.
    public func resumePosition(for itemID: UUID) -> TimeInterval {
        playlist.entries.first { $0.item?.id == itemID }?.resumePosition ?? 0
    }

    public func setResumePosition(_ seconds: TimeInterval, for itemID: UUID) {
        guard let entry = playlist.entries.first(where: { $0.item?.id == itemID }) else { return }
        let value = seconds.isFinite ? max(seconds, 0) : 0
        guard entry.resumePosition != value else { return }
        entry.resumePosition = value
        store.save()
    }

    // MARK: Private

    private func changed() {
        revision += 1
        onChange?(playlist.orderedItems.map(\.id))
    }

    static func titleOrder(_ items: [MediaItem]) -> [MediaItem] {
        items.sorted {
            let order = $0.title.localizedStandardCompare($1.title)
            return order == .orderedSame ? $0.dateAdded < $1.dateAdded : order == .orderedAscending
        }
    }
}
