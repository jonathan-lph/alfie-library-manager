import AppKit
import MediaCatalogueKit
import SwiftUI

struct MediaCard: View {
    let title: String
    let kind: MediaKind
    let image: NSImage?
    let duration: TimeInterval
    let tags: [SubtitleTag]
    var tagLimit = 3
    var isSelected = false
    /// Identifiers are `card-<key>`, `card-thumb-<key>` (value "artwork", "placeholder", or "preview" while
    /// the hover preview shows),
    /// `card-title-<key>`, `card-play-<key>`, `card-queue-<key>`, `card-more-<key>`, `card-subtitle-<key>`.
    var key: String
    var onSelect: () -> Void = {}
    /// Double-click; `nil` leaves a click to select at once, with no wait for a second click.
    var onOpen: (() -> Void)?
    var onPlay: () -> Void = {}
    var onAddToQueue: () -> Void = {}
    var menuItems: () -> [MenuItem] = { [] }
    var onTag: ((SubtitleTag) -> Void)?
    /// The hover preview's frames; `nil` for audio, which has none.
    var previewFrames: (() -> AsyncStream<Data>)?

    @State private var isHovered = false
    /// A menu from the card's ⋯ or a right-click is showing: the card keeps its hover buttons.
    @State private var isMenuOpen = false
    /// The preview's frames so far, and the one showing; empty shows the poster frame.
    @State private var frames: [NSImage] = []
    @State private var frameIndex = 0
    @Environment(\.forcedInteractionState) private var forced

    var body: some View {
        let showsActions = forced?.isHovered ?? (isHovered || isMenuOpen)
        VStack(alignment: .leading, spacing: Spacing.sm) {
            // A click selects; with `onOpen`, a double-click also opens. The hover buttons sit above both.
            ThumbnailView(image: frames.isEmpty ? image : frames[frameIndex % frames.count], kind: kind, duration: duration)
                .task(id: isHovered) { await loadPreview() }
                .task(id: isHovered) { await stepPreview() }
                .contentShape(Rectangle())
                .cardClicks(onSelect: onSelect, onOpen: onOpen)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(title)
                .accessibilityValue(!frames.isEmpty ? "preview" : image == nil ? "placeholder" : "artwork")
                .accessibilityAddTraits(.isButton)
                .accessibilityAction { onSelect() }
                .accessibilityAction(named: "Play", onPlay)
                .accessibilityAction(named: "Add to queue", onAddToQueue)
                .accessibilityIdentifier("card-thumb-\(key)")
                .overlay {
                    if showsActions {
                        IconButton(.play, label: "Play", size: .medium, style: .overlay, action: onPlay)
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

            VStack(alignment: .leading, spacing: Spacing.xxs) {
                HStack(spacing: Spacing.xs) {
                    Text(title)
                        .textStyle(.body)
                        .foregroundStyle(Theme.text)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                        .cardClicks(onSelect: onSelect, onOpen: onOpen)
                        .accessibilityAddTraits(.isButton)
                        .accessibilityAction { onSelect() }
                        .accessibilityIdentifier("card-title-\(key)")
                    // Its room is kept, so nothing moves under the pointer: a stack, since an empty `Group` takes
                    // no frame. VoiceOver opens the menu with the card's "show menu" action.
                    ZStack {
                        if showsActions {
                            MenuButton(items: menuItems)
                                .accessibilityIdentifier("card-more-\(key)")
                        }
                    }
                    .frame(width: IconButtonSize.small.rawValue, height: IconButtonSize.small.rawValue)
                }
                TagSubtitle(tags: tags, limit: tagLimit, onTag: onTag, identifier: "card-subtitle-\(key)",
                            isInteractive: showsActions)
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
        .tracksMenuOpen($isMenuOpen)
        .accessibilityElement(children: .contain)
        // The title and the subtitle as shown ("Bravo, Chill, +1"), so VoiceOver reads the card as it looks.
        .accessibilityLabel(tags.isEmpty ? title : "\(title), \(SubtitleText.summary(tags.map(\.name), limit: tagLimit))")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("card-\(key)")
    }

    /// While hovered: wait a moment, then take the frames as they arrive. Leaving cancels this, which stops
    /// making frames and puts the poster frame back; the next hover starts again from the first frame.
    private func loadPreview() async {
        frames = []
        frameIndex = 0
        guard isHovered, let previewFrames else { return }
        try? await Task.sleep(for: PreviewFrames.startDelay)
        guard !Task.isCancelled else { return }
        for await data in previewFrames() {
            guard !Task.isCancelled else { return }
            if let image = NSImage(data: data) { frames.append(image) }
        }
    }

    /// While hovered: step through the frames there are so far, looping, silently.
    private func stepPreview() async {
        guard isHovered, previewFrames != nil else { return }
        while !Task.isCancelled {
            try? await Task.sleep(for: PreviewFrames.frameInterval)
            if !frames.isEmpty { frameIndex = (frameIndex + 1) % frames.count }
        }
    }
}

/// Compares what the card shows, not its closures, so `.equatable()` lets an unchanged card skip redrawing; see
/// `MediaListRow`'s conformance.
extension MediaCard: @MainActor Equatable {
    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.title == rhs.title && lhs.kind == rhs.kind && lhs.image === rhs.image && lhs.duration == rhs.duration
            && lhs.tags == rhs.tags && lhs.tagLimit == rhs.tagLimit && lhs.isSelected == rhs.isSelected
            && lhs.key == rhs.key && (lhs.onOpen == nil) == (rhs.onOpen == nil)
            && (lhs.onTag == nil) == (rhs.onTag == nil) && (lhs.previewFrames == nil) == (rhs.previewFrames == nil)
    }
}

private extension View {
    /// A click selects. With `onOpen`, a double-click also opens it (the first click still selects at once).
    @ViewBuilder
    func cardClicks(onSelect: @escaping () -> Void, onOpen: (() -> Void)?) -> some View {
        if let onOpen {
            onTapGesture(count: 2, perform: onOpen).simultaneousGesture(TapGesture().onEnded(onSelect))
        } else {
            onTapGesture(perform: onSelect)
        }
    }
}
