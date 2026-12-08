import Foundation

/// How the Library groups its items (A9 in proposal 0003): not at all, or by the tags of one category.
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
        items.sorted { lhs, rhs in
            let order = compare(lhs, rhs, by: sort.key)
            if order == .orderedSame {
                return lhs.title.localizedStandardCompare(rhs.title) == .orderedAscending
            }
            return sort.ascending ? order == .orderedAscending : order == .orderedDescending
        }
    }

    /// The sections the Library shows. Grouped by a category: one per tag of it that any item carries,
    /// A–Z (D23); an item with several of its tags appears in each; items with none come last, under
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
        var sections: [LibrarySection] = []
        for tag in category.sortedTags {
            let members = ordered.filter { $0.tagIDs.contains(tag.id) }
            if !members.isEmpty {
                sections.append(LibrarySection(id: tag.id.uuidString, title: tag.name, itemIDs: members.map(\.id)))
            }
        }
        let rest = ordered.filter { $0.tagIDs.isDisjoint(with: tagIDs) }
        if !rest.isEmpty {
            sections.append(LibrarySection(id: "none", title: "No \(category.name)", itemIDs: rest.map(\.id)))
        }
        return sections
    }

    @MainActor
    private static func compare(_ lhs: MediaItem, _ rhs: MediaItem, by key: LibrarySort.Key) -> ComparisonResult {
        switch key {
        case .title: return lhs.title.localizedStandardCompare(rhs.title)
        case .duration: return compare(lhs.duration, rhs.duration)
        case .dateAdded: return compare(lhs.dateAdded, rhs.dateAdded)
        case .dateCreated: return compare(lhs.sortableDateCreated, rhs.sortableDateCreated)
        }
    }

    private static func compare<Value: Comparable>(_ lhs: Value, _ rhs: Value) -> ComparisonResult {
        lhs < rhs ? .orderedAscending : (lhs > rhs ? .orderedDescending : .orderedSame)
    }
}

/// The grey line of tag names under a title (D8): the tags of the featured categories, category by category
/// in their order, A–Z within each. While no category is featured, every tag, A–Z, so subtitles are not
/// empty before the user features one (proposed; not in the design).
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
