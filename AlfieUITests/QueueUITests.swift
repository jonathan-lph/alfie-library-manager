import XCTest

/// The queue: adding, dragging, reordering, removing.
@MainActor
final class QueueUITests: AlfieUITestCase {
    func test07_addTagsToQueue() {
        launch()
        waitFor(queueCount: 0)
        addTagToQueue("Chill")
        waitFor(queueCount: 2)
        addTagToQueue("Focus")
        waitFor(queueCount: 3)
        waitFor(label: "Added 1, 1 already in queue", of: element("toast-message"))
        waitUntil("the toast hides itself", timeout: 10) { !element("toast").exists }
    }

    func test07b_dragATagOntoTheQueue() {
        launch()
        addTagToQueue("Chill")
        waitFor(queueCount: 2)
        openQueuePanel()
        XCTAssertFalse(element("queue-clear").exists, "Clear shows only on the header's hover")
        clearQueue()
        waitFor(queueCount: 0)
        showTags()
        // click(forDuration:thenDragTo:) starts a real drag session; press(forDuration:thenDragTo:) does not.
        tagRow("Chill").click(forDuration: 0.8, thenDragTo: element("player-bar"))
        waitFor(queueCount: 2)
    }

    func test08_queuePageListsItemsInOrder() {
        launch()
        buildFourItemQueue()
        openQueuePanel()
        waitFor(element("queue-row-Delta"))
        XCTAssertEqual(queueRowTitlesInOrder(), ["Alpha", "Bravo", "Charlie", "Delta"])
    }

