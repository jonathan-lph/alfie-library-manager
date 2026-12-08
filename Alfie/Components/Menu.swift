import AppKit
import SwiftUI

// Custom menus (A4): the same panel for ⋯ buttons and right-click, drawn with the design tokens instead of
// NSMenu. Keyboard: ↑ ↓ move, Return or Space choose, → opens a submenu, ← closes it, Esc closes all.
// Each row is a button with an identifier `menu-item-<title>`, so VoiceOver and the UI tests find it.

/// One entry of a custom menu.
struct MenuItem: Identifiable {
    enum Kind {
        case action(@MainActor () -> Void)
        case submenu([MenuItem])
        case separator
    }

    let id = UUID()
    var title = ""
    var icon: Icon?
    /// Destroys something (Delete, Remove). Drawn like the others, as designed; announced as such.
    var isDestructive = false
    var isEnabled = true
    /// The current choice in a menu of options (Sort, Group): drawn with a check at the trailing end.
    var isChecked = false
    var kind: Kind

    static func action(
        _ title: String, icon: Icon? = nil, destructive: Bool = false, enabled: Bool = true,
        perform: @escaping @MainActor () -> Void
    ) -> MenuItem {
        MenuItem(title: title, icon: icon, isDestructive: destructive, isEnabled: enabled, kind: .action(perform))
    }

    /// One option of a choice; `checked` marks the current one.
    static func option(_ title: String, checked: Bool, perform: @escaping @MainActor () -> Void) -> MenuItem {
        MenuItem(title: title, isChecked: checked, kind: .action(perform))
    }

    static func submenu(_ title: String, icon: Icon? = nil, enabled: Bool = true, items: [MenuItem]) -> MenuItem {
        MenuItem(title: title, icon: icon, isEnabled: enabled && !items.isEmpty, kind: .submenu(items))
    }

    static var separator: MenuItem { MenuItem(kind: .separator) }

    var isSelectable: Bool {
        if case .separator = kind { return false }
        return isEnabled
    }

    var submenuItems: [MenuItem]? {
        if case .submenu(let items) = kind { return items }
        return nil
    }

    var identifier: String { "menu-item-\(title)" }
}

/// The look of one menu row: optional icon, title, chevron for a submenu.
struct MenuRow: View {
    let item: MenuItem
    let isHighlighted: Bool
    /// Reserve the icon column even without an icon, so titles line up (page 15).
    var reservesIcon = true

    var body: some View {
        HStack(spacing: Spacing.sm) {
            if let icon = item.icon {
                IconView(icon, size: .xsmall).foregroundStyle(Theme.textMuted)
            } else if reservesIcon {
                Color.clear.frame(width: IconSize.xsmall.rawValue, height: IconSize.xsmall.rawValue)
            }
            Text(item.title)
                .textStyle(.caption)
                .foregroundStyle(Theme.text)
                .lineLimit(1)
            Spacer(minLength: Spacing.lg)
            if item.submenuItems != nil {
                IconView(.chevronRight, size: .xsmall).foregroundStyle(Theme.textMuted)
            } else if item.isChecked {
                IconView(.check, size: .xsmall).foregroundStyle(Theme.text)
            }
        }
        .padding(.horizontal, Spacing.sm)
        .frame(height: Metrics.menuRowHeight)
        .background {
            RoundedRectangle(cornerRadius: Radius.chip)
                .fill(isHighlighted ? Theme.surfaceStrong : .clear)
        }
        .opacity(item.isEnabled ? 1 : StateStyle.disabledOpacity)
    }
}

/// The raised surface menus and the search dropdown sit on.
struct DropdownSurface<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        content
            .padding(Spacing.xs)
            .background(Theme.surface, in: RoundedRectangle(cornerRadius: Radius.row))
    }
}

/// A whole menu. Used inside a `MenuWindow`, and in the gallery on its own.
struct MenuPanel: View {
    let items: [MenuItem]
    /// Depth in the stack of open menus (0 = top level). Set by the presenter.
    var level = 0
    /// Highlighted row, for the gallery. In a live menu the pointer and keys move it.
    var initialHighlight: Int?

    @State private var highlighted: Int?
    @FocusState private var hasFocus: Bool

