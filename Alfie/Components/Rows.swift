import AppKit
import MediaCatalogueKit
import SwiftUI

/// One item in the Library list (page 5): kind icon, swapped for Play on hover or selection; title and tag
/// subtitle; Added At; duration; Add to queue and ⋯ on hover or selection.
struct MediaListRow: View {
    let title: String
    let kind: MediaKind
    let tags: [SubtitleTag]
    var tagLimit = 3
    let dateAdded: Date
    let duration: TimeInterval
    var isSelected = false
    /// Identifiers: `row-<key>`, `row-play-<key>`, `row-queue-<key>`, `row-more-<key>`, `row-subtitle-<key>`.
    var key: String
    var onSelect: () -> Void = {}
    var onOpen: () -> Void = {}
    var onPlay: () -> Void = {}
    var onAddToQueue: () -> Void = {}
    var menuItems: () -> [MenuItem] = { [] }
    var onTag: ((SubtitleTag) -> Void)?

    @State private var isHovered = false
    /// A menu from the row's ⋯ or a right-click is showing: the row keeps its hover look.
    @State private var isMenuOpen = false
    @Environment(\.forcedInteractionState) private var forced

    var body: some View {
        let state = forced ?? InteractionState(isHovered: isHovered || isMenuOpen, isSelected: isSelected)
        let active = state.isHovered || state.isSelected
        HStack(spacing: Spacing.md) {
            Group {
                if active {
                    IconButton(.play, label: "Play", size: .small, action: onPlay)
                        .accessibilityIdentifier("row-play-\(key)")
                } else {
                    IconView(kind == .video ? .film : .audioLines, size: .small)
                        .foregroundStyle(Theme.textMuted)
                }
            }
            .frame(width: Metrics.listKindColumnWidth)

            VStack(alignment: .leading, spacing: Spacing.xxs) {
                Text(title)
                    .textStyle(.body)
                    .foregroundStyle(Theme.text)
                    .lineLimit(1)
                    .truncationMode(.middle)
                TagSubtitle(tags: tags, limit: tagLimit, onTag: onTag, identifier: "row-subtitle-\(key)")
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Text(dateAdded.formatted(Date.ISO8601FormatStyle(timeZone: .current).year().month().day()))
                .frame(width: Metrics.listAddedAtWidth, alignment: .leading)
            Text(DurationFormatter.string(from: duration))
                .frame(width: Metrics.listDurationWidth, alignment: .trailing)

            HStack(spacing: Spacing.xs) {
                IconButton(.listPlus, label: "Add to queue", size: .small, action: onAddToQueue)
                    .accessibilityIdentifier("row-queue-\(key)")
                MenuButton(items: menuItems)
                    .accessibilityIdentifier("row-more-\(key)")
            }
            .frame(width: Metrics.listActionsWidth, alignment: .trailing)
            .opacity(active ? 1 : 0)
            .allowsHitTesting(active)
        }
        .unforcedInteractionState()
        .font(FontFace.regular.monospacedDigitFont(size: TextStyle.caption.size))
        .foregroundStyle(Theme.textMuted)
        .padding(.horizontal, Spacing.sm)
        .frame(height: Metrics.listRowHeight)
        .contentShape(Rectangle())
        // A click selects at once; the second click of a double-click opens instead (selecting again would
        // deselect the row). One plain tap, so the row's buttons take their own clicks and the row never sees
        // them; a simultaneous gesture would select the row under every button.
        .onTapGesture {
            if (NSApp.currentEvent?.clickCount ?? 1) >= 2 { onOpen() } else { onSelect() }
        }
        .interactiveBackground(.row, state: state, in: RoundedRectangle(cornerRadius: Radius.row))
        .trackingHover($isHovered)
        .customContextMenu(menuItems)
        .tracksMenuOpen($isMenuOpen)
        .accessibilityElement(children: .contain)
        // The title and the subtitle as shown ("Bravo, Chill, +1"), as on a card.
        .accessibilityLabel(tags.isEmpty ? title : "\(title), \(SubtitleText.summary(tags.map(\.name), limit: tagLimit))")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("row-\(key)")
    }
}

/// The header above a `MediaListRow` list (page 12): Title, Added At, and a clock for duration.
struct ColumnHeader: View {
    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: Spacing.md) {
                Color.clear.frame(width: Metrics.listKindColumnWidth, height: 1)
                Text("Title").frame(maxWidth: .infinity, alignment: .leading)
                Text("Added At").frame(width: Metrics.listAddedAtWidth, alignment: .leading)
                IconView(.clock, size: .xsmall)
                    .accessibilityLabel("Duration")
                    .frame(width: Metrics.listDurationWidth, alignment: .trailing)
                Color.clear.frame(width: Metrics.listActionsWidth, height: 1)
            }
            .textStyle(.caption)
            .foregroundStyle(Theme.textMuted)
            .padding(.horizontal, Spacing.sm)
            .padding(.vertical, Spacing.sm)
            Rectangle().fill(Theme.surface).frame(height: Metrics.divider)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("column-header")
    }
}

