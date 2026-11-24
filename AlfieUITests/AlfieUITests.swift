import XCTest

/// End-to-end scenarios from docs/handoff.md (WP7). Each launch uses an in-memory store seeded with
/// Alpha, Bravo, Charlie (30 s silent audio) and Delta (video); `tagged` adds Mood: Chill, Focus.
@MainActor
final class AlfieUITests: XCTestCase {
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

    func showHome() {
        element("sidebar-home").click()
        waitFor(element("item-count"))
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
        // XCUITest jumps the pointer; coming from elsewhere makes sure the card sees it arrive.
        element("item-count").hover()
        card.hover()
        let button = element("\(kind)-\(title)")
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

    func categoryHeader(_ category: String) -> XCUIElement { element("category-header-\(category)") }

    /// New tags in a category come from its sidebar header's context menu.
    func clickCategoryAdd(_ category: String) {
        let header = categoryHeader(category)
        waitFor(header)
        header.rightClick()
        app.menuItems["New Tag in \(category)…"].firstMatch.click()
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

    /// 3. Create a category, add a tag from its header menu; it appears in the sidebar and the panel. Clicking
    /// the header collapses and expands it.
    func test03_createCategoryAndTag() {
        launch(tagged: false)
        element("sidebar-tags").click()
        element("tags-new-category").click()
        enterName("Genre")
        clickCategoryAdd("Genre")
        enterName("Jazz")
        waitFor(sidebarTag("Jazz"))
        categoryHeader("Genre").click()
        waitFor(value: "collapsed", of: categoryHeader("Genre"))
        XCTAssertFalse(sidebarTag("Jazz").exists)
        categoryHeader("Genre").click()
        waitFor(sidebarTag("Jazz"))
        element("sidebar-home").click()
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

    /// 9. Play Charlie while Alpha plays: Charlie plays, the queue still has four.
    func test09_playNowJumpsWithinTheQueue() {
        launch()
        buildFourItemQueue()
        play("Alpha")
        waitFor(nowPlaying: "Alpha")
        // Play shows the Queue page; go back to Home for the next one.
        waitFor(element("queue-list"))
        showHome()
        play("Charlie")
        waitFor(nowPlaying: "Charlie")
        waitFor(queueCount: 4)
    }

    /// 10. Remove the playing item on the Queue page: the next one plays.
    func test10_removingThePlayingItemPlaysTheNext() {
        launch()
        buildFourItemQueue()
        play("Charlie")
        waitFor(nowPlaying: "Charlie")
        showQueuePage()
        let row = element("queue-row-Charlie")
        waitFor(row)
        row.rightClick()
        app.menuItems["Remove from Queue"].firstMatch.click()
        waitFor(nowPlaying: "Delta")
        // Moving on to a video by itself does not go full screen; only the user's Play does.
        XCTAssertFalse(element("video-screen").exists)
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

    /// 13. Delta shows a thumbnail and no video on Home. Playing it switches to the Queue page and fills the
    /// window with the video; Esc returns to the queue list and pauses; the bar's button reopens it.
    func test13_videoPlaysFullScreen() {
        launch(tagged: false)
        let thumb = element("thumb-Delta")
        waitFor(thumb)
        waitFor(label: "artwork", of: thumb)
        XCTAssertFalse(element("video-surface").exists)
        play("Delta")
        waitFor(nowPlaying: "Delta")
        waitFor(element("video-screen"))
        waitFor(element("video-surface"))
        XCTAssertFalse(element("sidebar").exists)
        press(.escape)
        waitFor(element("queue-list"))
        XCTAssertFalse(element("video-surface").exists)
        // Leaving the video pauses it.
        waitFor(label: "Play", of: playPause())
        element("player-watch").click()
        waitFor(element("video-surface"))
    }

    /// 13b. Clicking a thumbnail selects the card and opens the tag panel without playing it.
    func test13b_thumbnailSelectsAndHoverButtonsAct() {
        launch()
        // Off-centre: the middle of the thumbnail is the hover Play button.
        element("thumb-Alpha").coordinate(withNormalizedOffset: CGVector(dx: 0.15, dy: 0.8)).click()
        waitFor(element("tag-panel"))
        XCTAssertTrue(element("card-Alpha").isSelected)
        waitFor(nowPlaying: "Not Playing")
        // Clicking the selected card again closes the panel; so does a click on empty space.
        caption("Alpha").click()
        waitUntil("the panel closes on reclick") { !element("tag-panel").exists }
        select("Alpha")
        let grid = element("media-grid")
        grid.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.97)).click()
        waitUntil("the panel closes on empty space") { !element("tag-panel").exists }
        hoverButton("enqueue", "Charlie").click()
        waitFor(queueCount: 1)
        // Double-click plays, in the grid and in the list.
        element("caption-Bravo").doubleClick()
        waitFor(nowPlaying: "Bravo")
        showHome()
        setViewMode("List")
        element("row-Charlie").doubleClick()
        waitFor(nowPlaying: "Charlie")
    }

    /// 14. Transport: Next advances, Pause toggles, the last item ends with the queue intact.
    func test14_transport() {
        launch()
        addTagToQueue("Chill")
        waitFor(queueCount: 2)
        play("Alpha")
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

    /// 15. Appearance: choosing Dark then Light from the View menu does not break layout.
    func test15_appearanceSwitching() {
        launch()
        for mode in ["Dark", "Light"] {
            app.menuBars.menuBarItems["View"].click()
            app.menuItems["Appearance"].firstMatch.hover()
            app.menuItems[mode].firstMatch.click()
            waitFor(itemCount: 4)
            XCTAssertTrue(element("card-Alpha").isHittable)
            XCTAssertTrue(element("sidebar-queue").isHittable)
            XCTAssertTrue(element("player-play-pause").exists)
        }
    }

    /// 16. Click Alpha's thumbnail (player takes focus): Space pauses and resumes; → moves elapsed time
    /// forward about 10 s; ← moves it back; ← near the start stops at 0:00 on the same item.
    func test16_spaceAndArrowsControlTheFocusedPlayer() {
        launch()
        startPlaying("Alpha")
        press(.space)
        waitFor(label: "Play", of: playPause())
        press(.space)
        waitFor(label: "Pause", of: playPause())

        let before = elapsedSeconds()
        press(.rightArrow)
        waitUntil("→ seeks forward about 10 s") { (9...13).contains(elapsedSeconds() - before) }
        let forward = elapsedSeconds()
        press(.leftArrow)
        waitUntil("← seeks back about 10 s") { (7...11).contains(forward - elapsedSeconds()) }
        press(.leftArrow)
        press(.leftArrow)
        waitUntil("← near the start stops at 0:00") { elapsedSeconds() <= 1 }
        waitFor(nowPlaying: "Alpha")
    }

    /// 17. With Alpha playing, click Bravo's caption (focus leaves the player): Space does not pause, and →
    /// moves the grid selection instead of seeking. Click the player bar: Space pauses again.
    func test17_clickingElsewhereReturnsKeysToTheGrid() {
        launch()
        startPlaying("Alpha")
        showHome()
        select("Bravo")
        press(.space)
        usleep(500_000)
        XCTAssertEqual(playPause().label, "Pause")
        let elapsed = elapsedSeconds()
        press(.rightArrow)
        waitUntil("→ selects the next card") { element("card-Charlie").isSelected }
        XCTAssertLessThan(elapsedSeconds() - elapsed, 5)

        nowPlaying.click()
        press(.space)
        waitFor(label: "Play", of: playPause())
    }

    /// 18. With Alpha playing, click the search field and type "a b": the field contains "a b" and playback
    /// did not pause.
    func test18_typingInSearchDoesNotControlPlayback() {
        launch()
        startPlaying("Alpha")
        let field = app.windows.firstMatch.searchFields.firstMatch
        field.click()
        field.typeText("a b")
        waitFor(label: "a b", of: field)
        XCTAssertEqual(playPause().label, "Pause")
        waitFor(nowPlaying: "Alpha")
    }

    /// 19. Rebind Play / Pause to K: with the player focused, K toggles playback and Space no longer does.
    /// Assigning K to a second action is refused with a conflict message. Restore Defaults brings Space back.
    func test19_rebindingAShortcut() {
        launch()
        openKeyboardSettings()
        settings("shortcut-playPause").click()
        app.typeKey("k", modifierFlags: [])
        waitFor(label: "K", of: settings("shortcut-playPause"))
        closeSettings()

        startPlaying("Alpha")
        app.typeKey("k", modifierFlags: [])
        waitFor(label: "Play", of: playPause())
        press(.space)
        usleep(500_000)
        XCTAssertEqual(playPause().label, "Play", "Space no longer toggles playback")
        app.typeKey("k", modifierFlags: [])
        waitFor(label: "Pause", of: playPause())

        openKeyboardSettings()
        settings("shortcut-mute").click()
        app.typeKey("k", modifierFlags: [])
        XCTAssertTrue(settings("shortcut-conflict").waitForExistence(timeout: 5))
        let conflict = settings("shortcut-conflict")
        let message = conflict.label + ((conflict.value as? String) ?? "")
        XCTAssertTrue(message.contains("Play / Pause"), "conflict message was “\(message)”")
        waitFor(label: "None", of: settings("shortcut-mute"))
        settings("restore-defaults").click()
        waitFor(label: "Space", of: settings("shortcut-playPause"))
        closeSettings()

        nowPlaying.click()
        press(.space)
        waitFor(label: "Play", of: playPause())
    }

    /// 20. Tags page: open Mood, add "Calm" with the field (it appears in the sidebar), then trash it.
    /// Closing the panel leaves the cards.
    func test20_tagsPageAddsAndDeletesTags() {
        launch()
        element("sidebar-tags").click()
        let card = element("tags-category-Mood")
        waitFor(card)
        card.click()
        let field = element("panel-new-tag")
        waitFor(field)
        field.click()
        field.typeText("Calm\r")
        waitFor(sidebarTag("Calm"))
        waitFor(element("panel-tag-Calm"))
        hoverRow("panel-tag-Calm")
        waitFor(element("panel-delete-Calm"))
        clickHoverButton(element("panel-delete-Calm"))
        waitUntil("Calm is deleted") { !sidebarTag("Calm").exists }
        element("panel-close").click()
        waitUntil("the panel closes") { !element("category-panel").exists }
        XCTAssertTrue(card.exists)
    }

    /// 21. Playlists page: a saved playlist opens its items in the side panel; trash removes one.
    func test21_playlistPanelShowsAndRemovesItems() {
        launch()
        addTagToQueue("Chill")
        waitFor(queueCount: 2)
        showQueuePage()
        element("queue-save").click()
        enterName("Evening")
        element("sidebar-playlists").click()
        let card = element("playlist-Evening")
        waitFor(card)
        card.click()
        waitFor(element("playlist-detail"))
        waitFor(element("panel-item-Alpha"))
        waitFor(element("panel-item-Bravo"))
        hoverRow("panel-item-Alpha")
        waitFor(element("panel-remove-Alpha"))
        clickHoverButton(element("panel-remove-Alpha"))
        waitUntil("Alpha is removed") { !element("panel-item-Alpha").exists }
        XCTAssertTrue(element("panel-item-Bravo").exists)
        XCTAssertFalse(element("tag-panel").exists)
    }

    // MARK: Tag panel, sort, tag limit, date created, video keys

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

    /// A list-view column header, by its title.
    func columnHeader(_ title: String) -> XCUIElement {
        let table = element("media-table")
        let button = table.buttons[title].firstMatch
        if button.waitForExistence(timeout: 3) { return button }
        return table.descendants(matching: .any).matching(NSPredicate(format: "label == %@ OR title == %@", title, title)).firstMatch
    }

    func tableTitlesInOrder() -> [String] {
        app.windows.firstMatch.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH 'row-'")).allElementsBoundByIndex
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

    /// 22. Creating a tag whose name exists in the category offers the existing tag; accepting tags the
    /// selection with it and adds no second tag.
    func test22_duplicateNewTagOffersTheExistingTag() {
        launch()
        select("Alpha")
        waitFor(value: "off", of: chip("Focus"))
        element("panel-add-Mood").click()
        enterName("focus")
        let use = app.buttons["Use Existing Tag"].firstMatch
        XCTAssertTrue(use.waitForExistence(timeout: 10), "the existing-tag offer appears")
        use.click()
        waitFor(value: "on", of: chip("Focus"))
        let focusRows = app.outlines["sidebar"].descendants(matching: .any).matching(identifier: "sidebar-tag-Focus")
        XCTAssertEqual(focusRows.count, 1, "no second Focus tag")
        XCTAssertFalse(sidebarTag("focus").exists)
    }

    /// 23. Right-clicking a chip in the tag panel renames the tag everywhere, then deletes it.
    func test23_tagPanelChipMenuRenamesAndDeletes() {
        launch()
        select("Alpha")
        waitFor(value: "on", of: chip("Chill"))
        chip("Chill").rightClick()
        app.menuItems["Rename…"].firstMatch.click()
        clearAndType("Calm")
        waitFor(sidebarTag("Calm"))
        waitFor(value: "on", of: chip("Calm"))
        XCTAssertFalse(sidebarTag("Chill").exists)

        chip("Calm").rightClick()
        app.menuItems["Delete Tag"].firstMatch.click()
        waitUntil("Calm is deleted") { !sidebarTag("Calm").exists && !chip("Calm").exists }
        XCTAssertTrue(chip("Focus").exists)
    }

    /// 24. The list's sort survives leaving Home: Date Added, newest first, is still applied on return.
    func test24_listSortIsKeptAcrossPages() {
        launch(tagged: false)
        setViewMode("List")
        waitFor(element("row-Alpha"))
        XCTAssertEqual(tableTitlesInOrder(), ["Alpha", "Bravo", "Charlie", "Delta"])
        let header = columnHeader("Date Added")
        waitFor(header)
        // SwiftUI reports table headers as not hittable, so click them by position.
        header.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).click()
        usleep(500_000)
        header.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).click()
        waitUntil("newest first") { tableTitlesInOrder() == ["Delta", "Charlie", "Bravo", "Alpha"] }

        element("sidebar-tags").click()
        waitFor(element("tags-new-category"))
        showHome()
        waitFor(element("row-Delta"))
        XCTAssertEqual(tableTitlesInOrder(), ["Delta", "Charlie", "Bravo", "Alpha"])
    }

    /// 25. Delta's embedded creation date shows in the list's Date Created column and in the tag panel; the
    /// audio items, which have none, leave it empty.
    func test25_dateCreatedFromMetadata() {
        launch(tagged: false)
        select("Delta")
        waitFor(element("panel-metadata"))
        // The metadata identifier is copied onto every line, so search the whole panel.
        let created = element("tag-panel").descendants(matching: .any)
            .matching(NSPredicate(format: "value CONTAINS '2020' OR label CONTAINS '2020'"))
        waitUntil("the panel shows the 2020 creation date") { created.count >= 1 }
        select("Alpha")
        waitUntil("Alpha has no creation date") { created.count == 0 }

        setViewMode("List")
        waitFor(columnHeader("Date Created"))
        let cells = element("media-table").descendants(matching: .any)
            .matching(NSPredicate(format: "value CONTAINS '2020' OR label CONTAINS '2020'"))
        waitUntil("one row shows 2020") { cells.count >= 1 }
    }

    /// 26. Home shows three tag chips then "+N"; Settings ▸ General changes the limit, All removes "+N".
    func test26_tagLimitSetting() {
        launch()
        select("Bravo")
        for name in ["Calm", "Deep"] {
            element("panel-add-Mood").click()
            enterName(name)
            waitFor(value: "on", of: chip(name))
        }
        // Bravo: Calm, Chill, Deep, Focus.
        waitFor(caption("Bravo"), labelContains: "+1")
        setTagLimit("1")
        waitFor(caption("Bravo"), labelContains: "+3")
        setTagLimit("All")
        waitUntil("no +N with All") { !caption("Bravo").label.contains("+") }
        XCTAssertTrue(caption("Bravo").label.contains("Focus"))

        setTagLimit("3")
        setViewMode("List")
        let more = element("media-table").descendants(matching: .any).matching(identifier: "more-tags")
        waitUntil("the list shows +N for Bravo only") { more.count == 1 }
    }

    /// 27. In the video screen the keys stay with the player wherever the user clicks: on the bar's title,
    /// after Tab, and on the video.
    func test27_videoScreenKeysWorkAfterClickingAnywhere() {
        launch(tagged: false)
        startPlaying("Delta")
        waitFor(element("video-screen"))
        nowPlaying.click()
        press(.tab)
        let before = elapsedSeconds()
        press(.rightArrow)
        waitUntil("→ seeks forward after Tab") { elapsedSeconds() - before >= 8 }
        element("video-surface").click()
        press(.space)
        waitFor(label: "Play", of: playPause())
        element("player-elapsed").click()
        press(.space)
        waitFor(label: "Pause", of: playPause())
    }
}
