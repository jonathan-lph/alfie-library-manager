import AppKit
import MediaCatalogueKit
import SwiftUI

struct DetailPanel: View {
    @Environment(AppModel.self) private var model
    let items: [MediaItem]
    let categories: [TagCategory]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.lg) {
                header
                if let item = items.first, items.count == 1 {
                    ThumbnailView(image: ThumbnailCache.shared.image(for: item), kind: item.kind)
                        .accessibilityIdentifier("panel-preview")
                }
                if !items.isEmpty {
                    VStack(alignment: .leading, spacing: Spacing.lg) {
                        ForEach(orderedCategories) { category in
                            CategoryTags(category: category, items: items, categories: categories)
                        }
                    }
                    .padding(.top, Spacing.sm)
                    Rectangle().fill(Theme.surface).frame(height: Metrics.divider)
                    MetadataGrid(items: items)
                }
            }
            // The same insets as the pages.
            .padding(.horizontal, Spacing.xl)
            .padding(.top, Spacing.lg)
            .padding(.bottom, Spacing.xl)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("tag-panel")
        .dropDestination(for: URL.self) { urls, _ in
            model.dropFiles(urls, on: video)
        } isTargeted: { model.fileDrag.isOverDetails = $0 }
        .overlay {
            if video != nil { DetailsDropOverlay() }
        }
        .onDisappear { model.fileDrag.isOverDetails = false }
    }

    /// The one video shown, which subtitles can be dropped on.
    private var video: MediaItem? {
        items.count == 1 && items[0].kind == .video ? items[0] : nil
    }

    private var header: some View {
        HStack(alignment: .center, spacing: Spacing.sm) {
            Text(items.count == 1 ? items[0].title : items.isEmpty ? "No selection" : "\(items.count) items selected")
                .textStyle(.title)
                .foregroundStyle(items.isEmpty ? Theme.textMuted : Theme.text)
                .lineLimit(2)
                .truncationMode(.middle)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("panel-title")
            IconButton(.panelRightClose, label: "Close Panel", size: .medium) { model.showsDetails = false }
                .accessibilityIdentifier("panel-close")
        }
    }

    private var orderedCategories: [TagCategory] {
        TagCategory.shownOrder(categories)
    }
}

private struct CategoryTags: View {
    @Environment(AppModel.self) private var model
    let category: TagCategory
    let items: [MediaItem]
    let categories: [TagCategory]

    @State private var text = ""
    @State private var highlighted: Int?
    @State private var isDismissed = false
    @FocusState private var isFocused: Bool
    @State private var region = FieldRegion()
    /// The field's frame, so the dropdown follows it when the panel scrolls.
    @State private var fieldFrame: CGRect = .zero
    @State private var watcher = ClickOutsideWatcher()

