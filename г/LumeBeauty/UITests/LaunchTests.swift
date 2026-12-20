import XCTest

final class LaunchTests: XCTestCase {
    @MainActor
    func testLaunchAndPicker() {
        let app = XCUIApplication()
        app.launch()
        let skip = app.buttons["intro.skip"]
        if skip.waitForExistence(timeout: 3) { skip.tap() }
        XCTAssertTrue(app.staticTexts["studio.title"].waitForExistence(timeout: 10))
        let open = app.buttons["studio.open"]
        XCTAssertTrue(open.waitForExistence(timeout: 5))
        XCTAssertTrue(open.isHittable)
        open.tap()
        let covered = expectation(
            for: NSPredicate { _, _ in !open.isHittable },
            evaluatedWith: open)
        wait(for: [covered], timeout: 10)
    }
}
