import AppKit
import MediaCatalogueKit
import SwiftUI

/// Home in list mode: a sortable table. Click selects (opening the tag panel); each row's buttons play it
/// or add it to the queue. The sort is kept in the model, so it survives leaving Home and relaunching.
///
/// Cells read only `MediaRow` values, built by the caller, never the SwiftData models: a model read while
/// drawing is slow and can redraw the whole table. The body does not read the selection either, so a click
/// redraws the selection highlight and the tag panel, not the rows. `items` is used only to act on rows.
struct MediaTableView: View {
    @Environment(AppModel.self) private var model
    let rows: [MediaRow]
    let items: [MediaItem]
    @AppStorage(HomeTagLimit.storageKey, store: AppearanceMode.store) private var tagLimit = HomeTagLimit.defaultValue

    var body: some View {
        @Bindable var model = model
        let order = rows.map(\.id)
        let limit = tagLimit
        let sortOrder = Binding<[KeyPathComparator<MediaRow>]>(
            get: { [model.homeSort.comparator] },
            set: { newValue in
                if let first = newValue.first, let sort = HomeSort(first) { model.homeSort = sort }
            }
        )

        Table(of: MediaRow.self, selection: $model.selection, sortOrder: sortOrder) {
            TableColumn("") { row in
                RowActions(row: row, play: { act(on: [row.id]) { model.playNow($0[0]) } },
                           enqueue: { act(on: [row.id]) { model.addToQueue($0) } })
            }
            .width(52)
            TableColumn("Title", value: \.title, comparator: .localizedStandard) { row in
                MediaTitleLabel(title: row.title, kind: row.kind, isCurrent: row.isCurrent)
                    .accessibilityIdentifier("row-\(row.title)")
            }
            TableColumn("Tags") { row in
                LimitedTagChips(chips: row.chips, limit: limit)
            }
            TableColumn("Duration", value: \.duration) { row in
                Text(DurationFormatter.string(from: row.duration))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
            .width(min: 60, ideal: 70, max: 90)
            TableColumn("Date Created", value: \.sortableDateCreated) { row in
                if let date = row.dateCreated {
                    Text(date, format: .dateTime.day().month().year())
                        .foregroundStyle(.secondary)
                }
            }
            .width(min: 90, ideal: 110, max: 140)
            TableColumn("Date Added", value: \.dateAdded) { row in
                Text(row.dateAdded, format: .dateTime.day().month().year())
                    .foregroundStyle(.secondary)
            }
            .width(min: 90, ideal: 110, max: 140)
        } rows: {
            ForEach(rows) { row in
                // The payload is an autoclosure: the selection is read when a drag starts, not on every redraw.
                TableRow(row)
                    .draggable(CatalogueDrag.media(
                        MediaRow.dragIDs(for: row.id, selection: model.selection, order: order)
                    ))
            }
        }
        .contextMenu(forSelectionType: UUID.self) { ids in
            let chosen = chosenItems(ids, in: order)
            if !chosen.isEmpty {
                MediaMenu(items: chosen)
            }
        } primaryAction: { ids in
            // Double-click plays the row (the first one, if several are selected).
            act(on: ids) { model.playNow($0[0]) }
        }
        .onDeleteCommand {
            act(on: model.selection) { model.delete($0) }
        }
        .background(TagPanelFollowsSelection())
        .accessibilityIdentifier("media-table")
    }

    /// The items for `ids`, in list order.
    private func chosenItems(_ ids: Set<UUID>, in order: [UUID]) -> [MediaItem] {
        guard !ids.isEmpty else { return [] }
        let byID = Dictionary(items.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return order.filter(ids.contains).compactMap { byID[$0] }
    }

    private func act(on ids: Set<UUID>, _ action: ([MediaItem]) -> Void) {
        let chosen = chosenItems(ids, in: rows.map(\.id))
        if !chosen.isEmpty { action(chosen) }
    }
}

/// Selecting in the table opens the tag panel; clicking empty space clears the selection and closes it.
/// A view of its own, so that reading the selection here does not redraw the table's rows.
private struct TagPanelFollowsSelection: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Color.clear
            .onChange(of: model.selection) { _, selection in
                model.showTagPanel = !selection.isEmpty
            }
    }
}

