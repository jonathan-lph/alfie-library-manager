import XCTest

/// End-to-end scenarios from docs/handoff.md (WP7). Each launch uses an in-memory store seeded with
/// Alpha, Bravo, Charlie (30 s silent audio) and Delta (video); `tagged` adds Mood: Chill, Focus.
@MainActor
final class MediaCatalogueUITests: XCTestCase {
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

    /// The sidebar merges a section header into one element; its ＋ sits at the trailing end.
    func clickCategoryAdd(_ category: String) {
        let header = element("category-add-\(category)")
        waitFor(header)
        header.coordinate(withNormalizedOffset: CGVector(dx: 1, dy: 0.5)).withOffset(CGVector(dx: -6, dy: 0)).click()
    }

    func addTagToQueue(_ name: String) {
        let row = sidebarTag(name)
        waitFor(row)
        row.rightClick()
        app.menuItems["Add to Queue"].firstMatch.click()
    }

    // MARK: Scenarios

    /// 3. Create a category, add a tag with its ＋; it appears in the sidebar and the panel.
    func test03_createCategoryAndTag() {
        launch(tagged: false)
        element("new-category").click()
        enterName("Genre")
        clickCategoryAdd("Genre")
        enterName("Jazz")
        waitFor(sidebarTag("Jazz"))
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
}