/// One item in the Queue panel (page 6): thumbnail with Play on hover; title and subtitle; Play next and
/// Remove from queue on hover (Play next is left out on the current item). The current item's title is
/// semibold (not in the design; proposed). A right-click opens `menuItems`.
struct QueueRow: View {
    let title: String
    let kind: MediaKind
    let image: NSImage?
    let tags: [SubtitleTag]
    var tagLimit = 3
    var isCurrent = false
    /// Identifiers: `queue-row-<key>`, `queue-play-<key>`, `queue-next-<key>`, `queue-remove-<key>`.
    var key: String
    var onPlay: () -> Void = {}
    var onPlayNext: () -> Void = {}
    var onRemove: () -> Void = {}
    var onTag: ((SubtitleTag) -> Void)?
    var showsPlayNext = true
    var menuItems: () -> [MenuItem] = { [] }

    @State private var isHovered = false
    /// The row's right-click menu is showing: the row keeps its hover look.
    @State private var isMenuOpen = false
    @Environment(\.forcedInteractionState) private var forced

    var body: some View {
        let state = forced ?? InteractionState(isHovered: isHovered || isMenuOpen)
        HStack(spacing: Spacing.md) {
            ThumbnailView(image: image, kind: kind)
                .frame(width: Metrics.queueThumbnailWidth)
                .overlay {
                    if state.isHovered {
                        IconButton(.play, label: "Play", size: .medium,
                                   style: image == nil ? .bare(ThumbnailView.bareIconColor(hasImage: false)) : .overlay,
                                   action: onPlay)
                            .accessibilityIdentifier("queue-play-\(key)")
                    }
                }
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                Text(title)
                    .font(isCurrent ? FontFace.semibold.font(size: TextStyle.body.size) : TextStyle.body.font)
                    .foregroundStyle(Theme.text)
                    .lineLimit(1)
                    .truncationMode(.middle)
                TagSubtitle(tags: tags, limit: tagLimit, onTag: onTag, identifier: "queue-subtitle-\(key)")
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: Spacing.xs) {
                if showsPlayNext {
                    IconButton(.listStart, label: "Play next", size: .small, action: onPlayNext)
                        .accessibilityIdentifier("queue-next-\(key)")
                }
                IconButton(.listMinus, label: "Remove from queue", size: .small, action: onRemove)
                    .accessibilityIdentifier("queue-remove-\(key)")
            }
            .opacity(state.isHovered ? 1 : 0)
            .allowsHitTesting(state.isHovered)
        }
        .unforcedInteractionState()
        .padding(Spacing.xs)
        .contentShape(Rectangle())
        .interactiveBackground(.row, state: state, in: RoundedRectangle(cornerRadius: Radius.thumbnail))
        .trackingHover($isHovered)
        .customContextMenu(menuItems)
        .tracksMenuOpen($isMenuOpen)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(isCurrent ? "\(title), playing" : title)
        // The hover buttons are not drawn until the pointer is over the row; VoiceOver reaches them here.
        .accessibilityAction(named: "Play", onPlay)
        .accessibilityAction(named: "Play next", onPlayNext)
        .accessibilityAction(named: "Remove from queue", onRemove)
        .accessibilityIdentifier("queue-row-\(key)")
    }
}

