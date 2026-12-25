import MediaCatalogueKit
import SwiftUI

/// What the Library's grid and list have in common: a scroll view that takes the focus and the keys, scrolls to
/// a file chosen in search, handles ⌘- and ⇧-clicks, and clears the selection on a click on empty space. The
/// grid and the list draw `content` and say what each arrow key does.
struct LibraryScrollView<Content: View>: View {
    @Environment(AppModel.self) private var model
    let sections: [LibrarySection]
    let identifier: String
    /// The key and whether ⇧ is down.
    let onArrow: (LibraryNavigator, KeyEquivalent, _ extending: Bool) -> KeyPress.Result
    @ViewBuilder let content: (LibraryNavigator) -> Content

    @FocusState private var isFocused: Bool
    @State private var viewportHeight: CGFloat = 0
    @State private var router = ModifierClickRouter()

    var body: some View {
        ScrollViewReader { proxy in
            let navigator = LibraryNavigator(
                model: model, sections: sections, router: router, proxy: proxy, isFocused: $isFocused
            )
            ScrollView {
                content(navigator)
                    // At least as tall as the visible area, so a click on empty space below the items lands here:
                    // it clears the selection and closes the details. The items' own taps win over this one.
                    .frame(maxWidth: .infinity, minHeight: viewportHeight, alignment: .topLeading)
                    .contentShape(Rectangle())
                    .onTapGesture { model.closeDetails() }
            }
            // List rows have no width of their own: take the page's, or the page shrinks to the rows.
            .frame(maxWidth: .infinity)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { viewportHeight = $0 }
            // Cards scrolled out of a group's row keep frames beside the grid (under the details panel, say).
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { router.bounds = $0 }
            .libraryKeys(focus: $isFocused, model: model) { onArrow(navigator, $0, $1) }
            // A file chosen in search: scroll to it, whether the page was showing or has just appeared.
            .onAppear { navigator.scrollToReveal() }
            .onChange(of: model.reveal) { _, _ in navigator.scrollToReveal() }
            .onAppear {
                // After switching between grid and list.
                if !model.selection.isEmpty { navigator.takeKeys() }
                router.onClick = navigator.modifiedClick
                router.start()
            }
            .onDisappear { router.stop() }
            // The handler holds these sections' order, for ⇧-click ranges: renew it when that changes.
            .onChange(of: navigator.order) { _, _ in router.onClick = navigator.modifiedClick }
            .accessibilityIdentifier(identifier)
        }
    }
}

/// Selects and scrolls for one drawing of a `LibraryScrollView`. An item can show in several sections, so its
/// views are told apart by `viewID`.
@MainActor
struct LibraryNavigator {
    let model: AppModel
    let sections: [LibrarySection]
    /// Each item once, in the order shown.
    let order: [UUID]
    /// The selected items in that order while several are selected (else empty): what dragging one carries.
    let selectedInOrder: [UUID]
    private let router: ModifierClickRouter
    private let proxy: ScrollViewProxy
    private let isFocused: FocusState<Bool>.Binding

    init(
        model: AppModel, sections: [LibrarySection], router: ModifierClickRouter, proxy: ScrollViewProxy,
        isFocused: FocusState<Bool>.Binding
    ) {
        self.model = model
        self.sections = sections
        self.router = router
        self.proxy = proxy
        self.isFocused = isFocused
        order = LibraryLayout.order(of: sections)
        selectedInOrder = model.selection.count > 1 ? order.filter(model.selection.contains) : []
    }

    func click(_ id: UUID) {
        isFocused.wrappedValue = true
        model.click(id)
    }

    fileprivate func modifiedClick(_ id: UUID, _ flags: NSEvent.ModifierFlags) {
        isFocused.wrappedValue = true
        if flags.contains(.shift) {
            model.extendSelection(to: id, in: order)
        } else {
            model.toggleSelected(id)
        }
    }

    /// Set at once, before the page is in the window, the focus can be lost.
    fileprivate func takeKeys() {
        let isFocused = isFocused
        DispatchQueue.main.async { isFocused.wrappedValue = true }
    }

    /// Moves the selection `step` places in `order`.
    func move(by step: Int, extending: Bool) {
        guard let id = model.picked.item(step, in: order) else { return }
        move(to: id, extending: extending)
    }

    /// Moves the selection to `id`, and scrolls to it in `section` (by default the first that shows it).
    func move(to id: UUID, in section: LibrarySection? = nil, extending: Bool) {
        if extending { model.extendSelection(to: id, in: order) } else { model.moveSelection(to: id) }
        guard let viewID = section.map({ Self.viewID(id, in: $0) }) ?? firstViewID(of: id) else { return }
        withAnimation(.easeInOut(duration: 0.15)) { proxy.scrollTo(viewID) }
    }

    fileprivate func scrollToReveal() {
        guard let id = model.takeReveal(), let viewID = firstViewID(of: id) else { return }
        // After the layout pass that brings the item in, or there is nothing yet to scroll to.
        DispatchQueue.main.async { proxy.scrollTo(viewID, anchor: .center) }
        takeKeys()
    }

    /// What a card and a row share: dragging, being scrolled to, and ⌘- and ⇧-clicks. `row` tells apart the
    /// copies of a card moved to another row, as its new copy appears before the old one disappears.
    func item(
        _ item: MediaItem, in section: LibrarySection, row: Int? = nil, view: some View,
        @ViewBuilder dragPreview: () -> some View
    ) -> some View {
        let viewID = Self.viewID(item.id, in: section)
        let frameKey = row.map { "\(viewID)/\($0)" } ?? viewID
        let (router, itemID) = (router, item.id)
        return view
            .draggable(CatalogueDrag.media(model.dragIDs(for: item, selectedInOrder: selectedInOrder)), preview: dragPreview)
            .id(viewID)
            // Straight into the router (not observed), so scrolling redraws nothing.
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frame in
                router.frames[frameKey] = (itemID, frame)
            }
            .onDisappear { router.frames[frameKey] = nil }
    }

    private static func viewID(_ itemID: UUID, in section: LibrarySection) -> String { "\(section.id)/\(itemID)" }

    private func firstViewID(of itemID: UUID) -> String? {
        sections.first { $0.itemIDs.contains(itemID) }.map { Self.viewID(itemID, in: $0) }
    }
}
