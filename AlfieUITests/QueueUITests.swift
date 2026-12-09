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

    func test09_playNowJumpsWithinTheQueue() {
        launch()
        buildFourItemQueue()
        play("Alpha")
        waitFor(nowPlaying: "Alpha")
        // Audio plays where the user is, and Play leaves the Queue panel as it was.
        XCTAssertTrue(element("library-page").exists)
        XCTAssertFalse(element("right-panel").exists)
        play("Charlie")
        waitFor(nowPlaying: "Charlie")
        waitFor(queueCount: 4)
    }

    func test10_removingThePlayingItemPlaysTheNext() {
        launch()
        buildFourItemQueue()
        play("Charlie")
        waitFor(nowPlaying: "Charlie")
        openQueuePanel()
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
        play("Alpha")
        waitFor(nowPlaying: "Alpha")
        // Paused, so Alpha (30 s) does not end and move the queue on mid-test.
        playPause().click()
        waitFor(label: "Play", of: playPause())
        openQueuePanel()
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
        waitFor(element("queue-heading-played"))

        clearQueue()
        waitFor(queueCount: 0)
        waitFor(element("queue-empty"))
    }
}
