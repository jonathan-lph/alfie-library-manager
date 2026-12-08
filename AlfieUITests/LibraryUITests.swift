import XCTest

/// The Library: browsing, search, grid and list, sort, tag limit and dates.
@MainActor
final class LibraryUITests: AlfieUITestCase {
    /// 1. The Library lists the four seeded items; the header's switch goes Grid ↔ List and keeps the count.
    func test01_gridAndListShowTheSameItems() {
        launch(tagged: false)
        waitFor(element("card-Alpha"))
        setViewMode("List")
        waitFor(element("media-list"))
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

    /// 13b. Clicking a thumbnail selects the card and opens the details panel without playing it; a
    /// double-click does not play either.
    func test13b_thumbnailSelectsAndHoverButtonsAct() {
        launch()
        // Off-centre: the middle of the thumbnail is the hover Play button.
        element("card-thumb-Alpha").coordinate(withNormalizedOffset: CGVector(dx: 0.15, dy: 0.8)).click()
        waitFor(element("tag-panel"))
        XCTAssertTrue(element("card-Alpha").isSelected)
        waitFor(nowPlaying: "Not Playing")
        // Clicking the selected card again closes the panel; so does a click on empty space.
        caption("Alpha").click()
        waitUntil("the panel closes on reclick") { !element("tag-panel").exists }
        select("Alpha")
        let grid = element("media-grid")
        // Right of the cards: beside the open panel the grid has room for one column only.
        grid.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.5)).click()
        waitUntil("the panel closes on empty space") { !element("tag-panel").exists }
        hoverButton("enqueue", "Charlie").click()
        waitFor(queueCount: 1)
        // In the grid a double-click is only two clicks (a card plays from its Play button); the list plays
        // on double-click.
        caption("Bravo").doubleClick()
        usleep(500_000)
        waitFor(nowPlaying: "Not Playing")
        hoverButton("play", "Bravo").click()
        waitFor(nowPlaying: "Bravo")
        setViewMode("List")
        // Near the row's start: the first click opens the details, which narrows the list under the pointer.
        element("row-Charlie").coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: 0.5)).doubleClick()
        waitFor(nowPlaying: "Charlie")
    }

    /// 24. The list's sort comes from the Sort pill and survives leaving the Library: Added At, newest first,
    /// is still applied on return.
    func test24_listSortIsKeptAcrossPages() {
        launch(tagged: false)
        setViewMode("List")
        waitFor(element("row-Alpha"))
        XCTAssertEqual(listTitlesInOrder(), ["Alpha", "Bravo", "Charlie", "Delta"])
        chooseSort("Added At")
        chooseSort("Descending")
        waitUntil("newest first") { listTitlesInOrder() == ["Delta", "Charlie", "Bravo", "Alpha"] }

        showTags()
        showLibrary()
        waitFor(element("row-Delta"))
        XCTAssertEqual(listTitlesInOrder(), ["Delta", "Charlie", "Bravo", "Alpha"])
    }

    /// 25. Delta's embedded creation date shows in the tag panel; the audio items, which have none, leave it
    /// empty. Sorting by Date Created, newest first, puts Delta first and the undated items after it, A–Z.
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
        waitFor(element("row-Alpha"))
        chooseSort("Date Created")
        chooseSort("Descending")
        waitUntil("Delta first") { listTitlesInOrder() == ["Delta", "Alpha", "Bravo", "Charlie"] }
    }

    /// 26. A card's subtitle shows three tags then "+N", which expands it; Settings ▸ General changes the
    /// limit, All removes "+N".
    func test26_tagLimitSetting() {
        launch()
        select("Bravo")
        for name in ["Calm", "Deep"] {
            addTag(name, in: "Mood")
        }
        // Bravo: Calm, Chill, Deep, Focus.
        waitFor(card("Bravo"), labelContains: "+1")
        // "+1" expands the subtitle in place (D17).
        XCTAssertFalse(element("card-subtitle-Bravo-Focus").exists)
        element("card-subtitle-Bravo-more").click()
        waitFor(element("card-subtitle-Bravo-Focus"))
        setTagLimit("1")
        waitFor(card("Bravo"), labelContains: "+3")
        setTagLimit("All")
        waitUntil("no +N with All") { !card("Bravo").label.contains("+") }
        XCTAssertTrue(card("Bravo").label.contains("Focus"))

        setTagLimit("3")
        setViewMode("List")
        waitFor(element("row-subtitle-Bravo-more"))
        for title in ["Alpha", "Charlie", "Delta"] {
            XCTAssertFalse(element("row-subtitle-\(title)-more").exists, title)
        }
    }

    /// 33. Group by Mood: a heading per tag, A–Z, with Bravo under both of its tags and Delta under "No Mood".
    /// Sort descending reorders inside each group. A heading's hover button queues its group. The card's ⋯
    /// menu offers A10's actions.
    func test33_groupSortAndCardMenu() {
        launch()
        element("library-group").click()
        app.buttons["menu-item-Mood"].firstMatch.click()
        let chill = element("group-Chill"), focus = element("group-Focus"), none = element("group-No Mood")
        waitFor(chill)
        waitFor(focus)
        waitFor(none)
        XCTAssertLessThan(chill.frame.minY, focus.frame.minY)
        XCTAssertLessThan(focus.frame.minY, none.frame.minY)
        let bravos = app.windows.firstMatch.descendants(matching: .any).matching(identifier: "card-Bravo")
        XCTAssertEqual(bravos.count, 2, "Bravo is under Chill and under Focus")
        waitFor(element("library-group"), labelContains: "Mood")
        let shot = XCTAttachment(screenshot: app.windows.firstMatch.screenshot())
        shot.name = "grouped-by-mood"
        shot.lifetime = .keepAlways
        add(shot)

        // Chill holds Alpha then Bravo; descending puts Bravo first.
        XCTAssertLessThan(card("Alpha").frame.minX, card("Bravo").frame.minX)
        element("library-sort").click()
        app.buttons["menu-item-Descending"].firstMatch.click()
        waitUntil("descending puts Bravo before Alpha") { card("Bravo").frame.minX < card("Alpha").frame.minX }
        waitFor(element("library-sort"), labelContains: "Sorted by")

        XCTAssertFalse(element("group-queue-Chill").exists, "the group's button shows only on hover")
        clickHoverButton(hoverButton("group-queue-Chill", over: "group-Chill", from: "library-sort"))
        waitFor(queueCount: 2)
        // Focus is Bravo and Charlie; Bravo is already queued.
        clickHoverButton(hoverButton("group-queue-Focus", over: "group-Focus", from: "library-sort"))
        waitFor(queueCount: 3)

        element("library-group").click()
        app.buttons["menu-item-None"].firstMatch.click()
        waitUntil("the groups go") { !element("group-Chill").exists }

        element("card-more-Delta").click()
        for title in ["Play now", "Add to queue", "Show in Finder", "Remove from library"] {
            XCTAssertTrue(app.buttons["menu-item-\(title)"].firstMatch.waitForExistence(timeout: 3), title)
        }
        // With the pointer on the menu, the card keeps its hover buttons.
        app.buttons["menu-item-Show in Finder"].firstMatch.hover()
        usleep(300_000)
        XCTAssertTrue(element("card-play-Delta").exists, "the card stays hovered while its menu shows")
        app.buttons["menu-item-Add to queue"].firstMatch.click()
        waitFor(queueCount: 4)
        // The ⋯ button takes its own click: the card is not selected and the details stay closed.
        XCTAssertFalse(element("tag-panel").exists)
    }

    /// 34. Resting the pointer on a video card plays its preview frames (A24); leaving shows the poster frame
    /// again. Audio cards have none.
    func test34_hoverPreview() {
        launch()
        let delta = element("card-thumb-Delta")
        waitFor(delta)
        delta.coordinate(withNormalizedOffset: CGVector(dx: 0.15, dy: 0.8)).hover()
        waitFor(value: "preview", of: delta)
        element("card-title-Alpha").hover()
        waitFor(value: "artwork", of: delta)
        element("card-thumb-Alpha").coordinate(withNormalizedOffset: CGVector(dx: 0.15, dy: 0.8)).hover()
        sleep(2)
        XCTAssertNotEqual(element("card-thumb-Alpha").value as? String, "preview")
    }

    /// 35. The list (page 12): ⋯ offers A10's actions and Add to queue queues the row, neither selecting it;
    /// a click selects a row and opens the details; the row's hover Play plays it. Grouped, each group has its
    /// own header.
    func test35_listRows() {
        launch()
        setViewMode("List")
        waitFor(element("row-Charlie"))

        // A row's buttons take their own clicks: neither selects the row or opens the details.
        element("row-Delta").hover()
        element("row-more-Delta").click()
        for title in ["Play now", "Add to queue", "Show in Finder", "Remove from library"] {
            XCTAssertTrue(app.buttons["menu-item-\(title)"].firstMatch.waitForExistence(timeout: 3), title)
        }
        // With the pointer on the menu, the row keeps its hover look: Play shows instead of the kind icon.
        app.buttons["menu-item-Show in Finder"].firstMatch.hover()
        usleep(300_000)
        XCTAssertTrue(element("row-play-Delta").exists, "the row stays hovered while its menu shows")
        app.typeKey(.escape, modifierFlags: [])
        waitUntil("the row is no longer hovered") { !element("row-play-Delta").exists }
        element("row-Bravo").hover()
        element("row-queue-Bravo").click()
        waitFor(queueCount: 1)
        usleep(500_000)
        XCTAssertFalse(element("tag-panel").exists)

        element("row-Charlie").click()
        waitFor(element("tag-panel"))
        waitFor(element("row-Charlie"), labelContains: "Focus")

        element("row-Alpha").hover()
        element("row-play-Alpha").click()
        waitFor(nowPlaying: "Alpha")


        element("library-group").click()
        app.buttons["menu-item-Mood"].firstMatch.click()
        waitFor(element("group-No Mood"))
        let headers = app.windows.firstMatch.descendants(matching: .any).matching(identifier: "column-header")
        waitUntil("a header per group") { headers.count == 3 }
    }

    /// 42. With nothing imported: the Library says so and offers Import; the Queue panel says it is empty; the
    /// Tags page offers Create Category, and a new category's column says it has no tags.
    func test42_emptyStates() {
        launchEmpty()
        let library = element("empty-state")
        waitFor(library)
        XCTAssertTrue(library.descendants(matching: .any).matching(identifier: "empty-action").firstMatch.exists,
                      "the empty Library offers Import")
        openQueuePanel()
        waitFor(element("queue-empty"))
        queueButton.click()

        showTags()
        let tags = element("empty-state")
        waitFor(tags)
        tags.descendants(matching: .any).matching(identifier: "empty-action").firstMatch.click()
        enterName("Mood")
        waitFor(element("category-empty-Mood"))
        XCTAssertFalse(element("empty-state").exists, "the page shows the column once a category exists")
    }

    /// 43. The small grid shows the same cards two thirds as wide. On a tag page the title's hover button queues
    /// every item on it. Play now from the menu of one of several selected cards queues them all and plays
    /// that card.
    func test43_smallGridTagPageQueueAllAndPlayNowOnASelection() {
        launch()
        let thumb = element("card-thumb-Alpha")
        waitFor(thumb)
        let normal = thumb.frame.width
        setViewMode("Small Grid")
        waitUntil("the cards shrink") { thumb.frame.width < normal * 0.8 }
        setViewMode("Grid")
        waitUntil("the cards grow back") { thumb.frame.width > normal * 0.9 }

        element("card-subtitle-Alpha-Chill").click()
        waitFor(element("tag-page"))
        clickHoverButton(hoverButton("page-queue-all", over: "page-title-group", from: "rail-tags"))
        waitFor(queueCount: 2)
        element("page-back").click()
        waitFor(element("library-page"))

        select("Charlie")
        XCUIElement.perform(withKeyModifiers: .command) { caption("Delta").click() }
        card("Delta").rightClick()
        let playNow = app.buttons["menu-item-Play now"].firstMatch
        waitFor(playNow)
        playNow.click()
        waitFor(nowPlaying: "Delta")
        waitFor(queueCount: 4)
    }
}
