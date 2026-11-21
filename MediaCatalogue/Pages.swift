import MediaCatalogueKit
import SwiftUI

// MARK: - Tags page

/// Manage categories and bulk-edit tags: select pills, then Move, Merge or Delete them together.
struct TagsPage: View {
    @Environment(AppModel.self) private var model
    let categories: [TagCategory]
    let tags: [Tag]

    @State private var selectedTagIDs: Set<UUID> = []
    @State private var confirmation: Confirmation?

    enum Confirmation: Identifiable {
        case merge(into: Tag), delete
        var id: String {
            switch self {
            case .merge(let tag): return "merge-\(tag.id)"
            case .delete: return "delete"
            }
        }
    }

    var body: some View {
        let selected = tags.filter { selectedTagIDs.contains($0.id) }

        VStack(spacing: 0) {
            if !selected.isEmpty {
                bulkBar(selected)
                Divider()
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    if categories.isEmpty && tags.isEmpty {
                        ContentUnavailableView(
                            "No Tags Yet",
                            systemImage: "tag",
                            description: Text("Create a category such as Genre or Actor, then add tags to it.")
                        )
                        .frame(maxWidth: .infinity)
                    }
                    ForEach(Array(categories.enumerated()), id: \.element.id) { index, category in
                        CategoryBlock(
                            category: category,
                            tags: category.sortedTags,
                            position: index,
                            categoryCount: categories.count,
                            categories: categories,
                            selection: $selectedTagIDs
                        )
                    }
                    let uncategorised = tags.filter { $0.category == nil }
                    if !uncategorised.isEmpty {
                        CategoryBlock(
                            category: nil, tags: uncategorised, position: 0, categoryCount: 0,
                            categories: categories, selection: $selectedTagIDs
                        )
                    }
                }
                .padding(20)
            }
        }
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    model.prompt(.newCategory)
                } label: {
                    Label("New Category", systemImage: "folder.badge.plus")
                }
                .accessibilityIdentifier("tags-new-category")
            }
        }
        .onChange(of: tags.map(\.id)) { _, ids in
            selectedTagIDs.formIntersection(ids)
        }
        .confirmationDialog(
            confirmationTitle(selected),
            isPresented: Binding(get: { confirmation != nil }, set: { if !$0 { confirmation = nil } }),
            presenting: confirmation
        ) { action in
            switch action {
            case .merge(let target):
                Button("Merge") { merge(selected, into: target) }
            case .delete:
                Button("Delete \(selected.count == 1 ? "Tag" : "\(selected.count) Tags")", role: .destructive) {
                    for tag in selected { model.delete(tag) }
                    selectedTagIDs = []
                }
            }
        } message: { action in
            switch action {
            case .merge(let target):
                Text("Every item with these tags will be tagged “\(target.name)”. The other tags are deleted.")
            case .delete:
                Text("Media keeps its files and its other tags.")
            }
        }
        .accessibilityIdentifier("tags-page")
    }

    private func bulkBar(_ selected: [Tag]) -> some View {
        HStack(spacing: 12) {
            Text("\(selected.count) selected")
                .foregroundStyle(.secondary)
                .accessibilityIdentifier("tags-selection-count")
            Menu("Move to") {
                ForEach(categories) { category in
                    Button(category.name) { move(selected, to: category) }
                }
                Divider()
                Button("Uncategorised") { move(selected, to: nil) }
            }
            .fixedSize()
            .accessibilityIdentifier("tags-bulk-move")
            Menu("Merge into") {
                ForEach(selected) { tag in
                    Button(tag.category.map { "\(tag.name) (\($0.name))" } ?? tag.name) {
                        confirmation = .merge(into: tag)
                    }
                }
            }
            .fixedSize()
            .disabled(selected.count < 2)
            .accessibilityIdentifier("tags-bulk-merge")
            Button("Delete…", role: .destructive) { confirmation = .delete }
                .accessibilityIdentifier("tags-bulk-delete")
            Spacer()
            Button("Deselect") { selectedTagIDs = [] }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 8)
        .background(.bar)
    }

    private func confirmationTitle(_ selected: [Tag]) -> String {
        switch confirmation {
        case .merge(let target): return "Merge \(selected.count) tags into “\(target.name)”?"
        case .delete: return selected.count == 1 ? "Delete “\(selected[0].name)”?" : "Delete \(selected.count) tags?"
        case nil: return ""
        }
    }

    private func move(_ selected: [Tag], to category: TagCategory?) {
        do {
            try model.store.move(selected, to: category)
        } catch {
            model.errorMessage = error.localizedDescription
        }
    }

    private func merge(_ selected: [Tag], into target: Tag) {
        do {
            try model.store.merge(selected, into: target)
            selectedTagIDs = [target.id]
            model.statusMessage = "Merged into “\(target.name)”"
        } catch {
            model.errorMessage = error.localizedDescription
        }
    }
}

