import XCTest

/// Shared set-up and helpers for the end-to-end scenarios. Each launch uses an
/// in-memory store seeded with Alpha, Bravo, Charlie (30 s silent audio) and Delta (video); `tagged` adds
/// Mood: Chill, Focus. The scenarios are in one subclass per area.
@MainActor
class AlfieUITestCase: XCTestCase {
    var app: XCUIApplication!

    override func setUp() async throws {
        continueAfterFailure = false
    }

    override func tearDown() async throws {
        app?.terminate()
    }

    func launch(tagged: Bool = true) {
        launch(scenario: tagged ? "tagged" : nil)
        waitFor(itemCount: 4)
    }

    func launchEmpty() {
        launch(scenario: "empty")
        waitFor(itemCount: 0)
    }

    /// `store` sets `UITEST_STORE`: `new` or `keep`, for a catalogue on disk that outlives the app.
    func launch(scenario: String?, store: String? = nil, keyboardNavigation: Bool = false) {
        app = XCUIApplication()
        // Only flag-style arguments: under XCUITest a "-key value" pair stops the window from opening.
        app.launchArguments = ["-ui-testing"]
        if let scenario { app.launchEnvironment["UITEST_SCENARIO"] = scenario }
        if let store { app.launchEnvironment["UITEST_STORE"] = store }
        if keyboardNavigation { app.launchEnvironment["UITEST_KEYBOARD_NAVIGATION"] = "on" }
        app.launch()
        XCTAssertTrue(element("page-title").waitForExistence(timeout: 20))
    }

