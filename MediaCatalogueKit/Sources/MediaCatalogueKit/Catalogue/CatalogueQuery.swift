import Foundation

/// Decides which items are visible: those carrying one tag (a tag page), or all of them, narrowed by a search
/// string matched against titles, file names and tag names.
public struct CatalogueQuery: Equatable, Sendable {
    /// Only items with this tag; `nil` for every item.
    public var tagID: UUID?
    public var searchText: String

    public init(tagID: UUID? = nil, searchText: String = "") {
        self.tagID = tagID
        self.searchText = searchText
    }

    public func matches(_ item: MediaItem) -> Bool {
        if let tagID, !item.tagIDs.contains(tagID) { return false }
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
