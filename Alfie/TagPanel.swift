import MediaCatalogueKit
import SwiftUI

/// Edits the tags of everything selected, then shows its metadata. Changes apply immediately.
struct TagPanel: View {
    @Environment(AppModel.self) private var model
    let items: [MediaItem]
    let categories: [TagCategory]
    let tags: [Tag]

    @State private var filter = ""

    var body: some View {
        Group {
            if items.isEmpty {
                ContentUnavailableView(
                    "No Selection",
                    systemImage: "tag",
                    description: Text("Click a caption to select media and edit its tags.")
                )
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        header
                        TextField("Filter Tags", text: $filter)
                            .textFieldStyle(.roundedBorder)
                            .accessibilityIdentifier("panel-filter")
                        ForEach(categories) { category in
                            CategoryChips(category: category, tags: category.sortedTags, items: items, filter: filter,
                                          categories: categories)
                        }
                        let uncategorised = tags.filter { $0.category == nil }
                        if !uncategorised.isEmpty {
                            CategoryChips(category: nil, tags: uncategorised, items: items, filter: filter,
                                          categories: categories)
                        }
                        Divider()
                        MetadataGrid(items: items)
                    }
                    .padding(14)
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("tag-panel")
    }

    @ViewBuilder
    private var header: some View {
        if let item = items.first, items.count == 1 {
            HStack(spacing: 10) {
                Thumbnail(item: item).frame(width: 72)
                Text(item.title)
                    .font(.headline)
                    .lineLimit(2)
            }
        } else {
            Text("\(items.count) items selected")
                .font(.headline)
        }
    }
}

/// One category's tags as toggle chips: applied first, then the rest alphabetically.
private struct CategoryChips: View {
    @Environment(AppModel.self) private var model
    let category: TagCategory?
    let tags: [Tag]
    let items: [MediaItem]
    let filter: String
    let categories: [TagCategory]

    @State private var showAll = false
    private static let unappliedLimit = 20

    var body: some View {
        let name = category?.name ?? "Uncategorised"
        let needle = filter.trimmingCharacters(in: .whitespaces)
        let shown = needle.isEmpty ? tags : tags.filter { $0.name.localizedStandardContains(needle) }
        let states = Dictionary(uniqueKeysWithValues: shown.map { ($0.id, TagAssignment.state(of: $0, on: items)) })
        let applied = shown.filter { states[$0.id] != .off }
        let unapplied = shown.filter { states[$0.id] == .off }
        let visibleUnapplied = showAll || !needle.isEmpty ? unapplied : Array(unapplied.prefix(Self.unappliedLimit))

        if needle.isEmpty || !shown.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Button {
                        model.setCollapsed(!model.isCollapsed(category), category)
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "chevron.right")
                                .rotationEffect(.degrees(model.isCollapsed(category) ? 0 : 90))
                                .font(.caption2.weight(.bold))
                            Text(name.uppercased())
                                .font(.caption.weight(.semibold))
                        }
                        .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(name)
                    .accessibilityValue(model.isCollapsed(category) ? "Collapsed" : "Expanded")
                    Spacer()
                    Button {
                        model.names.prompt(.newTag(categoryID: category?.id, assignTo: items.map(\.id)))
                    } label: {
                        Image(systemName: "plus")
                    }
                    .buttonStyle(.borderless)
                    .help("New Tag in \(name)")
                    .accessibilityLabel("New Tag in \(name)")
                    .accessibilityIdentifier("panel-add-\(name)")
                }

                if !model.isCollapsed(category) {
                    FlowLayout(spacing: 6) {
                        ForEach(applied + visibleUnapplied) { tag in
                            ToggleChip(tag: tag, state: states[tag.id] ?? .off) {
                                toggle(tag, from: states[tag.id] ?? .off)
                            }
                            // Rename, move or delete the tag itself (not just its use on the selection).
                            .contextMenu { TagMenu(tag: tag, categories: categories) }
                        }
                    }
                    if visibleUnapplied.count < unapplied.count {
                        Button("Show all \(unapplied.count)") { showAll = true }
                            .buttonStyle(.link)
                            .font(.caption)
                    }
                    if shown.isEmpty {
                        Text("No tags yet")
                            .font(.caption)
                            .foregroundStyle(.tertiary)
                    }
                }
            }
        }
    }

    /// off → on for all; on → off for all; mixed → on for all (a second click then removes it).
    private func toggle(_ tag: Tag, from state: TagAssignment.State) {
        model.store.setTag(tag, assigned: state != .on, on: items)
    }
}

