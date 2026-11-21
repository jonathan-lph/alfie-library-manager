import Foundation

/// Selects media by tags: an item matches if it carries ANY or ALL of the chosen tags.
public struct TagFilter: Equatable, Sendable {
    public enum Mode: String, CaseIterable, Identifiable, Sendable {
        case any
        case all
        public var id: String { rawValue }
    }

    public var tagIDs: Set<UUID>
    public var mode: Mode

    public init(tagIDs: Set<UUID> = [], mode: Mode = .any) {
        self.tagIDs = tagIDs
        self.mode = mode
    }

    public var isEmpty: Bool { tagIDs.isEmpty }

    /// An empty filter matches everything.
    public func matches(_ itemTagIDs: Set<UUID>) -> Bool {
        guard !tagIDs.isEmpty else { return true }
        switch mode {
        case .any: return !tagIDs.isDisjoint(with: itemTagIDs)
        case .all: return tagIDs.isSubset(of: itemTagIDs)
        }
    }
}

/// Decides which items are visible for a kind, a tag filter and a search string
/// (matched against titles, file names and tag names).
public struct CatalogueQuery: Equatable, Sendable {
    public var kind: MediaKind?
    public var tagFilter: TagFilter
    public var searchText: String

    public init(kind: MediaKind? = nil, tagFilter: TagFilter = TagFilter(), searchText: String = "") {
        self.kind = kind
        self.tagFilter = tagFilter
        self.searchText = searchText
    }

    public func matches(_ item: MediaItem) -> Bool {
        if let kind, item.kind != kind { return false }
        guard tagFilter.matches(item.tagIDs) else { return false }
        let needle = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !needle.isEmpty else { return true }
        return item.title.localizedStandardContains(needle)
            || item.fileName.localizedStandardContains(needle)
            || item.tags.contains { $0.name.localizedStandardContains(needle) }
    }

    /// Preserves the order of `items`.
    public func apply(to items: [MediaItem]) -> [MediaItem] {
        items.filter(matches)
    }
}

/// What the sidebar can select. Several tags may be selected together; anything else is exclusive.
public enum SidebarItem: Hashable, Sendable {
    case home
    case queue
    case tags
    case playlists
    case tag(UUID)

    public var isTag: Bool {
        if case .tag = self { return true }
        return false
    }

    public var tagID: UUID? {
        if case .tag(let id) = self { return id }
        return nil
    }

    /// Turns a raw multi-selection into a valid one: either a set of tags or exactly one other item.
    public static func normalize(old: Set<SidebarItem>, new: Set<SidebarItem>) -> Set<SidebarItem> {
        guard !new.isEmpty else { return old.isEmpty ? [.home] : old }
        let added = new.subtracting(old)
        if let exclusive = added.first(where: { !$0.isTag }) {
            return [exclusive]
        }
        if !added.isEmpty {
            return new.filter(\.isTag)
        }
        return new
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
