import MediaCatalogueKit
import SwiftUI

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
                    Button("New Playlist…") { model.names.prompt(.newPlaylist(adding: [])) }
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
            Button("Rename…") { model.names.prompt(.renamePlaylist(playlist.id), initialText: playlist.name) }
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
                    Button("Rename…") { model.names.prompt(.renamePlaylist(playlist.id), initialText: playlist.name) }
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
                EntryList(
                    entries: entries,
                    selection: $model.entrySelection,
                    removeTitle: "Remove from Playlist",
                    move: { model.store.moveEntries(in: playlist, fromOffsets: $0, toOffset: $1) },
                    remove: { model.store.remove($0, from: playlist) },
                    activate: { model.playNow($0) },
                    extraActions: { items in Button("Add to Queue") { model.addToQueue(items) } }
                ) { entry, item in
                    PlaylistItemRow(item: item) { remove([entry]) }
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

    /// The row's trash button; the same as removing from the list's menu.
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
            MediaTitleLabel(title: item.title, kind: item.kind, isCurrent: model.playback.currentItem?.id == item.id)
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
