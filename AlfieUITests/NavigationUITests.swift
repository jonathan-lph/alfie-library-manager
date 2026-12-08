import XCTest

/// The window's shell: the rail, the tag page and Back, and the right-hand panel slot.
@MainActor
final class NavigationUITests: AlfieUITestCase {
    /// 28. The rail switches between the Library and Tags. "Show tagged" in a tag's menu, or a click on its
    /// row, opens its page with the Library highlighted; Back returns to the Tags page; the rail starts afresh
    /// with no Back.
    func test28_railTagPageAndBack() {
        launch()
        waitFor(element("library-page"))
        XCTAssertTrue(element("rail-library").isSelected)
        XCTAssertFalse(element("page-back").exists)

        showTags()
        XCTAssertTrue(element("rail-tags").isSelected)
        tagRow("Chill").rightClick()
        app.buttons["menu-item-Show tagged"].firstMatch.click()
        waitFor(element("tag-page"))
        waitFor(label: "Chill", of: element("page-title"))
        waitFor(itemCount: 2)
        XCTAssertTrue(element("rail-library").isSelected)

        element("page-back").click()
        waitFor(element("tags-create-category"))

        // A click on a tag's row opens its page too.
        tagRow("Focus").click()
        waitFor(label: "Focus", of: element("page-title"))
        element("page-back").click()
        waitFor(element("tags-create-category"))
        showLibrary()
        waitFor(itemCount: 4)
        XCTAssertFalse(element("page-back").exists)
    }

    /// 38. A tag page opens from a subtitle link, from another tag page's subtitle, from the chip menu's
    /// "Show tagged" and from search; it has Sort but no Group, keeps Library lit on the rail, and Back walks
    /// back through each page to the Library.
    func test38_tagPageOpensFromEverywhereAndBackReturns() {
        launch()
        waitFor(element("library-page"))

        element("card-subtitle-Alpha-Chill").click()
        waitFor(element("tag-page"))
        waitFor(label: "Chill", of: element("page-title"))
        waitFor(itemCount: 2)
        XCTAssertTrue(element("rail-library").isSelected)
        XCTAssertFalse(element("library-group").exists, "a tag page has Sort but no Group")
        waitFor(element("library-sort"))

        element("card-subtitle-Bravo-Focus").click()
        waitFor(label: "Focus", of: element("page-title"))
        waitFor(itemCount: 2)

        select("Charlie")
        waitFor(chip("Focus"))
        element("page-back").click()
        waitFor(label: "Chill", of: element("page-title"))
        XCTAssertFalse(element("right-panel").exists, "the details belong to the page they were opened on")

        select("Alpha")
        waitFor(chip("Chill"))
        chip("Chill").rightClick()
        app.buttons["menu-item-Show tagged"].firstMatch.click()
        // Already on Chill's page: nothing to open, so Back still leads to the Library.
        waitFor(label: "Chill", of: element("page-title"))

        search("fo")
        element("suggestion-tag-Focus").click()
        waitFor(label: "Focus", of: element("page-title"))
        element("page-back").click()
        waitFor(label: "Chill", of: element("page-title"))
        element("page-back").click()
        waitFor(element("library-page"))
        waitFor(itemCount: 4)
        XCTAssertFalse(element("page-back").exists)
    }

    /// 29. One right-hand slot: the Queue panel replaces the tag panel and clears the selection, the queue
    /// button closes it again,
    /// and Show / Hide Details (⌥⌘I) toggles the details on the Library.
    func test29_panelsShareTheRightSlot() {
        launch()
        select("Alpha")
        waitFor(element("tag-panel"))
        queueButton.click()
        waitFor(element("queue-list"))
        XCTAssertFalse(element("tag-panel").exists)
        waitUntil("the selection goes with the details") { !element("card-Alpha").isSelected }
        queueButton.click()
        waitUntil("the Queue panel closes") { !element("right-panel").exists }
        XCTAssertFalse(element("card-Alpha").isSelected)

        press("i", [.option, .command])
        waitFor(element("tag-panel"))
        press("i", [.option, .command])
        waitUntil("the details close") { !element("right-panel").exists }
    }

    /// 30. The panel opens at 35% of the window. Dragging its leading edge widens it (35% is near the 360 pt
    /// minimum), and it reopens at that width; double-clicking the edge restores 35%.
    func test30_panelResizesFromItsEdge() {
        launch()
        openQueuePanel()
        let panel = element("right-panel")
        let handle = element("panel-resize-handle")
        waitFor(handle)
        waitUntilStill(panel)
        let start = panel.frame.width
        // The panel's own content: the slot's frame also takes in the handle hanging past its edge.
        let window = app.windows.firstMatch.frame.width
        XCTAssertEqual(element("queue-list").frame.width, window * 0.35, accuracy: 3, "opens at 35% of the window")

        let grip = handle.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        grip.click(forDuration: 0.3, thenDragTo: grip.withOffset(CGVector(dx: -100, dy: 0)),
                   withVelocity: .slow, thenHoldForDuration: 0.2)
        waitUntil("the panel widens") { panel.frame.width > start + 50 }
        let resized = panel.frame.width
        queueButton.click()
        waitUntil("the panel closes") { !panel.exists }
        openQueuePanel()
        waitUntilStill(panel)
        XCTAssertEqual(panel.frame.width, resized, accuracy: 2, "a resized width is kept")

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