private struct ToggleChip: View {
    let tag: Tag
    let state: TagAssignment.State
    let action: () -> Void

    var body: some View {
        let color = tag.color.color
        Button(action: action) {
            HStack(spacing: 4) {
                if state == .mixed {
                    Image(systemName: "minus")
                        .font(.caption2.weight(.bold))
                } else if state == .on {
                    Image(systemName: "checkmark")
                        .font(.caption2.weight(.bold))
                }
                Text(tag.name)
                    .font(.callout)
                    .fixedSize()
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 3)
            .background(
                Capsule().fill(color.opacity(state == .on ? 0.85 : state == .mixed ? 0.35 : 0.08))
            )
            .overlay(Capsule().strokeBorder(color.opacity(state == .off ? 0.5 : 0.9), lineWidth: 1))
            .foregroundStyle(state == .on ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .help(help)
        .accessibilityLabel(tag.name)
        .accessibilityValue(state.rawValue)
        .accessibilityIdentifier("panel-chip-\(tag.name)")
    }

    private var help: String {
        switch state {
        case .on: return "Remove “\(tag.name)” from the selection"
        case .off: return "Add “\(tag.name)” to the selection"
        case .mixed: return "Some selected items have “\(tag.name)”. Click to add it to all."
        }
    }
}

/// Label/value metadata in two columns.
private struct MetadataGrid: View {
    @Environment(AppModel.self) private var model
    let items: [MediaItem]

    var body: some View {
        Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 10, verticalSpacing: 6) {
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
                    VStack(alignment: .leading, spacing: 4) {
                        Text(item.path)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(4)
                            .truncationMode(.middle)
                            .textSelection(.enabled)
                        Button("Show in Finder") { model.showInFinder([item]) }
                            .buttonStyle(.link)
                            .font(.caption)
                    }
                }
            } else {
                row("Items", "\(items.count)")
                row("Total duration", DurationFormatter.string(from: items.reduce(0) { $0 + max($1.duration, 0) }))
            }
        }
        .font(.callout)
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
            .foregroundStyle(.secondary)
            .gridColumnAlignment(.trailing)
    }
}

/// Wraps children onto new lines, each child at its ideal size.
struct FlowLayout: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = arrange(width: proposal.width ?? .infinity, subviews: subviews)
        let height = rows.last.map { $0.y + $0.height } ?? 0
        let width = rows.map(\.width).max() ?? 0
        return CGSize(width: proposal.width ?? width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for row in arrange(width: bounds.width, subviews: subviews) {
            var x = bounds.minX
            for index in row.indices {
                let size = subviews[index].sizeThatFits(.unspecified)
                subviews[index].place(at: CGPoint(x: x, y: bounds.minY + row.y), proposal: ProposedViewSize(size))
                x += size.width + spacing
            }
        }
    }

    private struct Row {
        var indices: [Int] = []
        var y: CGFloat = 0
        var width: CGFloat = 0
        var height: CGFloat = 0
    }

    private func arrange(width: CGFloat, subviews: Subviews) -> [Row] {
        var rows: [Row] = []
        var current = Row()
        for index in subviews.indices {
            let size = subviews[index].sizeThatFits(.unspecified)
            let needed = current.indices.isEmpty ? size.width : current.width + spacing + size.width
            if needed > width, !current.indices.isEmpty {
                rows.append(current)
                current = Row(y: current.y + current.height + spacing)
            }
            current.width = current.indices.isEmpty ? size.width : current.width + spacing + size.width
            current.height = max(current.height, size.height)
            current.indices.append(index)
        }
        if !current.indices.isEmpty { rows.append(current) }
        return rows
    }
}
