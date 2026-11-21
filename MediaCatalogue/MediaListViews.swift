import MediaCatalogueKit
import SwiftUI

/// The library: a sortable table of media.
struct MediaTableView: View {
    @Environment(AppModel.self) private var model
    let items: [MediaItem]
    let tags: [Tag]
    let playlists: [Playlist]

    @State private var sortOrder = [KeyPathComparator(\MediaItem.title, comparator: .localizedStandard)]

    var body: some View {
        @Bindable var model = model
        let sorted = items.sorted(using: sortOrder)

        Table(sorted, selection: $model.selection, sortOrder: $sortOrder) {
            TableColumn("Title", value: \.title, comparator: .localizedStandard) { item in
                MediaTitleLabel(item: item)
            }
            TableColumn("Tags") { item in
                TagChips(tags: item.sortedTags)
            }
            TableColumn("Duration", value: \.duration) { item in
                Text(DurationFormatter.string(from: item.duration))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
            .width(min: 60, ideal: 70, max: 90)
            TableColumn("Date Added", value: \.dateAdded) { item in
                Text(item.dateAdded, format: .dateTime.day().month().year())
                    .foregroundStyle(.secondary)
            }
            .width(min: 90, ideal: 110, max: 140)
        }
        .contextMenu(forSelectionType: UUID.self) { ids in
            let chosen = sorted.filter { ids.contains($0.id) }
            if !chosen.isEmpty {
                MediaMenu(items: chosen, tags: tags, playlists: playlists, play: {
                    model.playback.play(sorted, startAt: chosen.first)
                })
                Divider()
                Button("Remove from Catalogue", role: .destructive) { model.delete(chosen) }
            }
        } primaryAction: { ids in
            if let first = sorted.first(where: { ids.contains($0.id) }) {
                model.playback.play(sorted, startAt: first)
            }
        }
        .onDeleteCommand {
            model.delete(sorted.filter { model.selection.contains($0.id) })
        }
        .accessibilityIdentifier("media-table")
    }
}

/// A playlist: an ordered list that can be rearranged by dragging.
struct PlaylistDetailView: View {
    @Environment(AppModel.self) private var model
    let playlist: Playlist
    let tags: [Tag]
    let playlists: [Playlist]

    var body: some View {
        @Bindable var model = model
        let query = CatalogueQuery(searchText: model.searchText)
        let entries = playlist.orderedEntries.filter { entry in
            entry.item.map(query.matches) ?? false
        }
        let isFiltered = !model.searchText.isEmpty

        List(selection: $model.entrySelection) {
            ForEach(entries) { entry in
                if let item = entry.item {
                    HStack {
                        MediaTitleLabel(item: item)
                        Spacer()
                        TagChips(tags: item.sortedTags)
                        Text(DurationFormatter.string(from: item.duration))
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                            .frame(width: 60, alignment: .trailing)
                    }
                    .tag(entry.id)
                }
            }
            .onMove(perform: isFiltered ? nil : { offsets, destination in
                model.store.moveEntries(in: playlist, fromOffsets: offsets, toOffset: destination)
            })
        }
        .listStyle(.inset(alternatesRowBackgrounds: true))
        .contextMenu(forSelectionType: UUID.self) { ids in
            let chosen = entries.filter { ids.contains($0.id) }
            if !chosen.isEmpty {
                MediaMenu(items: chosen.compactMap(\.item), tags: tags, playlists: playlists, play: {
                    play(from: chosen.first)
                })
                Divider()
                Button("Remove from Playlist", role: .destructive) { remove(chosen) }
            }
        } primaryAction: { ids in
            play(from: entries.first { ids.contains($0.id) })
        }
        .onDeleteCommand {
            remove(entries.filter { model.entrySelection.contains($0.id) })
        }
        .accessibilityIdentifier("playlist-list")
    }

    private func play(from entry: PlaylistEntry?) {
        model.playback.play(playlist.orderedItems, startAt: entry?.item)
    }

    private func remove(_ entries: [PlaylistEntry]) {
        model.entrySelection.subtract(entries.map(\.id))
        model.store.remove(entries, from: playlist)
    }
}

/// Actions shared by the library and playlist context menus.
struct MediaMenu: View {
    @Environment(AppModel.self) private var model
    let items: [MediaItem]
    let tags: [Tag]
    let playlists: [Playlist]
    let play: () -> Void

    var body: some View {
        Button("Play", action: play)
        Divider()
        Menu("Tags") {
            ForEach(tags) { tag in
                Toggle(tag.name, isOn: TagAssignment.binding(for: tag, on: items, store: model.store))
            }
            if !tags.isEmpty { Divider() }
            Button("New Tag…") { model.prompt(.newTag(assignTo: items.map(\.id))) }
        }
        Menu("Add to Playlist") {
            ForEach(playlists) { playlist in
                Button(playlist.name) { model.store.add(items, to: playlist) }
            }
            if !playlists.isEmpty { Divider() }
            Button("New Playlist…") { model.prompt(.newPlaylist(adding: items.map(\.id))) }
        }
        Divider()
        Button("Show in Finder") { model.showInFinder(items) }
    }
}

enum TagAssignment {
    /// On when every item carries the tag; switching assigns or removes it for all of them.
    @MainActor
    static func binding(for tag: Tag, on items: [MediaItem], store: CatalogueStore) -> Binding<Bool> {
        Binding(
            get: { !items.isEmpty && items.allSatisfy { $0.tagIDs.contains(tag.id) } },
            set: { store.setTag(tag, assigned: $0, on: items) }
        )
    }
}

struct MediaTitleLabel: View {
    @Environment(AppModel.self) private var model
    let item: MediaItem

    var body: some View {
        let isCurrent = model.playback.currentItem?.id == item.id
        HStack(spacing: 6) {
            Image(systemName: isCurrent ? "speaker.wave.2.fill" : (item.kind == .video ? "film" : "music.note"))
                .foregroundStyle(isCurrent ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                .frame(width: 18)
                .accessibilityHidden(true)
            Text(item.title)
                .fontWeight(isCurrent ? .semibold : .regular)
                .lineLimit(1)
        }
    }
}

struct TagChips: View {
    let tags: [Tag]

    var body: some View {
        HStack(spacing: 4) {
            ForEach(tags) { tag in
                Text(tag.name)
                    .font(.caption)
                    .lineLimit(1)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 1)
                    .background(tag.color.color.opacity(0.22), in: Capsule())
                    .overlay(Capsule().strokeBorder(tag.color.color.opacity(0.5), lineWidth: 0.5))
            }
        }
    }
}

extension TagColor {
    /// System colours, so chips adapt to light and dark mode.
    var color: Color {
        switch self {
        case .red: return .red
        case .orange: return .orange
        case .yellow: return .yellow
        case .green: return .green
        case .mint: return .mint
        case .blue: return .blue
        case .purple: return .purple
        case .pink: return .pink
        case .gray: return .gray
        }
    }
}
