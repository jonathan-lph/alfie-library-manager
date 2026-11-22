import MediaCatalogueKit
import SwiftUI

// MARK: - Shared pieces

/// A side panel's title row with a close button.
struct PanelHeader<Actions: View>: View {
    let title: String
    let subtitle: String
    let close: () -> Void
    @ViewBuilder var actions: Actions

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.headline)
                    .lineLimit(1)
                    .accessibilityIdentifier("panel-title")
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            actions
            Button(action: close) {
                Image(systemName: "xmark")
            }
            .buttonStyle(.borderless)
            .help("Close")
            .accessibilityLabel("Close")
            .accessibilityIdentifier("panel-close")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }
}

/// A card on the Tags or Playlists page: title, a count line, and an optional trailing control.
/// A click opens it in the side panel; the open card is outlined.
struct PageCard<Trailing: View>: View {
    let title: String
    let subtitle: String
    let isOpen: Bool
    var isTargeted = false
    let open: () -> Void
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.headline)
                    .lineLimit(1)
                Text(subtitle)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
            trailing
        }
        .padding(14)
        .frame(maxWidth: .infinity, minHeight: 72, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 10).fill(
                isTargeted || isOpen ? AnyShapeStyle(Color.accentColor.opacity(0.15)) : AnyShapeStyle(.quinary)
            )
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10).strokeBorder(isOpen ? Color.accentColor : .clear, lineWidth: 2)
        )
        .contentShape(RoundedRectangle(cornerRadius: 10))
        .onTapGesture(perform: open)
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(isOpen ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction(.default, open)
    }
}

/// The adaptive grid both card pages use.
private struct CardGrid<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        ScrollView {
            // Fixed-width cards: a narrower page shows fewer columns instead of resizing the cards.
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 240, maximum: 240), spacing: 14)],
                      alignment: .leading, spacing: 14) {
                content
            }
            .padding(20)
        }
    }
}

/// A trash button for a panel row, visible while the row is hovered.
private struct RowTrashButton: View {
    let isVisible: Bool
    let label: String
    let identifier: String
    let action: () -> Void

    var body: some View {
        // Always present, so VoiceOver can reach it (list cells do not pick up buttons added later), but drawn
        // only while the row is hovered. A pointer on the button is on the row, so it is never clicked unseen.
        Button(action: action) {
            Image(systemName: "trash")
                .foregroundStyle(isVisible ? AnyShapeStyle(.secondary) : AnyShapeStyle(.clear))
        }
        .buttonStyle(.borderless)
        .help(label)
        .accessibilityLabel(label)
        .accessibilityIdentifier(identifier)
    }
}

