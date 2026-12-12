import MediaCatalogueKit
import SwiftData
import SwiftUI

struct QueuePanel: View {
    @Environment(AppModel.self) private var model
    @AppStorage(LibraryTagLimit.storageKey, store: AppearanceMode.store) private var tagLimit = LibraryTagLimit.defaultValue
    @Query(filter: #Predicate<TagCategory> { $0.isFeatured }) private var featured: [TagCategory]
    @State private var isTargeted = false
    @State private var isHeaderHovered = false
    @State private var showsPlayed = false

    var body: some View {
        let items = playOrder
        VStack(alignment: .leading, spacing: Spacing.md) {
            header(isEmpty: items.isEmpty)
                .padding(.horizontal, Spacing.xl)
            if items.isEmpty {
                empty
            } else {
                list(items)
            }
        }
        // The same insets as the pages.
        .padding(.top, Spacing.lg)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(isTargeted ? Theme.surface.opacity(0.5) : .clear)
        .contentShape(Rectangle())
        .dropDestination(for: CatalogueDrag.self) { payloads, _ in
            model.dropOnQueue(payloads, before: nil)
        } isTargeted: { isTargeted = $0 }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("queue-list")
    }

    private func header(isEmpty: Bool) -> some View {
        HStack(alignment: .center, spacing: Spacing.md) {
            Text("Queue")
                .textStyle(.title)
                .foregroundStyle(Theme.text)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("panel-title")
            // Only while the pointer is on the header (like a heading's hover buttons); VoiceOver reaches it
            // through the header's action.
            IconButton(.listX, label: "Clear queue", size: .medium) { model.queue.clear() }
                .disabled(isEmpty)
                .opacity(isHeaderHovered ? 1 : 0)
                .allowsHitTesting(isHeaderHovered)
                .accessibilityIdentifier("queue-clear")
            Spacer(minLength: Spacing.sm)
            IconButton(.panelRightClose, label: "Close Panel", size: .medium) { model.toggleQueue() }
                .accessibilityIdentifier("panel-close")
        }
        .contentShape(Rectangle())
        .trackingHover($isHeaderHovered)
        .accessibilityElement(children: .contain)
        .accessibilityAction(named: "Clear queue") { if !isEmpty { model.queue.clear() } }
        .accessibilityIdentifier("queue-header")
    }

    private var empty: some View {
        EmptyState(icon: .listVideo, title: "Empty queue",
                   detail: "Add media from library to start.",
                   identifier: "queue-empty")
    }

    /// The queue as it plays: its own order, or the shuffled one while shuffle is on.
    private var playOrder: [MediaItem] {
        let queued = model.queue.items
        guard model.playback.isShuffled else { return queued }
        let byID = Dictionary(queued.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return model.playback.playOrder.compactMap { byID[$0] }
    }

    private func list(_ items: [MediaItem]) -> some View {
        let currentIndex = model.queue.currentItemID.flatMap { id in items.firstIndex { $0.id == id } }
        let next = currentIndex.map { Array(items[($0 + 1)...]) } ?? items
        let played = currentIndex.map { Array(items[..<$0]) } ?? []
        return ScrollView {
            LazyVStack(alignment: .leading, spacing: Spacing.xs) {
                if !played.isEmpty {
                    playedToggle(count: played.count)
                    if showsPlayed {
                        ForEach(played) { row($0) }
                    }
                }
                if let currentIndex {
                    heading("Now playing", identifier: "queue-heading-now")
                    row(items[currentIndex], isCurrent: true)
                }
                if !next.isEmpty {
                    heading("Playing next", identifier: "queue-heading-next")
                    ForEach(next) { row($0) }
                }
            }
            // The rows' hover background reaches past the header's edge; their thumbnails line up with it.
            .padding(.horizontal, Spacing.xl - Spacing.xs)
            .padding(.bottom, Spacing.xl)
        }
        .scrollIndicators(.automatic)
    }

    /// "3 items played", folded by default; the caret at the right shows or hides them.
    private func playedToggle(count: Int) -> some View {
        HStack(spacing: Spacing.sm) {
            Text("\(count) \(count == 1 ? "item" : "items") played")
                .textStyle(.subheading)
                .foregroundStyle(Theme.textMuted)
                .frame(maxWidth: .infinity, alignment: .leading)
            IconButton(showsPlayed ? .chevronUp : .chevronDown,
                       label: showsPlayed ? "Hide Played" : "Show Played", size: .small) { showsPlayed.toggle() }
                .accessibilityIdentifier("queue-played-toggle")
        }
        .padding(.leading, Spacing.xs)
        .padding(.bottom, Spacing.xxs)
        .contentShape(Rectangle())
        .onTapGesture { showsPlayed.toggle() }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(count) \(count == 1 ? "item" : "items") played")
        .accessibilityAddTraits(.isHeader)
        .accessibilityIdentifier("queue-heading-played")
    }

    private func heading(_ title: String, identifier: String) -> some View {
        Text(title)
            .textStyle(.subheading)
            .foregroundStyle(Theme.text)
            .padding(.horizontal, Spacing.xs)
            .padding(.top, Spacing.md)
            .padding(.bottom, Spacing.xxs)
            .accessibilityAddTraits(.isHeader)
            .accessibilityIdentifier(identifier)
    }

    private func row(_ item: MediaItem, isCurrent: Bool = false) -> some View {
        QueueDropRow(item: item) {
            QueueRow(
                title: item.title, kind: item.kind,
                image: ThumbnailCache.shared.image(for: item),
                tags: SubtitleTags.tags(of: item, anyFeatured: !featured.isEmpty)
                    .map { SubtitleTag(id: $0.id, name: $0.name) },
                tagLimit: tagLimit, isCurrent: isCurrent, key: item.title,
                onPlay: { model.jump(to: item) },
                onPlayNext: { model.playback.playNext(item) },
                onRemove: { model.queue.remove(items: [item]) },
                onTag: { model.open(.tag($0.id)) },
                showsPlayNext: !isCurrent,
                menuItems: { model.queueMenu(for: item, isCurrent: isCurrent) }
            )
        }
    }
}

/// A queue row as a drop target: whatever is dropped on it goes before it, shown by a line along its top.
private struct QueueDropRow<Content: View>: View {
    @Environment(AppModel.self) private var model
    let item: MediaItem
    @ViewBuilder var content: Content
    @State private var isTargeted = false

    var body: some View {
        content
            .overlay(alignment: .top) {
                if isTargeted {
                    Rectangle().fill(Theme.text).frame(height: 2)
                        .offset(y: -Spacing.xs / 2 - 1)
                        .allowsHitTesting(false)
                }
            }
            .draggable(CatalogueDrag.media([item.id])) {
                Text(item.title)
                    .textStyle(.body)
                    .foregroundStyle(Theme.text)
                    .padding(.horizontal, Spacing.sm)
                    .frame(height: Metrics.tagRowHeight)
                    .background(Theme.surface, in: RoundedRectangle(cornerRadius: Radius.row))
            }
            .dropDestination(for: CatalogueDrag.self) { payloads, _ in
                model.dropOnQueue(payloads, before: item)
            } isTargeted: { isTargeted = $0 }
    }
}
