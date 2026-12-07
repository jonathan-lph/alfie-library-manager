import AppKit
import MediaCatalogueKit
import SwiftUI

/// The Library in grid mode. A click on a card selects it (opening the tag panel); its hover buttons play it or add
/// it to the queue;
/// ⌘/⇧-click anywhere on a card extends the selection; arrows move it; Esc clears it.
struct MediaGridView: View {
    @Environment(AppModel.self) private var model
    let items: [MediaItem]

    @FocusState private var isFocused: Bool
    @State private var anchorID: UUID?
    @State private var columnCount = 1
    @State private var router = ModifierClickRouter()

    /// Cards keep one width; a narrower page shows fewer columns instead of smaller cards.
    private static let cardWidth: CGFloat = 200
    private static let spacing: CGFloat = 16

    var body: some View {
        // Worked out once here rather than in every card.
        let queued = Set(model.queue.itemIDs)
        let currentID = model.playback.currentItem?.id
        let selectedInOrder = model.selection.count > 1 ? items.map(\.id).filter(model.selection.contains) : []
        return ScrollViewReader { proxy in
            ScrollView {
                LazyVGrid(
                    columns: [GridItem(.adaptive(minimum: Self.cardWidth, maximum: Self.cardWidth), spacing: Self.spacing)],
                    alignment: .leading,
                    spacing: Self.spacing
                ) {
                    ForEach(items) { item in
                        GridCard(
                            item: item,
                            isSelected: model.selection.contains(item.id),
                            isPlaying: item.id == currentID,
                            isQueued: queued.contains(item.id),
                            dragIDs: model.dragIDs(for: item, selectedInOrder: selectedInOrder),
                            onSelect: { select(item, .replace) }
                        )
                        .id(item.id)
                        // Straight into the router (not observed), so scrolling redraws nothing.
                        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frame in
                            router.frames[item.id] = frame
                        }
                        .onDisappear { router.frames[item.id] = nil }
                    }
                }
                .padding(Self.spacing)
                .background(GeometryReader { geometry in
                    Color.clear.onAppear { updateColumns(geometry.size.width) }
                        .onChange(of: geometry.size.width) { _, width in updateColumns(width) }
                })
            }
            // A click on empty space clears the selection and closes the tag panel.
            .contentShape(Rectangle())
            .onTapGesture { closePanel() }
            .focusable()
            .focusEffectDisabled()
            .focused($isFocused)
            // A file chosen in search: scroll to it, whether the grid was showing or has just appeared.
            .onAppear { scrollToReveal(proxy) }
            .onChange(of: model.reveal) { _, _ in scrollToReveal(proxy) }
            .onKeyPress(keys: [.leftArrow, .rightArrow, .upArrow, .downArrow]) { press in
                guard press.modifiers.isDisjoint(with: [.command, .control, .option]) else { return .ignored }
                let step: Int
                switch press.key {
                case .leftArrow: step = -1
                case .rightArrow: step = 1
                case .upArrow: step = -columnCount
                default: step = columnCount
                }
                moveSelection(by: step, extending: press.modifiers.contains(.shift), proxy: proxy)
                return .handled
            }
            .onExitCommand {
                if model.selection.isEmpty {
                    model.showsDetails = false
                } else {
                    model.selection = []
                }
            }
            .onAppear {
                router.onClick = { id, flags in
                    guard let item = items.first(where: { $0.id == id }) else { return }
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
        guard !items.isEmpty else { return }
        let ids = items.map(\.id)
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
        withAnimation(.easeInOut(duration: 0.15)) { proxy.scrollTo(id) }
    }

    private func scrollToReveal(_ proxy: ScrollViewProxy) {
        guard let id = model.takeReveal() else { return }
        // After the layout pass that brings the item in, or there is nothing yet to scroll to.
        DispatchQueue.main.async { proxy.scrollTo(id, anchor: .center) }
    }

    private func range(from start: UUID, to end: UUID) -> Set<UUID>? {
        let ids = items.map(\.id)
        guard let a = ids.firstIndex(of: start), let b = ids.firstIndex(of: end) else { return nil }
        return Set(ids[min(a, b)...max(a, b)])
    }

    private func updateColumns(_ width: CGFloat) {
        let usable = width - 2 * Self.spacing
        columnCount = max(1, Int((usable + Self.spacing) / (Self.cardWidth + Self.spacing)))
    }
}

/// One card: thumbnail above a caption; a click anywhere selects. Hovering shows Play and Add to Queue.
private struct GridCard: View {
    @Environment(AppModel.self) private var model
    let item: MediaItem
    let isSelected: Bool
    let isPlaying: Bool
    let isQueued: Bool
    let dragIDs: [UUID]
    let onSelect: () -> Void

    @State private var isHovering = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            thumbnail(isPlaying: isPlaying, isQueued: isQueued)
            Caption(item: item)
                .contentShape(Rectangle())
                .onTapGesture(count: 2) { model.playNow(item) }
                .simultaneousGesture(TapGesture().onEnded(onSelect))
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isButton)
                .accessibilityAction { onSelect() }
                .accessibilityIdentifier("caption-\(item.title)")
        }
        .padding(6)
        .background(
            RoundedRectangle(cornerRadius: 10)
                .fill(isSelected ? AnyShapeStyle(Color.accentColor.opacity(0.18)) : AnyShapeStyle(.clear))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .strokeBorder(isSelected ? Color.accentColor : .clear, lineWidth: 2)
        )
        .onHover { isHovering = $0 }
        .draggable(CatalogueDrag.media(dragIDs)) {
            Thumbnail(item: item).frame(width: 120)
        }
        .contextMenu {
            MediaMenu(items: menuItems)
        }

        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("card-\(item.title)")
    }

    private func thumbnail(isPlaying: Bool, isQueued: Bool) -> some View {
        Thumbnail(item: item)
            .overlay(alignment: .bottomTrailing) { durationBadge }
            .overlay(alignment: .topLeading) {
                HStack(spacing: 4) {
                    if isPlaying { badge("speaker.wave.2.fill", label: "Playing") }
                    if isQueued { badge("list.bullet", label: "In queue") }
                }
                .padding(5)
            }
            .contentShape(Rectangle())
            // A click selects at once; a double-click also plays.
            .onTapGesture(count: 2) { model.playNow(item) }
            .simultaneousGesture(TapGesture().onEnded(onSelect))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(item.title)
            .accessibilityValue(item.thumbnail == nil ? "placeholder" : "artwork")
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { onSelect() }
            .accessibilityAction(named: "Play") { model.playNow(item) }
            .accessibilityAction(named: "Add to Queue") { model.addToQueue([item]) }
            .accessibilityIdentifier("thumb-\(item.title)")
            .overlay { hoverButtons(isQueued: isQueued) }
    }

    /// Play in the middle, Add to Queue in the top-right corner. Shown while the pointer is over the card.
    @ViewBuilder
    private func hoverButtons(isQueued: Bool) -> some View {
        if isHovering {
            ZStack(alignment: .topTrailing) {
                Button { model.playNow(item) } label: {
                    Image(systemName: "play.circle.fill")
                        .font(.system(size: 34))
                        .symbolRenderingMode(.palette)
                        .foregroundStyle(.white, .black.opacity(0.45))
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .help("Play")
                .accessibilityLabel("Play \(item.title)")
                .accessibilityIdentifier("play-\(item.title)")

                Button { model.addToQueue([item]) } label: {
                    Image(systemName: isQueued ? "checkmark" : "plus")
                        .font(.caption.weight(.bold))
                        .frame(width: 22, height: 22)
                        .background(.regularMaterial, in: Circle())
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .disabled(isQueued)
                .padding(5)
                .help(isQueued ? "In Queue" : "Add to Queue")
                .accessibilityLabel(isQueued ? "\(item.title) is in the queue" : "Add \(item.title) to Queue")
                .accessibilityIdentifier("enqueue-\(item.title)")
            }
        }
    }

    private var durationBadge: some View {
        Text(DurationFormatter.string(from: item.duration))
            .font(.caption2.monospacedDigit())
            .padding(.horizontal, 5)
            .padding(.vertical, 2)
            .background(.black.opacity(0.6), in: RoundedRectangle(cornerRadius: 4))
            .foregroundStyle(.white)
            .padding(5)
    }

    /// The context menu acts on the selection when the card is part of it, else on this card.
    private var menuItems: [MediaItem] {
        guard model.selection.contains(item.id), model.selection.count > 1 else { return [item] }
        return model.items(withIDs: Array(model.selection))
    }

    private func badge(_ symbol: String, label: String) -> some View {
        Image(systemName: symbol)
            .font(.caption2.weight(.semibold))
            .padding(4)
            .background(.regularMaterial, in: Circle())
            .accessibilityLabel(label)
    }
}

/// Title, then up to three pills coloured by category and "+N" for the rest.
private struct Caption: View {
    let item: MediaItem
    @AppStorage(LibraryTagLimit.storageKey, store: AppearanceMode.store) private var tagLimit = LibraryTagLimit.defaultValue

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(item.title)
                .font(.callout.weight(.medium))
                .lineLimit(1)
            LimitedTagChips(chips: MediaRow.Chip.chips(for: item.tags), limit: tagLimit)
                .frame(height: 16, alignment: .leading)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 2)
    }
}

/// Handles ⌘- and ⇧-clicks on cards. SwiftUI tap gestures in the grid never receive modified clicks, so a
/// local event monitor finds the card under the pointer (from the cards' window frames) and consumes the click.
@MainActor
private final class ModifierClickRouter {
    var frames: [UUID: CGRect] = [:]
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
        guard let id = frames.first(where: { $0.value.contains(point) })?.key else { return false }
        onClick?(id, flags)
        return true
    }
}
