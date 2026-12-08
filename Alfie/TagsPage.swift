import MediaCatalogueKit
import SwiftUI

/// The Tags page (pages 10, 15): the Sort pill, then one column per category in a row that scrolls sideways
/// (A16), featured first, ending with the Create category tile. Each column lists its tags with their item
/// counts; dragging a tag onto another column moves it there.
struct TagsPage: View {
    @Environment(AppModel.self) private var model
    let categories: [TagCategory]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            PageHeader(title: "Tags", trailing: { EmptyView() }, controls: { if !categories.isEmpty { sortPill } })
                .padding(.horizontal, Spacing.xl)
                .padding(.top, Spacing.lg)
            if categories.isEmpty {
                EmptyState(icon: .tags, title: "No categories",
                           detail: "Create a category and start adding tags.",
                           actionIcon: .bookPlus, actionLabel: "Create Category") { model.names.prompt(.newCategory) }
            } else {
                columns
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("tags-page")
    }

    private var columns: some View {
        ScrollView(.horizontal) {
            HStack(alignment: .top, spacing: Spacing.xxl) {
                ForEach(TagCategory.shownOrder(categories)) { category in
                    CategoryColumn(category: category, categories: categories)
                }
                CreateCategoryTile { model.names.prompt(.newCategory) }
            }
            .padding(.horizontal, Spacing.xl)
            .padding(.top, Spacing.xl)
            .frame(maxHeight: .infinity, alignment: .top)
        }
        .scrollIndicators(.automatic)
    }

    /// "Sorted by: Amount" or "Name" (A16), always showing its key; the menu also offers the direction, as the
    /// Library's Sort does.
    private var sortPill: some View {
        WithMenuAnchor { anchor in
            PillButton(icon: .arrowDownUp, label: "Sorted by", value: Self.title(model.tagSort.key)) {
                anchor.present(sortMenu)
            }
            .accessibilityIdentifier("tags-sort")
        }
    }

    private var sortMenu: [MenuItem] {
        let sort = model.tagSort
        return TagSort.Key.allCases.map { key in
            .option(Self.title(key), checked: sort.key == key) { model.tagSort.key = key }
        } + [
            .separator,
            .option("Ascending", checked: sort.ascending) { model.tagSort.ascending = true },
            .option("Descending", checked: !sort.ascending) { model.tagSort.ascending = false },
        ]
    }

    static func title(_ key: TagSort.Key) -> String {
        switch key {
        case .amount: return "Amount"
        case .name: return "Name"
        }
    }
}

/// One category: its heading (name; on hover the add-tag and ⋯ buttons; the star, filled when featured and
/// otherwise hollow on hover only; the tag count), an inline field while adding a tag (A17), then its tags.
private struct CategoryColumn: View {
    @Environment(AppModel.self) private var model
    let category: TagCategory
    let categories: [TagCategory]

    @State private var isHovered = false
    /// The heading's ⋯ menu, or its right-click menu, is showing: the heading keeps its hover buttons.
    @State private var isMenuOpen = false
    @State private var isAdding = false
    @State private var isTargeted = false

    var body: some View {
        let tags = model.tagSort.sorted(category.tags)
        VStack(alignment: .leading, spacing: Spacing.sm) {
            heading(count: tags.count)
            if isAdding {
                // As wide as the rows' hover background below it.
                NewTagField(category: category, isAdding: $isAdding)
                    .padding(.horizontal, -Spacing.sm)
            }
            if tags.isEmpty && !isAdding {
                Text("No tags yet")
                    .textStyle(.body)
                    .foregroundStyle(Theme.textMuted)
                    .accessibilityIdentifier("category-empty-\(category.name)")
            }
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(tags) { tag in
                        row(tag)
                    }
                }
            }
            .scrollIndicators(.never)
            // The rows' hover background reaches past the column's edge; their text lines up with the heading.
            .padding(.horizontal, -Spacing.sm)
        }
        .frame(width: Metrics.tagColumnWidth, alignment: .topLeading)
        .frame(maxHeight: .infinity, alignment: .top)
        .background {
            RoundedRectangle(cornerRadius: Radius.row)
                .fill(isTargeted ? Theme.surface : .clear)
                .padding(-Spacing.sm)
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
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("category-\(category.name)")
    }

    private func heading(count: Int) -> some View {
        SectionHeading(title: category.name, count: count, isStarred: category.isFeatured,
                       showsHollowStar: isHovered || isMenuOpen,
                       onStar: { model.store.setFeatured(!category.isFeatured, for: category) },
                       starIdentifier: "category-star-\(category.name)") {
            HStack(spacing: Spacing.xxs) {
                IconButton(.tagPlus, label: "Add tag", size: .small) { isAdding = true }
                    .accessibilityIdentifier("category-add-\(category.name)")
                MenuButton(items: { model.categoryMenu(for: category) })
                    .accessibilityIdentifier("category-more-\(category.name)")
            }
            // Drawn only while the heading is hovered; VoiceOver reaches both through the heading's actions.
            .opacity(isHovered || isMenuOpen ? 1 : 0)
            .allowsHitTesting(isHovered || isMenuOpen)
        }
        .contentShape(Rectangle())
        .trackingHover($isHovered)
        .customContextMenu { model.categoryMenu(for: category) }
        .tracksMenuOpen($isMenuOpen)
        .accessibilityElement(children: .contain)
        .accessibilityAction(named: "Add tag") { isAdding = true }
        .accessibilityIdentifier("category-heading-\(category.name)")
    }

    private func row(_ tag: Tag) -> some View {
        TagRow(
            name: tag.name, count: tag.items.count, key: tag.name,
            onOpen: { if !tag.items.isEmpty { model.open(.tag(tag.id)) } },
            onAddToQueue: { model.addToQueue(tag) },
            menuItems: { model.tagMenu(for: tag, categories: categories) }
        )
        .draggable(CatalogueDrag.tag(tag.id)) {
            Text(tag.name)
                .textStyle(.body)
                .foregroundStyle(Theme.text)
                .padding(.horizontal, Spacing.sm)
                .frame(height: Metrics.tagRowHeight)
                .background(Theme.surface, in: RoundedRectangle(cornerRadius: Radius.row))
        }
    }
}

