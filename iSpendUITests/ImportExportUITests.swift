//
//  ImportExportUITests.swift
//  iSpendUITests
//

import XCTest

final class ImportExportUITests: ISpendUITestCase {
    /// Copies the one expense as CSV, and goes back to an empty list with it.
    func testCopiedExpensesCanBeImportedAgain() {
        launch()
        addExpense(named: "Coffee", amount: "4.50")
        XCTAssertTrue(expenseRow(named: "Coffee").exists)
        openSettings("Data Management")
        app.buttons["Copy as CSV"].tap()
        app.alerts["Copied"].buttons["OK"].tap()
        importFromClipboard()
        app.buttons["Merge"].tap()
        XCTAssertTrue(app.staticTexts["Expenses added: 0\nAlready here: 1"].waitForExistence(timeout: 5))
        app.alerts.buttons["OK"].tap()

        importFromClipboard()
        app.buttons["Replace all existing data"].tap()
        XCTAssertTrue(app.staticTexts["Expenses added: 1"].waitForExistence(timeout: 5))
    }
}
