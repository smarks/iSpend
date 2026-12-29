//
//  LargeTextUITests.swift
//  iSpendUITests
//

import XCTest

/// Uses the app at the largest text size and keeps pictures.
final class LargeTextUITests: ISpendUITestCase {
    override func setUpWithError() throws {
        try super.setUpWithError()
        launch(adding: Self.largestText)
    }

    func testOverviewFiguresAreWhole() {
        addExpense(named: "Groceries", amount: "12449.88")
        XCTAssertTrue(app.staticTexts["1 expense"].waitForExistence(timeout: 5))
        keepPicture("large-overview")
        let card = app.cells.containing(.staticText, identifier: "Discretionary").firstMatch
        let label = card.staticTexts["Necessary"].frame
        // The total is the first of the two, and one of each type follows it.
        let amount = card.staticTexts.matching(identifier: "$12,449.88").element(boundBy: 1).frame
        let none = card.staticTexts["$0.00"].frame
        // One line each: a broken one would be about twice as high.
        XCTAssertLessThan(label.height, none.height * 1.4)
        XCTAssertLessThan(amount.height, none.height * 1.4)
        XCTAssertLessThan(card.staticTexts["Discretionary"].frame.height, none.height * 1.4)
        XCTAssertTrue(card.frame.contains(amount), "\(amount) is outside the card")

        // Large enough to read, and it still works.
        let span = app.buttons.matching(NSPredicate(format: "label CONTAINS 'This period' OR value CONTAINS 'This period'")).firstMatch
        XCTAssertGreaterThanOrEqual(span.frame.height, 43.9)
        span.tap()
        app.buttons["All time"].firstMatch.tap()
        let chosen = app.buttons.matching(NSPredicate(format: "label CONTAINS 'All time' OR value CONTAINS 'All time'")).firstMatch
        XCTAssertTrue(chosen.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["1 expense"].exists)
    }

    func testTableIsReadableAndSorts() {
        // The cheap one is the newest, so it comes first until they are sorted.
        addExpense(named: "Bread", amount: "1970.93")
        addExpense(named: "Apples", amount: "9.50")
        let list = app.collectionViews.firstMatch
        let category = app.buttons["Category"].firstMatch
        for _ in 1...6 where !category.exists || !category.isHittable { list.swipeUp(velocity: .slow) }
        let name = app.buttons["Name"].firstMatch
        XCTAssertGreaterThanOrEqual(category.frame.minY, name.frame.maxY, "The headings take two lines")
        app.buttons["Amount"].firstMatch.tap()
        for _ in 1...4 where !row(containing: "Apples").exists { list.swipeUp(velocity: .slow) }
        keepPicture("large-table")
        let cheap = row(containing: "Apples"), dear = row(containing: "Bread")
        XCTAssertTrue(dear.exists && cheap.exists)
        XCTAssertLessThan(dear.frame.minY, cheap.frame.minY, "The largest amount comes first")
        XCTAssertTrue(dear.label.contains("$1,970.93"), dear.label)
    }

    func testKeyboardLeavesTheFieldInSight() {
        openNewExpense(named: "Groceries")
        let nameField = app.textFields["Name"]
        XCTAssertLessThanOrEqual(app.staticTexts["Description:"].frame.maxY, nameField.frame.midY, "The name goes under its label")
        keepPicture("large-editor")
        nameField.typeText("\n")
        let keyboard = app.keyboards.firstMatch
        XCTAssertTrue(keyboard.waitForNonExistence(timeout: 5))
        // In short steps, so that the field comes in at the bottom, where the keyboard will be.
        let notes = app.textFields["Notes"]
        for _ in 1...15 where !notes.exists || !notes.isHittable { dragUp(by: 100) }
        notes.tap()
        notes.typeText("x")
        XCTAssertTrue(keyboard.waitForExistence(timeout: 5))
        keepPicture("large-notes")
        XCTAssertLessThanOrEqual(notes.frame.maxY, keyboard.frame.minY)
    }

    private func dragUp(by distance: CGFloat) {
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.6))
        start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -distance)), withVelocity: .slow, thenHoldForDuration: 0.2)
    }

    func testReportsAmountsAreWhole() {
        addExpense(named: "Groceries", amount: "12449.88")
        openSettings("Reports")
        let amounts = app.staticTexts.matching(identifier: "$12,449.88")
        let total = app.staticTexts["Total"]
        for _ in 1...4 where !total.exists || !total.isHittable { app.swipeUp(velocity: .slow) }
        app.swipeUp(velocity: .slow)
        keepPicture("large-reports")
        let last = amounts.element(boundBy: amounts.count - 1).frame
        XCTAssertGreaterThanOrEqual(last.minY, total.frame.maxY - 1, "The amount goes under its label")
        XCTAssertLessThan(last.height, total.frame.height * 1.4)
    }

    func testAboutScrollsToItsLastLink() {
        openSettings("About")
        let link = app.descendants(matching: .any)["Thanks Paul"].firstMatch
        XCTAssertTrue(link.waitForExistence(timeout: 5))
        keepPicture("large-about")
        for _ in 1...4 where !link.isHittable { app.swipeUp() }
        XCTAssertTrue(link.isHittable)
        keepPicture("large-about-end")
    }
}