    var body: some View {
        let reservesIcon = items.contains { $0.icon != nil }
        DropdownSurface {
            // A long menu (Merge into ▸ with many tags) scrolls rather than running off the window.
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                            if case .separator = item.kind {
                                Rectangle()
                                    .fill(Theme.surfaceStrong)
                                    .frame(height: Metrics.divider)
                                    .padding(.vertical, Spacing.xs)
                                    .accessibilityHidden(true)
                            } else {
                                row(item, index: index, reservesIcon: reservesIcon).id(index)
                            }
                        }
                    }
                    .frame(minWidth: Metrics.menuMinWidth, maxWidth: Metrics.menuMaxWidth, alignment: .leading)
                    .fixedSize()
                }
                .scrollBounceBehavior(.basedOnSize)
                .scrollIndicators(.automatic)
                .frame(maxHeight: Metrics.dropdownMaxHeight - 2 * Spacing.xs)
                .fixedSize()
                .onChange(of: highlighted) { _, index in
                    if let index { proxy.scrollTo(index) }
                }
            }
        }
        .focusable()
        .focusEffectDisabled()
        .focused($hasFocus)
        .onAppear {
            highlighted = initialHighlight
            hasFocus = true
        }
        .onKeyPress(.downArrow) { move(1); return .handled }
        .onKeyPress(.upArrow) { move(-1); return .handled }
        .onKeyPress(.return) { chooseHighlighted(); return .handled }
        .onKeyPress(.space) { chooseHighlighted(); return .handled }
        .onKeyPress(.rightArrow) {
            if let index = highlighted, items[index].submenuItems != nil { open(index, byKeyboard: true) }
            return .handled
        }
        .onKeyPress(.leftArrow) {
            if level > 0 { MenuPresenter.shared.close(from: level) }
            return .handled
        }
        .onKeyPress(.escape) { MenuPresenter.shared.closeAll(); return .handled }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Menu")
        .accessibilityIdentifier("menu-panel")
    }

    private func row(_ item: MenuItem, index: Int, reservesIcon: Bool) -> some View {
        Button { choose(index) } label: {
            MenuRow(item: item, isHighlighted: highlighted == index, reservesIcon: reservesIcon)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!item.isEnabled)
        .onHover { inside in
            guard inside, item.isEnabled else { return }
            highlighted = index
            if item.submenuItems != nil {
                open(index, byKeyboard: false)
            } else {
                MenuPresenter.shared.close(from: level + 1)
            }
        }
        .accessibilityIdentifier(item.identifier)
        .accessibilityLabel(item.title)
        .accessibilityAddTraits(item.isChecked ? .isSelected : [])
        .accessibilityHint(item.isDestructive ? "Destructive" : (item.submenuItems != nil ? "Opens a submenu" : ""))
    }

    private func move(_ step: Int) {
        let selectable = items.indices.filter { items[$0].isSelectable }
        guard !selectable.isEmpty else { return }
        guard let current = highlighted, let position = selectable.firstIndex(of: current) else {
            highlighted = step > 0 ? selectable.first : selectable.last
            return
        }
        highlighted = selectable[(position + step + selectable.count) % selectable.count]
    }

    private func chooseHighlighted() {
        if let highlighted { choose(highlighted) }
    }

    private func choose(_ index: Int) {
        let item = items[index]
        guard item.isEnabled else { return }
        switch item.kind {
        case .action(let perform):
            MenuPresenter.shared.closeAll()
            // After the menu has gone, so the action sees the main window as key again.
            DispatchQueue.main.async { perform() }
        case .submenu:
            open(index, byKeyboard: true)
        case .separator:
            break
        }
    }

    private func open(_ index: Int, byKeyboard: Bool) {
        guard let items = self.items[index].submenuItems else { return }
        MenuPresenter.shared.openSubmenu(items, level: level + 1, fromRow: index, highlightFirst: byKeyboard)
    }
}

extension MenuPanel {
    /// Height of a separator: the line and its padding.
    static let separatorHeight = Metrics.divider + 2 * Spacing.xs

    /// Distance from the panel's top to the top of row `index`. Rows and separators have fixed heights, so
    /// this needs no measuring.
    static func offset(ofRow index: Int, in items: [MenuItem]) -> CGFloat {
        items.prefix(index).reduce(Spacing.xs) { total, item in
            if case .separator = item.kind { return total + separatorHeight }
            return total + Metrics.menuRowHeight
        }
    }
}

// MARK: - Presenting

/// A borderless panel holding one menu. It becomes key so the menu gets the keyboard.
///
/// The window has no shadow of its own, since macOS rims shadowed windows with a light outline; the menu
/// draws `menuElevation()` instead, inside a transparent `margin` round the menu.
final class MenuWindow: NSPanel {
    static let margin = Elevation.menuBlur

