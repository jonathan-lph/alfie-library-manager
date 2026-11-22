import AppKit
import MediaCatalogueKit
import SwiftUI

/// Home in list mode: a sortable table. Click selects (opening the tag panel); each row's buttons play it
/// or add it to the queue.
struct MediaTableView: View {
    @Environment(AppModel.self) private var model
    let items: [MediaItem]

    @State private var sortOrder = [KeyPathComparator(\MediaItem.title, comparator: .localizedStandard)]

    var body: some View {
        @Bindable var model = model
        let sorted = items.sorted(using: sortOrder)

        Table(of: MediaItem.self, selection: $model.selection, sortOrder: $sortOrder) {
            TableColumn("") { item in
                RowActions(item: item)
            }
            .width(52)
            TableColumn("Title", value: \.title, comparator: .localizedStandard) { item in
                MediaTitleLabel(item: item)
                    .accessibilityIdentifier("row-\(item.title)")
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
        } rows: {
            ForEach(sorted) { item in
                TableRow(item)
                    .draggable(CatalogueDrag.media(model.dragIDs(for: item)))
            }
        }
        .contextMenu(forSelectionType: UUID.self) { ids in
            let chosen = sorted.filter { ids.contains($0.id) }
            if !chosen.isEmpty {
                MediaMenu(items: chosen)
            }
        }
        .onDeleteCommand {
            model.delete(sorted.filter { model.selection.contains($0.id) })
        }
        .onChange(of: model.selection) { _, selection in
            if !selection.isEmpty { model.showTagPanel = true }
        }
        .accessibilityIdentifier("media-table")
    }
}

/// Play and Add to Queue for one table row.
private struct RowActions: View {
    @Environment(AppModel.self) private var model
    let item: MediaItem

    var body: some View {
        let isQueued = model.queue.contains(itemID: item.id)
        HStack(spacing: 6) {
            Button { model.playNow(item) } label: {
                Image(systemName: "play.fill")
            }
            .help("Play")
            .accessibilityLabel("Play \(item.title)")
            .accessibilityIdentifier("play-\(item.title)")
            Button { model.addToQueue([item]) } label: {
                Image(systemName: isQueued ? "checkmark" : "plus")
            }
            .disabled(isQueued)
            .help(isQueued ? "In Queue" : "Add to Queue")
            .accessibilityLabel(isQueued ? "\(item.title) is in the queue" : "Add \(item.title) to Queue")
            .accessibilityIdentifier("enqueue-\(item.title)")
        }
        .buttonStyle(.borderless)
        .foregroundStyle(.secondary)
    }
}

/// The queue: reorder by dragging, remove, double-click to jump.
struct QueuePage: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        let entries = model.queue.entries
        let currentID = model.playback.currentItem?.id

        Group {
            if entries.isEmpty {
                ContentUnavailableView(
                    "The Queue Is Empty",
                    systemImage: "list.bullet.below.rectangle",
                    description: Text("Add a tag or media to start a queue.")
                )
            } else {
                List(selection: $model.entrySelection) {
                    ForEach(entries) { entry in
                        if let item = entry.item {
                            QueueRow(item: item, isCurrent: item.id == currentID)
                                .tag(entry.id)
                                .accessibilityIdentifier("queue-row-\(item.title)")
                        }
                    }
                    .onMove { offsets, destination in
                        model.queue.move(fromOffsets: offsets, toOffset: destination)
                    }
                }
                .listStyle(.inset(alternatesRowBackgrounds: true))
                .contextMenu(forSelectionType: UUID.self) { ids in
                    let chosen = entries.filter { ids.contains($0.id) }
                    if let first = chosen.first?.item {
                        Button("Play Now") { model.jump(to: first) }
                        Divider()
                        Button("Remove from Queue", role: .destructive) { remove(chosen) }
                    }
                } primaryAction: { ids in
                    if let item = entries.first(where: { ids.contains($0.id) })?.item {
                        model.jump(to: item)
                    }
                }
                .onDeleteCommand {
                    remove(entries.filter { model.entrySelection.contains($0.id) })
                }
            }
        }
        .dropDestination(for: CatalogueDrag.self) { payloads, _ in
            model.addToQueue(payloads)
        }
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                Button {
                    model.prompt(.saveQueue)
                } label: {
                    Label("Save as Playlist…", systemImage: "square.and.arrow.down")
                }
                .disabled(entries.isEmpty)
                .accessibilityIdentifier("queue-save")

