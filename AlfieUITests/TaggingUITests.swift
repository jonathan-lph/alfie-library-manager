import XCTest

/// Tagging: categories, the tag panel, the Tags page and the existing-tag offer.
@MainActor
final class TaggingUITests: AlfieUITestCase {
    /// 3. Create a category on the Tags page and add a tag in its panel; the tag panel offers it.
    func test03_createCategoryAndTag() {
        launch(tagged: false)
        showTags()
        element("tags-new-category").click()
        enterName("Genre")
        openCategory("Genre")
        let field = element("panel-new-tag")
        waitFor(field)
        field.click()
        field.typeText("Jazz\r")
        waitFor(tagRow("Jazz"))
        showLibrary()
        select("Alpha")
        let add = element("panel-add-Genre")
        waitFor(add)
        add.click()
        add.typeText("j")
        waitFor(anywhere("panel-suggestion-Jazz"))
        XCTAssertFalse(chip("Jazz").exists)
    }

    /// 4. Click a caption: the details panel opens; add two existing tags from Mood's field; both show as
    /// chips and in the card's subtitle.
    func test04_detailPanelAddsExistingTags() {
        launch()
        select("Delta")
        XCTAssertFalse(chip("Chill").exists)
        addTag("Chill", in: "Mood")
        addTag("Focus", in: "Mood")
        waitFor(card("Delta"), labelContains: "Chill")
        waitFor(card("Delta"), labelContains: "Focus")
    }

    /// 5. ⌘-select Alpha and Charlie: a tag on only one is an outlined chip (A12); clicking it tags both.
    func test05_mixedChipTagsTheWholeSelection() {
        launch()
        select("Alpha")
        XCUIElement.perform(withKeyModifiers: .command) { caption("Charlie").click() }
        waitFor(element("tag-panel"))
        waitFor(chip("Chill"), labelContains: "on some")
        chip("Chill").click()
        waitUntil("Chill is on both") { chip("Chill").exists && !chip("Chill").label.contains("on some") }
        waitFor(card("Charlie"), labelContains: "Chill")
    }

    /// WP4 check: a chip changed with three items selected changes all three; its cross removes it from all.
    func test05b_chipChangesEveryItemOfAThreeItemSelection() {
        launch()
        select("Alpha")
        XCUIElement.perform(withKeyModifiers: .command) {
            caption("Bravo").click()
            caption("Delta").click()
        }
        waitFor(element("tag-panel"))
        waitFor(chip("Focus"), labelContains: "on some")
        chip("Focus").click()
        waitUntil("Focus is on all three") { chip("Focus").exists && !chip("Focus").label.contains("on some") }
        for title in ["Alpha", "Bravo", "Delta"] {
            waitFor(card(title), labelContains: "Focus")
        }
        element("panel-chip-remove-Focus").click()
        waitUntil("Focus is gone") { !chip("Focus").exists }
        waitFor(card("Bravo"), labelContains: "Chill")
        XCTAssertFalse(card("Bravo").label.contains("Focus"))
    }

    /// 20. Tags page: open Mood, add "Calm" with the field, then trash it. Closing the panel leaves the cards.
    func test20_tagsPageAddsAndDeletesTags() {
        launch()
        openCategory("Mood")
        let card = element("tags-category-Mood")
        let field = element("panel-new-tag")
        waitFor(field)
        field.click()
        field.typeText("Calm\r")
        waitFor(tagRow("Calm"))
        hoverRow("panel-tag-Calm")
        waitFor(element("panel-delete-Calm"))
        clickHoverButton(element("panel-delete-Calm"))
        waitUntil("Calm is deleted") { !tagRow("Calm").exists }
        element("panel-close").click()
        waitUntil("the panel closes") { !element("category-panel").exists }
        XCTAssertTrue(card.exists)
    }

    /// 22. Typing a name that exists in the category offers that tag, not "create": picking it tags the
    /// selection and adds no second tag.
    func test22_existingNameOffersTheExistingTag() {
        launch()
        select("Alpha")
        let field = element("panel-add-Mood")
        waitFor(field)
        field.click()
        field.typeText("focus")
        waitFor(anywhere("panel-suggestion-Focus"))
        XCTAssertFalse(anywhere("panel-create-focus").exists)
        field.typeText("\r")
        waitFor(chip("Focus"))
        openCategory("Mood")
        waitFor(tagRow("Focus"))
        let focusRows = app.windows.firstMatch.descendants(matching: .any).matching(identifier: "panel-tag-Focus")
        XCTAssertEqual(focusRows.count, 1, "no second Focus tag")
        XCTAssertFalse(tagRow("focus").exists)
    }

