import AppKit
import MediaCatalogueKit
import SwiftUI

/// The Library in grid mode (pages 8, 9): cards in sections, one per group (or one untitled section). A click
/// on a card selects it (opening the details); a double-click plays it; its hover buttons play it or add it to
/// the queue; ⌘/⇧-click extends the selection; arrows move it; Esc clears it. With grouping an item can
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

    /// A card is the thumbnail's width plus the padding its selected background takes; a narrower page shows
    /// fewer columns instead of smaller cards.
    private static let cardWidth = Metrics.cardWidth + 2 * Spacing.sm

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
                                SectionHeading(title: title)
                                    .padding(.horizontal, Self.inset + Spacing.sm)
                                    .accessibilityIdentifier("group-\(title)")
                                ScrollView(.horizontal) {
                                    LazyHStack(alignment: .top, spacing: 0) {
                                        // A row offers no width of its own, so each card takes the grid's.
                                        cards(of: section, byID: byID, selectedInOrder: selectedInOrder)
                                            .frame(width: Self.cardWidth)
                                    }
                                    .padding(.horizontal, Self.inset)
                                }
                                .scrollIndicators(.automatic)
                            }
                        } else {
                            LazyVGrid(
                                columns: [GridItem(.adaptive(minimum: Self.cardWidth, maximum: Self.cardWidth),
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
                .onTapGesture { closePanel() }
            }
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { viewportHeight = $0 }
            // Cards scrolled out of a group's row keep frames beside the grid (under the details panel, say).
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { router.bounds = $0 }
            // The keys go to a view behind the grid rather than to the grid itself: SwiftUI tells every
            // button inside a focused view that it is focused, which would ring all the ⋯ buttons.
            .background {
                Color.clear
                    .focusable()
                    .focusEffectDisabled()
                    .focused($isFocused)
                    .onKeyPress(keys: [.leftArrow, .rightArrow, .upArrow, .downArrow]) { press in
                        guard press.modifiers.isDisjoint(with: [.command, .control, .option]) else { return .ignored }
                        let extending = press.modifiers.contains(.shift)
                        switch press.key {
                        case .leftArrow: moveSelection(by: -1, extending: extending, proxy: proxy)
                        case .rightArrow: moveSelection(by: 1, extending: extending, proxy: proxy)
                        case .upArrow where isGrouped: moveToGroup(by: -1, extending: extending, proxy: proxy)
                        case .downArrow where isGrouped: moveToGroup(by: 1, extending: extending, proxy: proxy)
                        case .upArrow: moveSelection(by: -columnCount, extending: extending, proxy: proxy)
                        default: moveSelection(by: columnCount, extending: extending, proxy: proxy)
                        }
                        return .handled
                    }
                    .onExitCommand {
                        if model.selection.isEmpty {
                            model.showsDetails = false
                        } else {
                            model.selection = []
                        }
                    }
            }
            // A file chosen in search: scroll to it, whether the grid was showing or has just appeared.
            .onAppear { scrollToReveal(proxy) }
            .onChange(of: model.reveal) { _, _ in scrollToReveal(proxy) }
            .onAppear {
                router.onClick = { id, flags in
                    guard let item = byID[id] else { return }
                    select(item, flags.contains(.shift) ? .range : .toggle)
                }
                router.start()
            }
            .onDisappear { router.stop() }
            .onChange(of: items.map(\.id)) { _, _ in
                router.onClick = { id, flags in
                    guard let item = items.first(where: { $0.id == id }) else { return }
                    select(item, flags.contains(.shift) ? .range : .toggle)
                }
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
            onSelect: { select(item, .replace) },
            onPlay: { model.playNow(item) },
            onAddToQueue: { model.addToQueue([item]) },
            menuItems: { menu(for: item) },
            onTag: { model.open(.tag($0.id)) },
            previewFrames: item.kind == .video ? { model.previewFrames(for: item) } : nil
        )
        .draggable(CatalogueDrag.media(model.dragIDs(for: item, selectedInOrder: selectedInOrder))) {
            ThumbnailView(image: ThumbnailCache.shared.image(for: item), kind: item.kind).frame(width: 120)
        }
        .id(cardID)
        // Straight into the router (not observed), so scrolling redraws nothing.
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frame in
            router.cards[cardID] = (item.id, frame)
        }
        .onDisappear { router.cards[cardID] = nil }
    }

    /// The card menu (A10). It acts on the selection when the card is part of a selection of several.
    private func menu(for item: MediaItem) -> [MenuItem] {
        let chosen = model.selection.contains(item.id) && model.selection.count > 1
            ? model.items(withIDs: Array(model.selection)) : [item]
        return [
            .action("Play now", icon: .play) { model.playNow(chosen.first ?? item) },
            .action("Add to queue", icon: .listPlus) { model.addToQueue(chosen) },
            .action("Show in Finder", icon: .folderOpen) { model.showInFinder(chosen) },
            .separator,
            .action("Remove from library", icon: .trash2, destructive: true) { model.delete(chosen) },
        ]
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

    // MARK: Clicks

    enum SelectMode { case replace, toggle, range }

    private func select(_ item: MediaItem, _ mode: SelectMode) {
        isFocused = true
        switch mode {
        case .range:
            if let anchorID, let range = range(from: anchorID, to: item.id) {
                model.selection.formUnion(range)
            } else {
                model.selection.insert(item.id)
                anchorID = item.id
            }
        case .toggle:
            if model.selection.contains(item.id) {
                model.selection.remove(item.id)
            } else {
                model.selection.insert(item.id)
            }
            anchorID = item.id
        case .replace:
            // Clicking the one selected card again deselects it and closes the panel.
            if model.selection == [item.id] && model.showsDetails {
                closePanel()
                return
            }
            model.selection = [item.id]
            anchorID = item.id
        }
        if !model.selection.isEmpty { model.showsDetails = true }
    }

    private func closePanel() {
        model.selection = []
        model.showsDetails = false
    }

    // MARK: Keyboard

    private func moveSelection(by step: Int, extending: Bool, proxy: ScrollViewProxy) {
        let ids = displayOrder
        guard !ids.isEmpty else { return }
        let currentIndex = anchorID.flatMap(ids.firstIndex(of:))
        let target: Int
        if let currentIndex {
            target = min(max(currentIndex + step, 0), ids.count - 1)
        } else {
            target = step < 0 ? ids.count - 1 : 0
        }
        let id = ids[target]
        if extending {
            model.selection.insert(id)
        } else {
            model.selection = [id]
        }
        anchorID = id
        model.showsDetails = true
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
        if extending { model.selection.insert(id) } else { model.selection = [id] }
        anchorID = id
        model.showsDetails = true
        withAnimation(.easeInOut(duration: 0.15)) { proxy.scrollTo(Self.cardID(id, in: section.id)) }
    }

    private func range(from start: UUID, to end: UUID) -> Set<UUID>? {
        let ids = displayOrder
        guard let a = ids.firstIndex(of: start), let b = ids.firstIndex(of: end) else { return nil }
        return Set(ids[min(a, b)...max(a, b)])
    }

    private func updateColumns(_ width: CGFloat) {
        let usable = width - 2 * (Spacing.xl - Spacing.sm)
        columnCount = max(1, Int(usable / Self.cardWidth))
    }
}

/// Handles ⌘- and ⇧-clicks on cards. SwiftUI tap gestures in the grid never receive modified clicks, so a
/// local event monitor finds the card under the pointer (from the cards' window frames) and consumes the click.
@MainActor
private final class ModifierClickRouter {
    /// Each card's item and window frame, by card (an item can have a card in several groups).
    var cards: [String: (itemID: UUID, frame: CGRect)] = [:]
    /// The grid's visible frame: a click outside it is not on a card.
    var bounds: CGRect = .infinite
    var onClick: ((UUID, NSEvent.ModifierFlags) -> Void)?
    private var monitor: Any?
    private static let extending: NSEvent.ModifierFlags = [.command, .shift]

    func start() {
        guard monitor == nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: .leftMouseDown) { [weak self] event in
            let flags = event.modifierFlags.intersection(Self.extending)
            guard !flags.isEmpty, let window = NSApp.mainWindow, let content = window.contentView else { return event }
            // The event may belong to another window (a tooltip, say), so start from the screen location.
            // SwiftUI's global space is the content view with a top-left origin.
            let inWindow = window.convertPoint(fromScreen: NSEvent.mouseLocation)
            let point = CGPoint(x: inWindow.x, y: content.frame.height - inWindow.y)
            let handled = MainActor.assumeIsolated { self?.handle(at: point, flags: flags) ?? false }
            return handled ? nil : event
        }
    }

    func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
    }

    private func handle(at point: CGPoint, flags: NSEvent.ModifierFlags) -> Bool {
        guard bounds.contains(point),
              let id = cards.values.first(where: { $0.frame.contains(point) })?.itemID else { return false }
        onClick?(id, flags)
        return true
    }
}
