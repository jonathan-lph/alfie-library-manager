import XCTest

/// End-to-end scenarios from docs/handoff.md (WP7). Each launch uses an in-memory store seeded with
/// Alpha, Bravo, Charlie (30 s silent audio) and Delta (video); `tagged` adds Mood: Chill, Focus.
@MainActor
final class MediaCatalogueUITests: XCTestCase {
    var app: XCUIApplication!

    override func setUp() async throws {
        continueAfterFailure = false
    }

    override func tearDown() async throws {
        app?.terminate()
    }

    // MARK: Helpers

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

    var queueCount: XCUIElement { app.staticTexts["queue-count"] }

    func waitFor(queueCount count: Int, file: StaticString = #filePath, line: UInt = #line) {
        waitFor(label: "\(count) in queue", of: queueCount, file: file, line: line)
    }

    func sidebarTag(_ name: String) -> XCUIElement {
        app.outlines["sidebar"].descendants(matching: .any).matching(identifier: "sidebar-tag-\(name)").firstMatch
    }

    func enterName(_ name: String) {
        let field = element("name-field")
        waitFor(field)
        field.typeText(name)
        element("name-confirm").click()
    }

    func caption(_ title: String) -> XCUIElement { element("caption-\(title)") }
    func chip(_ name: String) -> XCUIElement { element("panel-chip-\(name)") }

    /// Clicks a caption and waits for the tag panel. The first selection opens the panel and reflows the
    /// grid, so give the layout a moment before clicking anything else in it.
    func select(_ title: String) {
        let wasOpen = element("tag-panel").exists
        caption(title).click()
        waitFor(element("tag-panel"))
        if !wasOpen { usleep(800_000) }
    }

    func search(_ text: String) {
        let field = app.windows.firstMatch.searchFields.firstMatch
        waitFor(field)
        field.click()
        field.typeKey("a", modifierFlags: .command)
        field.typeKey(.delete, modifierFlags: [])
        if !text.isEmpty { field.typeText(text) }
    }

