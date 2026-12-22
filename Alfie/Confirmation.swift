import MediaCatalogueKit
import SwiftUI

/// A change that asks first, because it cannot be undone: removing media from the library, deleting a tag that
/// is on media, merging one tag into another, or deleting a category that has tags.
enum Confirmation: Identifiable {
    case removeMedia([MediaItem])
    case deleteTag(Tag)
    case mergeTag(Tag, into: Tag)
    case deleteCategory(TagCategory)

    var id: String {
        switch self {
        case .removeMedia(let items): return "remove-media-\(items.map(\.id.uuidString).joined(separator: "-"))"
        case .deleteTag(let tag): return "delete-\(tag.id)"
        case .mergeTag(let tag, let target): return "merge-\(tag.id)-\(target.id)"
        case .deleteCategory(let category): return "delete-category-\(category.id)"
        }
    }

    @MainActor
    var title: String {
        switch self {
        case .removeMedia(let items):
            return "Remove \(items.count == 1 ? "“\(items[0].title)”" : "\(items.count) items") from the library?"
        case .deleteTag(let tag): return "Delete “\(tag.name)”?"
        case .mergeTag(let tag, let target): return "Merge “\(tag.name)” into “\(target.name)”?"
        case .deleteCategory(let category): return "Delete “\(category.name)”?"
        }
    }

    @MainActor
    var message: String {
        switch self {
        case .removeMedia(let items):
            return items.count == 1
                ? "It loses its tags and its place in the queue. The media file is not touched."
                : "They lose their tags and their places in the queue. The media files are not touched."
        case .deleteTag(let tag):
            let count = tag.items.count
            return "\(count) \(count == 1 ? "item loses" : "items lose") this tag. Media keeps its files and its other tags."
        case .mergeTag(_, let target):
            return "Every item with this tag will be tagged “\(target.name)” instead."
        case .deleteCategory(let category):
            let tags = category.tags.count
            let items = category.taggedItemCount
            let tagText = "\(tags) \(tags == 1 ? "tag" : "tags")"
            let itemText = items == 0 ? "No media has them."
                : "\(items) \(items == 1 ? "item loses" : "items lose") \(tags == 1 ? "it" : "them")."
            return "Its \(tagText) will be deleted too. \(itemText) Media files are not touched."
        }
    }

    var confirmLabel: String {
        switch self {
        case .removeMedia: return "Remove"
        case .deleteTag: return "Delete Tag"
        case .mergeTag: return "Merge"
        case .deleteCategory: return "Delete Category"
        }
    }
}

extension AppModel {
    /// Remove from library and the Delete key.
    func askToRemove(_ items: [MediaItem]) {
        guard !items.isEmpty else { return }
        confirmation = .removeMedia(items)
    }

    func confirm(_ confirmation: Confirmation) {
        self.confirmation = nil
        switch confirmation {
        case .removeMedia(let items):
            delete(items)
        case .deleteCategory(let category):
            delete(category)
        case .deleteTag(let tag):
            delete(tag)
        case .mergeTag(let tag, let target):
            do {
                try store.merge([tag, target], into: target)
                showMessage("Merged into “\(target.name)”")
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }
}
