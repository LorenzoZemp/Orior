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

        // Touch and hold Latin sāl to dive a layer deeper: X appears, back moves right.
        let sal = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Latin, sāl,'")).firstMatch
        sal.press(forDuration: 0.8)
        XCTAssertTrue(sal.waitForSelection(timeout: 3))
        XCTAssertTrue(app.buttons["Close"].exists)

        // Back climbs to salary; back again leaves Explore for the sheet.
        app.buttons["Back"].firstMatch.tap()  // Search's own back sits underneath
        XCTAssertTrue(word.waitForSelection(timeout: 3))
        app.buttons["Back"].firstMatch.tap()  // Search's own back sits underneath
        XCTAssertTrue(app.buttons["Explore"].waitForExistence(timeout: 5), "back on the word sheet")
    }

    @MainActor
    func testSwipingSwitchesBetweenSenses() throws {
        app.buttons["Search"].tap()
        let field = app.textFields["Search any word"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.typeText("bank\n")

        let first = app.buttons["Meaning 1 of 4"]
        XCTAssertTrue(first.waitForExistence(timeout: 5))
        XCTAssertTrue(first.isSelected)
        app.staticTexts["bank"].firstMatch.swipeLeft()
        XCTAssertTrue(app.buttons["Meaning 2 of 4"].waitForSelection(timeout: 3))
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

extension OriorUITests {
    /// Swipe a result to save it, find it in Saved, and open its constellation.
    @MainActor
    func testSavedWordsListAndOpenExplore() throws {
        app.buttons["Search"].tap()
        let field = app.textFields["Search any word"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.typeText("muscle")

        let row = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'muscle'")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        row.swipeLeft()
        app.buttons["Save"].tap()

        app.buttons["Saved words"].tap()
        let saved = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'muscle'")).firstMatch
        XCTAssertTrue(saved.waitForExistence(timeout: 5))
        saved.tap()
        XCTAssertTrue(app.buttons["Unsave word"].waitForExistence(timeout: 5), "Explore shows it's saved")
    }
}

extension OriorUITests {
    /// In Simulator, Vision reads a still printed page; tapping a highlighted
    /// word lifts it into the sheet.
    @MainActor
    func testTappingAHighlightedWordOpensItsSheet() throws {
        let salary = app.buttons["salary"]
        XCTAssertTrue(salary.waitForExistence(timeout: 15), "Vision found and highlighted salary")
        XCTAssertFalse(app.buttons["the"].exists, "function words aren't highlighted")
        salary.tap()
        XCTAssertTrue(app.buttons["Explore"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["salary"].exists)
    }
}

private extension XCUIElement {
    func waitForSelection(timeout: TimeInterval) -> Bool {
        let predicate = NSPredicate(format: "isSelected == true")
        let expectation = XCTNSPredicateExpectation(predicate: predicate, object: self)
        return XCTWaiter.wait(for: [expectation], timeout: timeout) == .completed
    }
}