    /// 23. Right-clicking a chip opens the tag menu (A14): Rename… renames the tag everywhere; Delete tag, on a
    /// tag in use, asks first, then deletes it.
    func test23_chipMenuRenamesAndDeletes() {
        launch()
        select("Alpha")
        waitFor(chip("Chill"))
        chip("Chill").rightClick()
        for title in ["Show tagged", "Add to queue", "Rename…", "Move to category", "Merge into", "Delete tag"] {
            XCTAssertTrue(app.buttons["menu-item-\(title)"].firstMatch.waitForExistence(timeout: 3), title)
        }
        app.buttons["menu-item-Rename…"].firstMatch.click()
        clearAndType("Calm")
        waitFor(chip("Calm"))
        XCTAssertFalse(chip("Chill").exists)
        waitFor(card("Bravo"), labelContains: "Calm")

        chip("Calm").rightClick()
        app.buttons["menu-item-Delete tag"].firstMatch.click()
        let confirm = app.buttons["tag-confirm"].firstMatch
        XCTAssertTrue(confirm.waitForExistence(timeout: 5), "deleting a tag in use asks first")
        confirm.click()
        waitUntil("Calm is deleted") { !chip("Calm").exists }
        XCTAssertFalse(card("Bravo").label.contains("Calm"))
    }

    /// 36. "Create" in a category's dropdown makes a new tag there and tags the selection; clicking a
    /// suggestion with the pointer adds it and the field keeps the focus; a click on a chip or on blank space
    /// leaves the field; the chip's cross removes it.
    func test36_createTagFromTheDetailPanel() {
        launch()
        select("Delta")
        let field = element("panel-add-Mood")
        waitFor(field)
        field.click()
        field.typeText("Dreamy")
        let create = anywhere("panel-create-Dreamy")
        waitFor(create)
        let shot = XCTAttachment(screenshot: app.windows.firstMatch.screenshot())
        shot.name = "add-tag-dropdown"
        shot.lifetime = .keepAlways
        add(shot)
        create.click()
        waitFor(chip("Dreamy"))
        waitFor(card("Delta"), labelContains: "Dreamy")

        field.click()
        field.typeText("ch")
        let chill = anywhere("panel-suggestion-Chill")
        waitFor(chill)
        chill.click()
        waitFor(chip("Chill"))
        // The field keeps the focus after adding, ready for another tag...
        waitUntil("the field keeps focus") { hasFocus(field) }
        // ...and loses it on a click elsewhere: an applied chip (which does nothing), then blank space.
        chip("Chill").click()
        waitUntil("a click on a chip leaves the field") { !hasFocus(field) }
        XCTAssertTrue(chip("Chill").exists)
        field.click()
        waitUntil("the field has focus") { hasFocus(field) }
        element("panel-title").click()
        waitUntil("a click on blank space leaves the field") { !hasFocus(field) }

        element("panel-chip-remove-Dreamy").click()
        waitUntil("Dreamy is removed") { !chip("Dreamy").exists }
        XCTAssertFalse(card("Delta").label.contains("Dreamy"))
        openCategory("Mood")
        waitFor(tagRow("Dreamy"))
    }

    /// 37. The add-tag dropdown floats above everything in the window and stays inside it: with enough tags
    /// it reaches down over the player bar, and its last row can still be clicked there.
    func test37_tagDropdownFloatsAboveThePlayerBar() {
        launch()
        select("Delta")
        for index in 1...12 { addTag("Tone \(index)", in: "Mood") }
        // Enough chips on Alpha to push its field to a second line, low in the panel.
        select("Alpha")
        for index in 1...5 { addTag("Tone \(index)", in: "Mood") }
        element("panel-title").click()
        let field = element("panel-add-Mood")
        waitFor(field)
        field.click()
        let dropdown = anywhere("panel-suggestions")
        waitFor(dropdown)
        let shot = XCTAttachment(screenshot: app.windows.firstMatch.screenshot())
        shot.name = "tag-dropdown-over-player-bar"
        shot.lifetime = .keepAlways
        add(shot)

        let window = app.windows.firstMatch.frame
        XCTAssertTrue(window.contains(dropdown.frame), "\(dropdown.frame) is inside \(window)")
        let playerTop = element("player-progress").frame.minY
        XCTAssertGreaterThan(dropdown.frame.maxY, playerTop, "the dropdown reaches over the player bar")
        let rows = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'panel-suggestion-'"))
        let lowest = rows.allElementsBoundByIndex.filter { $0.isHittable }.max { $0.frame.maxY < $1.frame.maxY }
        guard let lowest else { return XCTFail("no row to click") }
        XCTAssertGreaterThan(lowest.frame.midY, playerTop, "the lowest row sits over the player bar")
        let name = String(lowest.identifier.dropFirst("panel-suggestion-".count))
        lowest.click()
        waitFor(chip(name))
    }

    private func hasFocus(_ element: XCUIElement) -> Bool {
        (element.value(forKey: "hasKeyboardFocus") as? Bool) ?? false
    }
}