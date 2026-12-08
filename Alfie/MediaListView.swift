import AppKit
import MediaCatalogueKit
import SwiftUI

/// The Library in list mode (pages 5, 12): rows under a column header (Title, Added At, duration), in the same
/// sections as the grid. A click selects (opening the details) and a double-click plays; the row's hover
/// buttons play it, add it to the queue or open its menu; ⌘/⇧-click extends the selection; ↑ ↓ move it; Esc
/// clears it. The order comes from the Sort pill, not the column header.
struct MediaListView: View {
    @Environment(AppModel.self) private var model
    let items: [MediaItem]
    let sections: [LibrarySection]
    /// Whether any category is featured, for the subtitle rule (D8).
    let anyFeatured: Bool
    @AppStorage(LibraryTagLimit.storageKey, store: AppearanceMode.store) private var tagLimit = LibraryTagLimit.defaultValue

    @FocusState private var isFocused: Bool
    @State private var anchorID: UUID?
    @State private var viewportHeight: CGFloat = 0
    @State private var columns = ListColumns()
    @State private var router = ModifierClickRouter()

    var body: some View {
        let byID = Dictionary(items.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let order = displayOrder
        let selectedInOrder = model.selection.count > 1 ? order.filter(model.selection.contains) : []
        return ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(sections) { section in
                        if let title = section.title {
                            GroupHeading(title: title, itemIDs: section.itemIDs)
                                .padding(.top, section.id == sections.first?.id ? 0 : Spacing.xl)
                                .padding(.bottom, Spacing.sm)
                        }
                        // Grouped, each group has its own header, as drawn.
                        if section.title != nil || section.id == sections.first?.id {
                            ColumnHeader()
                                .padding(.bottom, Spacing.xxs)
                        }
                        ForEach(section.itemIDs, id: \.self) { id in
                            if let item = byID[id] {
                                row(item, in: section, selectedInOrder: selectedInOrder)
                            }
                        }
                    }
                }
                .padding(.horizontal, Spacing.xl)
                .padding(.top, Spacing.sm)
                .padding(.bottom, Spacing.xl)
                // At least as tall as the visible area, so a click on empty space below the rows lands here:
                // it clears the selection and closes the details. The rows' own taps win over this one.
                .frame(maxWidth: .infinity, minHeight: viewportHeight, alignment: .topLeading)
                .contentShape(Rectangle())
                .onTapGesture { selection.closePanel() }
            }
            // Rows have no width of their own: take the page's, or the page shrinks to the rows.
            .frame(maxWidth: .infinity)
            .environment(\.listColumns, columns)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { viewportHeight = $0 }
            // A row is the list's width less the page's and the row's own insets.
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width in
                columns = ListColumns.forRow(width: width - 2 * Spacing.xl - 2 * Spacing.sm)
            }
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { router.bounds = $0 }
            .libraryKeys(focus: $isFocused, model: model) { key, extending in
                switch key {
                case .upArrow: moveSelection(by: -1, extending: extending, proxy: proxy)
                case .downArrow: moveSelection(by: 1, extending: extending, proxy: proxy)
                default: return .ignored
                }
                return .handled
            }
            // A file chosen in search: scroll to it, whether the list was showing or has just appeared.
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
            .accessibilityIdentifier("media-list")
        }
    }

    private func row(_ item: MediaItem, in section: LibrarySection, selectedInOrder: [UUID]) -> some View {
        let rowID = Self.rowID(item.id, in: section.id)
        return MediaListRow(
            title: item.title,
            kind: item.kind,
            tags: SubtitleTags.tags(of: item, anyFeatured: anyFeatured).map { SubtitleTag(id: $0.id, name: $0.name) },
            tagLimit: tagLimit,
            dateAdded: item.dateAdded,
            duration: item.duration,
            isSelected: model.selection.contains(item.id),
            key: item.title,
            onSelect: { select(item.id, .replace) },
            onOpen: { model.playNow(item) },
            onPlay: { model.playNow(item) },
            onAddToQueue: { model.addToQueue([item]) },
            menuItems: { model.libraryMenu(for: item) },
            onTag: { model.open(.tag($0.id)) }
        )
        .draggable(CatalogueDrag.media(model.dragIDs(for: item, selectedInOrder: selectedInOrder))) {
            Text(item.title).textStyle(.body).foregroundStyle(Theme.text).padding(Spacing.xs)
        }
        .id(rowID)
        // Straight into the router (not observed), so scrolling redraws nothing.
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frame in
            router.frames[rowID] = (item.id, frame)
        }
        .onDisappear { router.frames[rowID] = nil }
    }

    /// Each item once, in the order the sections show them.
    private var displayOrder: [UUID] {
        var seen = Set<UUID>()
        return sections.flatMap(\.itemIDs).filter { seen.insert($0).inserted }
    }

    private static func rowID(_ itemID: UUID, in sectionID: String) -> String { "\(sectionID)/\(itemID)" }

    private func firstRowID(of itemID: UUID) -> String? {
        sections.first { $0.itemIDs.contains(itemID) }.map { Self.rowID(itemID, in: $0.id) }
    }

    private func scrollToReveal(_ proxy: ScrollViewProxy) {
        guard let id = model.takeReveal(), let rowID = firstRowID(of: id) else { return }
        // After the layout pass that brings the item in, or there is nothing yet to scroll to.
        DispatchQueue.main.async { proxy.scrollTo(rowID, anchor: .center) }
    }

    private var selection: LibrarySelection { LibrarySelection(model: model, order: displayOrder) }

    private func select(_ id: UUID, _ mode: LibrarySelection.Mode) {
        isFocused = true
        selection.select(id, mode, anchor: &anchorID)
    }

    private func moveSelection(by step: Int, extending: Bool, proxy: ScrollViewProxy) {
        guard let id = selection.item(step, from: anchorID) else { return }
        selection.move(to: id, extending: extending, anchor: &anchorID)
        if let rowID = firstRowID(of: id) {
            withAnimation(.easeInOut(duration: 0.15)) { proxy.scrollTo(rowID) }
        }
    }
}
