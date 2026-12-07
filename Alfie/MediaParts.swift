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
