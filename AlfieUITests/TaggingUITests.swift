import XCTest

/// Tagging: categories, the details panel's tag fields and the Tags page.
@MainActor
final class TaggingUITests: AlfieUITestCase {
    /// 3. Create the first category with the empty Tags page's Create Category button and add two tags with its
    /// tag-plus field (the field stays for the next name; a taken name is refused); the details panel offers
    /// them.
    func test03_createCategoryAndTag() {
        launch(tagged: false)
        showTags()
        element("empty-action").click()
        enterName("Genre")
        waitFor(column("Genre"))
        addTagsOnTagsPage(["Jazz", "Blues"], to: "Genre")

        clickHoverButton(categoryButton("add", of: "Genre"))
        let field = element("category-new-tag-Genre")
        waitFor(field)
        field.typeText("jazz\r")
        waitFor(element("category-new-tag-error"))
        field.typeKey(.escape, modifierFlags: [])
        waitUntil("the field closes") { !field.exists }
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

    /// 20. Tags page: Mood's column lists its tags by amount (Chill and Focus, two items each, before the
    /// new, unused Calm), or by name either way round; the choice shows on the pill. A row's ⋯ opens the
    /// tag menu, and the row keeps its buttons while the pointer is on the menu; Delete tag removes an unused
    /// tag at once; dragging a tag onto another column moves it there.
    func test20_tagsPageAddsAndDeletesTags() {
        launch()
        showTags()
        waitFor(label: "Sorted by: Amount", of: element("tags-sort"))
        addTagsOnTagsPage(["Calm"], to: "Mood")
        XCTAssertEqual(tagNames(in: "Mood"), ["Chill", "Focus", "Calm"])

        element("tags-sort").click()
        app.buttons["menu-item-Name"].firstMatch.click()
        waitFor(label: "Sorted by: Name", of: element("tags-sort"))
        waitUntil("sorted by name, still descending") { tagNames(in: "Mood") == ["Focus", "Chill", "Calm"] }
        element("tags-sort").click()
        app.buttons["menu-item-Ascending"].firstMatch.click()
        waitUntil("sorted by name, A–Z") { tagNames(in: "Mood") == ["Calm", "Chill", "Focus"] }

        element("tags-sort").hover()
        tagRow("Calm").hover()
        let more = element("tag-row-more-Calm")
        waitFor(more)
        clickHoverButton(more)
        // With the pointer on the menu, the row keeps its buttons.
        app.buttons["menu-item-Rename…"].firstMatch.hover()
        usleep(300_000)
        XCTAssertTrue(more.exists, "the row stays hovered while its menu shows")
        app.buttons["menu-item-Delete tag"].firstMatch.click()
        waitUntil("Calm is deleted") { !tagRow("Calm").exists }
        XCTAssertFalse(app.buttons["tag-confirm"].exists, "an unused tag goes without asking")

        element("tags-create-category").click()
        enterName("Genre")
        waitFor(column("Genre"))
        tagRow("Focus").click(forDuration: 0.8, thenDragTo: column("Genre"))
        waitUntil("Focus moves to Genre") { tagNames(in: "Genre") == ["Focus"] }
        XCTAssertEqual(tagNames(in: "Mood"), ["Chill"])
    }

    /// 39. The category menu: Feature category puts the column first and fills its star (the star toggles it
    /// too; hollow, it shows only on hover, filled always), and the subtitles then show only featured tags; Move left and Move right reorder, never across
    /// featured ones; Rename…; Delete category asks first, naming its tags and items, then removes the tags
    /// from the media.
    func test39_categoryMenuFeaturesMovesRenamesAndDeletes() {
        launch()
        showTags()
        element("tags-create-category").click()
        enterName("Genre")
        waitFor(column("Genre"))
        showLibrary()
        select("Alpha")
        addTag("Jazz", in: "Genre")
        waitFor(card("Alpha"), labelContains: "Jazz")

        showTags()
        XCTAssertLessThan(column("Mood").frame.minX, column("Genre").frame.minX)
        element("tags-sort").hover()
        XCTAssertFalse(element("category-star-Genre").exists, "a hollow star shows only on hover")
        XCTAssertFalse(categoryButton("star", of: "Genre").isSelected, "a hollow star on hover")
        chooseCategoryMenu("Feature category", of: "Genre")
        waitUntil("Genre comes first") { column("Genre").frame.minX < column("Mood").frame.minX }
        waitUntil("its star fills") { element("category-star-Genre").isSelected }
        element("tags-sort").hover()
        XCTAssertTrue(element("category-star-Genre").exists, "a filled star shows without hover")
        chooseCategoryMenu("Move right", of: "Genre")
        XCTAssertLessThan(column("Genre").frame.minX, column("Mood").frame.minX, "not past an unfeatured one")
        showLibrary()
        waitFor(card("Alpha"), labelContains: "Jazz")
        XCTAssertFalse(card("Alpha").label.contains("Chill"), "only featured tags in the subtitle")

        showTags()
        // The star toggles it too.
        element("category-star-Genre").click()
        waitUntil("Genre goes back") { column("Mood").frame.minX < column("Genre").frame.minX }
        XCTAssertFalse(categoryButton("star", of: "Genre").isSelected)
        chooseCategoryMenu("Move left", of: "Genre")
        waitUntil("Genre moves left") { column("Genre").frame.minX < column("Mood").frame.minX }

        chooseCategoryMenu("Rename…", of: "Genre")
        clearAndType("Style")
        waitFor(column("Style"))

        chooseCategoryMenu("Delete category", of: "Style")
        let confirm = app.buttons["tag-confirm"].firstMatch
        XCTAssertTrue(confirm.waitForExistence(timeout: 5), "a category with tags asks first")
        let message = NSPredicate(format: "label CONTAINS 'Its 1 tag' OR value CONTAINS 'Its 1 tag'")
        XCTAssertTrue(app.staticTexts.matching(message).firstMatch.exists, "the message names the tags")
        confirm.click()
        waitUntil("Style is deleted") { !column("Style").exists }
        showLibrary()
        waitUntil("Alpha loses Jazz") { !card("Alpha").label.contains("Jazz") }
        waitFor(card("Alpha"), labelContains: "Chill")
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
        showTags()
        waitFor(tagRow("Focus"))
        let focusRows = app.windows.firstMatch.descendants(matching: .any).matching(identifier: "tag-row-Focus")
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
        showTags()
        waitFor(tagRow("Dreamy"))
    }

    /// 37. The add-tag dropdown floats above everything in the window and stays inside it: with enough tags
    /// it reaches down over the player bar, and its last row can still be clicked there.
    func test37_tagDropdownFloatsAboveThePlayerBar() {
        launch()
        select("Delta")
        for index in 1...12 { addTag("Tone \(index)", in: "Mood") }
        // Long chips (two to a line) push Alpha's field to its third line, low in the panel but with room for
        // the full-height dropdown below it (with less, it opens above); Delta's twelve tags fill it.
        select("Alpha")
        for index in 1...4 { addTag("A long, slow evening tone \(index)", in: "Mood") }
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

    /// The tags in a category's column on the Tags page, top to bottom.
    private func tagNames(in category: String) -> [String] {
        column(category).descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH 'tag-row-' AND NOT (identifier BEGINSWITH 'tag-row-queue-') AND NOT (identifier BEGINSWITH 'tag-row-more-')"))
            .allElementsBoundByIndex
            .sorted { $0.frame.minY < $1.frame.minY }
            .map { String($0.identifier.dropFirst("tag-row-".count)) }
    }
}