    /// 0 for the top menu, 1 for its submenu, and so on.
    let depth: Int
    let items: [MenuItem]

    init(depth: Int, items: [MenuItem]) {
        self.depth = depth
        self.items = items
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        self.level = .popUpMenu
        isReleasedWhenClosed = false
        hidesOnDeactivate = true
        animationBehavior = .utilityWindow
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    /// The menu's own frame, without the shadow margin.
    var menuFrame: NSRect { frame.insetBy(dx: Self.margin, dy: Self.margin) }
}

/// Opens, stacks and closes menu windows. One menu (with its submenus) is open at a time.
@MainActor
final class MenuPresenter {
    static let shared = MenuPresenter()

    private var windows: [MenuWindow] = []
    /// The view whose button opened the open menu, so a second click on it closes the menu.
    private weak var source: MenuAnchor?
    /// A source whose menu the current click just closed: the click's button action must not reopen it.
    private weak var closedSource: MenuAnchor?
    private var closedSourceMonitor: Any?
    private var mouseMonitor: Any?
    private var observers: [NSObjectProtocol] = []

    var isOpen: Bool { !windows.isEmpty }

    /// The window the open menu belongs to: menus and submenus stay inside it where they fit.
    private var bounds: NSRect?
    /// Called once when the open menu closes (the opener's `menuOpen` goes back to false).
    private var onClose: (() -> Void)?

    /// Shows a menu below `anchor` (a rect in screen coordinates), aligned to its leading edge; where that
    /// would cross the window's right edge, aligned to its trailing edge, and where there is no room below,
    /// above it.
    func present(
        _ items: [MenuItem], below anchor: NSRect, in window: NSWindow? = nil, onClose: (() -> Void)? = nil
    ) {
        closeAll()
        self.onClose = onClose
        bounds = (window ?? NSApp.mainWindow)?.frame
        show(items, level: 0, highlightFirst: false) { size, bounds in
            Self.place(size, x: anchor.minX, orX: anchor.maxX - size.width,
                       y: anchor.minY - Spacing.xs - size.height, orY: anchor.maxY + Spacing.xs, in: bounds)
        }
    }

    /// Shows a menu below `anchor`'s view, or closes it if this click on that view just closed it.
    /// Returns whether a menu opened.
    @discardableResult
    func present(_ items: [MenuItem], from anchor: MenuAnchor, onClose: (() -> Void)? = nil) -> Bool {
        if closedSource === anchor, NSApp.currentEvent?.type == .leftMouseUp {
            clearClosedSource()
            return false
        }
        clearClosedSource()
        guard let rect = anchor.screenRect else { return false }
        present(items, below: rect, in: anchor.window, onClose: onClose)
        source = anchor
        return isOpen
    }

    /// Shows a menu with its top-left corner at the pointer (right-click), or another corner where that
    /// keeps it inside the window.
    func present(
        _ items: [MenuItem], at point: NSPoint, in window: NSWindow? = nil, onClose: (() -> Void)? = nil
    ) {
        closeAll()
        self.onClose = onClose
        bounds = (window ?? NSApp.keyWindow ?? NSApp.mainWindow)?.frame
        show(items, level: 0, highlightFirst: false) { size, bounds in
            Self.place(size, x: point.x, orX: point.x - size.width, y: point.y - size.height, orY: point.y,
                       in: bounds)
        }
    }

    func openSubmenu(_ items: [MenuItem], level: Int, fromRow row: Int, highlightFirst: Bool) {
        if windows.count > level, openRows[level] == row { return }
        close(from: level)
        guard level > 0, windows.count >= level else { return }
        let parent = windows[level - 1].menuFrame
        let rowTop = parent.maxY - MenuPanel.offset(ofRow: row, in: windows[level - 1].items)
        openRows[level] = row
        show(items, level: level, highlightFirst: highlightFirst) { size, bounds in
            // The submenu's first row lines up with the row that opened it; it opens to the left of its
            // parent when there is no room on the right.
            let y = rowTop + Spacing.xs - size.height
            return Self.place(size, x: parent.maxX - Spacing.xs, orX: parent.minX + Spacing.xs - size.width,
                              y: y, orY: y, in: bounds)
        }
    }

    /// For each open submenu level, the parent row it belongs to.
    private var openRows: [Int: Int] = [:]

