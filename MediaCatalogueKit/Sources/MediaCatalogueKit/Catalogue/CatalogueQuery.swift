import Foundation

/// Decides which items a page shows: those carrying one tag (a tag page), or all of them. Search no longer
/// narrows a page (D11 in proposal 0003); it suggests tags and files instead (`SearchSuggestions`).
public struct CatalogueQuery: Equatable, Sendable {
    /// Only items with this tag; `nil` for every item.
    public var tagID: UUID?

    public init(tagID: UUID? = nil) {
        self.tagID = tagID
    }

    public func matches(_ item: MediaItem) -> Bool {
        guard let tagID else { return true }
        return item.tagIDs.contains(tagID)
    }

    /// Preserves the order of `items`.
    public func apply(to items: [MediaItem]) -> [MediaItem] {
        items.filter(matches)
    }
}

/// One row of the search dropdown.
public enum SearchSuggestion: Identifiable, Equatable, Sendable {
    case tag(id: UUID, name: String)
    /// `tagNames` sorted by name, for the row's summary.
    case item(id: UUID, title: String, kind: MediaKind, tagNames: [String])

    public var id: UUID {
        switch self {
        case .tag(let id, _), .item(let id, _, _, _): return id
        }
    }
}

/// What the top bar's search suggests as the user types: tags whose name matches, then files whose title,
/// file name or tags match. Matching ignores case and accents. Within each group a match at the start comes
/// before one inside, and a file matched by its own name before one matched only through a tag; then A–Z.
public enum SearchSuggestions {
    public static let tagLimit = 3
    public static let itemLimit = 6

    @MainActor
    public static func suggestions(
        for text: String, tags: [Tag], items: [MediaItem],
        tagLimit: Int = SearchSuggestions.tagLimit, itemLimit: Int = SearchSuggestions.itemLimit
    ) -> [SearchSuggestion] {
        let needle = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !needle.isEmpty else { return [] }

        var tagMatches: [(rank: Int, tag: Tag)] = []
        for tag in tags {
            if let rank = rank(tag.name, needle) { tagMatches.append((rank, tag)) }
        }
        tagMatches.sort { lhs, rhs in
            lhs.rank != rhs.rank ? lhs.rank < rhs.rank : ascending(lhs.tag.name, rhs.tag.name)
        }

        var itemMatches: [(rank: Int, item: MediaItem)] = []
        for item in items {
            if let rank = itemRank(item, needle) { itemMatches.append((rank, item)) }
        }
        itemMatches.sort { lhs, rhs in
            lhs.rank != rhs.rank ? lhs.rank < rhs.rank : ascending(lhs.item.title, rhs.item.title)
        }

        let matchedTags: [SearchSuggestion] = tagMatches.prefix(tagLimit).map { match in
            .tag(id: match.tag.id, name: match.tag.name)
        }
        let matchedItems: [SearchSuggestion] = itemMatches.prefix(itemLimit).map { match in
            .item(id: match.item.id, title: match.item.title, kind: match.item.kind,
                  tagNames: match.item.sortedTags.map(\.name))
        }
        return matchedTags + matchedItems
    }

    /// A file's own title or file name ranks as `rank`; a match only through one of its tags ranks 2.
    @MainActor
    private static func itemRank(_ item: MediaItem, _ needle: String) -> Int? {
        let own = [rank(item.title, needle), rank(item.fileName, needle)].compactMap { $0 }
        if let best = own.min() { return best }
        return item.tags.contains { rank($0.name, needle) != nil } ? 2 : nil
    }

    static func ascending(_ lhs: String, _ rhs: String) -> Bool {
        lhs.localizedStandardCompare(rhs) == .orderedAscending
    }

    /// 0 when `text` starts with `needle`, 1 when it contains it, `nil` otherwise.
    static func rank(_ text: String, _ needle: String) -> Int? {
        let options: String.CompareOptions = [.caseInsensitive, .diacriticInsensitive]
        if text.range(of: needle, options: options.union(.anchored)) != nil { return 0 }
        return text.range(of: needle, options: options) != nil ? 1 : nil
    }
}

/// What a category's add-tag field in the detail panel offers (A11): the category's tags that the selection
/// does not all have yet, matching what was typed, and whether to offer creating a tag of that name.
public enum TagSuggestions {
    /// The tags of `category` not in `applied` (the tags every selected item has) whose name matches `text`;
    /// all of them when `text` is empty. A match at the start comes before one inside, then A–Z.
    @MainActor
    public static func suggestions(for text: String, in category: TagCategory, excluding applied: Set<UUID>) -> [Tag] {
        let needle = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let open = category.tags.filter { !applied.contains($0.id) }
        guard !needle.isEmpty else {
            return open.sorted { SearchSuggestions.ascending($0.name, $1.name) }
        }
        return open
            .compactMap { tag in SearchSuggestions.rank(tag.name, needle).map { (rank: $0, tag: tag) } }
            .sorted { $0.rank != $1.rank ? $0.rank < $1.rank : SearchSuggestions.ascending($0.tag.name, $1.tag.name) }
            .map(\.tag)
    }

    /// Whether to offer "create" for `text`: it is not blank and no tag of `category` has that name (as names
    /// compare for uniqueness). When one does, it is offered as a suggestion instead, so picking it uses the
    /// existing tag.
    @MainActor
    public static func offersCreate(_ text: String, in category: TagCategory) -> Bool {
        let name = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return !name.isEmpty && !category.tags.contains { CatalogueStore.sameName($0.name, name) }
    }
}

public enum DurationFormatter {
    /// "3:07", "1:02:45"; unknown or invalid durations render as "–:––".
    public static func string(from seconds: TimeInterval) -> String {
        guard seconds.isFinite, seconds >= 0 else { return "–:––" }
        let total = Int(seconds.rounded(.down))
        let hours = total / 3600
        let minutes = (total % 3600) / 60
        let secs = total % 60
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, secs)
        }
        return String(format: "%d:%02d", minutes, secs)
    }
}
