import MediaCatalogueKit
import SwiftUI

/// An ordered list of playlist entries: the Queue page and a saved playlist's panel.
///
/// Drag to reorder, Delete or the context menu to remove, double-click (or Play Now) to activate. The
/// selection is entry IDs. The caller supplies the row, what activating does, and any menu items between
/// Play Now and the remove item.
struct EntryList<Row: View, ExtraActions: View>: View {
    let entries: [PlaylistEntry]
    @Binding var selection: Set<UUID>
    var alternatesRowBackgrounds = false
    /// "Remove from Queue", "Remove from Playlist".
    let removeTitle: String
    let move: (IndexSet, Int) -> Void
    let remove: ([PlaylistEntry]) -> Void
    let activate: (MediaItem) -> Void
    @ViewBuilder let extraActions: ([MediaItem]) -> ExtraActions
    @ViewBuilder let row: (PlaylistEntry, MediaItem) -> Row

    var body: some View {
        List(selection: $selection) {
            ForEach(entries) { entry in
                if let item = entry.item {
                    row(entry, item)
                        .tag(entry.id)
                }
            }
            .onMove(perform: move)
        }
        .listStyle(.inset(alternatesRowBackgrounds: alternatesRowBackgrounds))
        .contextMenu(forSelectionType: UUID.self) { ids in
            let chosen = entries.filter { ids.contains($0.id) }
            if let first = chosen.first?.item {
                Button("Play Now") { activate(first) }
                extraActions(chosen.compactMap(\.item))
                Divider()
                Button(removeTitle, role: .destructive) { removeAndDeselect(chosen) }
            }
        } primaryAction: { ids in
            if let item = entries.first(where: { ids.contains($0.id) })?.item {
                activate(item)
            }
        }
        .onDeleteCommand {
            removeAndDeselect(entries.filter { selection.contains($0.id) })
        }
    }

    /// Rows can call this too (a trash button), so removed entries leave the selection the same way.
    func removeAndDeselect(_ chosen: [PlaylistEntry]) {
        guard !chosen.isEmpty else { return }
        selection.subtract(chosen.map(\.id))
        remove(chosen)
    }
}