    func close(from level: Int) {
        while windows.count > level {
            let window = windows.removeLast()
            openRows[window.depth] = nil
            window.orderOut(nil)
            window.close()
        }
        if let top = windows.last { top.makeKey() }
        if windows.isEmpty {
            source = nil
            bounds = nil
            stopWatching()
            let closed = onClose
            onClose = nil
            closed?()
        }
    }

    func closeAll() { close(from: 0) }

    private func show(
        _ items: [MenuItem], level: Int, highlightFirst: Bool, origin: (NSSize, NSRect?) -> NSPoint
    ) {
        let window = MenuWindow(depth: level, items: items)
        let firstSelectable = highlightFirst ? items.firstIndex(where: \.isSelectable) : nil
        let margin = MenuWindow.margin
        let panel = MenuPanel(items: items, level: level, initialHighlight: firstSelectable)
            .menuElevation()
            .padding(margin)
            .environment(\.colorScheme, .dark)
        let host = NSHostingView(rootView: panel)
        let size = NSSize(width: host.fittingSize.width - 2 * margin, height: host.fittingSize.height - 2 * margin)
        host.frame = NSRect(origin: .zero, size: host.fittingSize)
        window.contentView = host
        let menuFrame = fitted(NSRect(origin: origin(size, bounds), size: size))
        window.setFrame(menuFrame.insetBy(dx: -margin, dy: -margin), display: false)
        windows.append(window)
        window.makeKeyAndOrderFront(nil)
        startWatching()
    }

    /// The menu's origin: (`x`, `y`) unless that crosses the window's right or bottom edge and the
    /// alternative (`orX`, `orY`) does not; then nudged inside the window if it fits there at all.
    static func place(_ size: NSSize, x: CGFloat, orX: CGFloat, y: CGFloat, orY: CGFloat,
                      in bounds: NSRect?) -> NSPoint {
        guard let bounds else { return NSPoint(x: x, y: y) }
        var origin = NSPoint(x: x, y: y)
        if x + size.width > bounds.maxX, orX >= bounds.minX { origin.x = orX }
        if y < bounds.minY, orY + size.height <= bounds.maxY { origin.y = orY }
        if size.width <= bounds.width { origin.x = min(max(origin.x, bounds.minX), bounds.maxX - size.width) }
        if size.height <= bounds.height { origin.y = min(max(origin.y, bounds.minY), bounds.maxY - size.height) }
        return origin
    }

    /// Keeps the menu on the screen it opens on.
    private func fitted(_ frame: NSRect) -> NSRect {
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(frame.origin) }) ?? NSScreen.main
        else { return frame }
        let visible = screen.visibleFrame
        var result = frame
        result.origin.x = min(max(result.minX, visible.minX), visible.maxX - result.width)
        result.origin.y = min(max(result.minY, visible.minY), visible.maxY - result.height)
        return result
    }

    private func startWatching() {
        guard mouseMonitor == nil else { return }
        // A click anywhere outside the menus closes them, and still reaches what was clicked.
        mouseMonitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { event in
            MainActor.assumeIsolated {
                if !(event.window is MenuWindow) { MenuPresenter.shared.closeForClick(event) }
            }
            return event
        }
        let center = NotificationCenter.default
        observers = [
            center.addObserver(forName: NSApplication.didResignActiveNotification, object: nil, queue: .main) { _ in
                MainActor.assumeIsolated { MenuPresenter.shared.closeAll() }
            },
            center.addObserver(forName: NSWindow.didBecomeKeyNotification, object: nil, queue: .main) { note in
                let isMenu = note.object is MenuWindow
                MainActor.assumeIsolated {
                    if !isMenu { MenuPresenter.shared.closeAll() }
                }
            },
        ]
    }

    /// Closes the menus for a click outside them. A click on the button that opened them is remembered, so
    /// its action, which runs when the button is released, doesn't open the menu again.
    private func closeForClick(_ event: NSEvent) {
        if event.type == .leftMouseDown, let source, let rect = source.screenRect,
           rect.contains(NSEvent.mouseLocation) {
            closedSource = source
            let time = event.timestamp
            // Forgotten at the next click, in case the button was never released over itself.
            closedSourceMonitor = NSEvent.addLocalMonitorForEvents(matching: .leftMouseDown) { event in
                if event.timestamp != time {
                    MainActor.assumeIsolated { MenuPresenter.shared.clearClosedSource() }
                }
                return event
            }
        }
        closeAll()
    }

    private func clearClosedSource() {
        closedSource = nil
        if let closedSourceMonitor { NSEvent.removeMonitor(closedSourceMonitor) }
        closedSourceMonitor = nil
    }

    private func stopWatching() {
        if let mouseMonitor { NSEvent.removeMonitor(mouseMonitor) }
        mouseMonitor = nil
        observers.forEach(NotificationCenter.default.removeObserver)
        observers = []
    }
}

