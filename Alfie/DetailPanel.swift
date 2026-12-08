import AppKit
import MediaCatalogueKit
import SwiftUI

/// The details panel (design pages 8, 12, 13): the selection's title and close button, a still preview for one
/// item (D10), one block per category (featured first) with the applied tags as chips and a field that adds
/// one (A11), then the metadata (A13). With several items selected, a tag only some of them have is an
/// outlined chip (A12). Changes apply at once.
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
            .padding(.horizontal, Spacing.lg)
            .padding(.top, Spacing.md)
            .padding(.bottom, Spacing.xl)
        }
        // The add-tag dropdowns are drawn here, over the scroll view, so it does not clip them.
        .overlayPreferenceValue(TagDropdownKey.self) { dropdown in
            if let dropdown {
                GeometryReader { geometry in
                    let field = geometry[dropdown.anchor]
                    TagDropdownView(dropdown: dropdown)
                        .frame(width: max(field.width, Metrics.menuMinWidth), alignment: .leading)
                        .offset(x: field.minX, y: field.maxY + Spacing.xs)
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("tag-panel")
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline, spacing: Spacing.sm) {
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

    /// Featured categories first (D8), each group in the categories' own order.
    private var orderedCategories: [TagCategory] {
        categories.filter(\.isFeatured) + categories.filter { !$0.isFeatured }
    }
}

/// One category's block: its name, its applied tags as chips, and the field that adds one.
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
    @State private var watcher = ClickOutsideWatcher()

    var body: some View {
        let shared = sharedTagIDs
        let chips = category.sortedTags.filter { tag in items.contains { $0.tagIDs.contains(tag.id) } }
        let rows = dropdownRows(excluding: shared)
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
                    .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { region.field = $0 }
                    .anchorPreference(key: TagDropdownKey.self, value: .bounds) { anchor in
                        guard isFocused, !isDismissed, !rows.isEmpty else { return nil }
                        return TagDropdown(anchor: anchor, categoryName: category.name, rows: rows,
                                           highlighted: highlighted, choose: choose,
                                           hover: { highlighted = $0 }, region: region)
                    }
            }
        }
        .onChange(of: text) { _, _ in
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
        .onDisappear { watcher.stop() }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("panel-category-\(category.name)")
    }

    /// The tags every selected item has.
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

/// An open add-tag dropdown, handed up to the panel to draw.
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

    let anchor: Anchor<CGRect>
    let categoryName: String
    let rows: [Row]
    let highlighted: Int?
    let choose: (Row) -> Void
    let hover: (Int?) -> Void
    /// Where the dropdown is, so a click on it does not count as leaving the field.
    let region: FieldRegion
}

/// An add-tag field and its dropdown, in SwiftUI's global space (the window's content, top-left origin).
/// Written straight from geometry changes, not observed, so nothing redraws for it.
@MainActor
final class FieldRegion {
    var field: CGRect = .null
    var dropdown: CGRect = .null

    func contains(screenPoint point: NSPoint) -> Bool {
        guard let window = NSApp.keyWindow ?? NSApp.mainWindow, let content = window.contentView else { return false }
        let inWindow = window.convertPoint(fromScreen: point)
        let global = CGPoint(x: inWindow.x, y: content.frame.height - inWindow.y)
        return field.contains(global) || dropdown.contains(global)
    }
}

private struct TagDropdownKey: PreferenceKey {
    static var defaultValue: TagDropdown? { nil }
    static func reduce(value: inout TagDropdown?, nextValue: () -> TagDropdown?) {
        value = value ?? nextValue()
    }
}

/// The dropdown under a category's add-tag field (page 8): "create" with a tag-plus icon, a line, then the
/// matching tags. Rows are buttons `panel-suggestion-<name>`; the create row is `panel-create-<name>`.
private struct TagDropdownView: View {
    let dropdown: TagDropdown
    private static let maxHeight: CGFloat = 8 * Metrics.menuRowHeight

    var body: some View {
        DropdownSurface {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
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
            .frame(maxHeight: Self.maxHeight)
            .fixedSize(horizontal: false, vertical: true)
        }
        .menuElevation()
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { dropdown.region.dropdown = $0 }
        .onDisappear { dropdown.region.dropdown = .null }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("panel-suggestions")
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

/// Label and value in two columns, with no background (A13).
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
                    VStack(alignment: .leading, spacing: Spacing.xs) {
                        Text(item.path)
                            .textStyle(.caption)
                            .foregroundStyle(Theme.textMuted)
                            .lineLimit(4)
                            .truncationMode(.middle)
                            .textSelection(.enabled)
                        Button("Show in Finder") { model.showInFinder([item]) }
                            .buttonStyle(.plain)
                            .textStyle(.caption)
                            .foregroundStyle(Theme.text)
                            .underline()
                            .accessibilityIdentifier("panel-show-in-finder")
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

    private func label(_ title: String) -> some View {
        Text(title)
            .foregroundStyle(Theme.textMuted)
            .gridColumnAlignment(.trailing)
    }
}