/// Play and Add to Queue for one table row.
private struct RowActions: View {
    let row: MediaRow
    let play: () -> Void
    let enqueue: () -> Void

    var body: some View {
        HStack(spacing: 6) {
            Button(action: play) {
                Image(systemName: "play.fill")
            }
            .help("Play")
            .accessibilityLabel("Play \(row.title)")
            .accessibilityIdentifier("play-\(row.title)")
            Button(action: enqueue) {
                Image(systemName: row.isQueued ? "checkmark" : "plus")
            }
            .disabled(row.isQueued)
            .help(row.isQueued ? "In Queue" : "Add to Queue")
            .accessibilityLabel(row.isQueued ? "\(row.title) is in the queue" : "Add \(row.title) to Queue")
            .accessibilityIdentifier("enqueue-\(row.title)")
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
            MediaTitleLabel(title: item.title, kind: item.kind, isCurrent: isCurrent)
            Spacer()
            TagChips(chips: MediaRow.Chip.chips(for: item.tags))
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
            Button("New Playlist…") { model.names.prompt(.newPlaylist(adding: items.map(\.id))) }
        }
        Divider()
        Button("Show in Finder") { model.showInFinder(items) }
        Divider()
        Button("Remove from Catalogue", role: .destructive) { model.delete(items) }
    }
}

/// Poster frame or artwork, else a placeholder for the kind. 16:9, rounded. Video frames are fitted on black,
/// so a vertical (or 4:3) video shows whole with bars at the sides; artwork fills the frame.
struct Thumbnail: View {
    let item: MediaItem

    var body: some View {
        let image = ThumbnailCache.shared.image(for: item)
        ZStack {
            Rectangle().fill(image != nil && item.kind == .video ? AnyShapeStyle(.black) : AnyShapeStyle(.quaternary))
            if let image {
                Image(nsImage: image)
                    .resizable()
                    .aspectRatio(contentMode: item.kind == .video ? .fit : .fill)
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

/// Decoded thumbnails by item. Thumbnails live in external storage, so reading `item.thumbnail` loads a file
/// and decoding it costs more; without the cache every redraw of every visible card did both.
@MainActor
final class ThumbnailCache {
    static let shared = ThumbnailCache()

    private final class Entry {
        let image: NSImage?
        init(_ image: NSImage?) { self.image = image }
    }

    private let cache: NSCache<NSUUID, Entry> = {
        let cache = NSCache<NSUUID, Entry>()
        cache.countLimit = 1_000
        return cache
    }()

    func image(for item: MediaItem) -> NSImage? {
        let key = item.id as NSUUID
        if let entry = cache.object(forKey: key) { return entry.image }
        let image = item.thumbnail.flatMap(NSImage.init(data:))
        cache.setObject(Entry(image), forKey: key)
        return image
    }
}

struct MediaTitleLabel: View {
    let title: String
    let kind: MediaKind
    let isCurrent: Bool

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: isCurrent ? "speaker.wave.2.fill" : (kind == .video ? "film" : "music.note"))
                .foregroundStyle(isCurrent ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                .frame(width: 18)
                .accessibilityHidden(true)
            Text(title)
                .fontWeight(isCurrent ? .semibold : .regular)
                .lineLimit(1)
        }
    }
}

/// Up to `limit` chips (the Settings ▸ General limit; 0 for all), then "+N" for the rest (Home's list and
/// grid). The caller reads the limit once, rather than every row keeping its own `@AppStorage`.
struct LimitedTagChips: View {
    let chips: [MediaRow.Chip]
    let limit: Int

    var body: some View {
        let shown = limit > 0 ? limit : chips.count
        HStack(spacing: 4) {
            TagChips(chips: Array(chips.prefix(shown)))
            if chips.count > shown {
                Text("+\(chips.count - shown)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .help(chips.dropFirst(shown).map(\.name).joined(separator: ", "))
                    .accessibilityIdentifier("more-tags")
            }
        }
    }
}

struct TagChips: View {
    let chips: [MediaRow.Chip]

    var body: some View {
        HStack(spacing: 4) {
            ForEach(chips) { tag in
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