// MARK: - Sources

/// Finds the screen rect of the view it is attached to.
@MainActor
final class MenuAnchor {
    fileprivate weak var view: NSView?

    var screenRect: NSRect? {
        guard let view, let window = view.window else { return nil }
        return window.convertToScreen(view.convert(view.bounds, to: nil))
    }

    /// The part of the view that is on screen (inside any scroll view's visible area), or `nil`.
    var visibleScreenRect: NSRect? {
        guard let view, let window = view.window else { return nil }
        let visible = view.visibleRect
        guard !visible.isEmpty, !view.isHiddenOrHasHiddenAncestor else { return nil }
        return window.convertToScreen(view.convert(visible, to: nil))
    }

    var window: NSWindow? { view?.window }
    var isAttached: Bool { view != nil }

    /// Opens `items` below the anchored view. `menuOpen` (from `tracksMenuOpen`) is true while it shows.
    func present(_ items: [MenuItem], menuOpen: Binding<Bool>? = nil) {
        let opened = MenuPresenter.shared.present(items, from: self) { menuOpen?.wrappedValue = false }
        if opened { menuOpen?.wrappedValue = true }
    }
}

/// Points a `MenuAnchor` at the view it sits behind.
struct MenuAnchorTarget: NSViewRepresentable {
    let anchor: MenuAnchor

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        anchor.view = view
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        anchor.view = nsView
    }
}

/// Gives its content a `MenuAnchor` for the content's own frame, to open a menu below it.
struct WithMenuAnchor<Content: View>: View {
    @State private var anchor = MenuAnchor()
    @ViewBuilder let content: (MenuAnchor) -> Content

    var body: some View {
        content(anchor).background(MenuAnchorTarget(anchor: anchor))
    }
}

/// The ⋯ button that opens a menu (pages 8, 12, 15). While the menu shows, the button looks pressed and the
/// view around it that set `tracksMenuOpen` keeps its hover look.
struct MenuButton: View {
    var icon: Icon = .ellipsis
    var label = "More"
    var size: IconButtonSize = .small
    let items: () -> [MenuItem]

    @Environment(\.menuOpen) private var menuOpen
    @State private var isOpen = false

    var body: some View {
        WithMenuAnchor { anchor in
            IconButton(icon, label: label, size: size, isToggled: isOpen) { open(anchor) }
                .accessibilityAction(.showMenu) { open(anchor) }
        }
    }

    private func open(_ anchor: MenuAnchor) {
        let both = Binding<Bool>(
            get: { isOpen },
            set: { value in
                isOpen = value
                menuOpen?.wrappedValue = value
            }
        )
        anchor.present(items(), menuOpen: both)
    }
}

private struct MenuOpenKey: EnvironmentKey {
    static let defaultValue: Binding<Bool>? = nil
}

extension EnvironmentValues {
    /// Set by `tracksMenuOpen`: the ⋯ buttons and right-click menu inside report whether their menu shows.
    var menuOpen: Binding<Bool>? {
        get { self[MenuOpenKey.self] }
        set { self[MenuOpenKey.self] = newValue }
    }
}

extension View {
    /// Sets `isOpen` while a menu opened from inside this view (a ⋯ button, or a right-click on a
    /// `customContextMenu` within) shows, so a row or card can keep its hover look and buttons meanwhile.
    /// Apply it outside `customContextMenu`.
    func tracksMenuOpen(_ isOpen: Binding<Bool>) -> some View {
        environment(\.menuOpen, isOpen)
    }
}

/// Opens custom context menus. Each `customContextMenu` registers its view's region here; one event monitor
/// catches right-clicks and Control-clicks and opens the menu of the smallest region under the pointer.
/// Nothing is laid over the content, so ordinary clicks and hovers are untouched.
@MainActor
final class ContextMenuRegistry {
    static let shared = ContextMenuRegistry()

    private final class Entry {
        let anchor: MenuAnchor
        var items: () -> [MenuItem]
        var menuOpen: Binding<Bool>?
        init(anchor: MenuAnchor, items: @escaping () -> [MenuItem], menuOpen: Binding<Bool>?) {
            self.anchor = anchor
            self.items = items
            self.menuOpen = menuOpen
        }
    }