    /// Grid is the first segment, List the second (the toolbar shows them as icons).
    func setViewMode(_ label: String) {
        let control = element("view-mode")
        waitFor(control)
        let index = label == "Grid" ? 0 : 1
        let radios = control.radioButtons
        let segment = radios.count > index ? radios.element(boundBy: index) : control.buttons.element(boundBy: index)
        waitFor(segment)
        segment.click()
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

    func showQueuePage() {
        element("sidebar-queue").click()
        waitFor(element("queue-list"))
    }

    /// Queue: Alpha, Bravo, Charlie (from Chill and Focus) then Delta through its context menu.
    func buildFourItemQueue() {
        addTagToQueue("Chill")
        addTagToQueue("Focus")
        waitFor(queueCount: 3)
        let delta = element("card-Delta")
        waitFor(delta)
        delta.rightClick()
        app.menuItems["Add to Queue"].firstMatch.click()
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

    /// The sidebar merges a section header into one element; its ＋ sits at the trailing end.
    func clickCategoryAdd(_ category: String) {
        let header = element("category-add-\(category)")
        waitFor(header)
        header.coordinate(withNormalizedOffset: CGVector(dx: 1, dy: 0.5)).withOffset(CGVector(dx: -6, dy: 0)).click()
    }

    func addTagToQueue(_ name: String) {
        let row = sidebarTag(name)
        waitFor(row)
        row.rightClick()
        app.menuItems["Add to Queue"].firstMatch.click()
    }

    // MARK: Scenarios

    /// 1. Home lists the four seeded items; switching Grid ↔ List keeps the count.
    func test01_gridAndListShowTheSameItems() {
        launch(tagged: false)
        waitFor(element("card-Alpha"))
        setViewMode("List")
        waitFor(element("media-table"))
        waitFor(itemCount: 4)
        setViewMode("Grid")
        waitFor(element("card-Delta"))
        waitFor(itemCount: 4)
    }

    /// 2. Search by title, by file name (.wav), and by tag name narrows the list.
    func test02_searchNarrowsTheList() {
        launch()
        search("Alpha")
        waitFor(itemCount: 1)
        search(".wav")
        waitFor(itemCount: 3)
        search("Chill")
        waitFor(itemCount: 2)
        setViewMode("List")
        waitFor(itemCount: 2)
        search("")
        waitFor(itemCount: 4)
    }

    /// 4. Click a caption: the tag panel opens; toggle two chips; both pills appear.
    func test04_tagPanelTogglesChips() {
        launch()
        select("Delta")
        waitFor(value: "off", of: chip("Chill"))
        chip("Chill").click()
        chip("Focus").click()
        waitFor(value: "on", of: chip("Chill"))
        waitFor(value: "on", of: chip("Focus"))
        waitFor(caption("Delta"), labelContains: "Chill")
        waitFor(caption("Delta"), labelContains: "Focus")
    }

    /// 5. ⌘-select Alpha and Charlie: a chip on only one shows mixed; clicking it tags both.
    func test05_mixedChipTagsTheWholeSelection() {
        launch()
        select("Alpha")
        XCUIElement.perform(withKeyModifiers: .command) { caption("Charlie").click() }
        waitFor(element("tag-panel"))
        waitFor(value: "mixed", of: chip("Chill"))
        chip("Chill").click()
        waitFor(value: "on", of: chip("Chill"))
        waitFor(caption("Charlie"), labelContains: "Chill")
    }

    /// WP4 check: a chip toggled with three items selected changes all three.
    func test05b_chipChangesEveryItemOfAThreeItemSelection() {
        launch()
        select("Alpha")
        XCUIElement.perform(withKeyModifiers: .command) {
            caption("Bravo").click()
            caption("Delta").click()
        }
        waitFor(element("tag-panel"))
        waitFor(value: "mixed", of: chip("Focus"))
        chip("Focus").click()
        waitFor(value: "on", of: chip("Focus"))
        for title in ["Alpha", "Bravo", "Delta"] {
            waitFor(caption(title), labelContains: "Focus")
        }
        chip("Focus").click()
        waitFor(value: "off", of: chip("Focus"))
        waitFor(caption("Bravo"), labelContains: "Chill")
        XCTAssertFalse(caption("Bravo").label.contains("Focus"))
    }

    /// 6. Select Chill: 2 items. ⌘-click Focus as well: 1 item (Bravo). No Any/All switch exists.
    func test06_selectingTagsNarrowsHome() {
        launch()
        sidebarTag("Chill").click()
        waitFor(itemCount: 2)
        XCUIElement.perform(withKeyModifiers: .command) { sidebarTag("Focus").click() }
        waitFor(itemCount: 1)
        waitFor(element("card-Bravo"))
        XCTAssertFalse(element("match-mode").exists)
    }

    /// 3. Create a category, add a tag with its ＋; it appears in the sidebar and the panel.
    func test03_createCategoryAndTag() {
        launch(tagged: false)
        element("new-category").click()
        enterName("Genre")
        clickCategoryAdd("Genre")
        enterName("Jazz")
        waitFor(sidebarTag("Jazz"))
        select("Alpha")
        waitFor(value: "off", of: chip("Jazz"))
    }

    /// 7 (first half). Add to Queue on Chill: badge 2. On Focus: badge 3, one already in queue.
    func test07_addTagsToQueue() {
        launch()
        waitFor(queueCount: 0)
        addTagToQueue("Chill")
        waitFor(queueCount: 2)
        addTagToQueue("Focus")
        waitFor(queueCount: 3)
        waitFor(label: "Added 1, 1 already in queue", of: app.staticTexts["status-message"])
    }

    /// 7 (second half). Clear, then drag Chill onto Queue: badge 2.
    func test07b_dragATagOntoTheQueue() {
        launch()
        addTagToQueue("Chill")
        waitFor(queueCount: 2)
        showQueuePage()
        element("queue-clear").click()
        waitFor(queueCount: 0)
        // click(forDuration:thenDragTo:) starts a real drag session; press(forDuration:thenDragTo:) does not.
        sidebarTag("Chill").click(forDuration: 0.8, thenDragTo: element("sidebar-queue"))
        waitFor(queueCount: 2)
    }

    /// 8. Add Delta through its context menu; the Queue page lists four items in order.
    func test08_queuePageListsItemsInOrder() {
        launch()
        buildFourItemQueue()
        showQueuePage()
        waitFor(element("queue-row-Delta"))
        XCTAssertEqual(queueRowTitlesInOrder(), ["Alpha", "Bravo", "Charlie", "Delta"])
    }

    /// WP5 check: the queue can be reordered by dragging on the Queue page.
    func test08b_queueCanBeReordered() {
        launch()
        buildFourItemQueue()
        showQueuePage()
        let delta = element("queue-row-Delta"), alpha = element("queue-row-Alpha")
        waitFor(delta)
        delta.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).click(
            forDuration: 0.8,
            thenDragTo: alpha.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.15)),
            withVelocity: .slow,
            thenHoldForDuration: 0.5
        )
        for _ in 0..<10 where queueRowTitlesInOrder().last == "Delta" { usleep(300_000) }
        // Exactly where the drop lands depends on the insertion indicator; what matters is that Delta moved
        // up and nothing was lost or duplicated.
        let order = queueRowTitlesInOrder()
        XCTAssertNotEqual(order.last, "Delta", "order is \(order)")
        XCTAssertEqual(order.sorted(), ["Alpha", "Bravo", "Charlie", "Delta"])
        XCTAssertEqual(order.filter { $0 != "Delta" }, ["Alpha", "Bravo", "Charlie"])
    }

    /// 9. Click Charlie's thumbnail while Alpha plays: Charlie plays, the queue still has four.
    func test09_playNowJumpsWithinTheQueue() {
        launch()
        buildFourItemQueue()
        element("thumb-Alpha").click()
        waitFor(nowPlaying: "Alpha")
        element("thumb-Charlie").click()
        waitFor(nowPlaying: "Charlie")
        waitFor(queueCount: 4)
    }

    /// 10. Remove the playing item on the Queue page: the next one plays.
    func test10_removingThePlayingItemPlaysTheNext() {
        launch()
        buildFourItemQueue()
        element("thumb-Charlie").click()
        waitFor(nowPlaying: "Charlie")
        showQueuePage()
        let row = element("queue-row-Charlie")
        waitFor(row)
        row.rightClick()
        app.menuItems["Remove from Queue"].firstMatch.click()
        waitFor(nowPlaying: "Delta")
        waitFor(queueCount: 3)
    }

    /// 11. Save as Playlist "Evening", Clear (badge 0), then Add to Queue from "Evening": four items.
    /// Adding "Evening" again adds none.
    func test11_saveClearAndRefillFromAPlaylist() {
        launch()
        buildFourItemQueue()
        showQueuePage()
        element("queue-save").click()
        enterName("Evening")
        element("queue-clear").click()
        waitFor(queueCount: 0)
        element("sidebar-playlists").click()
        let add = element("playlist-add-Evening")
        waitFor(add)
        add.click()
        waitFor(queueCount: 4)
        add.click()
        waitFor(label: "All 4 already in queue", of: app.staticTexts["status-message"])
        waitFor(queueCount: 4)
        showQueuePage()
        XCTAssertEqual(queueRowTitlesInOrder(), ["Alpha", "Bravo", "Charlie", "Delta"])
    }

    /// 13. Delta shows a thumbnail and the video surface appears when it plays.
    func test13_videoHasAThumbnailAndASurface() {
        launch(tagged: false)
        let thumb = element("thumb-Delta")
        waitFor(thumb)
        waitFor(label: "artwork", of: thumb)
        XCTAssertFalse(element("video-surface").exists)
        thumb.click()
        waitFor(nowPlaying: "Delta")
        waitFor(element("video-surface"))
    }

    /// 14. Transport: Next advances, Pause toggles, the last item ends with the queue intact.
    func test14_transport() {
        launch()
        addTagToQueue("Chill")
        waitFor(queueCount: 2)
        element("thumb-Alpha").click()
        waitFor(nowPlaying: "Alpha")
        element("player-next").click()
        waitFor(nowPlaying: "Bravo")
        waitFor(label: "Pause", of: playPause())
        playPause().click()
        waitFor(label: "Play", of: playPause())
        playPause().click()
        waitFor(label: "Pause", of: playPause())
        element("player-scrubber").adjust(toNormalizedSliderPosition: 0.95)
        waitFor(nowPlaying: "Not Playing")
        waitFor(queueCount: 2)
    }
}
