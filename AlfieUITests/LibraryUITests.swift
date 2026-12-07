import XCTest

/// The Library: browsing, search, grid and list, sort, tag limit and dates.
@MainActor
final class LibraryUITests: AlfieUITestCase {
    /// 1. The Library lists the four seeded items; the header's switch goes Grid ↔ List and keeps the count.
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

    /// 2. Search suggests tags and files without narrowing the Library (D11). A tag opens its tag page; a
    /// file shows the Library with it selected and its details open; Return with nothing highlighted does
    /// nothing; ⌘F puts the caret in the field.
    func test02_searchSuggestsTagsAndFiles() {
        launch()
        search("fo")
        waitFor(element("suggestion-tag-Focus"))
        waitFor(element("suggestion-file-Bravo"))
        waitFor(element("suggestion-file-Charlie"))
        XCTAssertFalse(element("suggestion-file-Alpha").exists)
        waitFor(itemCount: 4)

        element("suggestion-tag-Focus").click()
        waitFor(element("tag-page"))
        waitFor(label: "Focus", of: element("page-title"))
        waitFor(itemCount: 2)
        XCTAssertFalse(element("search-suggestions").exists)

        search("Charlie")
        waitFor(element("suggestion-file-Charlie"))
        app.typeKey(.return, modifierFlags: [])
        XCTAssertTrue(element("search-suggestions").exists, "Return with nothing highlighted does nothing")
        app.typeKey(.downArrow, modifierFlags: [])
        app.typeKey(.return, modifierFlags: [])
        waitFor(element("library-page"))
        waitFor(element("tag-panel"))
        waitUntil("Charlie is selected") { element("card-Charlie").isSelected }

        search("zzz")
        waitFor(element("search-no-results"))
        app.typeKey(.escape, modifierFlags: [])
        waitUntil("Esc closes the suggestions") { !element("search-suggestions").exists }

        caption("Alpha").click()
        app.typeKey("f", modifierFlags: .command)
        app.typeText("Delta")
        waitFor(element("suggestion-file-Delta"))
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
        setViewMode("List")
        element("row-Charlie").doubleClick()
        waitFor(nowPlaying: "Charlie")
    }

    /// 24. The list's sort survives leaving the Library: Date Added, newest first, is still applied on return.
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

        showTags()
        showLibrary()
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

    /// 26. The Library shows three tag chips then "+N"; Settings ▸ General changes the limit, All removes "+N".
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
