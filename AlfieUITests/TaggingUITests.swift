import XCTest

/// Tagging: categories, the tag panel, the Tags page and the existing-tag offer.
@MainActor
final class TaggingUITests: AlfieUITestCase {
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
}
