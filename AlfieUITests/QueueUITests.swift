import XCTest

/// The queue and saved playlists: adding, dragging, reordering, removing, saving.
@MainActor
final class QueueUITests: AlfieUITestCase {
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
        waitUntil("Delta moves up", timeout: 3) { queueRowTitlesInOrder().last != "Delta" }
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
}
