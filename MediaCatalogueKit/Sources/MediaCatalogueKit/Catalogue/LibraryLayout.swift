import Foundation

/// How the Library groups its items: not at all, or by the tags of one category.
public enum LibraryGrouping: Equatable, Hashable, Sendable {
    case none
    case category(UUID)

    public static let storageKey = "libraryGroup"

    /// "none", or the category's UUID.
    public var stored: String {
        switch self {
        case .none: return "none"
        case .category(let id): return id.uuidString
        }
    }

    public init(stored: String) {
        self = UUID(uuidString: stored).map(Self.category) ?? .none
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

    /// "dateAdded:desc" and the like.
    public var stored: String { "\(key.rawValue):\(ascending ? "asc" : "desc")" }

    public init?(stored: String) {
        let parts = stored.split(separator: ":").map(String.init)
        guard parts.count == 2, let key = Key(rawValue: parts[0]) else { return nil }
        self.init(key: key, ascending: parts[1] != "desc")
    }
}

/// A run of items under one heading. Without grouping there is one section with no title.
public struct LibrarySection: Identifiable, Equatable, Sendable {
    /// The tag's UUID, "none" for the items without a tag of the category, "all" when not grouped.
    public let id: String
    public let title: String?
    public let itemIDs: [UUID]
}

/// The order and grouping of the Library's items.
public enum LibraryLayout {
    /// `items` in `sort`'s order; ties keep title order, A–Z.
    @MainActor
    public static func sorted(_ items: [MediaItem], by sort: LibrarySort) -> [MediaItem] {
        // Each value read once: reading a model's property goes through SwiftData, and a sort reads each item
        // about log₂(n) times.
        let keys = items.map(SortKeys.init)
        let order = keys.indices.sorted { lhs, rhs in
            let order = compare(keys[lhs], keys[rhs], by: sort.key)
            if order == .orderedSame {
                return keys[lhs].title.localizedStandardCompare(keys[rhs].title) == .orderedAscending
            }
            return sort.ascending ? order == .orderedAscending : order == .orderedDescending
        }
        return order.map { items[$0] }
    }

    /// The sections the Library shows. Grouped by a category: one per tag of it that any item carries,
    /// A–Z; an item with several of its tags appears in each; items with none come last, under
    /// "No <category>". `sort` orders the items inside each section.
    @MainActor
    public static func sections(
        for items: [MediaItem], sort: LibrarySort, groupedBy category: TagCategory?
    ) -> [LibrarySection] {
        let ordered = sorted(items, by: sort)
        guard let category else {
            return [LibrarySection(id: "all", title: nil, itemIDs: ordered.map(\.id))]
        }
        let tagIDs = Set(category.tags.map(\.id))
        let itemTagIDs = Dictionary(ordered.map { ($0.id, $0.tagIDs) }, uniquingKeysWith: { first, _ in first })
        var sections: [LibrarySection] = []
        for tag in category.sortedTags {
            let members = ordered.filter { itemTagIDs[$0.id]?.contains(tag.id) == true }
            if !members.isEmpty {
                sections.append(LibrarySection(id: tag.id.uuidString, title: tag.name, itemIDs: members.map(\.id)))
            }
        }
        let rest = ordered.filter { itemTagIDs[$0.id]?.isDisjoint(with: tagIDs) ?? true }
        if !rest.isEmpty {
            sections.append(LibrarySection(id: "none", title: "No \(category.name)", itemIDs: rest.map(\.id)))
        }
        return sections
    }

    /// Each item once, where it shows first.
    public static func order(of sections: [LibrarySection]) -> [UUID] {
        var seen = Set<UUID>()
        return sections.flatMap(\.itemIDs).filter { seen.insert($0).inserted }
    }

    @MainActor
    public static func pageOrder(
        _ items: [MediaItem], by sort: LibrarySort, groupedBy category: TagCategory?
    ) -> [MediaItem] {
        let byID = Dictionary(items.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return order(of: sections(for: items, sort: sort, groupedBy: category)).compactMap { byID[$0] }
    }

    /// What dragging the item `id` carries: the whole selection, in the page's `order`, when the item is part of
    /// a selection of several; otherwise just the item.
    public static func dragIDs(for id: UUID, selection: Set<UUID>, order: [UUID]) -> [UUID] {
        guard selection.contains(id), selection.count > 1 else { return [id] }
        return order.filter(selection.contains)
    }

    @MainActor
    private struct SortKeys {
        let title: String
        let duration: TimeInterval
        let dateAdded: Date
        let dateCreated: Date

        @MainActor
        init(_ item: MediaItem) {
            title = item.title
            duration = item.duration
            dateAdded = item.dateAdded
            dateCreated = item.sortableDateCreated
        }
    }

    private static func compare(_ lhs: SortKeys, _ rhs: SortKeys, by key: LibrarySort.Key) -> ComparisonResult {
        switch key {
        case .title: return lhs.title.localizedStandardCompare(rhs.title)
        case .duration: return compare(lhs.duration, rhs.duration)
        case .dateAdded: return compare(lhs.dateAdded, rhs.dateAdded)
        case .dateCreated: return compare(lhs.dateCreated, rhs.dateCreated)
        }
    }

    private static func compare<Value: Comparable>(_ lhs: Value, _ rhs: Value) -> ComparisonResult {
        lhs < rhs ? .orderedAscending : (lhs > rhs ? .orderedDescending : .orderedSame)
    }
}

/// The grey line of tag names under a title: the tags of the featured categories, category by category
/// in their order, A–Z within each. While no category is featured, every tag, A–Z, so subtitles are not
/// empty before the user features one.
public enum SubtitleTags {
    /// `anyFeatured`: whether any category in the catalogue is featured.
    @MainActor
    public static func tags(of item: MediaItem, anyFeatured: Bool) -> [Tag] {
        guard anyFeatured else { return item.sortedTags }
        return item.tags.filter { $0.category?.isFeatured == true }.sorted { lhs, rhs in
            let left = lhs.category?.position ?? .max, right = rhs.category?.position ?? .max
            if left != right { return left < right }
            return lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending
        }
    }
}
