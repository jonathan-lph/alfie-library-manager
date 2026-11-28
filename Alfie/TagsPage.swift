import MediaCatalogueKit
import SwiftUI

/// Categories as cards with their tag counts. A click opens the category's tags in the side panel.
/// Tags dragged onto a card move into that category.
struct TagsPage: View {
    @Environment(AppModel.self) private var model
    let categories: [TagCategory]
    let tags: [Tag]

    var body: some View {
        let uncategorised = tags.filter { $0.category == nil }
        Group {
            if categories.isEmpty && tags.isEmpty {
                ContentUnavailableView {
                    Label("No Tags Yet", systemImage: "tag")
                } description: {
                    Text("Create a category such as Genre or Actor, then add tags to it.")
                } actions: {
                    Button("New Category…") { model.names.prompt(.newCategory) }
                }
            } else {
                CardGrid {
                    ForEach(Array(categories.enumerated()), id: \.element.id) { index, category in
                        CategoryCard(category: category, count: category.tags.count, position: index,
                                     categoryCount: categories.count)
                    }
                    if !uncategorised.isEmpty {
                        CategoryCard(category: nil, count: uncategorised.count, position: 0, categoryCount: 0)
                    }
                }
            }
        }
        .accessibilityIdentifier("tags-page")
    }
}

private struct CategoryCard: View {
    @Environment(AppModel.self) private var model
    let category: TagCategory?
    let count: Int
    let position: Int
    let categoryCount: Int

    @State private var isTargeted = false

    var body: some View {
        let name = category?.name ?? "Uncategorised"
        PageCard(
            title: name,
            subtitle: "\(count) \(count == 1 ? "tag" : "tags")",
            isOpen: model.openCategoryKey == AppModel.sectionKey(category),
            isTargeted: isTargeted,
            open: { model.toggleCategory(category) }
        ) {
            if let category {
                CategoryColourMenu(category: category)
            } else {
                Image(nsImage: TagColor.gray.swatch)
                    .help("Uncategorised tags are grey")
            }
        }
        .dropDestination(for: CatalogueDrag.self) { payloads, _ in
            let moving = payloads.compactMap(\.tagID).compactMap(model.tag(withID:))
            guard !moving.isEmpty else { return false }
            do {
                try model.store.move(moving, to: category)
                return true
            } catch {
                model.errorMessage = error.localizedDescription
                return false
            }
        } isTargeted: { isTargeted = $0 }
        .contextMenu {
            if let category {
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
                Button("Move Up") { model.store.moveCategories(fromOffsets: [position], toOffset: position - 1) }
                    .disabled(position == 0)
                Button("Move Down") { model.store.moveCategories(fromOffsets: [position], toOffset: position + 2) }
                    .disabled(position >= categoryCount - 1)
                Divider()
                Button("Delete Category", role: .destructive) { model.delete(category) }
            }
        }
        .accessibilityIdentifier("tags-category-\(name)")
    }
}

/// A category's colour swatch; choosing a colour recolours every tag in the category.
struct CategoryColourMenu: View {
    @Environment(AppModel.self) private var model
    let category: TagCategory

    var body: some View {
        Menu {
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
            .pickerStyle(.inline)
        } label: {
            Image(nsImage: category.color.swatch)
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("Colour of \(category.name) and its tags")
        .accessibilityLabel("Colour of \(category.name)")
        .accessibilityValue(category.color.rawValue.capitalized)
        .accessibilityIdentifier("category-colour-\(category.name)")
    }
}

/// One category's tags. The field at the top adds a tag on Return; a row's trash button deletes it.
struct CategoryTagsPanel: View {
    @Environment(AppModel.self) private var model
    let category: TagCategory?
    let tags: [Tag]
    let categories: [TagCategory]

    @State private var newName = ""
    @State private var error: String?
    @State private var confirmation: Confirmation?
    @FocusState private var fieldFocused: Bool

    enum Confirmation: Identifiable {
        case delete(Tag), merge(Tag, into: Tag)
        var id: String {
            switch self {
            case .delete(let tag): return "delete-\(tag.id)"
            case .merge(let tag, let target): return "merge-\(tag.id)-\(target.id)"
            }
        }
    }

