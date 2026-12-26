//
//  MoneyEntryUITests.swift
//  iSpendUITests
//

import XCTest

/// Types amounts the way a person does and reads back what the app saved.
///
/// These tests save to the simulator's real store (#60), so each has a
/// teardown that removes the expense it adds or puts back the budget it changes.
final class MoneyEntryUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
    }

    func testTypedExpenseAmountIsSaved() {
        launch(region: "en_US")
        let name = addExpense(typing: "12.50")
        let row = expenseRow(named: name)
        XCTAssertTrue(row.staticTexts["$12.50"].exists, row.debugDescription)
    }

    func testEditingAnExpenseAmount() {
        launch(region: "en_US")
        let name = addExpense(typing: "12.50")
        expenseRow(named: name).staticTexts[name].doubleTap()
        let field = app.textFields["money-field"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        XCTAssertEqual(field.value as? String, "12.50")
        replaceText(in: field, with: "8.75")
        app.navigationBars["Expense Editor"].buttons["Done"].tap()
        let row = expenseRow(named: name)
        XCTAssertTrue(row.staticTexts["$8.75"].waitForExistence(timeout: 5), row.debugDescription)
    }

    func testUnreadableAmountKeepsDoneDisabledAndSaysWhy() {
        launch(region: "en_US")
        openNewExpense(named: "Unreadable")
        let field = app.textFields["money-field"]
        let done = app.navigationBars["Expense Editor"].buttons["Done"]
        XCTAssertEqual(field.label, "Amount:", "VoiceOver needs the field's name")
        XCTAssertEqual(app.staticTexts["money-problem"].label, "Enter an amount.")
        field.tap()
        field.typeText("12.505")
        XCTAssertEqual(app.staticTexts["money-problem"].label, "The amount can have at most 2 decimals.")
        XCTAssertFalse(done.isEnabled)
        replaceText(in: field, with: "12.50")
        XCTAssertFalse(app.staticTexts["money-problem"].exists)
        XCTAssertTrue(done.isEnabled)
        app.buttons["Cancel"].tap()
    }

    func testAmountTypedInTheNameIsInDollarsInAnyRegion() {
        launch(region: "fr_FR")
        openNewExpense(named: "Lunch $12.50")
        app.textFields["money-field"].tap()
        XCTAssertEqual(app.textFields["money-field"].value as? String, "12,50")
        XCTAssertEqual(app.textFields["Name"].value as? String, "Lunch")
        app.buttons["Cancel"].tap()
    }

    func testClearingASavedAmountLeavesTheNameAlone() {
        launch(region: "en_US")
        let name = addExpense(typing: "12.50")
        expenseRow(named: name).staticTexts[name].doubleTap()
        let nameField = app.textFields["Name"]
        XCTAssertTrue(nameField.waitForExistence(timeout: 5))
        nameField.tap()
        nameField.typeText("7")
        let nameWithDigit = nameField.value as? String
        XCTAssertEqual(nameWithDigit?.contains("7"), true)
        let field = app.textFields["money-field"]
        replaceText(in: field, with: "")
        nameField.tap()
        app.textFields["Notes"].tap()
        // Typing fails unless Notes took the focus, so the name has lost it.
        app.textFields["Notes"].typeText("x")
        XCTAssertEqual(nameField.value as? String, nameWithDigit)
        XCTAssertEqual(typedText(of: field), "")
        app.buttons["Cancel"].tap()
    }

    func testBudgetTypedOnTheMainScreen() {
        launch(region: "en_US")
        checkBudget(region: "en_US", typing: "500", shows: "$500.00")
    }

    func testBudgetTypedWithADecimalComma() {
        launch(region: "fr_FR")
        checkBudget(region: "fr_FR", typing: "750,50", shows: "750,50")
    }

    func testBudgetsTypedInSettings() {
        launch(region: "en_US")
        openBudgetSettings()
        let field = app.textFields.matching(identifier: "money-field").firstMatch
        restoreBudgetAfterTest(typedText(of: field), region: "en_US")
        replaceText(in: field, with: "1,234.50")
        app.navigationBars["Set Budgets"].buttons["Save"].tap()
        app.navigationBars["Preferences and Settings"].buttons["Done"].tap()
        XCTAssertTrue(budgetButton(showing: "$1,234.50").waitForExistence(timeout: 5))

        openBudgetSettings()
        replaceText(in: field, with: "abc")
        XCTAssertFalse(app.navigationBars["Set Budgets"].buttons["Save"].isEnabled)
        XCTAssertTrue(app.staticTexts["money-problem"].exists)
    }

    // MARK: - Helpers

    private func launch(region: String) {
        app = XCUIApplication()
        app.launchArguments = ["--uitesting", "-AppleLocale", region, "-AppleLanguages", "(en)"]
        app.launch()
    }

    private func openNewExpense(named name: String) {
        app.navigationBars["iSpend"].buttons.element(boundBy: 0).tap()
        let nameField = app.textFields["Name"]
        XCTAssertTrue(nameField.waitForExistence(timeout: 5))
        nameField.tap()
        nameField.typeText(name)
    }

    /// Adds a necessary expense and returns its name, which holds no digits
    /// because the editor would take them for the amount.
    private func addExpense(typing amount: String) -> String {
        let letters = "abcdefghijklmnopqrstuvwxyz"
        let name = "Test" + String((0..<6).map { _ in letters.randomElement()! })
        openNewExpense(named: name)
        let field = app.textFields["money-field"]
        field.tap()
        field.typeText(amount)
        XCTAssertEqual(field.value as? String, amount)
        // Autocorrection may have changed the name, so use the one on screen.
        let savedName = app.textFields["Name"].value as? String ?? name
        addTeardownBlock { @MainActor [self] in
            launch(region: "en_US")
            delete(expenseRow(named: savedName))
        }
        app.navigationBars["Expense Editor"].buttons["Done"].tap()
        return savedName
    }

    private func expenseRow(named name: String) -> XCUIElement {
        let row = app.cells.containing(.staticText, identifier: name).firstMatch
        let list = app.collectionViews.firstMatch
        for _ in 0..<4 where !row.waitForExistence(timeout: 2) {
            list.swipeUp(velocity: .slow)
        }
        XCTAssertTrue(row.exists, "No row for \(name)")
        return row
    }

    private func delete(_ row: XCUIElement) {
        row.swipeLeft()
        app.buttons["Delete"].tap()
        XCTAssertTrue(row.waitForNonExistence(timeout: 5))
        // The app stores a deletion when it leaves the screen, so go Home
        // before anything ends it.
        XCUIDevice.shared.press(.home)
        XCTAssertTrue(app.wait(for: .runningBackground, timeout: 5) || app.wait(for: .runningBackgroundSuspended, timeout: 5))
    }

    private func budgetButton(showing amount: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label CONTAINS 'Budget' AND label CONTAINS %@", amount)).firstMatch
    }

    private func checkBudget(region: String, typing text: String, shows amount: String) {
        budgetButton(showing: "$").tap()
        let field = app.textFields["money-field"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        restoreBudgetAfterTest(typedText(of: field), region: region)
        // Typing before any tap fails unless the field has the focus already.
        // It is deleted at once: a tap on a lone digit can put the cursor before it.
        field.typeText("1" + XCUIKeyboardKey.delete.rawValue)
        replaceText(in: field, with: text)
        app.navigationBars["Edit Budget"].buttons["Save"].tap()
        XCTAssertTrue(budgetButton(showing: amount).waitForExistence(timeout: 5))

        // Saved, not only shown: it is still there after the app is ended.
        app.terminate()
        launch(region: region)
        XCTAssertTrue(budgetButton(showing: amount).waitForExistence(timeout: 5))
    }

    /// Puts the necessary budget back to `text`, whether or not the test passes.
    private func restoreBudgetAfterTest(_ text: String, region: String) {
        addTeardownBlock { @MainActor [self] in
            launch(region: region)
            budgetButton(showing: "$").tap()
            let field = app.textFields["money-field"]
            XCTAssertTrue(field.waitForExistence(timeout: 5))
            replaceText(in: field, with: text)
            app.navigationBars["Edit Budget"].buttons["Save"].tap()
            XCTAssertTrue(field.waitForNonExistence(timeout: 5))
        }
    }

    private func openBudgetSettings() {
        app.navigationBars["iSpend"].buttons.element(boundBy: 1).tap()
        let budgets = app.buttons["Budgets"]
        XCTAssertTrue(budgets.waitForExistence(timeout: 5))
        budgets.tap()
        XCTAssertTrue(app.navigationBars["Set Budgets"].waitForExistence(timeout: 5))
    }

    /// What is typed in `field`; an empty field reports its placeholder.
    private func typedText(of field: XCUIElement) -> String {
        let value = field.value as? String ?? ""
        return value == field.placeholderValue ? "" : value
    }

    private func replaceText(in field: XCUIElement, with text: String) {
        // The right edge puts the cursor after the last digit.
        field.coordinate(withNormalizedOffset: CGVector(dx: 0.98, dy: 0.5)).tap()
        let current = typedText(of: field)
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: current.count) + text)
    }
}
