//
//  MoneyEntryUITests.swift
//  iSpendUITests
//

import XCTest

/// Types amounts the way a person does and reads back what the app saved.
final class MoneyEntryUITests: ISpendUITestCase {
    func testTypedExpenseAmountIsSaved() {
        launch()
        addExpense(named: "Coffee", amount: "12.50")
        XCTAssertTrue(expenseRow(named: "Coffee").label.contains("$12.50"))
    }

    func testEditingAnExpenseAmount() {
        launch()
        addExpense(named: "Coffee", amount: "12.50")
        expenseRow(named: "Coffee").tap()
        let field = app.textFields["money-field"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        XCTAssertEqual(field.value as? String, "12.50")
        replaceText(in: field, with: "8.75")
        app.navigationBars["Expense Editor"].buttons["Done"].tap()
        XCTAssertTrue(row(containing: "$8.75").waitForExistence(timeout: 5))
    }

    func testUnreadableAmountKeepsDoneDisabledAndSaysWhy() {
        launch()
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
    }

    func testAmountTypedInTheNameIsInDollarsInAnyRegion() {
        launch(region: "fr_FR")
        openNewExpense(named: "Lunch $12.50")
        app.textFields["money-field"].tap()
        XCTAssertEqual(app.textFields["money-field"].value as? String, "12,50")
        XCTAssertEqual(app.textFields["Name"].value as? String, "Lunch")
    }

    func testNumberInTheNameIsNotAnAmount() {
        launch()
        openNewExpense(named: "iPhone 15")
        let field = app.textFields["money-field"]
        field.tap()
        // Typing fails unless the amount took the focus, so the name has lost it.
        field.typeText("999")
        XCTAssertEqual(field.value as? String, "999")
        XCTAssertEqual(app.textFields["Name"].value as? String, "iPhone 15")
        app.navigationBars["Expense Editor"].buttons["Done"].tap()
        XCTAssertTrue(expenseRow(named: "iPhone 15").label.contains("$999.00"))
    }

    func testClearingASavedAmountLeavesTheNameAlone() {
        launch()
        addExpense(named: "Coffee", amount: "12.50")
        expenseRow(named: "Coffee").tap()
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
    }

    func testMissingBudgetIsNotShownAsNothingLeft() {
        launch()
        let summary = app.cells.containing(.staticText, identifier: "Remaining").firstMatch
        let missing = summary.staticTexts["No budget set"]
        XCTAssertTrue(missing.waitForExistence(timeout: 5))
        addExpense(named: "Coffee", amount: "12.50")
        XCTAssertTrue(expenseRow(named: "Coffee").exists)
        XCTAssertTrue(missing.exists, "Spending sets no budget")
        setBudget("400")
        XCTAssertTrue(missing.waitForNonExistence(timeout: 5))
        XCTAssertTrue(summary.staticTexts["$387.50"].exists, "What is left of it")
    }

    func testBudgetTypedOnTheMainScreen() {
        launch()
        setBudget("500")
        relaunch()
        XCTAssertTrue(budgetButton(showing: "$500.00").waitForExistence(timeout: 5))
    }

    func testBudgetTypedWithADecimalComma() {
        launch(region: "fr_FR")
        setBudget("750,50")
        relaunch()
        XCTAssertTrue(budgetButton(showing: "750,50").waitForExistence(timeout: 5))
    }

    func testBudgetsTypedInSettings() {
        launch()
        openSettings("Budgets")
        let field = app.textFields.matching(identifier: "money-field").firstMatch
        replaceText(in: field, with: "abc")
        XCTAssertFalse(app.navigationBars["Set Budgets"].buttons["Save"].isEnabled)
        XCTAssertTrue(app.staticTexts["money-problem"].exists)
        replaceText(in: field, with: "1,234.50")
        app.navigationBars["Set Budgets"].buttons["Save"].tap()
        app.navigationBars["Preferences and Settings"].buttons["Done"].tap()
        XCTAssertTrue(budgetButton(showing: "$1,234.50").waitForExistence(timeout: 5))
    }
}
