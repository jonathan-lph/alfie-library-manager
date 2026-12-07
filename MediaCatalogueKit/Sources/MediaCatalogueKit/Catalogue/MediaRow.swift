import Foundation

/// One row of the Library's list as plain values, read once from the model.
///
/// Reading SwiftData properties while a cell draws is slow, and the first read of a relationship (an item's
/// tags, a tag's category) can make SwiftUI redraw the whole table, so the cells read only this. Being
/// `Equatable`, an unchanged row is skipped when the list is redrawn.
public struct MediaRow: Identifiable, Equatable, Sendable {
    /// A tag as the row shows it: name and its category's colour.
    public struct Chip: Identifiable, Equatable, Sendable {
        public let id: UUID
        public let name: String
        public let color: TagColor

        public init(id: UUID, name: String, color: TagColor) {
            self.id = id
            self.name = name
            self.color = color
        }

        /// The tags as chips, sorted by name as everywhere else.
        @MainActor
        public static func chips(for tags: [Tag]) -> [Chip] {
            tags.sortedByName.map { Chip(id: $0.id, name: $0.name, color: $0.color) }
        }
    }

    public let id: UUID
    public let title: String
    public let kind: MediaKind
    public let duration: TimeInterval
    public let dateCreated: Date?
    public let dateAdded: Date
    public let chips: [Chip]
    public let isQueued: Bool
    public let isCurrent: Bool

    /// For sorting: items without a creation date sort first ascending.
    public var sortableDateCreated: Date { dateCreated ?? .distantPast }

    public init(
        id: UUID, title: String, kind: MediaKind, duration: TimeInterval, dateCreated: Date?, dateAdded: Date,
        chips: [Chip], isQueued: Bool, isCurrent: Bool
    ) {
        self.id = id
        self.title = title
        self.kind = kind
        self.duration = duration
        self.dateCreated = dateCreated
        self.dateAdded = dateAdded
        self.chips = chips
        self.isQueued = isQueued
        self.isCurrent = isCurrent
    }

    @MainActor
    public init(_ item: MediaItem, isQueued: Bool, isCurrent: Bool) {
        self.init(
            id: item.id, title: item.title, kind: item.kind, duration: item.duration, dateCreated: item.dateCreated,
            dateAdded: item.dateAdded, chips: Chip.chips(for: item.tags), isQueued: isQueued, isCurrent: isCurrent
        )
    }

    /// The Library's list: one row per item, in `sort` order.
    @MainActor
    public static func rows(
        for items: [MediaItem], sortedBy sort: LibrarySort, queued: Set<UUID>, currentID: UUID?
    ) -> [MediaRow] {
        items.map { MediaRow($0, isQueued: queued.contains($0.id), isCurrent: $0.id == currentID) }
            .sorted(using: sort.comparator)
    }

    /// What dragging the row `id` carries: the whole selection, in list order, when the row is part of a
    /// selection of several; otherwise just the row.
    public static func dragIDs(for id: UUID, selection: Set<UUID>, order: [UUID]) -> [UUID] {
        guard selection.contains(id), selection.count > 1 else { return [id] }
        return order.filter(selection.contains)
    }
}

/// The list's sort: a column and a direction. Kept by the app, so it survives leaving the Library and relaunching.
public struct LibrarySort: Equatable, Sendable {
    public enum Key: String, CaseIterable, Sendable {
        case title, duration, dateAdded, dateCreated
    }

    public var key: Key
    public var ascending: Bool

    /// Named before Home became the Library; kept so stored sorts carry over.
    public static let storageKey = "homeSort"

    public init(key: Key = .title, ascending: Bool = true) {
        self.key = key
        self.ascending = ascending
    }

    /// The comparator for the table's sort descriptors.
    public var comparator: KeyPathComparator<MediaRow> {
        let order: SortOrder = ascending ? .forward : .reverse
        switch key {
        case .title: return KeyPathComparator(\.title, comparator: .localizedStandard, order: order)
        case .duration: return KeyPathComparator(\.duration, order: order)
        case .dateAdded: return KeyPathComparator(\.dateAdded, order: order)
        case .dateCreated: return KeyPathComparator(\.sortableDateCreated, order: order)
        }
    }

    /// The sort a table comparator stands for; `nil` for a column this type does not know.
    public init?(_ comparator: KeyPathComparator<MediaRow>) {
        guard let key = Key.allCases.first(where: { LibrarySort(key: $0).comparator.keyPath == comparator.keyPath })
        else { return nil }
        self.init(key: key, ascending: comparator.order == .forward)
    }

    /// "dateAdded:desc" and the like.
    public var stored: String { "\(key.rawValue):\(ascending ? "asc" : "desc")" }

    public init?(stored: String) {
        let parts = stored.split(separator: ":").map(String.init)
        guard parts.count == 2, let key = Key(rawValue: parts[0]) else { return nil }
        self.init(key: key, ascending: parts[1] != "desc")
    }
}
