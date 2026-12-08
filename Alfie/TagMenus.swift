import MediaCatalogueKit
import SwiftUI

/// Tag actions shared by the Tags page and the tag panel. Rebuilt as a custom menu in M8 and M10.
struct TagMenu: View {
    @Environment(AppModel.self) private var model
    let tag: Tag
    let categories: [TagCategory]

    var body: some View {
        Button("Add to Queue") { model.addToQueue(tag) }
            .disabled(tag.items.isEmpty)
        Divider()
        Button("Rename…") { model.names.prompt(.renameTag(tag.id), initialText: tag.name) }
        Menu("Move to Category") {
            ForEach(categories) { category in
                Button(category.name) { model.move(tag, to: category) }
                    .disabled(tag.category?.id == category.id)
            }
            Divider()
            Button("Uncategorised") { model.move(tag, to: nil) }
                .disabled(tag.category == nil)
        }
        Divider()
        Button("Delete Tag", role: .destructive) { model.delete(tag) }
    }
}

/// Category actions on the Tags page. Rebuilt as a custom menu in M10.
struct CategoryMenu: View {
    @Environment(AppModel.self) private var model
    let category: TagCategory

    var body: some View {
        Button("Rename…") { model.names.prompt(.renameCategory(category.id), initialText: category.name) }
        Picker("Colour", selection: Binding(
            get: { category.color },
            set: { model.store.setColor($0, for: category) }
        )) {
            ForEach(TagColor.palette, id: \.self) { color in
                Label {
                    Text(color.rawValue.capitalized)
                } icon: {
                    Image(nsImage: color.swatch)
                }
                .tag(color)
            }
        }
        Divider()
        Button("Delete Category", role: .destructive) { model.delete(category) }
    }
}

/// A tag change that asks first: deleting a tag that is on media, or merging one into another.
enum TagConfirmation: Identifiable {
    case delete(Tag)
    case merge(Tag, into: Tag)

    var id: String {
        switch self {
        case .delete(let tag): return "delete-\(tag.id)"
        case .merge(let tag, let target): return "merge-\(tag.id)-\(target.id)"
        }
    }

    var title: String {
        switch self {
        case .delete(let tag): return "Delete “\(tag.name)”?"
        case .merge(let tag, let target): return "Merge “\(tag.name)” into “\(target.name)”?"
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
        }
    }

    var confirmLabel: String {
        switch self {
        case .delete: return "Delete Tag"
        case .merge: return "Merge"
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

    func confirm(_ confirmation: TagConfirmation) {
        tagConfirmation = nil
        switch confirmation {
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
