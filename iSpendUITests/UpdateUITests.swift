//
//  UpdateUITests.swift
//  iSpendUITests
//

import XCTest

/// The first launch after updating from version 1.2.
final class UpdateUITests: ISpendUITestCase {
    func testOldExpensesAndBudgetAppearAndStay() {
        launch(adding: oldData(Self.rentOfMarch2024))
        XCTAssertTrue(expenseRow(named: "Rent").label.contains("$900.50"))
        XCTAssertTrue(budgetButton(showing: "$1,200.00").exists)
        relaunch()
        XCTAssertTrue(expenseRow(named: "Rent").exists)
    }

    func testUnreadableOldDataIsReported() {
        // Together with another problem, which must not hide it.
        launch(adding: oldData("damaged") + ["--uitesting-in-memory"])
        dismissError(starting: "Your saved data could not be opened")
        dismissError(starting: "Your data from the earlier version")
        XCTAssertTrue(app.navigationBars["iSpend"].waitForExistence(timeout: 5))
    }
}
