import MediaCatalogueKit
import SwiftUI

/// Context-menu actions for media in the Library.
struct MediaMenu: View {
    @Environment(AppModel.self) private var model
    let items: [MediaItem]

    var body: some View {
        if let first = items.first {
            Button("Play Now") { model.playNow(first) }
        }
        Button("Add to Queue") { model.addToQueue(items) }
        Divider()
        Button("Show in Finder") { model.showInFinder(items) }
        Divider()
        Button("Remove from Catalogue", role: .destructive) { model.delete(items) }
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

/// A group's heading in the grouped Library (grid and list): the title, and while the pointer is on it an
/// Add to queue button that queues the group's items in the order shown.
struct GroupHeading: View {
    @Environment(AppModel.self) private var model
    let title: String
    let itemIDs: [UUID]
    @State private var isHovered = false

    var body: some View {
        SectionHeading(title: title) {
            IconButton(.listPlus, label: "Add group to queue", size: .small, action: addToQueue)
                .opacity(isHovered ? 1 : 0)
                .allowsHitTesting(isHovered)
                .accessibilityIdentifier("group-queue-\(title)")
        }
        .contentShape(Rectangle())
        .trackingHover($isHovered)
        .accessibilityElement(children: .contain)
        // The button is drawn only on hover; VoiceOver reaches it here.
        .accessibilityAction(named: "Add group to queue", addToQueue)
        .accessibilityIdentifier("group-\(title)")
    }

    private func addToQueue() {
        model.addToQueue(model.items(withIDs: itemIDs))
    }
}