    /// Looks inside the main window (sheets included). Queries rooted at the app miss sheet contents.
    func element(_ identifier: String) -> XCUIElement {
        app.windows.firstMatch.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    /// Looks in every window of the app: for views in a window of their own, such as the details panel's
    /// add-tag dropdown.
    func anywhere(_ identifier: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    func waitFor(_ element: XCUIElement, timeout: TimeInterval = 10, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(element.waitForExistence(timeout: timeout), "\(element) not found", file: file, line: line)
    }

    /// The page's item count, which only VoiceOver reads (the page title's value).
    func waitFor(itemCount: Int, file: StaticString = #filePath, line: UInt = #line) {
        waitFor(label: "\(itemCount) \(itemCount == 1 ? "item" : "items")", of: element("page-title"), file: file, line: line)
    }

    func waitFor(label: String, of element: XCUIElement, timeout: TimeInterval = 10, file: StaticString = #filePath, line: UInt = #line) {
        let predicate = NSPredicate(format: "label == %@ OR value == %@", label, label)
        let expectation = XCTNSPredicateExpectation(predicate: predicate, object: element)
        let result = XCTWaiter().wait(for: [expectation], timeout: timeout)
        XCTAssertEqual(result, .completed, "expected “\(label)”, got label “\(element.label)” value “\(String(describing: element.value))”", file: file, line: line)
    }

    /// The player bar's queue button, whose label carries the queue's length.
    var queueButton: XCUIElement { element("player-queue") }

    func waitFor(queueCount count: Int, file: StaticString = #filePath, line: UInt = #line) {
        waitFor(label: "Queue, \(count) items", of: queueButton, file: file, line: line)
    }

    func tagRow(_ name: String) -> XCUIElement { element("tag-row-\(name)") }

    func column(_ category: String) -> XCUIElement { element("category-\(category)") }

    /// Hovers a category's heading on the Tags page, so its hover buttons draw, and returns one:
    /// `category-add-<name>` (kind "add") or `category-more-<name>` (kind "more").
    func categoryButton(_ kind: String, of category: String) -> XCUIElement {
        let heading = element("category-heading-\(category)")
        let button = element("category-\(kind)-\(category)")
        // XCUITest jumps the pointer, so the heading may miss it arriving: come from elsewhere, at a few points.
        for dx in [0.5, 0.2, 0.8] where !button.exists {
            element("tags-sort").hover()
            heading.coordinate(withNormalizedOffset: CGVector(dx: dx, dy: 0.5)).hover()
            _ = button.waitForExistence(timeout: 2)
        }
        waitFor(button)
        return button
    }

    /// A button drawn only while `anchor` is hovered: moves the pointer to `away`, then onto `anchor` at a few
    /// points (XCUITest jumps the pointer, so the anchor may miss it arriving), until the button shows.
    func hoverButton(_ buttonID: String, over anchorID: String, from awayID: String) -> XCUIElement {
        let anchor = element(anchorID)
        let button = element(buttonID)
        waitFor(anchor)
        for dx in [0.5, 0.2, 0.8] where !button.exists {
            element(awayID).hover()
            anchor.coordinate(withNormalizedOffset: CGVector(dx: dx, dy: 0.5)).hover()
            _ = button.waitForExistence(timeout: 2)
        }
        waitFor(button)
        return button
    }

    func clearQueue() {
        clickHoverButton(hoverButton("queue-clear", over: "queue-header", from: "player-bar"))
    }

    /// Hovers a Queue panel row and returns one of its hover buttons (`play`, `next`, `remove`).
    func queueRowButton(_ kind: String, of title: String) -> XCUIElement {
        let row = element("queue-row-\(title)")
        let button = element("queue-\(kind)-\(title)")
        waitFor(row)
        // As for category headings: come from elsewhere, so the row sees the pointer arrive.
        for dx in [0.5, 0.3, 0.7] where !button.exists {
            element("panel-title").hover()
            row.coordinate(withNormalizedOffset: CGVector(dx: dx, dy: 0.5)).hover()
            _ = button.waitForExistence(timeout: 2)
        }
        waitFor(button)
        return button
    }

    /// Adds tags to a category on the Tags page with its tag-plus field, one Return each, then closes the field.
    func addTagsOnTagsPage(_ names: [String], to category: String) {
        clickHoverButton(categoryButton("add", of: category))
        let field = element("category-new-tag-\(category)")
        waitFor(field)
        field.click()
        for name in names {
            field.typeText(name + "\r")
            waitFor(tagRow(name))
        }
        field.typeKey(.escape, modifierFlags: [])
        waitUntil("the field closes") { !field.exists }
    }

    /// Chooses `title` from the category menu, opened by right-clicking the category's heading.
    func chooseCategoryMenu(_ title: String, of category: String) {
        element("category-heading-\(category)").rightClick()
        let item = app.buttons["menu-item-\(title)"].firstMatch
        XCTAssertTrue(item.waitForExistence(timeout: 3), title)
        item.click()
    }

    func enterName(_ name: String) {
        let field = element("name-field")
        waitFor(field)
        field.typeText(name)
        element("name-confirm").click()
    }

    /// A card's title: click it to select the card without touching the hover buttons.
    func caption(_ title: String) -> XCUIElement { element("card-title-\(title)") }

    /// A card, labelled with its title and subtitle ("Bravo, Chill, +1").
    func card(_ title: String) -> XCUIElement { element("card-\(title)") }

    /// An applied tag's chip in the details panel (its name button). A tag only some of the selection has is
    /// labelled "<name>, on some selected items".
    func chip(_ name: String) -> XCUIElement { element("panel-chip-\(name)") }

    /// Types `name` into a category's add-tag field in the details panel and presses Return, which picks the
    /// first row: the existing tag of that name, or "create" for a new one. Waits for its chip.
    func addTag(_ name: String, in category: String) {
        let field = element("panel-add-\(category)")
        waitFor(field)
        field.click()
        field.typeText(name)
        waitFor(anywhere("panel-suggestions"))
        field.typeText("\r")
        waitFor(chip(name))
    }

    /// Clicks a caption and waits for the tag panel. The first selection opens the panel and reflows the
    /// grid, so wait until the clicked card stops moving before clicking anything else in it.
    func select(_ title: String) {
        let wasOpen = element("tag-panel").exists
        caption(title).click()
        waitFor(element("tag-panel"))
        if !wasOpen { waitUntilStill(caption(title)) }
    }

    /// Waits until `element` has kept the same frame for a few checks in a row (a layout has settled).
    func waitUntilStill(_ element: XCUIElement, timeout: TimeInterval = 3, file: StaticString = #filePath, line: UInt = #line) {
        var last = element.frame
        var steady = 0
        waitUntil("\(element) stops moving", timeout: timeout, {
            let frame = element.frame
            steady = frame == last ? steady + 1 : 0
            last = frame
            return steady >= 3
        }, file: file, line: line)
    }

    /// Asserts that `element` does not come to show `label` within `duration`: for checking that a key did
    /// nothing, where there is no change to wait for.
    func expectNoChange(to label: String, of element: XCUIElement, within duration: TimeInterval = 0.5,
                        _ message: String, file: StaticString = #filePath, line: UInt = #line) {
        let predicate = NSPredicate(format: "label == %@ OR value == %@", label, label)
        let expectation = XCTNSPredicateExpectation(predicate: predicate, object: element)
        expectation.isInverted = true
        let result = XCTWaiter().wait(for: [expectation], timeout: duration)
        XCTAssertEqual(result, .completed, message, file: file, line: line)
    }

    var searchField: XCUIElement { element("search-field") }

    func search(_ text: String) {
        let field = searchField
        waitFor(field)
        field.click()
        field.typeKey("a", modifierFlags: .command)
        field.typeKey(.delete, modifierFlags: [])
        if !text.isEmpty { field.typeText(text) }
    }

    func setViewMode(_ label: String) {
        let button = element(["Grid": "view-grid", "Small Grid": "view-small-grid"][label] ?? "view-list")
        waitFor(button)
        button.click()
    }

    func waitFor(value: String, of element: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        waitFor(label: value, of: element, file: file, line: line)
    }

    func waitFor(_ element: XCUIElement, labelContains text: String, file: StaticString = #filePath, line: UInt = #line) {
        let predicate = NSPredicate(format: "label CONTAINS %@", text)
        let result = XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: predicate, object: element)], timeout: 10)
        XCTAssertEqual(result, .completed, "“\(element.label)” does not contain “\(text)”", file: file, line: line)
    }

    var nowPlaying: XCUIElement { element("now-playing-title") }

    func waitFor(nowPlaying title: String, file: StaticString = #filePath, line: UInt = #line) {
        waitFor(label: title, of: nowPlaying, file: file, line: line)
    }

    func showLibrary() {
        element("rail-library").click()
        waitFor(element("library-page"))
    }

    func showTags() {
        element("rail-tags").click()
        waitFor(element("tags-page"))
    }

    func openQueuePanel() {
        if !element("queue-list").exists { queueButton.click() }
        waitFor(element("queue-list"))
    }

    /// Queue: Alpha, Bravo, Charlie (from Chill and Focus) then Delta through its context menu.
    func buildFourItemQueue() {
        addTagToQueue("Chill")
        addTagToQueue("Focus")
        waitFor(queueCount: 3)
        showLibrary()
        let delta = element("card-Delta")
        waitFor(delta)
        delta.rightClick()
        app.buttons["menu-item-Add to queue"].firstMatch.click()
        waitFor(queueCount: 4)
    }

    func queueRowTitlesInOrder() -> [String] {
        let rows = app.windows.firstMatch.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH 'queue-row-'")).allElementsBoundByIndex
        return rows.sorted { $0.frame.minY < $1.frame.minY }
            .map { String($0.identifier.dropFirst("queue-row-".count)) }
            .reduce(into: [String]()) { if $0.last != $1 { $0.append($1) } }
    }

    func playPause() -> XCUIElement { element("player-play-pause") }

    /// Elapsed time in seconds, from the player's "m:ss" label.
    func elapsedSeconds() -> Int {
        let element = self.element("player-elapsed")
        let text = (element.value as? String).flatMap { $0.isEmpty ? nil : $0 } ?? element.label
        let parts = text.split(separator: ":").compactMap { Int($0) }
        return parts.reduce(0) { $0 * 60 + $1 }
    }

    func press(_ key: XCUIKeyboardKey, _ modifiers: XCUIElement.KeyModifierFlags = []) {
        app.typeKey(key, modifierFlags: modifiers)
    }

    func waitUntil(_ description: String, timeout: TimeInterval = 5, _ condition: () -> Bool,
                   file: StaticString = #filePath, line: UInt = #line) {
        let deadline = Date().addingTimeInterval(timeout)
        while !condition() && Date() < deadline { usleep(200_000) }
        XCTAssertTrue(condition(), description, file: file, line: line)
    }

    func play(_ title: String) {
        hoverButton("play", title).click()
    }

    /// A card's hover button (`play`, `enqueue` or `more`), after moving the pointer over the card.
    func hoverButton(_ kind: String, _ title: String) -> XCUIElement {
        let card = element("card-\(title)")
        waitFor(card)
        // With a side panel open the grid may have one column; bring the card's middle into view.
        // `isHittable` is true for a card scrolled out of sight, so compare frames. (XCUITest's scroll sign
        // follows a system setting, so try one way, then the other.)
        let grid = element("media-grid"), thumb = element("card-thumb-\(title)")
        for deltaY in [-60.0, 60.0] {
            for _ in 0..<12 where !grid.frame.contains(thumb.frame) {
                grid.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).scroll(byDeltaX: 0, deltaY: deltaY)
            }
        }
        // XCUITest jumps the pointer; coming from elsewhere makes sure the card sees it arrive.
        element("page-title").hover()
        card.hover()
        let button = element("card-\(kind == "enqueue" ? "queue" : kind)-\(title)")
        waitFor(button)
        return button
    }

    func hoverRow(_ identifier: String) {
        element("panel-title").hover()
        let row = element(identifier)
        waitFor(row)
        row.hover()
    }

    /// Clicks a row's hover button by position. XCUITest jumps the pointer rather than moving it, so the row
    /// may not see the hover and the button can still be drawn clear, which XCUITest treats as not hittable.
    func clickHoverButton(_ button: XCUIElement) {
        button.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).click()
    }

    func startPlaying(_ title: String) {
        play(title)
        waitFor(nowPlaying: title)
        waitFor(label: "Pause", of: playPause())
    }

    func enterFullScreen() {
        element("player-full-screen").click()
        waitFor(element("video-screen"))
    }

    func showFullScreenBar() {
        let screen = element("video-screen")
        for dx in [0.4, 0.6, 0.45, 0.55] {
            screen.coordinate(withNormalizedOffset: CGVector(dx: dx, dy: 0.4)).hover()
            if queueButton.waitForExistence(timeout: 1) { return }
        }
        XCTFail("moving the pointer does not show the player bar")
    }

    func click(_ element: XCUIElement, holding modifiers: XCUIElement.KeyModifierFlags) {
        XCUIElement.perform(withKeyModifiers: modifiers) { element.click() }
    }

    /// Opens Settings on the Keyboard tab (Settings remembers its last tab, so click it only if needed).
    func openKeyboardSettings() {
        app.typeKey(",", modifierFlags: .command)
        if !settings("shortcut-playPause").waitForExistence(timeout: 3) {
            let tab = app.toolbars.descendants(matching: .any).matching(NSPredicate(format: "label == 'Keyboard' OR title == 'Keyboard'")).firstMatch
            XCTAssertTrue(tab.waitForExistence(timeout: 5))
            tab.click()
        }
        XCTAssertTrue(settings("shortcut-playPause").waitForExistence(timeout: 5))
    }

    func settings(_ identifier: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    func closeSettings() {
        app.typeKey("w", modifierFlags: .command)
        waitFor(element("page-title"))
    }

    func addTagToQueue(_ name: String) {
        showTags()
        let row = tagRow(name)
        waitFor(row)
        row.rightClick()
        app.buttons["menu-item-Add to queue"].firstMatch.click()
    }

    /// Opens Settings on the General tab (Settings remembers its last tab, so click it only if needed).
    func openGeneralSettings() {
        app.typeKey(",", modifierFlags: .command)
        if !settings("tag-limit-picker").waitForExistence(timeout: 3) {
            let tab = app.toolbars.descendants(matching: .any).matching(NSPredicate(format: "label == 'General' OR title == 'General'")).firstMatch
            XCTAssertTrue(tab.waitForExistence(timeout: 5))
            tab.click()
        }
        XCTAssertTrue(settings("tag-limit-picker").waitForExistence(timeout: 5))
    }

    func setTagLimit(_ label: String) {
        openGeneralSettings()
        let picker = settings("tag-limit-picker")
        picker.click()
        let item = app.buttons["menu-item-\(label)"].firstMatch
        XCTAssertTrue(item.waitForExistence(timeout: 5))
        item.click()
        closeSettings()
    }

    func chooseSort(_ title: String) {
        element("library-sort").click()
        let item = app.buttons["menu-item-\(title)"].firstMatch
        XCTAssertTrue(item.waitForExistence(timeout: 3), title)
        item.click()
    }

    func listTitlesInOrder() -> [String] {
        let parts = ["row-play-", "row-queue-", "row-more-", "row-subtitle-"]
        return app.windows.firstMatch.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH 'row-'")).allElementsBoundByIndex
            .filter { element in !parts.contains { element.identifier.hasPrefix($0) } }
            .sorted { $0.frame.minY < $1.frame.minY }
            .map { String($0.identifier.dropFirst("row-".count)) }
    }

    func clearAndType(_ text: String) {
        let field = element("name-field")
        waitFor(field)
        field.typeKey("a", modifierFlags: .command)
        field.typeText(text)
        element("name-confirm").click()
    }
}
