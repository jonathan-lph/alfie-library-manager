import XCTest

@MainActor
final class HierarchyProbe: XCTestCase {
    func testDumpHierarchy() {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-ApplePersistenceIgnoreState", "YES"]
        app.launchEnvironment["UITEST_SCENARIO"] = "tagged"
        app.launch()
        XCTAssertTrue(app.staticTexts["item-count"].waitForExistence(timeout: 15))
        sleep(2)
        print("HIERARCHY-BEGIN\n\(app.debugDescription)\nHIERARCHY-END")
    }
}
