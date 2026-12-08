import XCTest

/// Shared set-up and helpers for the end-to-end scenarios (listed in docs/testing.md). Each launch uses an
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
        app = XCUIApplication()
        // Only flag-style arguments: under XCUITest a "-key value" pair stops the window from opening.
        app.launchArguments = ["-ui-testing"]
        if tagged { app.launchEnvironment["UITEST_SCENARIO"] = "tagged" }
        app.launch()
        XCTAssertTrue(app.staticTexts["item-count"].waitForExistence(timeout: 20))
        waitFor(itemCount: 4)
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

    func waitFor(itemCount: Int, file: StaticString = #filePath, line: UInt = #line) {
        waitFor(label: "\(itemCount) \(itemCount == 1 ? "item" : "items")", of: app.staticTexts["item-count"], file: file, line: line)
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

    /// A tag's row in its category's panel on the Tags page (open it with `openCategory`).
    func tagRow(_ name: String) -> XCUIElement { element("panel-tag-\(name)") }

    /// Shows the Tags page with `category`'s tags open in the right panel.
    func openCategory(_ category: String) {
        showTags()
        // Clicking the open category's card again closes its panel, so click only to open or switch.
        // The title is static text, which XCUITest may report in `value` rather than `label`.
        let title = element("panel-title")
        let shown = element("category-panel").exists
            && (title.label.contains(category) || ((title.value as? String) ?? "").contains(category))
        if !shown {
            let card = element("tags-category-\(category)")
            waitFor(card)
            card.click()
        }
        waitFor(element("category-panel"))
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

    /// Replaces the top bar's search text; suggestions appear under it.
    func search(_ text: String) {
        let field = searchField
        waitFor(field)
        field.click()
        field.typeKey("a", modifierFlags: .command)
        field.typeKey(.delete, modifierFlags: [])
        if !text.isEmpty { field.typeText(text) }
    }

    /// The page header's grid / list switch.
    func setViewMode(_ label: String) {
        let button = element(label == "Grid" ? "view-grid" : "view-list")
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
        waitFor(element("tags-new-category"))
    }

    /// Opens the Queue panel from the player bar, unless it is open already.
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

    /// Hovers a card and clicks its Play button.
    func play(_ title: String) {
        hoverButton("play", title).click()
    }

    /// A card's hover button (`play` or `enqueue`), after moving the pointer over the card.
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
        element("item-count").hover()
        card.hover()
        let button = element("card-\(kind == "play" ? "play" : "queue")-\(title)")
        waitFor(button)
        return button
    }

    /// Moves the pointer off the panel and back onto a row.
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
        waitFor(element("item-count"))
    }

    /// Adds a tag's items to the queue from its row on the Tags page. The seeded tags are in Mood.
    func addTagToQueue(_ name: String, in category: String = "Mood") {
        openCategory(category)
        let row = tagRow(name)
        waitFor(row)
        row.rightClick()
        app.menuItems["Add to Queue"].firstMatch.click()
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
        // Look inside the pop-up: the menu bar has hidden items with the same titles.
        let item = picker.menuItems[label].firstMatch
        XCTAssertTrue(item.waitForExistence(timeout: 5))
        item.click()
        closeSettings()
    }

    /// Chooses an entry in the Sort pill's menu ("Added At", "Descending", …).
    func chooseSort(_ title: String) {
        element("library-sort").click()
        let item = app.buttons["menu-item-\(title)"].firstMatch
        XCTAssertTrue(item.waitForExistence(timeout: 3), title)
        item.click()
    }

    /// The list's rows, top to bottom, by title.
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
