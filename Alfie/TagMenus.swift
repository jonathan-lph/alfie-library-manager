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
