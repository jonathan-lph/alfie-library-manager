import AppKit
import MediaCatalogueKit
import SwiftUI

struct MediaGridView: View {
    @Environment(AppModel.self) private var model
    let items: [MediaItem]
    let sections: [LibrarySection]
    let anyFeatured: Bool
    @AppStorage(LibraryTagLimit.storageKey, store: AppearanceMode.store) private var tagLimit = LibraryTagLimit.defaultValue

    @State private var contentWidth: CGFloat = 0

    var thumbnailWidth = Metrics.cardWidth

    /// A card is the thumbnail's width plus the padding its selected background takes; a narrower page shows
    /// fewer columns instead of smaller cards.
    private var cardWidth: CGFloat { thumbnailWidth + 2 * Spacing.sm }

    var body: some View {
        let byID = Dictionary(items.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return LibraryScrollView(sections: sections, identifier: "media-grid", onArrow: arrow) { navigator in
            LazyVStack(alignment: .leading, spacing: 0) {
                ForEach(sections) { section in
                    if let title = section.title {
                        // Grouped: a heading, then the group's cards in one row that scrolls sideways.
                        VStack(alignment: .leading, spacing: Spacing.sm) {
                            GroupHeading(title: title, itemIDs: section.itemIDs)
                                .padding(.horizontal, Self.inset + Spacing.sm)
                            ScrollView(.horizontal) {
                                LazyHStack(alignment: .top, spacing: 0) {
                                    // A row offers no width of its own, so each card takes the grid's.
                                    cards(of: section, byID: byID, navigator: navigator)
                                        .frame(width: cardWidth)
                                }
                                .padding(.horizontal, Self.inset)
                            }
                            .scrollIndicators(.automatic)
                        }
                        .padding(.top, section.id == sections.first?.id ? 0 : Spacing.xl)
                    } else {
                        // Rows of cards straight in the lazy stack rather than a LazyVGrid, which measures
                        // every row above the visible ones again on each scroll step.
                        ForEach(rows(of: section), id: \.self) { row in
                            HStack(alignment: .top, spacing: 0) {
                                ForEach(row, id: \.self) { id in
                                    if let item = byID[id] {
                                        card(item, in: section, navigator: navigator, row: row.hashValue)
                                            .frame(width: cardWidth)
                                    }
                                }
                            }
                            .padding(.horizontal, Self.inset)
                            // The page's width, which sets the column count.
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                }
            }
            .padding(.top, Spacing.sm)
            .padding(.bottom, Spacing.xl)
            .background(GeometryReader { geometry in
                Color.clear.onAppear { contentWidth = geometry.size.width }
                    .onChange(of: geometry.size.width) { _, width in contentWidth = width }
            })
        }
    }

    /// An ungrouped section's cards, `columnCount` to a row.
    private func rows(of section: LibrarySection) -> [[UUID]] {
        stride(from: 0, to: section.itemIDs.count, by: columnCount).map {
            Array(section.itemIDs[$0..<min($0 + columnCount, section.itemIDs.count)])
        }
    }

    /// The page's side margin, less the padding round each card's selected background.
    private static let inset = Spacing.xl - Spacing.sm

    private func cards(of section: LibrarySection, byID: [UUID: MediaItem], navigator: LibraryNavigator) -> some View {
        ForEach(section.itemIDs, id: \.self) { id in
            if let item = byID[id] {
                card(item, in: section, navigator: navigator)
            }
        }
    }

    private func card(_ item: MediaItem, in section: LibrarySection, navigator: LibraryNavigator,
                      row: Int? = nil) -> some View {
        let card = MediaCard(
            title: item.title,
            kind: item.kind,
            image: ThumbnailCache.shared.image(for: item),
            duration: item.duration,
            tags: SubtitleTags.tags(of: item, anyFeatured: anyFeatured).map { SubtitleTag(id: $0.id, name: $0.name) },
            tagLimit: tagLimit,
            isSelected: model.selection.contains(item.id),
            key: item.title,
            onSelect: { navigator.select(item.id, .replace) },
            onPlay: { model.play(fromPage: item) },
            onAddToQueue: { model.addToQueue([item]) },
            menuItems: { model.libraryMenu(for: item) },
            onTag: { model.open(.tag($0.id)) },
            previewFrames: item.kind == .video ? { model.previewFrames(for: item) } : nil
        )
        .equatable()
        return navigator.item(item, in: section, row: row, view: card) {
            ThumbnailView(image: ThumbnailCache.shared.image(for: item), kind: item.kind).frame(width: 120)
        }
    }

    // MARK: Keyboard

    private func arrow(_ navigator: LibraryNavigator, _ key: KeyEquivalent, extending: Bool) -> KeyPress.Result {
        switch key {
        case .leftArrow: navigator.move(by: -1, extending: extending)
        case .rightArrow: navigator.move(by: 1, extending: extending)
        case .upArrow where isGrouped: moveToGroup(by: -1, extending: extending, navigator: navigator)
        case .downArrow where isGrouped: moveToGroup(by: 1, extending: extending, navigator: navigator)
        case .upArrow: navigator.move(by: -columnCount, extending: extending)
        default: navigator.move(by: columnCount, extending: extending)
        }
        return .handled
    }

    private var isGrouped: Bool { sections.contains { $0.title != nil } }

    /// ↑ and ↓ in groups: the card at the same place in the group above or below (or its last card).
    private func moveToGroup(by step: Int, extending: Bool, navigator: LibraryNavigator) {
        let groups = sections.filter { !$0.itemIDs.isEmpty }
        guard !groups.isEmpty else { return }
        let anchorID = navigator.anchorID
        let current = anchorID.flatMap { id in groups.firstIndex { $0.itemIDs.contains(id) } }
        let target: Int
        let position: Int
        if let current, let anchorID, let index = groups[current].itemIDs.firstIndex(of: anchorID) {
            target = min(max(current + step, 0), groups.count - 1)
            position = index
        } else {
            target = step < 0 ? groups.count - 1 : 0
            position = 0
        }
        let section = groups[target]
        let id = section.itemIDs[min(position, section.itemIDs.count - 1)]
        navigator.move(to: id, in: section, extending: extending)
    }

    /// From the width and the card size, so switching between Grid and Small Grid regroups the rows.
    private var columnCount: Int {
        max(1, Int((contentWidth - 2 * Self.inset) / cardWidth))
    }
}
