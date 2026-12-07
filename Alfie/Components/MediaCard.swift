import AppKit
import MediaCatalogueKit
import SwiftUI

/// One item in the Library grid (page 4): thumbnail with duration; on hover, Play in the middle and Add to
/// queue in the corner; title with ⋯; the tag subtitle.
///
/// Selected is not in the design; proposed: the card sits on `surfaceStrong`, like a selected row.
struct MediaCard: View {
    let title: String
    let kind: MediaKind
    let image: NSImage?
    let duration: TimeInterval
    let tags: [SubtitleTag]
    var tagLimit = 3
    var isSelected = false
    /// Identifiers are `card-<key>`, `card-play-<key>`, `card-queue-<key>`, `card-more-<key>`,
    /// `card-subtitle-<key>`.
    var key: String
    var onSelect: () -> Void = {}
    var onOpen: () -> Void = {}
    var onPlay: () -> Void = {}
    var onAddToQueue: () -> Void = {}
    var menuItems: () -> [MenuItem] = { [] }
    var onTag: ((SubtitleTag) -> Void)?

    @State private var isHovered = false
    @Environment(\.forcedInteractionState) private var forced

    var body: some View {
        let showsActions = forced?.isHovered ?? isHovered
        VStack(alignment: .leading, spacing: Spacing.sm) {
            ThumbnailView(image: image, kind: kind, duration: duration)
                .overlay {
                    if showsActions {
                        IconButton(.play, label: "Play", size: .large, style: .overlay, action: onPlay)
                            .accessibilityIdentifier("card-play-\(key)")
                    }
                }
                .overlay(alignment: .topTrailing) {
                    if showsActions {
                        IconButton(.listPlus, label: "Add to queue", size: .medium, style: .overlay, action: onAddToQueue)
                            .padding(Spacing.sm)
                            .accessibilityIdentifier("card-queue-\(key)")
                    }
                }
                .contentShape(Rectangle())
                .onTapGesture(count: 2, perform: onOpen)
                .onTapGesture(perform: onSelect)

            VStack(alignment: .leading, spacing: Spacing.xxs) {
                HStack(spacing: Spacing.xs) {
                    Text(title)
                        .textStyle(.body)
                        .foregroundStyle(Theme.text)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                        .onTapGesture(count: 2, perform: onOpen)
                        .onTapGesture(perform: onSelect)
                    MenuButton(items: menuItems)
                        .accessibilityIdentifier("card-more-\(key)")
                }
                TagSubtitle(tags: tags, limit: tagLimit, onTag: onTag, identifier: "card-subtitle-\(key)")
            }
        }
        .unforcedInteractionState()
        .padding(Spacing.sm)
        .background {
            RoundedRectangle(cornerRadius: Radius.thumbnail + Spacing.sm)
                .fill((forced?.isSelected ?? isSelected) ? Theme.surfaceStrong : .clear)
        }
        .trackingHover($isHovered)
        .customContextMenu(menuItems)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(title)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("card-\(key)")
    }
}
