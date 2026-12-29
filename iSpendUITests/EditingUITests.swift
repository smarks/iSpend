//
//  EditingUITests.swift
//  iSpendUITests
//

import notify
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

    func testIndulgentAsksBeforeSaving() {
        checkQuestion("Are you sure?", for: "Indulgent")
    }

    func testDontDoItAsksBeforeSaving() {
        checkQuestion("Are you really sure?", for: "Don't Do It")
    }

    /// Picks `priority` for a new expense: Done asks, Keep Editing loses nothing,
    /// Save stores it, and editing it later does not ask again.
    private func checkQuestion(_ question: String, for priority: String) {
        launch()
        fillNewExpense(named: "Boat", amount: "900")
        app.buttons[priority].tap()
        let bar = app.navigationBars["Expense Editor"]
        bar.buttons["Done"].tap()
        let alert = app.alerts[question]
        XCTAssertTrue(alert.waitForExistence(timeout: 5), "Done should ask \(question)")
        alert.buttons["Keep Editing"].tap()
        XCTAssertTrue(alert.waitForNonExistence(timeout: 5))
        XCTAssertEqual(app.textFields["Name"].value as? String, "Boat")
        XCTAssertTrue(app.buttons[priority].isSelected)

        bar.buttons["Done"].tap()
        XCTAssertTrue(alert.waitForExistence(timeout: 5))
        alert.buttons["Save"].tap()
        XCTAssertTrue(bar.waitForNonExistence(timeout: 5))

        expenseRow(named: "Boat").tap()
        let name = app.textFields["Name"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons[priority].isSelected)
        name.tap()
        name.typeText("s")
        bar.buttons["Done"].tap()
        XCTAssertTrue(bar.waitForNonExistence(timeout: 5), "It was asked about when it was picked")
    }

    func testReflectionFollowsThePriority() {
        launch()
        openNewExpense(named: "Boat")
        let reflection = app.staticTexts["reflection"]
        XCTAssertTrue(reflection.waitForExistence(timeout: 5))
        let atFirst = reflection.label
        app.buttons["Essential"].tap()
        XCTAssertEqual(reflection.label, atFirst, "The editor opens in this group, so nothing changes")

        app.buttons["Indulgent"].tap()
        let changed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label != %@", atFirst), object: reflection)
        wait(for: [changed], timeout: 5)
        let pointed = reflection.label
        app.buttons["Don't Do It"].tap()
        XCTAssertTrue(app.buttons["Don't Do It"].isSelected)
        XCTAssertEqual(reflection.label, pointed, "Still the same group")
    }

    func testOnlySectionsOfExpensesHaveAnAddButton() {
        launch()
        let add = app.collectionViews.buttons.matching(NSPredicate(format: "label == 'Add'"))
        XCTAssertTrue(add.firstMatch.waitForExistence(timeout: 5))
        let overview = app.staticTexts["Overview"], necessary = app.staticTexts["Necessary Expenses"]
        XCTAssertEqual(add.firstMatch.frame.midY, necessary.frame.midY, accuracy: necessary.frame.height)
        XCTAssertGreaterThan(add.firstMatch.frame.minY, overview.frame.maxY)
        add.firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Expense Editor"].waitForExistence(timeout: 5))
    }

    /// The total has to match the budgets under it, which count one period.
    func testOverviewCountsThisPeriodUnlessToldOtherwise() {
        launch(adding: oldData(Self.rentOfMarch2024))
        addExpense(named: "Coffee", amount: "4.50")

        XCTAssertTrue(app.staticTexts["1 expense"].waitForExistence(timeout: 5), "Only the one from this month")
        // The total, its necessary part, and the card's "Spent". The fourth is the expense.
        XCTAssertGreaterThanOrEqual(app.staticTexts.matching(identifier: "$4.50").count, 3)
        XCTAssertFalse(app.staticTexts["$905.00"].exists)
        let old = expenseRow(named: "Rent")
        XCTAssertEqual((old.value as? String)?.contains("outside the budget period"), true)
        app.buttons["All time"].tap()
        XCTAssertTrue(app.staticTexts["2 expenses"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["$905.00"].exists)
        relaunch()
        XCTAssertTrue(app.staticTexts["2 expenses"].waitForExistence(timeout: 5), "The choice is remembered")
        app.buttons["This period"].tap()
        XCTAssertTrue(app.staticTexts["1 expense"].waitForExistence(timeout: 5))
    }

    func testOverviewSaysWhenTheBudgetsCoverDifferentPeriods() {
        launch()
        let note = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'The budgets cover different periods.'")).firstMatch
        XCTAssertTrue(app.buttons["This period"].waitForExistence(timeout: 5))
        XCTAssertFalse(note.exists)
        button(showing: "Monthly").tap()
        app.buttons["Yearly"].tap()
        XCTAssertTrue(note.waitForExistence(timeout: 5))
        keepPicture("different-periods")
        app.buttons["All time"].tap()
        XCTAssertTrue(note.waitForNonExistence(timeout: 5))
    }

    func testRowsAndPrioritiesSayWhatTheirColorsShow() {
        launch()
        openNewExpense(named: "Coffee")
        let essential = app.buttons["Essential"]
        XCTAssertEqual(essential.value as? String, "1 of 7")
        essential.tap()
        app.textFields["money-field"].tap()
        app.textFields["money-field"].typeText("4.50")
        app.navigationBars["Expense Editor"].buttons["Done"].tap()
        let coffee = expenseRow(named: "Coffee")
        XCTAssertEqual(coffee.value as? String, "Priority: Essential")
        XCTAssertTrue(coffee.label.contains("$4.50"), coffee.label)
        XCTAssertFalse(budgetButton(showing: "$0.00").label.contains("✎"))
        setBudget("9")
        let spent = app.progressIndicators["Budget spent"].firstMatch
        XCTAssertTrue(spent.waitForExistence(timeout: 5))
        XCTAssertEqual(spent.value as? String, "50%")
    }

    func testSmallButtonsAreLargeEnoughToTap() {
        launch()
        let smallest: CGFloat = 43.9
        func check(_ button: XCUIElement, _ name: String) {
            XCTAssertTrue(button.waitForExistence(timeout: 5), name)
            XCTAssertGreaterThanOrEqual(button.frame.height, smallest, "\(name) \(button.frame)")
            XCTAssertGreaterThanOrEqual(button.frame.width, smallest, "\(name) \(button.frame)")
        }
        for name in ["Date", "Name", "Category", "Amount"] { check(app.buttons[name].firstMatch, name) }
        check(app.collectionViews.buttons["Add"].firstMatch, "Add")
        check(budgetButton(showing: "$"), "Budget")
        check(app.buttons["All time"], "All time")
        // Above the word.
        app.buttons["Name"].firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.05)).tap()
        XCTAssertTrue(app.buttons["Name"].firstMatch.isSelected)
        keepPicture("main-buttons")

        // The far corner of the +, which opens a new expense.
        app.collectionViews.buttons["Add"].firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.05, dy: 0.05)).tap()
        XCTAssertTrue(app.navigationBars["Expense Editor"].waitForExistence(timeout: 5))
        app.buttons["Cancel"].tap()
        XCTAssertTrue(app.navigationBars["Expense Editor"].waitForNonExistence(timeout: 5))
        app.collectionViews.buttons["Add"].firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.95)).tap()
        XCTAssertTrue(app.navigationBars["Expense Editor"].waitForExistence(timeout: 5))
        for name in ["Essential", "Important", "Necessary", "Could Skip", "Discretionary", "Indulgent", "Don't Do It"] {
            check(app.buttons[name], name)
        }
        // The corner, outside the circle.
        app.buttons["Could Skip"].coordinate(withNormalizedOffset: CGVector(dx: 0.05, dy: 0.05)).tap()
        XCTAssertTrue(app.buttons["Could Skip"].isSelected)
        keepPicture("editor-buttons")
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

    /// The store starts with two categories named "Twice", as two devices can make.
    func testDuplicateCategoryIsMergedAtLaunch() {
        launch(adding: ["--uitesting-duplicate"])
        openSettings("Categories")
        XCTAssertTrue(listField("Twice").waitForExistence(timeout: 5))
        XCTAssertEqual(app.textFields.matching(NSPredicate(format: "value == 'Twice'")).count, 1)
    }

    func testEmptiedCategoriesStayEmpty() {
        launch()
        openSettings("Categories")
        let names = ["Food", "Transport", "Shopping", "Entertainment", "Bills", "Other"]
        for name in names {
            let field = listField(name)
            XCTAssertTrue(field.waitForExistence(timeout: 5), name)
            field.swipeLeft()
            app.buttons["Delete"].tap()
            XCTAssertTrue(field.waitForNonExistence(timeout: 5), name)
        }
        relaunch()
        openSettings("Categories")
        XCTAssertTrue(app.textFields["Add Category"].waitForExistence(timeout: 5))
        let returned = app.textFields.matching(NSPredicate(format: "value IN %@", names))
        XCTAssertEqual(returned.count, 0)
    }

    private func listField(_ text: String) -> XCUIElement {
        app.textFields.matching(NSPredicate(format: "value == %@", text)).firstMatch
    }

    func testRenamingACategoryTakesItsExpensesAlong() {
        launch()
        fillNewExpense(named: "Bus", amount: "2.50")
        let picker = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Category' AND label CONTAINS 'None'")).firstMatch
        for _ in 1...4 where !picker.isHittable { app.swipeUp() }
        picker.tap()
        app.buttons["Transport"].tap()
        app.navigationBars["Expense Editor"].buttons["Done"].tap()
        XCTAssertTrue(expenseRow(named: "Bus").label.contains("Transport"))

        openSettings("Categories")
        let transport = listField("Transport")
        XCTAssertTrue(transport.waitForExistence(timeout: 5))
        replaceText(in: transport, with: "food\n")
        XCTAssertTrue(alreadyInList.waitForExistence(timeout: 5))
        reopenCategories()
        XCTAssertTrue(listField("Transport").waitForExistence(timeout: 5), "The refused name was not stored")
        // Done without return first.
        replaceText(in: listField("Transport"), with: "Travel")
        reopenCategories()
        XCTAssertTrue(listField("Travel").waitForExistence(timeout: 5))

        relaunch()
        let label = expenseRow(named: "Bus").label
        XCTAssertTrue(label.contains("Travel"), label)
    }

    func testRefusedNameIsKeptOnceItIsFree() {
        launch()
        openSettings("Categories")
        XCTAssertTrue(listField("Transport").waitForExistence(timeout: 5))
        replaceText(in: listField("Transport"), with: "food\n")
        XCTAssertTrue(alreadyInList.waitForExistence(timeout: 5))
        listField("Food").swipeLeft()
        app.buttons["Delete"].tap()
        XCTAssertTrue(alreadyInList.waitForNonExistence(timeout: 5))

        // Two that wait for the same name: only one can have it.
        replaceText(in: listField("Shopping"), with: "bills\n")
        XCTAssertTrue(alreadyInList.waitForExistence(timeout: 5))
        replaceText(in: listField("Other"), with: "bills\n")
        XCTAssertTrue(app.staticTexts.matching(identifier: alreadyInListText).element(boundBy: 1).waitForExistence(timeout: 5))
        listField("Bills").swipeLeft()
        app.buttons["Delete"].tap()
        XCTAssertTrue(listField("Bills").waitForNonExistence(timeout: 5))
        XCTAssertTrue(alreadyInList.waitForExistence(timeout: 5), "The second one still waits")

        reopenCategories()
        XCTAssertTrue(listField("food").waitForExistence(timeout: 5))
        XCTAssertFalse(listField("Transport").exists)
        XCTAssertEqual(app.textFields.matching(NSPredicate(format: "value == 'bills'")).count, 1)

        // A new one that was typed but not entered.
        let newField = app.textFields.matching(NSPredicate(format: "placeholderValue == 'Add Category'")).firstMatch
        for _ in 1...4 where !newField.isHittable { app.swipeUp() }
        newField.tap()
        newField.typeText("Pets")
        reopenCategories()
        XCTAssertTrue(listField("Pets").waitForExistence(timeout: 5))
    }

    func testRefusedTextIsStillThereAfterScrolling() {
        // Large text, so that the list is longer than the screen.
        launch(adding: Self.largestText)
        openSettings("Reflections")
        let newField = app.textFields.matching(NSPredicate(format: "placeholderValue == 'Add Reflection'")).firstMatch
        for text in ["One", "Two"] {
            for _ in 1...8 where !newField.exists || !newField.isHittable { app.swipeUp() }
            newField.tap()
            newField.typeText(text + "\n")
            XCTAssertTrue(listField(text).waitForExistence(timeout: 5))
        }
        replaceText(in: listField("Two"), with: "one\n")
        XCTAssertTrue(alreadyInList.waitForExistence(timeout: 5))
        for _ in 1...8 where listField("one").exists { app.swipeDown() }
        XCTAssertFalse(listField("one").exists, "The row has to leave the screen")
        for _ in 1...8 where !listField("one").exists { app.swipeUp() }
        XCTAssertTrue(listField("one").exists)
        XCTAssertTrue(alreadyInList.exists)
    }

    private let alreadyInListText = "This is already in the list."
    private var alreadyInList: XCUIElement { app.staticTexts[alreadyInListText].firstMatch }

    private func reopenCategories() {
        app.navigationBars["Categories"].buttons["Done"].tap()
        XCTAssertTrue(app.navigationBars["Categories"].waitForNonExistence(timeout: 5))
        app.buttons["Categories"].tap()
    }

    func testFailedSavesAreSaidAndLoseNothing() {
        launch()
        addExpense(named: "Coffee", amount: "4.50")
        XCTAssertTrue(expenseRow(named: "Coffee").exists)
        relaunch(adding: ["--uitesting-failing"])

        expenseRow(named: "Coffee").swipeLeft()
        app.buttons["Delete"].tap()
        dismissError(starting: "Nothing was deleted")
        waitUntilHittable(expenseRow(named: "Coffee"))

        button(showing: "Monthly").tap()
        app.buttons["Weekly"].tap()
        dismissError(starting: "The budget period could not be changed")
        XCTAssertTrue(button(showing: "Weekly").waitForNonExistence(timeout: 5), "Back to what is stored")

        budgetButton(showing: "$0.00").tap()
        let field = app.textFields["money-field"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        replaceText(in: field, with: "400")
        app.navigationBars["Edit Budget"].buttons["Save"].tap()
        dismissError(starting: "The budget could not be saved")
        XCTAssertEqual(field.value as? String, "400", "What was typed stays")
        discardChanges()
        XCTAssertTrue(budgetButton(showing: "$0.00").waitForExistence(timeout: 5))

        openSettings("Budgets")
        let fields = app.textFields.matching(identifier: "money-field")
        XCTAssertTrue(fields.firstMatch.waitForExistence(timeout: 5))
        replaceText(in: fields.firstMatch, with: "300")
        app.navigationBars["Set Budgets"].buttons["Save"].tap()
        dismissError(starting: "The budget could not be saved")
        XCTAssertEqual(fields.firstMatch.value as? String, "300", "What was typed stays")
        discardChanges()

        app.buttons["Categories"].tap()
        XCTAssertTrue(listField("Food").waitForExistence(timeout: 5))
        listField("Food").swipeLeft()
        app.buttons["Delete"].tap()
        dismissError(starting: "Nothing was deleted")
        waitUntilHittable(listField("Food"))

        // Done with a row still being typed in tries again each time.
        replaceText(in: listField("Food"), with: "Meals")
        for _ in 1...2 {
            app.navigationBars["Categories"].buttons["Done"].tap()
            dismissError(starting: "The list could not be saved")
            XCTAssertTrue(listField("Meals").exists, "What was typed stays")
        }
        discardChanges()
        XCTAssertTrue(app.navigationBars["Categories"].waitForNonExistence(timeout: 5))
    }

    /// The question before saving is an alert too, and the error comes right after it.
    func testFailedExpenseStaysInTheEditor() {
        launch()
        relaunch(adding: ["--uitesting-failing"])
        fillNewExpense(named: "Boat", amount: "900")
        app.buttons["Don't Do It"].tap()
        let done = app.navigationBars["Expense Editor"].buttons["Done"]
        for _ in 1...2 {
            done.tap()
            let save = app.alerts.buttons["Save"]
            XCTAssertTrue(save.waitForExistence(timeout: 5))
            save.tap()
            dismissError(starting: "The expense could not be saved")
            XCTAssertEqual(app.textFields["Name"].value as? String, "Boat")
        }
        discardChanges()
        XCTAssertTrue(app.navigationBars["iSpend"].waitForExistence(timeout: 5))
        // It would be in the last section, whose rows only exist on the screen.
        let empty = app.staticTexts.matching(identifier: "No expenses yet")
        for _ in 1...4 where empty.count < 2 { app.swipeUp(velocity: .slow) }
        XCTAssertEqual(empty.count, 2, "Neither section has an expense")
        XCTAssertFalse(row(containing: "Boat").exists)
    }

    /// iCloud's copy of the budget takes the place of the one being edited.
    func testBudgetTypedWhileICloudDeliversIsKept() {
        launch()
        budgetButton(showing: "$0.00").tap()
        let field = app.textFields["money-field"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        replaceText(in: field, with: "400")
        notify_post("iSpend.uitesting.synced-budget")
        // The main screen behind the sheet shows when it has arrived.
        XCTAssertTrue(budgetButton(showing: "$50.00").waitForExistence(timeout: 5))
        XCTAssertEqual(field.value as? String, "400")
        app.navigationBars["Edit Budget"].buttons["Save"].tap()
        XCTAssertTrue(budgetButton(showing: "$400.00").waitForExistence(timeout: 5))
        relaunch()
        XCTAssertTrue(budgetButton(showing: "$400.00").waitForExistence(timeout: 5))
    }

    /// Behind each sheet of the main screen in turn.
    func testProblemWaitsUntilTheSheetIsClosed() {
        let sheets: [(open: () -> Void, close: () -> Void)] = [
            ({ self.openNewExpense(named: "Tea") }, { self.discardChanges() }),
            ({ self.budgetButton(showing: "$").tap() }, { self.app.navigationBars["Edit Budget"].buttons["Cancel"].tap() }),
            ({ self.app.navigationBars["iSpend"].buttons.element(boundBy: 1).tap() }, {
                self.app.navigationBars["Preferences and Settings"].buttons["Done"].tap()
            })
        ]
        for sheet in sheets {
            launch()
            XCTAssertTrue(budgetButton(showing: "$").waitForExistence(timeout: 5))
            sheet.open()
            XCTAssertTrue(app.navigationBars.element(boundBy: 1).waitForExistence(timeout: 5))
            notify_post("iSpend.uitesting.problem")
            XCTAssertFalse(app.alerts.firstMatch.waitForExistence(timeout: 1))
            sheet.close()
            dismissError(starting: "iSpend could not save a change")
        }
    }

    private func waitUntilHittable(_ element: XCUIElement) {
        let hittable = expectation(for: NSPredicate(format: "isHittable == true"), evaluatedWith: element)
        wait(for: [hittable], timeout: 5)
    }

    func testDataThatWillNotBeKeptIsSaidAtLaunch() {
        launch(adding: ["--uitesting-in-memory"])
        dismissError(starting: "Your saved data could not be opened")
        addExpense(named: "Coffee", amount: "4.50")
        XCTAssertTrue(expenseRow(named: "Coffee").exists)
    }

    func testMissingSyncIsSaidAtLaunch() {
        launch(adding: ["--uitesting-no-icloud"])
        dismissError(starting: "iCloud sync could not be started")
    }

    func testSettingsShowTheLastSyncAndWhatWentWrong() {
        launch(adding: ["--uitesting-synced"])
        app.navigationBars["iSpend"].buttons.element(boundBy: 1).tap()
        let nothingYet = app.staticTexts["No sync has been recorded on this device yet"]
        XCTAssertTrue(nothingYet.waitForExistence(timeout: 5))
        let lastSync = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Last sync:'")).firstMatch
        XCTAssertFalse(lastSync.exists)
        notify_post("iSpend.uitesting.sync-worked")
        XCTAssertTrue(lastSync.waitForExistence(timeout: 5))
        XCTAssertFalse(nothingYet.exists)
        notify_post("iSpend.uitesting.sync-failed")
        let full = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Your iCloud storage is full'")).firstMatch
        XCTAssertTrue(full.waitForExistence(timeout: 5))
        XCTAssertTrue(lastSync.exists, "It says how old the synced data is")
        keepPicture("sync-failed")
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
        button(showing: "Monthly").tap()
        app.buttons["Yearly"].tap()
        XCTAssertTrue(button(showing: "Yearly").waitForExistence(timeout: 5))
        relaunch()
        XCTAssertTrue(button(showing: "Yearly").waitForExistence(timeout: 5))
    }
}