/// One category: header with colour, actions and ＋, then its tags as selectable pills.
/// Tags dragged onto the block move into this category.
private struct CategoryBlock: View {
    @Environment(AppModel.self) private var model
    let category: TagCategory?
    let tags: [Tag]
    let position: Int
    let categoryCount: Int
    let categories: [TagCategory]
    @Binding var selection: Set<UUID>

    @State private var isTargeted = false

    var body: some View {
        let name = category?.name ?? "Uncategorised"
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                if let category {
                    Menu {
                        Picker("Colour", selection: Binding(
                            get: { category.color },
                            set: { model.store.setColor($0, for: category) }
                        )) {
                            ForEach(TagColor.allCases.filter { $0 != .gray }, id: \.self) { color in
                                Text(color.rawValue.capitalized).tag(color)
                            }
                        }
                        .pickerStyle(.inline)
                    } label: {
                        Circle().fill(category.color.color).frame(width: 12, height: 12)
                    }
                    .menuStyle(.borderlessButton)
                    .menuIndicator(.hidden)
                    .fixedSize()
                    .help("Colour")
                    .accessibilityLabel("Colour of \(name)")
                } else {
                    Circle().fill(TagColor.gray.color).frame(width: 12, height: 12)
                }
                Text(name).font(.title3.weight(.semibold))
                Text("\(tags.count)").foregroundStyle(.secondary)
                Spacer()
                Button {
                    model.prompt(.newTag(categoryID: category?.id, assignTo: []))
                } label: {
                    Label("New Tag", systemImage: "plus")
                }
                .buttonStyle(.borderless)
                .accessibilityIdentifier("tags-add-\(name)")
                if let category {
                    Menu {
                        Button("Rename…") { model.prompt(.renameCategory(category.id), initialText: category.name) }
                        Button("Move Up") { model.store.moveCategories(fromOffsets: [position], toOffset: position - 1) }
                            .disabled(position == 0)
                        Button("Move Down") { model.store.moveCategories(fromOffsets: [position], toOffset: position + 2) }
                            .disabled(position >= categoryCount - 1)
                        Divider()
                        Button("Delete Category", role: .destructive) { model.delete(category) }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                    }
                    .menuStyle(.borderlessButton)
                    .menuIndicator(.hidden)
                    .fixedSize()
                    .accessibilityLabel("\(name) actions")
                    .accessibilityIdentifier("tags-menu-\(name)")
                }
            }

            if tags.isEmpty {
                Text("No tags. Use ＋ or drag a tag here.")
                    .font(.callout)
                    .foregroundStyle(.tertiary)
            } else {
                FlowLayout(spacing: 6) {
                    ForEach(tags) { tag in
                        TagPill(tag: tag, isSelected: selection.contains(tag.id), categories: categories) {
                            if selection.contains(tag.id) { selection.remove(tag.id) } else { selection.insert(tag.id) }
                        }
                    }
                }
            }
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 10)
                .fill(isTargeted ? AnyShapeStyle(Color.accentColor.opacity(0.15)) : AnyShapeStyle(.quinary))
        )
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
        .accessibilityIdentifier("tags-category-\(name)")
    }
}

