import AppKit
import MediaCatalogueKit
import SwiftUI

/// The Library in grid mode (pages 8, 9): cards in sections, one per group (or one untitled section). A click
/// on a card selects it (opening the details); its hover buttons play it or add it to the queue; ⌘/⇧-click
/// extends the selection; arrows move it; Esc clears it. With grouping an item can
/// appear in several sections; it is still one item to select.
struct MediaGridView: View {
    @Environment(AppModel.self) private var model
    let items: [MediaItem]
    let sections: [LibrarySection]
    /// Whether any category is featured, for the subtitle rule (D8).
    let anyFeatured: Bool
    @AppStorage(LibraryTagLimit.storageKey, store: AppearanceMode.store) private var tagLimit = LibraryTagLimit.defaultValue

    @FocusState private var isFocused: Bool
    @State private var anchorID: UUID?
    @State private var columnCount = 1
    @State private var viewportHeight: CGFloat = 0
    @State private var router = ModifierClickRouter()

    /// The thumbnail's width: `Metrics.cardWidth`, or `smallCardWidth` in the small grid.
    var thumbnailWidth = Metrics.cardWidth

    /// A card is the thumbnail's width plus the padding its selected background takes; a narrower page shows
    /// fewer columns instead of smaller cards.
    private var cardWidth: CGFloat { thumbnailWidth + 2 * Spacing.sm }

