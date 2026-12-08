import AppKit
import MediaCatalogueKit
import SwiftUI

/// The window's frame (pages 2, 7, 8): the top bar across the full width (A6), then the rail, the page and
/// the right panel, with the player bar along the bottom. The page and the panels come from the caller.
struct AppShell<Page: View, Panel: View>: View {
    @Environment(AppModel.self) private var model
    /// Whether the right panel is showing (a panel can be set yet not belong to this page).
    let showsPanel: Bool
    @ViewBuilder var page: Page
    @ViewBuilder var panel: Panel

    var body: some View {
        VStack(spacing: 0) {
            // Above the page, so the search dropdown hanging from it draws over the page.
            TopBar().zIndex(1)
            HStack(spacing: 0) {
                NavRail()
                Rectangle().fill(Theme.surface).frame(width: Metrics.divider)
                GeometryReader { proxy in
                    content(width: proxy.size.width)
                }
            }
            // Over the rail, page and panel, just above the player bar; it takes no clicks but its own.
            .overlay(alignment: .bottom) { ToastHost() }
            PlayerBar()
        }
        .background(Theme.base)
        .background(WindowChrome())
        .ignoresSafeArea(.container, edges: .top)
    }

    /// The page, with the panel sliding in over its right edge. The page resizes in one step, unanimated,
    /// so its cards reflow once rather than through every width the panel passes.
    private func content(width available: CGFloat) -> some View {
        // The rail and its divider are left of `available`; the initial share is of the whole window.
        let windowWidth = available + Metrics.railWidth + Metrics.divider
        let panelWidth = RightPanelWidth.clamped(
            model.rightPanelWidth ?? RightPanelWidth.initial(windowWidth: windowWidth), windowWidth: available)
        return ZStack(alignment: .trailing) {
            page
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.trailing, showsPanel ? panelWidth : 0)
                .animation(nil, value: showsPanel)
            if showsPanel {
                RightPanelSlot(width: panelWidth, available: available) { panel }
                    .transition(.move(edge: .trailing))
            }
        }
        .clipped()
        .animation(Motion.panel, value: showsPanel)
    }
}

/// Holds whichever right panel is open, with a leading edge that resizes it (D18, A23): drag it between
/// the minimum and half the window; double-click it to return to the initial 35% of the window.
private struct RightPanelSlot<Content: View>: View {
    @Environment(AppModel.self) private var model
    let width: CGFloat
    /// The width the page and panel share, which bounds the panel's.
    let available: CGFloat
    @ViewBuilder var content: Content

    @State private var dragStartWidth: CGFloat?

    var body: some View {
        content
            .frame(width: width)
            .frame(maxHeight: .infinity, alignment: .top)
            .background(Theme.base)
            .overlay(alignment: .leading) {
                Rectangle().fill(Theme.surface).frame(width: Metrics.divider)
            }
            .overlay(alignment: .leading) { handle }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("right-panel")
    }

    private var handle: some View {
        Color.clear
            .frame(width: Metrics.resizeHandleWidth)
            .contentShape(Rectangle())
            .offset(x: -Metrics.resizeHandleWidth / 2)
            .onHover { inside in
                if inside { NSCursor.resizeLeftRight.push() } else { NSCursor.pop() }
            }
            .gesture(
                DragGesture(minimumDistance: 1, coordinateSpace: .global)
                    .onChanged { drag in
                        let start = dragStartWidth ?? width
                        dragStartWidth = start
                        model.rightPanelWidth = RightPanelWidth.clamped(start - drag.translation.width,
                                                                        windowWidth: available)
                    }
                    .onEnded { _ in dragStartWidth = nil }
            )
            // Back to the initial share of the window.
            .onTapGesture(count: 2) { model.rightPanelWidth = nil }
            .accessibilityElement()
            .accessibilityLabel("Panel width")
            .accessibilityValue("\(Int(width.rounded())) points")
            .accessibilityAdjustableAction { direction in
                let step: CGFloat = direction == .increment ? 20 : -20
                model.rightPanelWidth = RightPanelWidth.clamped(width + step, windowWidth: available)
            }
            .accessibilityIdentifier("panel-resize-handle")
    }
}

/// The bar across the top of the window (page 2): the window's own buttons on the left and the search
/// field in the middle. Dragging the bar moves the window and double-clicking it zooms, like a title bar.
private struct TopBar: View {
    var body: some View {
        ZStack {
            TopBarSearch()
                .frame(height: Metrics.searchFieldLargeHeight)
        }
        .frame(maxWidth: .infinity)
        .frame(height: Metrics.topBarHeight)
        // The divider along its bottom edge, as between the other regions. A background, so the search
        // dropdown hanging below the bar draws over it.
        .background(alignment: .bottom) {
            Rectangle().fill(Theme.surface).frame(height: Metrics.divider).allowsHitTesting(false)
        }
        .background(WindowDragArea())
        .background(Theme.base)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("top-bar")
    }
}

/// The navigation rail (page 7): Library and Tags. Playlists is deferred (D14).
private struct NavRail: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(spacing: Spacing.md) {
            item(.library, icon: .library, label: "Library")
            item(.tags, icon: .tags, label: "Tags")
            Spacer(minLength: 0)
        }
        .padding(.top, Spacing.sm)
        .frame(width: Metrics.railWidth)
        .frame(maxHeight: .infinity)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("rail")
    }

    private func item(_ item: RailItem, icon: Icon, label: String) -> some View {
        let isActive = model.history.railItem == item
        return IconButton(icon, label: label, size: .medium, isToggled: isActive) { model.select(item) }
            .accessibilityIdentifier("rail-\(label.lowercased())")
    }
}