    var body: some View {
        let name = category?.name ?? "Uncategorised"
        VStack(spacing: 0) {
            PanelHeader(title: name, subtitle: "\(tags.count) \(tags.count == 1 ? "tag" : "tags")",
                        close: { model.openCategoryKey = nil }) { EmptyView() }
            VStack(alignment: .leading, spacing: 4) {
                TextField("Add a tag", text: $newName)
                    .textFieldStyle(.roundedBorder)
                    .focused($fieldFocused)
                    .onSubmit(add)
                    .onChange(of: newName) { _, _ in error = nil }
                    .accessibilityIdentifier("panel-new-tag")
                if let error {
                    Text(error)
                        .font(.caption)
                        .foregroundStyle(.red)
                        .accessibilityIdentifier("panel-new-tag-error")
                }
            }
            .padding(.horizontal, 14)
            .padding(.bottom, 10)
            Divider()
            if tags.isEmpty {
                ContentUnavailableView("No Tags", systemImage: "tag",
                                       description: Text("Type a name above and press Return."))
            } else {
                List {
                    ForEach(tags) { tag in
                        TagListRow(tag: tag, siblings: tags, categories: categories, confirm: { confirmation = $0 })
                    }
                }
                .listStyle(.inset)
                .accessibilityIdentifier("panel-tag-list")
            }
        }
        .confirmationDialog(
            confirmationTitle,
            isPresented: Binding(get: { confirmation != nil }, set: { if !$0 { confirmation = nil } }),
            presenting: confirmation
        ) { action in
            switch action {
            case .delete(let tag):
                Button("Delete Tag", role: .destructive) { model.delete(tag) }
            case .merge(let tag, let target):
                Button("Merge") { merge(tag, into: target) }
            }
        } message: { action in
            switch action {
            case .delete(let tag):
                Text("\(tag.items.count) \(tag.items.count == 1 ? "item loses" : "items lose") this tag. "
                     + "Media keeps its files and its other tags.")
            case .merge(_, let target):
                Text("Every item with this tag will be tagged “\(target.name)” instead.")
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("category-panel")
    }

    private var confirmationTitle: String {
        switch confirmation {
        case .delete(let tag): return "Delete “\(tag.name)”?"
        case .merge(let tag, let target): return "Merge “\(tag.name)” into “\(target.name)”?"
        case nil: return ""
        }
    }

    private func add() {
        let name = newName.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty else { return }
        do {
            _ = try model.store.createTag(named: name, in: category)
            newName = ""
        } catch {
            self.error = error.localizedDescription
        }
        fieldFocused = true
    }

    private func merge(_ tag: Tag, into target: Tag) {
        do {
            try model.store.merge([tag, target], into: target)
            model.statusMessage = "Merged into “\(target.name)”"
        } catch {
            model.errorMessage = error.localizedDescription
        }
    }
}

private struct TagListRow: View {
    @Environment(AppModel.self) private var model
    let tag: Tag
    let siblings: [Tag]
    let categories: [TagCategory]
    let confirm: (CategoryTagsPanel.Confirmation) -> Void

    @State private var isHovering = false

    var body: some View {
        HStack(spacing: 8) {
            Text(tag.name)
                .lineLimit(1)
            Spacer()
            Text("\(tag.items.count)")
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .accessibilityLabel("\(tag.items.count) items")
            RowTrashButton(isVisible: isHovering, label: "Delete \(tag.name)", identifier: "panel-delete-\(tag.name)") {
                // Unused tags go at once; a tag on media asks first, since removing it is not undoable.
                if tag.items.isEmpty { model.delete(tag) } else { confirm(.delete(tag)) }
            }
        }
        .padding(.vertical, 2)
        .contentShape(Rectangle())
        .onHover { isHovering = $0 }
        .draggable(CatalogueDrag.tag(tag.id)) {
            Label(tag.name, systemImage: "tag")
                .padding(6)
                .background(.regularMaterial, in: Capsule())
        }
        .contextMenu {
            Button("Show Media") { model.show(.tag(tag.id)) }
                .disabled(tag.items.isEmpty)
            TagMenu(tag: tag, categories: categories)
            let others = siblings.filter { $0.id != tag.id }
            if !others.isEmpty {
                Menu("Merge Into") {
                    ForEach(others) { target in
                        Button(target.name) { confirm(.merge(tag, into: target)) }
                    }
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("panel-tag-\(tag.name)")
    }
}
