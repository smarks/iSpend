//
//  UpdateUITests.swift
//  iSpendUITests
//

import XCTest

/// The first launch after updating from version 1.2. The old data is given as
/// launch arguments, which UserDefaults reads like stored values.
final class UpdateUITests: ISpendUITestCase {
    private func oldData(_ expenses: String) -> [String] {
        let bytes = Data(expenses.utf8).map { String(format: "%02x", $0) }.joined()
        return ["-Items", "<\(bytes)>", "-necessaryBudget", "1200"]
    }

    func testOldExpensesAndBudgetAppearAndStay() {
        let expense = """
        [{"id":"6F9619FF-8B86-4D01-B42D-00CF4FC964FF","name":"Rent","type":"Necessary",\
        "amount":900.5,"note":"","date":731289600}]
        """
        launch(adding: oldData(expense))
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
