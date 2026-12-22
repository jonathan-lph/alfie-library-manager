import MediaCatalogueKit
import SwiftUI

extension AppModel {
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
                .action(target.name) { self.confirmation = .mergeTag(tag, into: target) }
            }),
            .separator,
            .action("Delete tag", icon: .trash2, destructive: true) {
                if tag.items.isEmpty { self.delete(tag) } else { self.confirmation = .deleteTag(tag) }
            },
        ]
    }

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
                if category.tags.isEmpty { self.delete(category) } else { self.confirmation = .deleteCategory(category) }
            },
        ]
    }
}