    var body: some View {
        let byID = Dictionary(items.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let order = displayOrder
        let selectedInOrder = model.selection.count > 1 ? order.filter(model.selection.contains) : []
        return ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: Spacing.xl) {
                    ForEach(sections) { section in
                        if let title = section.title {
                            // Grouped: a heading, then the group's cards in one row that scrolls sideways.
                            VStack(alignment: .leading, spacing: Spacing.sm) {
                                GroupHeading(title: title, itemIDs: section.itemIDs)
                                    .padding(.horizontal, Self.inset + Spacing.sm)
                                ScrollView(.horizontal) {
                                    LazyHStack(alignment: .top, spacing: 0) {
                                        // A row offers no width of its own, so each card takes the grid's.
                                        cards(of: section, byID: byID, selectedInOrder: selectedInOrder)
                                            .frame(width: cardWidth)
                                    }
                                    .padding(.horizontal, Self.inset)
                                }
                                .scrollIndicators(.automatic)
                            }
                        } else {
                            LazyVGrid(
                                columns: [GridItem(.adaptive(minimum: cardWidth, maximum: cardWidth),
                                                   spacing: 0, alignment: .top)],
                                alignment: .leading,
                                spacing: 0
                            ) {
                                cards(of: section, byID: byID, selectedInOrder: selectedInOrder)
                            }
                            .padding(.horizontal, Self.inset)
                        }
                    }
                }
                .padding(.top, Spacing.sm)
                .padding(.bottom, Spacing.xl)
                .background(GeometryReader { geometry in
                    Color.clear.onAppear { updateColumns(geometry.size.width) }
                        .onChange(of: geometry.size.width) { _, width in updateColumns(width) }
                })
                // At least as tall as the visible area, so a click on empty space below the cards lands here:
                // it clears the selection and closes the details. The cards' own taps win over this one.
                .frame(maxWidth: .infinity, minHeight: viewportHeight, alignment: .topLeading)
                .contentShape(Rectangle())
                .onTapGesture { selection.closePanel() }
            }
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { viewportHeight = $0 }
            // Cards scrolled out of a group's row keep frames beside the grid (under the details panel, say).
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { router.bounds = $0 }
            .libraryKeys(focus: $isFocused, model: model) { key, extending in
                switch key {
                case .leftArrow: moveSelection(by: -1, extending: extending, proxy: proxy)
                case .rightArrow: moveSelection(by: 1, extending: extending, proxy: proxy)
                case .upArrow where isGrouped: moveToGroup(by: -1, extending: extending, proxy: proxy)
                case .downArrow where isGrouped: moveToGroup(by: 1, extending: extending, proxy: proxy)
                case .upArrow: moveSelection(by: -columnCount, extending: extending, proxy: proxy)
                default: moveSelection(by: columnCount, extending: extending, proxy: proxy)
                }
                return .handled
            }
            // A file chosen in search: scroll to it, whether the grid was showing or has just appeared.
            .onAppear { scrollToReveal(proxy) }
            .onChange(of: model.reveal) { _, _ in scrollToReveal(proxy) }
            .onAppear {
                router.onClick = { id, flags in select(id, flags.contains(.shift) ? .range : .toggle) }
                router.start()
            }
            .onDisappear { router.stop() }
            // The handler holds this view's sections, for ⇧-click ranges: renew it when they change.
            .onChange(of: order) { _, _ in
                router.onClick = { id, flags in select(id, flags.contains(.shift) ? .range : .toggle) }
            }
            .accessibilityIdentifier("media-grid")
        }
    }

    /// The page's side margin, less the padding round each card's selected background.
    private static let inset = Spacing.xl - Spacing.sm

    private func cards(of section: LibrarySection, byID: [UUID: MediaItem], selectedInOrder: [UUID]) -> some View {
        ForEach(section.itemIDs, id: \.self) { id in
            if let item = byID[id] {
                card(item, in: section, selectedInOrder: selectedInOrder)
            }
        }
    }

    private func card(_ item: MediaItem, in section: LibrarySection, selectedInOrder: [UUID]) -> some View {
        let cardID = Self.cardID(item.id, in: section.id)
        return MediaCard(
            title: item.title,
            kind: item.kind,
            image: ThumbnailCache.shared.image(for: item),
            duration: item.duration,
            tags: SubtitleTags.tags(of: item, anyFeatured: anyFeatured).map { SubtitleTag(id: $0.id, name: $0.name) },
            tagLimit: tagLimit,
            isSelected: model.selection.contains(item.id),
            key: item.title,
            onSelect: { select(item.id, .replace) },
            onPlay: { model.playNow(item) },
            onAddToQueue: { model.addToQueue([item]) },
            menuItems: { model.libraryMenu(for: item) },
            onTag: { model.open(.tag($0.id)) },
            previewFrames: item.kind == .video ? { model.previewFrames(for: item) } : nil
        )
        .draggable(CatalogueDrag.media(model.dragIDs(for: item, selectedInOrder: selectedInOrder))) {
            ThumbnailView(image: ThumbnailCache.shared.image(for: item), kind: item.kind).frame(width: 120)
        }
        .id(cardID)
        // Straight into the router (not observed), so scrolling redraws nothing.
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frame in
            router.frames[cardID] = (item.id, frame)
        }
        .onDisappear { router.frames[cardID] = nil }
    }

    /// Each item once, in the order the sections show them.
    private var displayOrder: [UUID] {
        var seen = Set<UUID>()
        return sections.flatMap(\.itemIDs).filter { seen.insert($0).inserted }
    }

    private static func cardID(_ itemID: UUID, in sectionID: String) -> String { "\(sectionID)/\(itemID)" }

    /// The first card of an item, to scroll to.
    private func firstCardID(of itemID: UUID) -> String? {
        sections.first { $0.itemIDs.contains(itemID) }.map { Self.cardID(itemID, in: $0.id) }
    }

    private func scrollToReveal(_ proxy: ScrollViewProxy) {
        guard let id = model.takeReveal(), let cardID = firstCardID(of: id) else { return }
        // After the layout pass that brings the item in, or there is nothing yet to scroll to.
        DispatchQueue.main.async { proxy.scrollTo(cardID, anchor: .center) }
    }

    // MARK: Selection

    private var selection: LibrarySelection { LibrarySelection(model: model, order: displayOrder) }

    private func select(_ id: UUID, _ mode: LibrarySelection.Mode) {
        isFocused = true
        selection.select(id, mode, anchor: &anchorID)
    }

    // MARK: Keyboard

    private func moveSelection(by step: Int, extending: Bool, proxy: ScrollViewProxy) {
        guard let id = selection.item(step, from: anchorID) else { return }
        selection.move(to: id, extending: extending, anchor: &anchorID)
        if let cardID = firstCardID(of: id) {
            withAnimation(.easeInOut(duration: 0.15)) { proxy.scrollTo(cardID) }
        }
    }

    private var isGrouped: Bool { sections.contains { $0.title != nil } }

    /// ↑ and ↓ in groups: the card at the same place in the group above or below (or its last card).
    private func moveToGroup(by step: Int, extending: Bool, proxy: ScrollViewProxy) {
        let groups = sections.filter { !$0.itemIDs.isEmpty }
        guard !groups.isEmpty else { return }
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
        selection.move(to: id, extending: extending, anchor: &anchorID)
        withAnimation(.easeInOut(duration: 0.15)) { proxy.scrollTo(Self.cardID(id, in: section.id)) }
    }

    private func updateColumns(_ width: CGFloat) {
        let usable = width - 2 * (Spacing.xl - Spacing.sm)
        columnCount = max(1, Int(usable / cardWidth))
    }
}
