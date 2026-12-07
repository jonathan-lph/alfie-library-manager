import MediaCatalogueKit
import SwiftUI

/// The Queue panel (D6): a header with Clear (D15) and the collapse button, then the queue. Rebuilt in M11.
struct QueuePanel: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let count = model.queue.count
        VStack(spacing: 0) {
            PanelHeader(title: "Queue", subtitle: "\(count) \(count == 1 ? "item" : "items")",
                        close: model.toggleQueue) {
                PillButton(icon: .trash2, label: "Clear") {
                    model.entrySelection = []
                    model.queue.clear()
                }
                .disabled(model.queue.entries.isEmpty)
                .accessibilityIdentifier("queue-clear")
            }
            QueuePage()
                .frame(maxHeight: .infinity)
        }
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
                EntryList(
                    entries: entries,
                    selection: $model.entrySelection,
                    alternatesRowBackgrounds: true,
                    removeTitle: "Remove from Queue",
                    move: { model.queue.move(fromOffsets: $0, toOffset: $1) },
                    remove: { model.queue.remove(entries: $0) },
                    activate: { model.jump(to: $0) },
                    extraActions: { _ in EmptyView() }
                ) { _, item in
                    QueueListRow(item: item, isCurrent: item.id == currentID)
                        .accessibilityIdentifier("queue-row-\(item.title)")
                }
            }
        }
        .dropDestination(for: CatalogueDrag.self) { payloads, _ in
            model.addToQueue(payloads)
        }
        .accessibilityIdentifier("queue-list")
    }
}

struct QueueListRow: View {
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