    var body: some View {
        let shared = sharedTagIDs
        let onAny = items.reduce(into: Set<UUID>()) { $0.formUnion($1.tagIDs) }
        let chips = category.tags.filter { onAny.contains($0.id) }.sortedByName
        // Only for the field in use: listing a category's tags sorts them all, which every other category
        // would pay for each time the panel opens or redraws.
        let rows = isFocused ? dropdownRows(excluding: shared) : []
        VStack(alignment: .leading, spacing: Spacing.sm) {
            Text(category.name)
                .textStyle(.subheading)
                .foregroundStyle(Theme.text)
                .accessibilityAddTraits(.isHeader)
            FlowLayout(spacing: Spacing.sm) {
                ForEach(chips) { tag in
                    let onAll = shared.contains(tag.id)
                    TagChip(
                        name: tag.name,
                        variant: onAll ? .applied : .partial,
                        onTap: onAll ? nil : { model.store.setTag(tag, assigned: true, on: items) },
                        onRemove: { model.store.setTag(tag, assigned: false, on: items) },
                        identifierPrefix: "panel-chip"
                    )
                    .customContextMenu { model.tagMenu(for: tag, categories: categories) }
                }
                SearchField(placeholder: "Search \(category.name)…", text: $text, size: .small,
                            isFocused: $isFocused, onKey: { handle($0, rows: rows) },
                            identifier: "panel-add-\(category.name)")
                    .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: {
                        region.field = $0
                        fieldFrame = $0
                    }
                    // In a panel of its own, above the window: nothing covers or clips it.
                    .background {
                        FloatingDropdown(isPresented: isFocused && !isDismissed && !rows.isEmpty,
                                         fieldFrame: fieldFrame, onFrame: { region.dropdown = $0 }) {
                            TagDropdownView(dropdown: TagDropdown(
                                categoryName: category.name, rows: rows, highlighted: highlighted,
                                choose: choose, hover: { highlighted = $0 }
                            ))
                            .frame(width: Metrics.searchFieldSmallWidth, alignment: .leading)
                        }
                    }
            }
        }
        .onChange(of: text) { _, _ in
            model.isTypingTag = !text.isEmpty
            highlighted = text.trimmingCharacters(in: .whitespaces).isEmpty ? nil : 0
            isDismissed = false
        }
        .onChange(of: isFocused) { _, focused in
            if focused {
                model.playerHasFocus = false
                isDismissed = false
                // Clicking anywhere else (blank space, a chip) leaves the field; SwiftUI keeps the focus there.
                watcher.start(isOutside: { !region.contains(screenPoint: $0) }) { isFocused = false }
            } else {
                watcher.stop()
                text = ""
                highlighted = nil
            }
        }
        .onDisappear {
            watcher.stop()
            if !text.isEmpty { model.isTypingTag = false }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("panel-category-\(category.name)")
    }

    private var sharedTagIDs: Set<UUID> {
        guard let first = items.first else { return [] }
        return items.dropFirst().reduce(first.tagIDs) { $0.intersection($1.tagIDs) }
    }

    private func dropdownRows(excluding applied: Set<UUID>) -> [TagDropdown.Row] {
        let name = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let create: [TagDropdown.Row] = TagSuggestions.offersCreate(name, in: category) ? [.create(name)] : []
        return create + TagSuggestions.suggestions(for: name, in: category, excluding: applied).map { .tag($0) }
    }

    private func handle(_ key: SearchField.Key, rows: [TagDropdown.Row]) -> Bool {
        switch key {
        case .down:
            guard !rows.isEmpty else { return true }
            isDismissed = false
            highlighted = min((highlighted ?? -1) + 1, rows.count - 1)
            return true
        case .up:
            if let current = highlighted { highlighted = current > 0 ? current - 1 : nil }
            return true
        case .submit:
            if let index = highlighted, rows.indices.contains(index) { choose(rows[index]) }
            return true
        case .escape:
            if !isDismissed && !rows.isEmpty { isDismissed = true } else { isFocused = false }
            return true
        }
    }

    /// Picking a tag adds it to the whole selection; "create" makes it in this category first. The field
    /// stays focused and empties, ready for the next tag.
    private func choose(_ row: TagDropdown.Row) {
        switch row {
        case .create(let name):
            do {
                // `offersCreate` showed this row only for a new name, so this creates rather than offers one.
                _ = try model.store.createTag(named: name, in: category, tagging: items)
            } catch {
                model.errorMessage = error.localizedDescription
            }
        case .tag(let tag):
            model.store.setTag(tag, assigned: true, on: items)
        }
        text = ""
        highlighted = nil
    }
}

struct TagDropdown {
    enum Row: Identifiable {
        case create(String)
        case tag(Tag)

        var id: String {
            switch self {
            case .create(let name): return "create-\(name)"
            case .tag(let tag): return tag.id.uuidString
            }
        }
    }

    let categoryName: String
    let rows: [Row]
    let highlighted: Int?
    let choose: (Row) -> Void
    let hover: (Int?) -> Void
}

/// Where a search field and its dropdown are, so a click on either does not count as leaving the field.
/// Written straight from geometry changes, not observed, so nothing redraws for it.
@MainActor
final class FieldRegion {
    /// In SwiftUI's global space (the window's content, top-left origin).
    var field: CGRect = .null
    /// On screen: the add-tag dropdown is a window of its own.
    var dropdown: NSRect = .null
    /// Like `field`: the top search's dropdown is drawn in the window.
    var dropdownInWindow: CGRect = .null

    func contains(screenPoint point: NSPoint) -> Bool {
        if dropdown.contains(point) { return true }
        guard let window = NSApp.mainWindow else { return false }
        let point = window.globalPoint(fromScreen: point)
        return field.contains(point) || dropdownInWindow.contains(point)
    }
}

/// The dropdown under a category's add-tag field: "create" with a tag-plus icon, a line, then the
/// matching tags. Rows are buttons `panel-suggestion-<name>`; the create row is `panel-create-<name>`.
private struct TagDropdownView: View {
    let dropdown: TagDropdown

