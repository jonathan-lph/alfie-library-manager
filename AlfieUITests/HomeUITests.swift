import XCTest

/// Home: browsing, search, grid and list, sort, tag limit, dates and appearance.
@MainActor
final class HomeUITests: AlfieUITestCase {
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
        // The first click sorts oldest first, which is the order already shown, so there is nothing to wait
        // for; a pause keeps the two clicks from being read as a double-click.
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
}