/// The field the tag-plus button opens (A17): Return adds the tag and keeps the field for the next one; Esc,
/// Return on an empty field, or a click elsewhere closes it.
private struct NewTagField: View {
    @Environment(AppModel.self) private var model
    let category: TagCategory
    @Binding var isAdding: Bool

    @State private var name = ""
    @State private var error: String?
    @State private var frame: CGRect = .null
    @State private var watcher = ClickOutsideWatcher()
    @FocusState private var isFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            SearchField(placeholder: "New tag in \(category.name)…", text: $name, size: .medium,
                        isFocused: $isFocused, onKey: handle, identifier: "category-new-tag-\(category.name)",
                        icon: .tagPlus, fillsWidth: true)
            if let error {
                Text(error)
                    .textStyle(.caption)
                    .foregroundStyle(Theme.textMuted)
                    .accessibilityIdentifier("category-new-tag-error")
            }
        }
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frame = $0 }
        .onChange(of: name) { _, _ in error = nil }
        .onAppear {
            model.playerHasFocus = false
            // Once the field is in the window; set at once, the focus can be lost.
            Task { @MainActor in isFocused = true }
            watcher.start(isOutside: { !contains(screenPoint: $0) }) { isAdding = false }
        }
        .onDisappear { watcher.stop() }
    }

    private func handle(_ key: SearchField.Key) -> Bool {
        switch key {
        case .submit:
            add()
            return true
        case .escape:
            isAdding = false
            return true
        case .up, .down:
            return true
        }
    }

    private func add() {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else {
            isAdding = false
            return
        }
        do {
            try model.store.createTag(named: trimmed, in: category)
            name = ""
        } catch {
            self.error = error.localizedDescription
        }
        isFocused = true
    }

    private func contains(screenPoint point: NSPoint) -> Bool {
        guard let window = NSApp.mainWindow, let content = window.contentView else { return false }
        let inWindow = window.convertPoint(fromScreen: point)
        return frame.contains(CGPoint(x: inWindow.x, y: content.frame.height - inWindow.y))
    }
}

/// The last column (page 15): an outlined tile that names a new category.
private struct CreateCategoryTile: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: Spacing.sm) {
                IconView(.bookPlus, size: .small)
                Text("Create category").textStyle(.body)
            }
            .frame(width: Metrics.tagColumnWidth, height: Metrics.createCategoryHeight)
            .contentShape(RoundedRectangle(cornerRadius: Radius.button))
        }
        .buttonStyle(InteractiveButtonStyle { label, state in
            label
                .foregroundStyle(state.isHovered ? Theme.text : Theme.textMuted)
                .overlay {
                    RoundedRectangle(cornerRadius: Radius.button)
                        .strokeBorder(Theme.surfaceStrong, lineWidth: Metrics.outline)
                }
                .interactiveBackground(StateColors(idle: nil, hover: Theme.surface, selected: Theme.surface),
                                       state: state, in: RoundedRectangle(cornerRadius: Radius.button))
        })
        .accessibilityLabel("Create category")
        .accessibilityIdentifier("tags-create-category")
    }
}
