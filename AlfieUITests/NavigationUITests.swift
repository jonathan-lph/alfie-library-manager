import XCTest

/// The window's shell: the rail, the tag page and Back, and the right-hand panel slot.
@MainActor
final class NavigationUITests: AlfieUITestCase {
    /// 28. The rail switches between the Library and Tags. "Show Tagged" on a tag opens its page with the
    /// Library highlighted; Back returns to the Tags page; the rail starts afresh with no Back.
    func test28_railTagPageAndBack() {
        launch()
        waitFor(element("library-page"))
        XCTAssertTrue(element("rail-library").isSelected)
        XCTAssertFalse(element("page-back").exists)

        openCategory("Mood")
        XCTAssertTrue(element("rail-tags").isSelected)
        tagRow("Chill").rightClick()
        app.menuItems["Show Tagged"].firstMatch.click()
        waitFor(element("tag-page"))
        waitFor(label: "Chill", of: element("page-title"))
        waitFor(itemCount: 2)
        XCTAssertTrue(element("rail-library").isSelected)
        XCTAssertFalse(element("category-panel").exists, "the Tags page's panel stays with its page")

        element("page-back").click()
        waitFor(element("tags-new-category"))
        showLibrary()
        waitFor(itemCount: 4)
        XCTAssertFalse(element("page-back").exists)
    }

    /// 29. One right-hand slot: the Queue panel replaces the tag panel, the queue button closes it again,
    /// and Show / Hide Details (⌥⌘I) toggles the details on the Library.
    func test29_panelsShareTheRightSlot() {
        launch()
        select("Alpha")
        waitFor(element("tag-panel"))
        queueButton.click()
        waitFor(element("queue-list"))
        XCTAssertFalse(element("tag-panel").exists)
        queueButton.click()
        waitUntil("the Queue panel closes") { !element("right-panel").exists }

        press("i", [.option, .command])
        waitFor(element("tag-panel"))
        press("i", [.option, .command])
        waitUntil("the details close") { !element("right-panel").exists }
    }

    /// 30. Dragging the panel's leading edge narrows it; double-clicking the edge restores the width.
    func test30_panelResizesFromItsEdge() {
        launch()
        openQueuePanel()
        let panel = element("right-panel")
        let handle = element("panel-resize-handle")
        waitFor(handle)
        waitUntilStill(panel)
        let start = panel.frame.width

        let grip = handle.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        grip.click(forDuration: 0.3, thenDragTo: grip.withOffset(CGVector(dx: 100, dy: 0)),
                   withVelocity: .slow, thenHoldForDuration: 0.2)
        waitUntil("the panel narrows") { panel.frame.width < start - 50 }

        handle.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).doubleClick()
        waitUntil("the width is restored") { abs(panel.frame.width - start) < 2 }
    }

    /// 31. The top bar stands in for the title bar: dragging it moves the window, and double-clicking it
    /// zooms (the system default) and back. The window is put back where it was.
    func test31_topBarMovesAndZoomsTheWindow() {
        launch()
        let window = app.windows.firstMatch
        let bar = element("top-bar")
        waitFor(bar)
        let start = window.frame
        // Right of the search field, clear of the window's buttons.
        let grip = bar.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5))
        grip.click(forDuration: 0.3, thenDragTo: grip.withOffset(CGVector(dx: 0, dy: 60)),
                   withVelocity: .slow, thenHoldForDuration: 0.2)
        waitUntil("the window moves down") { abs(window.frame.minY - (start.minY + 60)) < 8 }

        bar.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)).doubleClick()
        waitUntil("the window zooms") { window.frame.width > start.width + 20 }
        bar.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)).doubleClick()
        waitUntil("the window unzooms") { abs(window.frame.width - start.width) < 2 }

        let back = bar.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5))
        back.click(forDuration: 0.3, thenDragTo: back.withOffset(CGVector(dx: start.minX - window.frame.minX,
                                                                          dy: start.minY - window.frame.minY)),
                   withVelocity: .slow, thenHoldForDuration: 0.2)
    }

    private func press(_ key: String, _ modifiers: XCUIElement.KeyModifierFlags) {
        app.typeKey(key, modifierFlags: modifiers)
    }
}
