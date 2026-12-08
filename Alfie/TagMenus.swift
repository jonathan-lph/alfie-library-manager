import MediaCatalogueKit
import SwiftUI

/// A change that asks first: deleting a tag that is on media, merging one tag into another, or deleting a
/// category that has tags (D22).
enum TagConfirmation: Identifiable {
    case delete(Tag)
    case merge(Tag, into: Tag)
    case deleteCategory(TagCategory)

    var id: String {
        switch self {
        case .delete(let tag): return "delete-\(tag.id)"
        case .merge(let tag, let target): return "merge-\(tag.id)-\(target.id)"
        case .deleteCategory(let category): return "delete-category-\(category.id)"
        }
    }

    @MainActor
    var title: String {
        switch self {
        case .delete(let tag): return "Delete “\(tag.name)”?"
        case .merge(let tag, let target): return "Merge “\(tag.name)” into “\(target.name)”?"
        case .deleteCategory(let category): return "Delete “\(category.name)”?"
        }
    }

    @MainActor
    var message: String {
        switch self {
        case .delete(let tag):
            let count = tag.items.count
            return "\(count) \(count == 1 ? "item loses" : "items lose") this tag. Media keeps its files and its other tags."
        case .merge(_, let target):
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
        case .delete: return "Delete Tag"
        case .merge: return "Merge"
        case .deleteCategory: return "Delete Category"
        }
    }
}

extension AppModel {
    /// The tag menu (A14, with Merge into, open point 2), the same wherever a tag is shown: Show tagged, Add to
    /// queue, Rename…, Move to category ▸, Merge into ▸, then Delete tag. Deleting a tag on media, and merging,
    /// ask first.
    func tagMenu(for tag: Tag, categories: [TagCategory]) -> [MenuItem] {
        let others = categories.filter { $0.id != tag.category?.id }
        let siblings = (tag.category?.sortedTags ?? []).filter { $0.id != tag.id }
        return [
            .action("Show tagged", icon: .tags, enabled: !tag.items.isEmpty) { self.open(.tag(tag.id)) },
            .action("Add to queue", icon: .listPlus, enabled: !tag.items.isEmpty) { self.addToQueue(tag) },
            .action("Rename…", icon: .pencil) { self.names.prompt(.renameTag(tag.id), initialText: tag.name) },
            .submenu("Move to category", icon: .squareArrowUp, items: others.map { category in
                .action(category.name) { self.move(tag, to: category) }
            }),
            .submenu("Merge into", icon: .merge, items: siblings.map { target in
                .action(target.name) { self.tagConfirmation = .merge(tag, into: target) }
            }),
            .separator,
            .action("Delete tag", icon: .trash2, destructive: true) {
                if tag.items.isEmpty { self.delete(tag) } else { self.tagConfirmation = .delete(tag) }
            },
        ]
    }

    /// The category menu (page 15), from a column's ⋯ or a right-click on its heading: Rename…, Feature (or
    /// Unfeature) category, Move left, Move right, then Delete category. Deleting one with tags asks first (D22).
    func categoryMenu(for category: TagCategory) -> [MenuItem] {
        [
            .action("Rename…", icon: .pencil) {
                self.names.prompt(.renameCategory(category.id), initialText: category.name)
            },
            .action(category.isFeatured ? "Unfeature category" : "Feature category", icon: .star) {
                self.store.setFeatured(!category.isFeatured, for: category)
            },
            .action("Move left", enabled: store.canMove(category, by: -1)) { self.store.move(category, by: -1) },
            .action("Move right", enabled: store.canMove(category, by: 1)) { self.store.move(category, by: 1) },
            .separator,
            .action("Delete category", icon: .trash2, destructive: true) {
                if category.tags.isEmpty { self.delete(category) } else { self.tagConfirmation = .deleteCategory(category) }
            },
        ]
    }

    func confirm(_ confirmation: TagConfirmation) {
        tagConfirmation = nil
        switch confirmation {
        case .deleteCategory(let category):
            delete(category)
        case .delete(let tag):
            delete(tag)
        case .merge(let tag, let target):
            do {
                try store.merge([tag, target], into: target)
                statusMessage = "Merged into “\(target.name)”"
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }
}
