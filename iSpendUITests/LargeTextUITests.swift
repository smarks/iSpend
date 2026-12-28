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
    }

    func testTableIsReadableAndSorts() {
        addExpense(named: "Apples", amount: "9.50")
        addExpense(named: "Bread", amount: "1970.93")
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

    func testKeyboardLeavesTheAmountInSight() {
        openNewExpense(named: "Groceries")
        let field = app.textFields["money-field"]
        field.tap()
        field.typeText("12")
        keepPicture("large-editor")
        let keyboard = app.keyboards.firstMatch
        XCTAssertTrue(keyboard.waitForExistence(timeout: 5))
        XCTAssertLessThanOrEqual(field.frame.maxY, keyboard.frame.minY)
        XCTAssertTrue(field.isHittable)
        let label = app.staticTexts["Description:"].frame
        XCTAssertLessThanOrEqual(label.maxY, app.textFields["Name"].frame.midY, "The name goes under its label")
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
        let link = app.links["Thanks Paul"].exists ? app.links["Thanks Paul"] : app.buttons["Thanks Paul"]
        XCTAssertTrue(link.waitForExistence(timeout: 5))
        keepPicture("large-about")
        for _ in 1...4 where !link.isHittable { app.swipeUp() }
        XCTAssertTrue(link.isHittable)
        keepPicture("large-about-end")
    }
}