/// A selectable tag with its item count. The count shows Home filtered by the tag.
private struct TagPill: View {
    @Environment(AppModel.self) private var model
    let tag: Tag
    let isSelected: Bool
    let categories: [TagCategory]
    let toggle: () -> Void

    var body: some View {
        let color = tag.color.color
        HStack(spacing: 0) {
            Button(action: toggle) {
                Text(tag.name)
                    .padding(.leading, 10)
                    .padding(.trailing, 6)
                    .padding(.vertical, 4)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(tag.name)
            .accessibilityValue(isSelected ? "selected" : "")
            .accessibilityIdentifier("tags-pill-\(tag.name)")

            Button {
                model.show(.tag(tag.id))
            } label: {
                Text("\(tag.items.count)")
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .padding(.trailing, 10)
                    .padding(.vertical, 4)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Show media tagged “\(tag.name)”")
            .accessibilityLabel("Show \(tag.items.count) items tagged \(tag.name)")
            .accessibilityIdentifier("tags-count-\(tag.name)")
        }
        .background(Capsule().fill(color.opacity(isSelected ? 0.45 : 0.15)))
        .overlay(Capsule().strokeBorder(isSelected ? Color.accentColor : color.opacity(0.5), lineWidth: isSelected ? 2 : 1))
        .fixedSize()
        .draggable(CatalogueDrag.tag(tag.id)) {
            Label(tag.name, systemImage: "tag.fill")
                .padding(6)
                .background(.regularMaterial, in: Capsule())
        }
        .contextMenu { TagMenu(tag: tag, categories: categories) }
    }
}

// MARK: - Playlists page

/// Saved playlists only (the queue is not listed). Open one to edit it; add it back to the queue.
struct PlaylistsPage: View {
    @Environment(AppModel.self) private var model
    let playlists: [Playlist]

    var body: some View {
        Group {
            if let id = model.openPlaylistID, let playlist = playlists.first(where: { $0.id == id }) {
                PlaylistDetailView(playlist: playlist)
            } else if playlists.isEmpty {
                ContentUnavailableView {
                    Label("No Playlists", systemImage: "music.note.list")
                } description: {
                    Text("Save the queue as a playlist from the Queue page, or create an empty one.")
                } actions: {
                    Button("New Playlist…") { model.prompt(.newPlaylist(adding: [])) }
                }
            } else {
                List {
                    ForEach(playlists) { playlist in
                        PlaylistRow(playlist: playlist)
                    }
                }
                .listStyle(.inset(alternatesRowBackgrounds: true))
                .accessibilityIdentifier("playlists-list")
            }
        }
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    model.prompt(.newPlaylist(adding: []))
                } label: {
                    Label("New Playlist", systemImage: "plus")
                }
                .accessibilityIdentifier("playlists-new")
            }
        }
    }
}

private struct PlaylistRow: View {
    @Environment(AppModel.self) private var model
    let playlist: Playlist
    @State private var isTargeted = false

