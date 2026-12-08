import MediaCatalogueKit
import SwiftData
import SwiftUI

/// The Queue panel (D6, pages 6 and 14): the title with the Clear icon button beside it (D15, shown while the
/// header is hovered) and the close button; the
/// current item; "Playing next" with the items after it; then "Played" with those before it (not in the
/// design: the queue keeps them, so the panel shows them). Each row plays, moves to play next or leaves the
/// queue (A18). Dragging a row onto another puts it before that one; dropping below the rows puts it last.
/// Media and tags dropped on the panel join the queue the same way.
struct QueuePanel: View {
    @Environment(AppModel.self) private var model
    @AppStorage(LibraryTagLimit.storageKey, store: AppearanceMode.store) private var tagLimit = LibraryTagLimit.defaultValue
    /// Featured categories, if any: subtitles then show only their tags, as cards do.
    @Query(filter: #Predicate<TagCategory> { $0.isFeatured }) private var featured: [TagCategory]
    @State private var isTargeted = false
    /// The pointer is on the header: Clear shows.
    @State private var isHeaderHovered = false

    var body: some View {
        let items = model.queue.items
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

    /// Centred in the panel, as the pages' empty states are.
    private var empty: some View {
        EmptyState(icon: .listVideo, title: "Empty queue",
                   detail: "Add media from library to start.",
                   identifier: "queue-empty")
    }

    private func list(_ items: [MediaItem]) -> some View {
        let currentIndex = model.queue.currentItemID.flatMap { id in items.firstIndex { $0.id == id } }
        let next = currentIndex.map { Array(items[($0 + 1)...]) } ?? items
        let played = currentIndex.map { Array(items[..<$0]) } ?? []
        return ScrollView {
            LazyVStack(alignment: .leading, spacing: Spacing.xs) {
                if let currentIndex {
                    row(items[currentIndex], isCurrent: true)
                }
                if !next.isEmpty {
                    heading("Playing next", identifier: "queue-heading-next")
                    ForEach(next) { row($0) }
                }
                if !played.isEmpty {
                    heading("Played", identifier: "queue-heading-played")
                    ForEach(played) { row($0) }
                }
            }
            // The rows' hover background reaches past the header's edge; their thumbnails line up with it.
            .padding(.horizontal, Spacing.xl - Spacing.xs)
            .padding(.bottom, Spacing.xl)
        }
        .scrollIndicators(.automatic)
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
                onPlayNext: { model.queue.playNext(item) },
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
