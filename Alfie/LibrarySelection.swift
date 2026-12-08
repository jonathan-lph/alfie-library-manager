import AppKit
import MediaCatalogueKit
import SwiftUI

/// Selecting in the Library's grid and list: clicks, ⌘- and ⇧-clicks, the arrow keys and Esc. `anchor` is
/// the item the last click or key landed on; ⇧ extends from it. With grouping an item can show in several
/// sections; `order` holds each item once, in the order shown.
@MainActor
struct LibrarySelection {
    enum Mode { case replace, toggle, range }

    let model: AppModel
    let order: [UUID]

    func select(_ id: UUID, _ mode: Mode, anchor: inout UUID?) {
        switch mode {
        case .range:
            if let start = anchor, let a = order.firstIndex(of: start), let b = order.firstIndex(of: id) {
                model.selection.formUnion(order[min(a, b)...max(a, b)])
            } else {
                model.selection.insert(id)
                anchor = id
            }
        case .toggle:
            if model.selection.contains(id) {
                model.selection.remove(id)
            } else {
                model.selection.insert(id)
            }
            anchor = id
        case .replace:
            // Clicking the one selected item again deselects it and closes the panel.
            if model.selection == [id] && model.showsDetails {
                closePanel()
                return
            }
            model.selection = [id]
            anchor = id
        }
        if !model.selection.isEmpty { model.showsDetails = true }
    }

    /// The item `step` places from the anchor in `order`, kept in range; with no anchor, the first (or the last,
    /// going back).
    func item(_ step: Int, from anchor: UUID?) -> UUID? {
        guard !order.isEmpty else { return nil }
        guard let index = anchor.flatMap(order.firstIndex(of:)) else { return step < 0 ? order.last : order.first }
        return order[min(max(index + step, 0), order.count - 1)]
    }

    /// Selects `id` from the keyboard (⇧ adds it to the selection) and opens the panel.
    func move(to id: UUID, extending: Bool, anchor: inout UUID?) {
        if extending { model.selection.insert(id) } else { model.selection = [id] }
        anchor = id
        model.showsDetails = true
    }

    func closePanel() {
        model.selection = []
        model.showsDetails = false
    }
}

extension AppModel {
    /// The card and row menu (A10). It acts on the selection when the item is part of a selection of several.
    func libraryMenu(for item: MediaItem) -> [MenuItem] {
        let isMany = selection.contains(item.id) && selection.count > 1
        // The selection in the page's order, so the queue gets them as they are shown.
        let chosen = isMany ? items(withIDs: LibraryLayout.sections(
            for: items(withIDs: Array(selection)), sort: librarySort, groupedBy: nil).flatMap(\.itemIDs)) : [item]
        return [
            .action("Play now", icon: .play) {
                if isMany { self.playNow(item, along: chosen) } else { self.playNow(item) }
            },
            .action("Add to queue", icon: .listPlus) { self.addToQueue(chosen) },
            .action("Show in Finder", icon: .folderOpen) { self.showInFinder(chosen) },
            .separator,
            .action("Remove from library", icon: .trash2, destructive: true) { self.delete(chosen) },
        ]
    }
}

extension View {
    /// The Library's keys, on a view behind the grid or list rather than on it: SwiftUI tells every button
    /// inside a focused view that it is focused, which would ring all the ⋯ buttons. `onArrow` gets the key and
    /// whether ⇧ is down. Esc clears the selection, then closes the panel; Delete removes the selection from
    /// the library.
    func libraryKeys(
        focus: FocusState<Bool>.Binding, model: AppModel,
        onArrow: @escaping (KeyEquivalent, _ extending: Bool) -> KeyPress.Result
    ) -> some View {
        background {
            Color.clear
                .focusable()
                .focusEffectDisabled()
                .focused(focus)
                .onKeyPress(keys: [.leftArrow, .rightArrow, .upArrow, .downArrow]) { press in
                    guard press.modifiers.isDisjoint(with: [.command, .control, .option]) else { return .ignored }
                    return onArrow(press.key, press.modifiers.contains(.shift))
                }
                .onExitCommand {
                    if model.selection.isEmpty {
                        model.showsDetails = false
                    } else {
                        model.selection = []
                    }
                }
                .onDeleteCommand {
                    let chosen = model.items(withIDs: Array(model.selection))
                    if !chosen.isEmpty { model.delete(chosen) }
                }
        }
    }
}

/// Handles ⌘- and ⇧-clicks on cards and rows. SwiftUI tap gestures never receive modified clicks, so a local
/// event monitor finds the item under the pointer (from the views' window frames) and consumes the click.
@MainActor
final class ModifierClickRouter {
    /// Each view's item and window frame, by view (an item can show in several groups).
    var frames: [String: (itemID: UUID, frame: CGRect)] = [:]
    /// The scroll view's visible frame: a click outside it is not on an item.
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
              let id = frames.values.first(where: { $0.frame.contains(point) })?.itemID else { return false }
        onClick?(id, flags)
        return true
    }
}
