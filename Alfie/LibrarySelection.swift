import AppKit
import MediaCatalogueKit
import SwiftUI

/// The selection is the model's rather than a view's, so switching between grid and list goes on from it.
extension AppModel {
    /// What a click changed, for the double-click it may turn out to begin.
    struct ClickedSelection {
        let itemID: UUID
        let picked: ItemSelection
        let rightPanel: RightPanel?
    }

    /// Clicking the one selected item again deselects it and closes the panel.
    func click(_ id: UUID) {
        beforeClick = ClickedSelection(itemID: id, picked: picked, rightPanel: rightPanel)
        if selection == [id], showsDetails {
            closeDetails()
        } else {
            picked.select(id)
            showsDetails = true
        }
    }

    /// Plays like the item's Play button. The first click has already deselected the item, or everything else
    /// selected with it, so what was selected before comes back first.
    func doubleClick(_ item: MediaItem) {
        if let before = beforeClick, before.itemID == item.id, before.picked.ids.contains(item.id) {
            picked = before.picked
            rightPanel = before.rightPanel
        }
        beforeClick = nil
        play(fromPage: item)
    }

    func toggleSelected(_ id: UUID) {
        beforeClick = nil
        picked.toggle(id)
        if selection.isEmpty { closeDetails() } else { showsDetails = true }
    }

    func extendSelection(to id: UUID, in order: [UUID]) {
        beforeClick = nil
        picked.extend(to: id, in: order)
        showsDetails = true
    }

    func moveSelection(to id: UUID) {
        picked.select(id)
        showsDetails = true
    }
}

extension AppModel {
    func libraryMenu(for item: MediaItem) -> [MenuItem] {
        // The selection in the page's order, so the queue gets them as they are shown.
        let chosen = selectionInPageOrder(around: item)
        return [
            .action("Play now", icon: .play) { self.play(fromPage: item) },
            .action("Add to queue", icon: .listPlus) { self.addToQueue(fromPage: item) },
            .action("Show in Finder", icon: .folderOpen) { self.showInFinder(chosen) },
            .separator,
            .action("Remove from library", icon: .trash2, destructive: true) { self.askToRemove(chosen) },
        ]
    }
}

extension View {
    /// The Library's keys, on a view behind the grid or list rather than on it: SwiftUI tells every button
    /// inside a focused view that it is focused, which would ring all the ⋯ buttons. `onArrow` gets the key and
    /// whether ⇧ is down. Esc clears the selection, then closes the panel; Delete asks to remove the
    /// selection from the library.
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
                    guard !model.isPageCovered, press.modifiers.isDisjoint(with: [.command, .control, .option])
                    else { return .ignored }
                    return onArrow(press.key, press.modifiers.contains(.shift))
                }
                .onExitCommand {
                    guard !model.isPageCovered else { return }
                    if model.selection.isEmpty {
                        model.showsDetails = false
                    } else {
                        model.clearSelection()
                    }
                }
                .onDeleteCommand {
                    guard !model.isPageCovered else { return }
                    model.askToRemove(model.items(withIDs: Array(model.selection)))
                }
        }
    }
}

/// Handles ⌘- and ⇧-clicks on cards and rows. SwiftUI tap gestures never receive modified clicks, so a local
/// event monitor finds the item under the pointer (from the views' window frames) and consumes the click.
@MainActor
final class ModifierClickRouter {
    /// Each view's item and window frame, by view (an item can show in several groups, and a card moved to
    /// another row has two copies for a moment).
    fileprivate(set) var frames: [ObjectIdentifier: (itemID: UUID, frame: CGRect)] = [:]
    /// The scroll view's visible frame: a click outside it is not on an item.
    var bounds: CGRect = .infinite
    /// Returns whether it took the click.
    var onClick: ((UUID, NSEvent.ModifierFlags) -> Bool)?
    let anchor = MenuAnchor()
    private var monitor: Any?
    private static let extending: NSEvent.ModifierFlags = [.command, .shift]

    func start() {
        guard monitor == nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: .leftMouseDown) { [weak self] event in
            let flags = event.modifierFlags.intersection(Self.extending)
            guard !flags.isEmpty else { return event }
            let handled = MainActor.assumeIsolated { self?.handle(event, flags: flags) ?? false }
            return handled ? nil : event
        }
    }

    func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
    }

    private func handle(_ event: NSEvent, flags: NSEvent.ModifierFlags) -> Bool {
        guard let window = anchor.window, let clicked = event.window, Self.isClick(in: clicked, meantFor: window)
        else { return false }
        let point = window.globalPoint(fromScreen: clicked.convertPoint(toScreen: event.locationInWindow))
        guard bounds.contains(point),
              let id = frames.values.first(where: { $0.frame.contains(point) })?.itemID else { return false }
        return onClick?(id, flags) ?? false
    }

    /// A click can arrive through another window over the items. One that never takes the keyboard, such as a
    /// tooltip, does not count; menus, the tag dropdown, sheets and Settings keep their own clicks.
    private static func isClick(in clicked: NSWindow, meantFor window: NSWindow) -> Bool {
        clicked === window || !(clicked.canBecomeKey || clicked is DropdownWindow)
    }
}

struct ModifierClickTarget: ViewModifier {
    let router: ModifierClickRouter
    let itemID: UUID

    /// Kept while the view is away: SwiftUI can bring back a view it had removed, with its state, and then
    /// reports its frame only if that has changed.
    private final class Place {
        var frame: CGRect?
    }
    @State private var place = Place()

    func body(content: Content) -> some View {
        content
            // Straight into the router (not observed), so scrolling redraws nothing.
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frame in
                place.frame = frame
                router.frames[ObjectIdentifier(place)] = (itemID, frame)
            }
            .onAppear { if let frame = place.frame { router.frames[ObjectIdentifier(place)] = (itemID, frame) } }
            .onDisappear { router.frames[ObjectIdentifier(place)] = nil }
    }
}
