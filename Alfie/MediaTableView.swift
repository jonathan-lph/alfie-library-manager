import MediaCatalogueKit
import SwiftUI

/// The Library in list mode: a sortable table. Click selects (opening the tag panel); each row's buttons play it
/// or add it to the queue. The sort is kept in the model, so it survives leaving the Library and relaunching.
///
/// Cells read only `MediaRow` values, built by the caller, never the SwiftData models: a model read while
/// drawing is slow and can redraw the whole table. The body does not read the selection either, so a click
/// redraws the selection highlight and the tag panel, not the rows. `items` is used only to act on rows.
struct MediaTableView: View {
    @Environment(AppModel.self) private var model
    let rows: [MediaRow]
    let items: [MediaItem]
    @AppStorage(LibraryTagLimit.storageKey, store: AppearanceMode.store) private var tagLimit = LibraryTagLimit.defaultValue

    var body: some View {
        @Bindable var model = model
        let order = rows.map(\.id)
        let limit = tagLimit
        let sortOrder = Binding<[KeyPathComparator<MediaRow>]>(
            get: { [model.librarySort.comparator] },
            set: { newValue in
                if let first = newValue.first, let sort = LibrarySort(first) { model.librarySort = sort }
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
                model.showsDetails = !selection.isEmpty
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