/// One tag on the Tags page (page 10): its item count, name, and on hover Add to queue and ⋯.
struct TagRow: View {
    let name: String
    let count: Int
    /// Identifiers: `tag-row-<key>`, `tag-row-queue-<key>`, `tag-row-more-<key>`.
    var key: String
    var onOpen: () -> Void = {}
    var onAddToQueue: () -> Void = {}
    var menuItems: () -> [MenuItem] = { [] }

    @State private var isHovered = false
    /// A menu from the row's ⋯ or a right-click is showing: the row keeps its hover look.
    @State private var isMenuOpen = false
    @Environment(\.forcedInteractionState) private var forced

    var body: some View {
        let state = forced ?? InteractionState(isHovered: isHovered || isMenuOpen)
        HStack(spacing: Spacing.sm) {
            Text("\(count)")
                .font(FontFace.regular.monospacedDigitFont(size: TextStyle.caption.size))
                .foregroundStyle(Theme.textMuted)
                .frame(width: Metrics.tagCountWidth, alignment: .leading)
            Text(name)
                .textStyle(.body)
                .foregroundStyle(Theme.text)
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: Spacing.xxs) {
                IconButton(.listPlus, label: "Add to queue", size: .small, action: onAddToQueue)
                    .accessibilityIdentifier("tag-row-queue-\(key)")
                MenuButton(items: menuItems)
                    .accessibilityIdentifier("tag-row-more-\(key)")
            }
            .opacity(state.isHovered ? 1 : 0)
            .allowsHitTesting(state.isHovered)
        }
        .unforcedInteractionState()
        .padding(.horizontal, Spacing.sm)
        .frame(height: Metrics.tagRowHeight)
        .contentShape(Rectangle())
        .onTapGesture(perform: onOpen)
        .interactiveBackground(.row, state: state, in: RoundedRectangle(cornerRadius: Radius.row))
        .trackingHover($isHovered)
        .customContextMenu(menuItems)
        .tracksMenuOpen($isMenuOpen)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(name), \(count) items")
        .accessibilityIdentifier("tag-row-\(key)")
    }
}

/// A search suggestion (page 11): a tag, or a file with its tag summary as plain text (A22).
struct SuggestionRow: View {
    enum Kind {
        case tag
        case file(MediaKind, tagSummary: String)
    }

    let title: String
    let kind: Kind
    var isHighlighted = false
    /// Identifier `suggestion-<key>`.
    var key: String
    /// When set, the owner tracks the pointer and draws it through `isHighlighted`, so the pointer and the
    /// arrow keys share one highlight.
    var onHover: ((Bool) -> Void)?
    let action: () -> Void

    @State private var isHovered = false
    @Environment(\.forcedInteractionState) private var forced

    var body: some View {
        let highlighted = forced?.isHovered ?? (isHighlighted || (onHover == nil && isHovered))
        Button(action: action) {
            HStack(spacing: Spacing.md) {
                IconView(icon, size: .medium).foregroundStyle(Theme.textMuted)
                Text(title)
                    .textStyle(.body)
                    .foregroundStyle(Theme.text)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if case .file(_, let summary) = kind {
                    Text(summary)
                        .textStyle(.caption)
                        .foregroundStyle(Theme.textMuted)
                        .lineLimit(1)
                }
            }
            .padding(.horizontal, Spacing.md)
            .frame(height: Metrics.suggestionRowHeight)
            .contentShape(Rectangle())
            .background {
                RoundedRectangle(cornerRadius: Radius.row).fill(highlighted ? Theme.surfaceStrong : .clear)
            }
        }
        .buttonStyle(.plain)
        .onHover { inside in
            isHovered = inside
            onHover?(inside)
        }
        .accessibilityLabel(title)
        .accessibilityIdentifier("suggestion-\(key)")
    }

    private var icon: Icon {
        switch kind {
        case .tag: return .tag
        case .file(let kind, _): return kind == .video ? .film : .audioLines
        }
    }
}
