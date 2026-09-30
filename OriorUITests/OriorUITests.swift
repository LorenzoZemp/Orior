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

extension OriorUITests {
    /// Reading used to stop for good after visiting Search.
    @MainActor
    func testHighlightsReturnAfterVisitingSearch() throws {
        XCTAssertTrue(app.buttons["salary"].waitForExistence(timeout: 15))
        app.buttons["Search"].tap()
        XCTAssertTrue(app.textFields["Search any word"].waitForExistence(timeout: 5))
        app.buttons["Back"].firstMatch.tap()
        XCTAssertTrue(app.buttons["salary"].waitForExistence(timeout: 10), "reading resumed")
    }

    /// A single word held in view lifts itself; after closing the sheet it
    /// stays put until it has left the frame.
    @MainActor
    func testASingleWordLiftsItselfOnce() throws {
        app.terminate()
        app.launchArguments = ["-OriorUITestMode", "-OriorStillText", "salary"]
        app.launch()

        let explore = app.buttons["Explore"]
        XCTAssertTrue(explore.waitForExistence(timeout: 15), "lifted without a tap")
        XCTAssertTrue(app.staticTexts["salary"].exists)

        app.buttons["Close"].tap()
        XCTAssertTrue(app.buttons["salary"].waitForExistence(timeout: 5))
        XCTAssertFalse(explore.waitForExistence(timeout: 3), "suppressed while still in view")
    }
}

private extension XCUIElement {
    func waitForSelection(timeout: TimeInterval) -> Bool {
        let predicate = NSPredicate(format: "isSelected == true")
        let expectation = XCTNSPredicateExpectation(predicate: predicate, object: self)
        return XCTWaiter.wait(for: [expectation], timeout: timeout) == .completed
    }
}

extension OriorUITests {
    /// Settings' one destructive action really empties Recent, and can't be
    /// offered again when there's nothing left to clear.
    @MainActor
    func testClearingRecentSearchesFromSettings() throws {
        app.buttons["Search"].tap()
        let field = app.textFields["Search any word"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.typeText("muscle\n")
        XCTAssertTrue(app.buttons["Explore"].waitForExistence(timeout: 5), "sheet opened")
        app.buttons["Close"].tap()
        app.buttons["Back"].firstMatch.tap()

        app.buttons["Settings"].tap()
        let clear = app.buttons["Clear recent searches"]
        XCTAssertTrue(clear.waitForExistence(timeout: 5))
        clear.tap()
        let confirm = app.buttons["Clear"].firstMatch
        XCTAssertTrue(confirm.waitForExistence(timeout: 3), "asks before clearing")
        confirm.tap()
        // SwiftData updates the @Query a moment later, so wait for the change.
        let disabled = expectation(for: NSPredicate(format: "isEnabled == false"), evaluatedWith: clear)
        wait(for: [disabled], timeout: 3)

        app.buttons["Back"].firstMatch.tap()
        app.buttons["Search"].tap()
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        let header = app.staticTexts.matching(NSPredicate(format: "label ==[c] 'recent'")).firstMatch
        XCTAssertFalse(header.waitForExistence(timeout: 2), "Recent is empty")
        XCTAssertFalse(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'muscle'")).firstMatch.exists)
    }

    /// The licence requires the credit to be reachable, and the dump date proves
    /// the page reads the bundled database.
    @MainActor
    func testSourcesAndCreditsCreditsWiktionary() throws {
        app.buttons["Settings"].tap()
        let sources = app.buttons["Sources and credits"]
        XCTAssertTrue(sources.waitForExistence(timeout: 5))
        sources.tap()
        let credit = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Wiktionary'")).firstMatch
        XCTAssertTrue(credit.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Wiktionary dump of'")).firstMatch.exists)
        // wordfreq's licence asks that its SUBTLEX and OpenSubtitles sources are credited too.
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'SUBTLEX' AND label CONTAINS 'OpenSubtitles'")).firstMatch.exists)
    }
}