    private var entries: [ObjectIdentifier: Entry] = [:]
    /// Each view's frame in SwiftUI's global space (the window's content, top-left origin). The anchor's
    /// NSView can be larger than the view (in a lazy grid every card's is the whole grid), so this is what is
    /// hit-tested; the NSView still says which part is visible. Kept apart, as it can arrive before `register`.
    private var frames: [ObjectIdentifier: CGRect] = [:]
    private var monitor: Any?

    func register(_ anchor: MenuAnchor, items: @escaping () -> [MenuItem], menuOpen: Binding<Bool>? = nil) {
        // `Entry` is a class: setting `items` through `entries[_, default:]` would only read the default and
        // never store it.
        if let entry = entries[ObjectIdentifier(anchor)] {
            entry.items = items
            entry.menuOpen = menuOpen
        } else {
            entries[ObjectIdentifier(anchor)] = Entry(anchor: anchor, items: items, menuOpen: menuOpen)
        }
        startIfNeeded()
    }

    func setFrame(_ frame: CGRect, for anchor: MenuAnchor) {
        frames[ObjectIdentifier(anchor)] = frame
    }

    func unregister(_ anchor: MenuAnchor) {
        entries[ObjectIdentifier(anchor)] = nil
        frames[ObjectIdentifier(anchor)] = nil
    }

    private func startIfNeeded() {
        guard monitor == nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.rightMouseDown, .leftMouseDown]) { event in
            let isContextClick = event.type == .rightMouseDown
                || (event.type == .leftMouseDown && event.modifierFlags.contains(.control))
            guard isContextClick, let window = event.window, !(window is MenuWindow) else { return event }
            let point = window.convertPoint(toScreen: event.locationInWindow)
            let opened = MainActor.assumeIsolated {
                ContextMenuRegistry.shared.open(at: point, in: window)
            }
            return opened ? nil : event
        }
    }

    /// Opens the menu of the innermost registered view at `point`. Returns whether one opened.
    private func open(at point: NSPoint, in window: NSWindow) -> Bool {
        entries = entries.filter { $0.value.anchor.isAttached }
        frames = frames.filter { entries[$0.key] != nil }
        let inWindow = window.convertPoint(fromScreen: point)
        let global = CGPoint(x: inWindow.x, y: (window.contentView?.frame.height ?? 0) - inWindow.y)
        let hits = entries.values.compactMap { entry -> (Entry, CGRect)? in
            guard entry.anchor.window === window, let rect = entry.anchor.visibleScreenRect, rect.contains(point)
            else { return nil }
            if let frame = frames[ObjectIdentifier(entry.anchor)] {
                return frame.contains(global) ? (entry, frame) : nil
            }
            return (entry, rect)
        }
        guard let (entry, _) = hits.min(by: { $0.1.width * $0.1.height < $1.1.width * $1.1.height }) else {
            return false
        }
        let items = entry.items()
        guard !items.isEmpty else { return false }
        // After this click is handled: opened now, the menu's own click watcher would see this same click
        // as one outside the menu and close it at once.
        let menuOpen = entry.menuOpen
        DispatchQueue.main.async {
            MenuPresenter.shared.present(items, at: point, in: window) { menuOpen?.wrappedValue = false }
            menuOpen?.wrappedValue = true
        }
        return true
    }
}

private struct ContextMenuSource: ViewModifier {
    let items: () -> [MenuItem]
    @State private var anchor = MenuAnchor()
    @Environment(\.menuOpen) private var menuOpen

    func body(content: Content) -> some View {
        content
            .background(MenuAnchorTarget(anchor: anchor))
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frame in
                ContextMenuRegistry.shared.setFrame(frame, for: anchor)
            }
            .onAppear { ContextMenuRegistry.shared.register(anchor, items: items, menuOpen: menuOpen) }
            .onDisappear { ContextMenuRegistry.shared.unregister(anchor) }
            .accessibilityAction(.showMenu) {
                if let rect = anchor.screenRect {
                    MenuPresenter.shared.present(items(), at: NSPoint(x: rect.minX, y: rect.maxY))
                }
            }
    }
}

extension View {
    /// The custom menu on right-click or Control-click, and as VoiceOver's "show menu" action.
    func customContextMenu(_ items: @escaping () -> [MenuItem]) -> some View {
        modifier(ContextMenuSource(items: items))
    }
}
