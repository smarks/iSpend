//
//  EditingUITests.swift
//  iSpendUITests
//

import XCTest

/// Opening, leaving and saving the screens that edit an expense or a budget.
final class EditingUITests: ISpendUITestCase {
    func testOneTapOpensAnExpense() {
        launch()
        addExpense(named: "Coffee", amount: "4.50")
        expenseRow(named: "Coffee").tap()
        XCTAssertTrue(app.navigationBars["Expense Editor"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.textFields["Name"].value as? String, "Coffee")
        // Nothing has changed, so Cancel closes it without asking.
        app.buttons["Cancel"].tap()
        XCTAssertTrue(app.navigationBars["Expense Editor"].waitForNonExistence(timeout: 5))
    }

    func testSwipingDownDoesNotKeepOrLoseEdits() {
        launch()
        addExpense(named: "Coffee", amount: "4.50")
        expenseRow(named: "Coffee").tap()
        let name = app.textFields["Name"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        name.tap()
        name.typeText("ZZZ")
        let bar = app.navigationBars["Expense Editor"]
        bar.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).press(forDuration: 0.1, thenDragTo: app.windows.firstMatch.coordinate(
            withNormalizedOffset: CGVector(dx: 0.5, dy: 0.95)
        ))
        XCTAssertTrue(bar.waitForExistence(timeout: 3), "An edited expense should stay open")
        XCTAssertEqual((name.value as? String)?.contains("ZZZ"), true)

        discardChanges()
        XCTAssertTrue(bar.waitForNonExistence(timeout: 5))
        XCTAssertTrue(expenseRow(named: "Coffee").exists)
        relaunch()
        XCTAssertTrue(expenseRow(named: "Coffee").exists)
        XCTAssertFalse(row(containing: "ZZZ").exists)
    }

    func testDeletedExpenseStaysDeleted() {
        launch()
        addExpense(named: "Coffee", amount: "4.50")
        expenseRow(named: "Coffee").swipeLeft()
        app.buttons["Delete"].tap()
        XCTAssertTrue(row(containing: "Coffee").waitForNonExistence(timeout: 5))
        relaunch()
        XCTAssertFalse(row(containing: "Coffee").waitForExistence(timeout: 2))
    }

    func testBudgetSetAfterResetSurvivesARelaunch() {
        launch()
        setBudget("400")
        openSettings("Data Management")
        app.buttons["Reset budget data"].tap()
        app.buttons["Reset"].firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Data Management"].waitForNonExistence(timeout: 5))
        app.navigationBars["Preferences and Settings"].buttons["Done"].tap()
        XCTAssertTrue(budgetButton(showing: "$0.00").waitForExistence(timeout: 5))
        XCTAssertFalse(budgetButton(showing: "$400.00").exists)

        setBudget("900")
        relaunch()
        XCTAssertTrue(budgetButton(showing: "$900.00").waitForExistence(timeout: 5))
    }

    func testCancellingBudgetsAsksAndChangesNothing() {
        launch()
        setBudget("400")
        openSettings("Budgets")
        replaceText(in: app.textFields.matching(identifier: "money-field").firstMatch, with: "777")
        discardChanges()
        XCTAssertTrue(app.navigationBars["Set Budgets"].waitForNonExistence(timeout: 5))
        app.navigationBars["Preferences and Settings"].buttons["Done"].tap()
        XCTAssertTrue(budgetButton(showing: "$400.00").waitForExistence(timeout: 5))
    }

    func testBudgetPeriodSurvivesARelaunch() {
        launch()
        app.buttons["Monthly"].firstMatch.tap()
        app.buttons["Yearly"].tap()
        XCTAssertTrue(app.buttons["Yearly"].waitForExistence(timeout: 5))
        relaunch()
        XCTAssertTrue(app.buttons["Yearly"].waitForExistence(timeout: 5))
    }
}