// MARK: - Tags page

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
                    Button("New Category…") { model.prompt(.newCategory) }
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
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    model.prompt(.newCategory)
                } label: {
                    Label("New Category", systemImage: "folder.badge.plus")
                }
                .help("New Category")
                .accessibilityIdentifier("tags-new-category")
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
                Button("Rename…") { model.prompt(.renameCategory(category.id), initialText: category.name) }
                Picker("Colour", selection: Binding(
                    get: { category.color },
                    set: { model.store.setColor($0, for: category) }
                )) {
                    ForEach(TagColor.allCases.filter { $0 != .gray }, id: \.self) { color in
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
                ForEach(TagColor.allCases.filter { $0 != .gray }, id: \.self) { color in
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

// MARK: - Playlists page

/// Saved playlists as cards (the queue is not listed). A click opens the playlist's items in the side panel.
struct PlaylistsPage: View {
    @Environment(AppModel.self) private var model
    let playlists: [Playlist]

    var body: some View {
        Group {
            if playlists.isEmpty {
                ContentUnavailableView {
                    Label("No Playlists", systemImage: "music.note.list")
                } description: {
                    Text("Save the queue as a playlist from the Queue page, or create an empty one.")
                } actions: {
                    Button("New Playlist…") { model.prompt(.newPlaylist(adding: [])) }
                }
            } else {
                CardGrid {
                    ForEach(playlists) { playlist in
                        PlaylistCard(playlist: playlist)
                    }
                }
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
                .help("New Playlist")
                .accessibilityIdentifier("playlists-new")
            }
        }
    }
}

private struct PlaylistCard: View {
    @Environment(AppModel.self) private var model
    let playlist: Playlist
    @State private var isTargeted = false

    var body: some View {
        let count = playlist.entries.count
        PageCard(
            title: playlist.name,
            subtitle: "\(count) \(count == 1 ? "item" : "items") · \(DurationFormatter.string(from: playlist.totalDuration))",
            isOpen: model.openPlaylistID == playlist.id,
            isTargeted: isTargeted,
            open: { model.togglePlaylist(playlist) }
        ) {
            Button { model.addToQueue(playlist) } label: {
                Image(systemName: "text.badge.plus")
            }
            .buttonStyle(.borderless)
            .disabled(count == 0)
            .help("Add to Queue")
            .accessibilityLabel("Add \(playlist.name) to Queue")
            .accessibilityIdentifier("playlist-add-\(playlist.name)")
        }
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
            Button("Add to Queue") { model.addToQueue(playlist) }
                .disabled(count == 0)
            Divider()
            Button("Rename…") { model.prompt(.renamePlaylist(playlist.id), initialText: playlist.name) }
            Button("Delete Playlist", role: .destructive) { model.delete(playlist) }
        }
        .accessibilityIdentifier("playlist-\(playlist.name)")
    }
}

/// A saved playlist's items: drag to reorder, trash to remove, double-click to play now.
struct PlaylistItemsPanel: View {
    @Environment(AppModel.self) private var model
    let playlist: Playlist

    var body: some View {
        @Bindable var model = model
        let entries = playlist.orderedEntries
        let count = entries.count

        VStack(spacing: 0) {
            PanelHeader(
                title: playlist.name,
                subtitle: "\(count) \(count == 1 ? "item" : "items") · \(DurationFormatter.string(from: playlist.totalDuration))",
                close: { model.openPlaylistID = nil }
            ) {
                Menu {
                    Button("Add to Queue") { model.addToQueue(playlist) }
                        .disabled(entries.isEmpty)
                    Button("Rename…") { model.prompt(.renamePlaylist(playlist.id), initialText: playlist.name) }
                    Divider()
                    Button("Delete Playlist", role: .destructive) { model.delete(playlist) }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .accessibilityLabel("\(playlist.name) actions")
                .accessibilityIdentifier("panel-playlist-menu")
            }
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
                            PlaylistItemRow(item: item) { remove([entry]) }
                                .tag(entry.id)
                        }
                    }
                    .onMove { offsets, destination in
                        model.store.moveEntries(in: playlist, fromOffsets: offsets, toOffset: destination)
                    }
                }
                .listStyle(.inset)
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
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("playlist-detail")
    }

    private func remove(_ entries: [PlaylistEntry]) {
        model.entrySelection.subtract(entries.map(\.id))
        model.store.remove(entries, from: playlist)
    }
}

private struct PlaylistItemRow: View {
    @Environment(AppModel.self) private var model
    let item: MediaItem
    let remove: () -> Void

    @State private var isHovering = false

    var body: some View {
        HStack(spacing: 8) {
            Thumbnail(item: item)
                .frame(width: 48)
            MediaTitleLabel(item: item)
            Spacer(minLength: 4)
            Text(DurationFormatter.string(from: item.duration))
                .font(.callout)
                .monospacedDigit()
                .foregroundStyle(.secondary)
            RowTrashButton(isVisible: isHovering, label: "Remove \(item.title)", identifier: "panel-remove-\(item.title)",
                           action: remove)
        }
        .padding(.vertical, 2)
        .onHover { isHovering = $0 }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("panel-item-\(item.title)")
    }
}