    func test08b_queueCanBeReordered() {
        launch()
        buildFourItemQueue()
        openQueuePanel()
        let delta = element("queue-row-Delta"), alpha = element("queue-row-Alpha")
        waitFor(delta)
        delta.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).click(
            forDuration: 0.8,
            thenDragTo: alpha.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.15)),
            withVelocity: .slow,
            thenHoldForDuration: 0.5
        )
        waitUntil("Delta moves up", timeout: 3) { queueRowTitlesInOrder().last != "Delta" }
        // Exactly where the drop lands depends on the insertion indicator; what matters is that Delta moved
        // up and nothing was lost or duplicated.
        let order = queueRowTitlesInOrder()
        XCTAssertNotEqual(order.last, "Delta", "order is \(order)")
        XCTAssertEqual(order.sorted(), ["Alpha", "Bravo", "Charlie", "Delta"])
        XCTAssertEqual(order.filter { $0 != "Delta" }, ["Alpha", "Bravo", "Charlie"])
    }

    func test09_playNowReplacesTheQueue() {
        launch()
        buildFourItemQueue()
        play("Alpha")
        waitFor(nowPlaying: "Alpha")
        waitFor(queueCount: 1)
        // Audio plays where the user is, and Play leaves the Queue panel as it was.
        XCTAssertTrue(element("library-page").exists)
        XCTAssertFalse(element("right-panel").exists)
        play("Charlie")
        waitFor(nowPlaying: "Charlie")
        waitFor(queueCount: 1)
    }

    func test45_playOnAMultiSelectionQueuesTheSelection() {
        launch()
        buildFourItemQueue()
        select("Bravo")
        XCUIElement.perform(withKeyModifiers: .command) { caption("Delta").click() }
        play("Delta")
        waitFor(nowPlaying: "Delta")
        waitFor(queueCount: 2)
        openQueuePanel()
        waitFor(element("queue-heading-played"))
        XCTAssertEqual(queueRowTitlesInOrder(), ["Delta"], "Bravo is folded away under 1 item played")
        element("queue-played-toggle").click()
        waitUntil("the played item shows above") { queueRowTitlesInOrder() == ["Bravo", "Delta"] }
    }

    /// ⌘↩ adds the selection as the page shows it, like Add to queue in the card's menu.
    func test51_addSelectionToQueueFollowsThePageOrder() {
        launch()
        waitFor(card("Delta"))
        chooseSort("Descending")
        waitFor(element("library-sort"), labelContains: "Sorted by")
        select("Bravo")
        XCUIElement.perform(withKeyModifiers: .command) { caption("Delta").click() }
        press(.return, .command)
        waitFor(queueCount: 2)
        openQueuePanel()
        XCTAssertEqual(queueRowTitlesInOrder(), ["Delta", "Bravo"])
    }

    func test46_shuffleShowsThePlayOrderAndUnshuffleRestoresTheQueue() {
        launch()
        buildFourItemQueue()
        openQueuePanel()
        queueRowButton("play", of: "Alpha").click()
        waitFor(nowPlaying: "Alpha")
        playPause().click()
        waitFor(label: "Play", of: playPause())
        element("player-shuffle").click()
        waitUntil("shuffle is on") { element("player-shuffle").isSelected }
        let shuffled = queueRowTitlesInOrder()
        XCTAssertEqual(shuffled.first, "Alpha", "the playing item stays current")
        XCTAssertEqual(shuffled.sorted(), ["Alpha", "Bravo", "Charlie", "Delta"])
        // What the panel shows next is what plays next.
        element("player-next").click()
        waitFor(nowPlaying: shuffled[1])
        element("player-shuffle").click()
        waitUntil("shuffle is off") { !element("player-shuffle").isSelected }
        element("queue-played-toggle").click()
        waitUntil("the queue's own order is back") { queueRowTitlesInOrder() == ["Alpha", "Bravo", "Charlie", "Delta"] }
    }

    func test10_removingThePlayingItemPlaysTheNext() {
        launch()
        buildFourItemQueue()
        openQueuePanel()
        queueRowButton("play", of: "Charlie").click()
        waitFor(nowPlaying: "Charlie")
        let row = element("queue-row-Charlie")
        waitFor(row)
        row.rightClick()
        app.buttons["menu-item-Remove from queue"].firstMatch.click()
        waitFor(nowPlaying: "Delta")
        // Moving on to a video by itself does not open the playing screen; only the user's Play does.
        XCTAssertFalse(element("playing-screen").exists)
        waitFor(queueCount: 3)
    }

    func test41_queueRowActionsAndClear() {
        launch()
        buildFourItemQueue()
        openQueuePanel()
        queueRowButton("play", of: "Alpha").click()
        waitFor(nowPlaying: "Alpha")
        // Paused, so Alpha (30 s) does not end and move the queue on mid-test.
        playPause().click()
        waitFor(label: "Play", of: playPause())
        waitFor(element("queue-heading-next"))
        XCTAssertEqual(queueRowTitlesInOrder(), ["Alpha", "Bravo", "Charlie", "Delta"])

        queueRowButton("next", of: "Charlie").click()
        waitUntil("Charlie plays next") { queueRowTitlesInOrder() == ["Alpha", "Charlie", "Bravo", "Delta"] }
        XCTAssertFalse(element("queue-next-Alpha").exists, "the current item has no Play next")

        queueRowButton("remove", of: "Bravo").click()
        waitFor(queueCount: 3)
        XCTAssertEqual(queueRowTitlesInOrder(), ["Alpha", "Charlie", "Delta"])

        queueRowButton("play", of: "Charlie").click()
        waitFor(nowPlaying: "Charlie")
        // Played items fold away at the top.
        waitFor(label: "1 item played", of: element("queue-heading-played"))
        waitFor(element("queue-heading-now"))
        XCTAssertEqual(queueRowTitlesInOrder(), ["Charlie", "Delta"])

        clearQueue()
        waitFor(queueCount: 0)
        waitFor(element("queue-empty"))
    }

    func test62_theAddButtonTakesTheSelection() {
        launch()
        select("Alpha")
        click(caption("Bravo"), holding: .command)
        waitFor(label: "2 items selected", of: element("panel-title"))
        hoverButton("enqueue", "Charlie").click()
        waitFor(queueCount: 1)
        hoverButton("enqueue", "Bravo").click()
        waitFor(queueCount: 3)

        clearedQueue()
        setViewMode("List")
        element("row-Alpha").click()
        waitFor(label: "Alpha", of: element("panel-title"))
        click(element("row-Bravo"), holding: .command)
        waitFor(label: "2 items selected", of: element("panel-title"))
        element("row-queue-Bravo").click()
        waitFor(queueCount: 2)
    }

    private func clearedQueue() {
        openQueuePanel()
        clearQueue()
        waitFor(queueCount: 0)
        queueButton.click()
        waitUntil("the Queue panel closes") { !element("right-panel").exists }
    }

    /// The "Now playing" row is one view that comes to show another item.
    func test63_theNowPlayingRowsMenuFollowsTheItem() {
        launch()
        buildFourItemQueue()
        openQueuePanel()
        queueRowButton("play", of: "Alpha").click()
        waitFor(nowPlaying: "Alpha")
        playPause().click()
        waitFor(label: "Play", of: playPause())
        element("player-next").click()
        waitFor(nowPlaying: "Bravo")
        XCTAssertEqual(playPause().label, "Play", "Next stays paused")
        element("queue-row-Bravo").rightClick()
        app.buttons["menu-item-Remove from queue"].firstMatch.click()
        waitFor(nowPlaying: "Charlie")
        waitFor(queueCount: 3)
        element("queue-played-toggle").click()
        waitUntil("Alpha is still queued") { queueRowTitlesInOrder() == ["Alpha", "Charlie", "Delta"] }
    }
}
