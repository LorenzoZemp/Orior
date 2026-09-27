import XCTest

/// The main reading flow: search for a word, open its sheet, explore its
/// history, re-centre on an ancestor and walk back.
final class OriorUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        // An empty, in-memory library for every run.
        app.launchArguments = ["-OriorUITestMode"]
        app.launch()
    }

    @MainActor
    func testSearchOpensTheSheetAndExplore() throws {
        app.buttons["Search"].tap()
        let field = app.textFields["Search any word"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.typeText("salary")

        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'salary'")).firstMatch.tap()
        let explore = app.buttons["Explore"]
        XCTAssertTrue(explore.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["salary"].exists)

        explore.tap()
        let word = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'English, salary'")).firstMatch
        XCTAssertTrue(word.waitForExistence(timeout: 5))
        XCTAssertTrue(word.isSelected, "The word itself is the current node")

        // Re-centre on Latin sāl, then back returns to salary before leaving.
        let sal = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Latin, sāl,'")).firstMatch
        sal.tap()
        XCTAssertTrue(sal.waitForSelection(timeout: 3))
        app.buttons["Back"].tap()
        XCTAssertTrue(word.waitForSelection(timeout: 3))
        app.buttons["Back"].tap()
        XCTAssertTrue(app.buttons["Search"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testLookedUpWordsAppearInRecent() throws {
        app.buttons["Search"].tap()
        let field = app.textFields["Search any word"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.typeText("muscle\n")
        XCTAssertTrue(app.buttons["Explore"].waitForExistence(timeout: 5), "sheet opened")
        app.buttons["Close"].tap()

        field.tap()
        app.buttons["Clear text"].tap()
        // The header is styled uppercase, so match it either way.
        let header = app.staticTexts.matching(NSPredicate(format: "label ==[c] 'recent'")).firstMatch
        XCTAssertTrue(header.waitForExistence(timeout: 5), "Recent header")
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'muscle'")).firstMatch.exists, "muscle row")
    }
}

private extension XCUIElement {
    func waitForSelection(timeout: TimeInterval) -> Bool {
        let predicate = NSPredicate(format: "isSelected == true")
        let expectation = XCTNSPredicateExpectation(predicate: predicate, object: self)
        return XCTWaiter.wait(for: [expectation], timeout: timeout) == .completed
    }
}
