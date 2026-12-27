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

    private func importFromClipboard() {
        let button = app.buttons["Import from Clipboard"]
        XCTAssertTrue(button.waitForExistence(timeout: 5))
        button.tap()
        // iOS may ask before the app can read the clipboard.
        let allow = XCUIApplication(bundleIdentifier: "com.apple.springboard").buttons["Allow Paste"]
        if !app.buttons["Merge"].waitForExistence(timeout: 3), allow.exists { allow.tap() }
        XCTAssertTrue(app.buttons["Merge"].waitForExistence(timeout: 5))
    }
}