    var body: some View {
        let count = playlist.entries.count
        HStack(spacing: 10) {
            Image(systemName: "music.note.list").foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: 2) {
                Text(playlist.name).font(.body.weight(.medium))
                Text("\(count) \(count == 1 ? "item" : "items") · \(DurationFormatter.string(from: playlist.totalDuration))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button("Add to Queue") { model.addToQueue(playlist) }
                .disabled(count == 0)
                .accessibilityIdentifier("playlist-add-\(playlist.name)")
            Button("Open") { model.openPlaylistID = playlist.id }
                .accessibilityIdentifier("playlist-open-\(playlist.name)")
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
        .onTapGesture(count: 2) { model.openPlaylistID = playlist.id }
        .listRowBackground(isTargeted ? Color.accentColor.opacity(0.2) : nil)
        .dropDestination(for: CatalogueDrag.self) { payloads, _ in
            let ids = payloads.flatMap { payload -> [UUID] in
                if case .media(let ids) = payload { return ids }
                return payload.tagID.flatMap(model.tag(withID:)).map { $0.items.map(\.id) } ?? []
            }
            guard !ids.isEmpty else { return false }
            let result = model.store.add(model.items(withIDs: ids), to: playlist)
            model.statusMessage = result.summary(listName: "“\(playlist.name)”")
            return true
        } isTargeted: { isTargeted = $0 }
        .contextMenu {
            Button("Open") { model.openPlaylistID = playlist.id }
            Button("Add to Queue") { model.addToQueue(playlist) }
            Divider()
            Button("Rename…") { model.prompt(.renamePlaylist(playlist.id), initialText: playlist.name) }
            Button("Delete Playlist", role: .destructive) { model.delete(playlist) }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("playlist-\(playlist.name)")
    }
}

/// A saved playlist's items: reorder, remove; double-click plays now.
struct PlaylistDetailView: View {
    @Environment(AppModel.self) private var model
    let playlist: Playlist

    var body: some View {
        @Bindable var model = model
        let entries = playlist.orderedEntries

        VStack(spacing: 0) {
            HStack {
                Button {
                    model.openPlaylistID = nil
                } label: {
                    Label("Playlists", systemImage: "chevron.left")
                }
                .buttonStyle(.borderless)
                .accessibilityIdentifier("playlist-back")
                Text(playlist.name).font(.headline)
                Spacer()
                Button("Add to Queue") { model.addToQueue(playlist) }
                    .disabled(entries.isEmpty)
                Button("Rename…") { model.prompt(.renamePlaylist(playlist.id), initialText: playlist.name) }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            Divider()
            if entries.isEmpty {
                ContentUnavailableView(
                    "Empty Playlist",
                    systemImage: "music.note.list",
                    description: Text("Drag media here, or use “Add to Playlist” on Home.")
                )
            } else {
                List(selection: $model.entrySelection) {
                    ForEach(entries) { entry in
                        if let item = entry.item {
                            QueueRow(item: item, isCurrent: model.playback.currentItem?.id == item.id)
                                .tag(entry.id)
                        }
                    }
                    .onMove { offsets, destination in
                        model.store.moveEntries(in: playlist, fromOffsets: offsets, toOffset: destination)
                    }
                }
                .listStyle(.inset(alternatesRowBackgrounds: true))
                .contextMenu(forSelectionType: UUID.self) { ids in
                    let chosen = entries.filter { ids.contains($0.id) }
                    if let first = chosen.first?.item {
                        Button("Play Now") { model.playNow(first) }
                        Button("Add to Queue") { model.addToQueue(chosen.compactMap(\.item)) }
                        Divider()
                        Button("Remove from Playlist", role: .destructive) { remove(chosen) }
                    }
                } primaryAction: { ids in
                    if let item = entries.first(where: { ids.contains($0.id) })?.item {
                        model.playNow(item)
                    }
                }
                .onDeleteCommand {
                    remove(entries.filter { model.entrySelection.contains($0.id) })
                }
            }
        }
        .dropDestination(for: CatalogueDrag.self) { payloads, _ in
            let ids = payloads.flatMap { payload -> [UUID] in
                if case .media(let ids) = payload { return ids }
                return []
            }
            guard !ids.isEmpty else { return false }
            model.store.add(model.items(withIDs: ids), to: playlist)
            return true
        }
        .accessibilityIdentifier("playlist-detail")
    }

    private func remove(_ entries: [PlaylistEntry]) {
        model.entrySelection.subtract(entries.map(\.id))
        model.store.remove(entries, from: playlist)
    }
}