                Button {
                    model.entrySelection = []
                    model.queue.clear()
                } label: {
                    Label("Clear", systemImage: "trash")
                }
                .disabled(entries.isEmpty)
                .accessibilityIdentifier("queue-clear")
            }
        }
        .accessibilityIdentifier("queue-list")
    }

    private func remove(_ entries: [PlaylistEntry]) {
        model.entrySelection.subtract(entries.map(\.id))
        model.queue.remove(entries: entries)
    }
}

struct QueueRow: View {
    let item: MediaItem
    let isCurrent: Bool

    var body: some View {
        HStack(spacing: 10) {
            Thumbnail(item: item)
                .frame(width: 64, height: 36)
            MediaTitleLabel(item: item)
            Spacer()
            TagChips(tags: item.sortedTags)
            Text(DurationFormatter.string(from: item.duration))
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .frame(width: 60, alignment: .trailing)
        }
        .padding(.vertical, 2)
        .listRowBackground(isCurrent ? Color.accentColor.opacity(0.15) : nil)
    }
}

/// Context-menu actions for media on Home.
struct MediaMenu: View {
    @Environment(AppModel.self) private var model
    let items: [MediaItem]

    var body: some View {
        if let first = items.first {
            Button("Play Now") { model.playNow(first) }
        }
        Button("Add to Queue") { model.addToQueue(items) }
        Menu("Add to Playlist") {
            ForEach(model.store.playlists()) { playlist in
                Button(playlist.name) {
                    let result = model.store.add(items, to: playlist)
                    model.statusMessage = result.summary(listName: "“\(playlist.name)”")
                }
            }
            Divider()
            Button("New Playlist…") { model.prompt(.newPlaylist(adding: items.map(\.id))) }
        }
        Divider()
        Button("Show in Finder") { model.showInFinder(items) }
        Divider()
        Button("Remove from Catalogue", role: .destructive) { model.delete(items) }
    }
}

/// Poster frame or artwork, else a placeholder for the kind. 16:9, rounded.
struct Thumbnail: View {
    let item: MediaItem

    var body: some View {
        ZStack {
            Rectangle().fill(.quaternary)
            if let data = item.thumbnail, let image = NSImage(data: data) {
                Image(nsImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
            } else {
                Image(systemName: item.kind == .video ? "film" : "music.note")
                    .font(.title2)
                    .foregroundStyle(.secondary)
            }
        }
        .aspectRatio(16 / 9, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: 6))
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

extension TagColor {
    /// A filled circle in this colour for menus. Menus draw symbol images in one colour, so the swatch is a
    /// non-template image.
    @MainActor
    var swatch: NSImage {
        let size = NSSize(width: 12, height: 12)
        let image = NSImage(size: size, flipped: false) { rect in
            nsColor.setFill()
            NSBezierPath(ovalIn: rect.insetBy(dx: 0.5, dy: 0.5)).fill()
            return true
        }
        image.isTemplate = false
        return image
    }

    private var nsColor: NSColor {
        switch self {
        case .red: return .systemRed
        case .orange: return .systemOrange
        case .yellow: return .systemYellow
        case .green: return .systemGreen
        case .mint: return .systemMint
        case .blue: return .systemBlue
        case .purple: return .systemPurple
        case .pink: return .systemPink
        case .gray: return .systemGray
        }
    }
}

enum TagAssignment {
    enum State: String { case on, off, mixed }

    /// on: every item has the tag; off: none; mixed: some.
    @MainActor
    static func state(of tag: Tag, on items: [MediaItem]) -> State {
        let count = items.filter { $0.tagIDs.contains(tag.id) }.count
        if count == 0 || items.isEmpty { return .off }
        return count == items.count ? .on : .mixed
    }

    /// On when every item carries the tag; switching assigns or removes it for all of them.
    @MainActor
    static func binding(for tag: Tag, on items: [MediaItem], store: CatalogueStore) -> Binding<Bool> {
        Binding(
            get: { state(of: tag, on: items) == .on },
            set: { store.setTag(tag, assigned: $0, on: items) }
        )
    }
}