    var body: some View {
        DropdownSurface {
            ScrollView {
                // Lazy, with its height worked out rather than measured: a category can have hundreds of tags,
                // and the dropdown updates on every keystroke and every row the pointer crosses.
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(dropdown.rows.enumerated()), id: \.element.id) { index, row in
                        button(row, index: index)
                        if case .create = row, dropdown.rows.count > 1 {
                            Rectangle()
                                .fill(Theme.surfaceStrong)
                                .frame(height: Metrics.divider)
                                .padding(.vertical, Spacing.xs)
                                .accessibilityHidden(true)
                        }
                    }
                }
            }
            .scrollBounceBehavior(.basedOnSize)
            .frame(height: min(contentHeight, Metrics.dropdownMaxHeight - 2 * Spacing.xs))
        }
        .menuElevation()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("panel-suggestions")
    }

    private var contentHeight: CGFloat {
        let rows = dropdown.rows
        let hasDivider = rows.count > 1 && rows.contains { if case .create = $0 { true } else { false } }
        return CGFloat(rows.count) * Metrics.menuRowHeight
            + (hasDivider ? Metrics.divider + 2 * Spacing.xs : 0)
    }

    private func button(_ row: TagDropdown.Row, index: Int) -> some View {
        let item: MenuItem
        let identifier: String
        switch row {
        case .create(let name):
            item = .action(name, icon: .tagPlus) {}
            identifier = "panel-create-\(name)"
        case .tag(let tag):
            item = .action(tag.name) {}
            identifier = "panel-suggestion-\(tag.name)"
        }
        return Button { dropdown.choose(row) } label: {
            MenuRow(item: item, isHighlighted: dropdown.highlighted == index, reservesIcon: false)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { inside in
            if inside { dropdown.hover(index) } else if dropdown.highlighted == index { dropdown.hover(nil) }
        }
        .accessibilityLabel(row.isCreate ? "Create tag \(item.title) in \(dropdown.categoryName)" : item.title)
        .accessibilityIdentifier(identifier)
    }
}

private extension TagDropdown.Row {
    var isCreate: Bool {
        if case .create = self { return true }
        return false
    }
}

private struct MetadataGrid: View {
    @Environment(AppModel.self) private var model
    let items: [MediaItem]

    var body: some View {
        Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: Spacing.md, verticalSpacing: Spacing.sm) {
            if let item = items.first, items.count == 1 {
                row("Title", item.title)
                row("File name", item.fileName)
                row("Kind", item.kind == .audio ? "Audio" : "Video")
                row("Duration", DurationFormatter.string(from: item.duration))
                if let created = item.dateCreated {
                    row("Date created", created.formatted(date: .abbreviated, time: .shortened))
                }
                row("Date added", item.dateAdded.formatted(date: .abbreviated, time: .shortened))
                GridRow {
                    label("Location")
                    file(item.path) { showInFinder(item.path, identifier: "panel-show-in-finder") }
                }
                if item.kind == .video {
                    GridRow {
                        label("Subtitles")
                        subtitles(of: item)
                    }
                }
            } else {
                row("Items", "\(items.count)")
                row("Total duration", DurationFormatter.string(from: items.reduce(0) { $0 + max($1.duration, 0) }))
            }
        }
        .textStyle(.body)
        .foregroundStyle(Theme.text)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("panel-metadata")
    }

    private func row(_ title: String, _ value: String) -> some View {
        GridRow {
            label(title)
            Text(value)
                .lineLimit(3)
                .textSelection(.enabled)
        }
    }

    @ViewBuilder
    private func subtitles(of item: MediaItem) -> some View {
        if let path = item.captionsPath {
            file(path) {
                showInFinder(path, identifier: "panel-show-subtitles-in-finder")
                link("Remove subtitles", identifier: "panel-remove-subtitles") { model.removeCaptions(from: item) }
            }
        } else {
            link("Add subtitles…", identifier: "panel-add-subtitles") { model.chooseCaptions(for: item) }
        }
    }

    /// Where a linked file is, with what can be done with it below.
    private func file(_ path: String, @ViewBuilder links: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Text(path)
                .textStyle(.caption)
                .foregroundStyle(Theme.textMuted)
                .lineLimit(4)
                .truncationMode(.middle)
                .textSelection(.enabled)
            HStack(spacing: Spacing.md) { links() }
        }
    }

    private func showInFinder(_ path: String, identifier: String) -> some View {
        link("Show in Finder", identifier: identifier) { model.showInFinder(paths: [path]) }
    }

    private func link(_ title: String, identifier: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { Text(title).labelFocusOutline() }
            .buttonStyle(.plain)
            .textStyle(.caption)
            .foregroundStyle(Theme.text)
            .underline()
            .lineLimit(1)
            .accessibilityIdentifier(identifier)
    }

    private func label(_ title: String) -> some View {
        Text(title)
            .foregroundStyle(Theme.textMuted)
            .gridColumnAlignment(.trailing)
    }
}
