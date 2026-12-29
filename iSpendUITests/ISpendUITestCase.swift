//
//  ISpendUITestCase.swift
//  iSpendUITests
//

import XCTest

/// Launches the app on a store of its own and holds the steps the tests share.
class ISpendUITestCase: XCTestCase {
    /// Opens the UI tests' own store, emptied first: see DataStore.
    static let freshStore = ["--uitesting", "--uitesting-fresh"]

    static let largestText = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]

    var app: XCUIApplication!
    private var region = "en_US"
    private var language = "en"

    override func setUpWithError() throws {
        continueAfterFailure = false
        // The simulator keeps the orientation it was left in, and the launch
        // tests can leave it in landscape.
        XCUIDevice.shared.orientation = .portrait
    }

    /// Starts with an empty store.
    func launch(region: String = "en_US", language: String = "en", adding arguments: [String] = []) {
        self.region = region
        self.language = language
        start(Self.freshStore + arguments)
    }

    /// Ends the app at once and starts it again on the same store, so only
    /// what was really saved is still there.
    func relaunch(adding arguments: [String] = []) {
        app.terminate()
        start(["--uitesting"] + arguments)
    }

    private func start(_ arguments: [String]) {
        app = XCUIApplication()
        app.launchArguments = arguments + ["-AppleLocale", region, "-AppleLanguages", "(\(language))"]
        app.launch()
    }

    static let rentOfMarch2024 = """
        [{"id":"6F9619FF-8B86-4D01-B42D-00CF4FC964FF","name":"Rent","type":"Necessary",\
        "amount":900.5,"note":"","date":731289600}]
        """

    /// What version 1.2 left, with a budget of $1,200. Launch arguments, which
    /// UserDefaults reads like stored values.
    func oldData(_ expenses: String) -> [String] {
        let bytes = Data(expenses.utf8).map { String(format: "%02x", $0) }.joined()
        return ["-Items", "<\(bytes)>", "-necessaryBudget", "1200"]
    }

    func openNewExpense(named name: String) {
        app.navigationBars["iSpend"].buttons.element(boundBy: 0).tap()
        let nameField = app.textFields["Name"]
        XCTAssertTrue(nameField.waitForExistence(timeout: 5))
        nameField.tap()
        nameField.typeText(name)
    }

    func addExpense(named name: String, amount: String) {
        fillNewExpense(named: name, amount: amount)
        app.navigationBars["Expense Editor"].buttons["Done"].tap()
    }

    func fillNewExpense(named name: String, amount: String) {
        openNewExpense(named: name)
        let field = app.textFields["money-field"]
        field.tap()
        field.typeText(amount)
        XCTAssertEqual(field.value as? String, amount)
    }

    /// The row for the expense whose label holds `text`.
    func row(containing text: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
    }

    func expenseRow(named name: String) -> XCUIElement {
        let row = row(containing: name)
        // A row below the edge of the screen does not exist until it is scrolled to.
        for _ in 1...4 where !row.waitForExistence(timeout: 2) { app.swipeUp(velocity: .slow) }
        XCTAssertTrue(row.waitForExistence(timeout: 5), "No row for \(name)")
        return row
    }

    /// A menu's button, which says its name too.
    func button(showing choice: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label CONTAINS %@ OR value CONTAINS %@", choice, choice)).firstMatch
    }

    func budgetButton(showing amount: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label CONTAINS 'Budget' AND label CONTAINS %@", amount)).firstMatch
    }

    /// Types the necessary budget on the main screen.
    func setBudget(_ text: String) {
        budgetButton(showing: "$").tap()
        let field = app.textFields["money-field"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        // Typing before any tap fails unless the field has the focus already.
        // It is deleted at once: a tap on a lone digit can put the cursor before it.
        field.typeText("1" + XCUIKeyboardKey.delete.rawValue)
        replaceText(in: field, with: text)
        app.navigationBars["Edit Budget"].buttons["Save"].tap()
        XCTAssertTrue(field.waitForNonExistence(timeout: 5))
    }

    func openSettings(_ item: String) {
        app.navigationBars["iSpend"].buttons.element(boundBy: 1).tap()
        let button = app.buttons[item]
        XCTAssertTrue(app.navigationBars["Preferences and Settings"].waitForExistence(timeout: 5))
        // With large text it can be below the edge of the screen.
        for _ in 1...4 where !button.waitForExistence(timeout: 1) || !button.isHittable { app.swipeUp() }
        button.tap()
    }

    func discardChanges() {
        app.navigationBars.buttons["Cancel"].firstMatch.tap()
        let discard = app.buttons["Discard Changes"].firstMatch
        XCTAssertTrue(discard.waitForExistence(timeout: 5), "Cancel should ask first")
        discard.tap()
    }

    /// What is typed in `field`; an empty field reports its placeholder.
    func typedText(of field: XCUIElement) -> String {
        let value = field.value as? String ?? ""
        return value == field.placeholderValue ? "" : value
    }

    func replaceText(in field: XCUIElement, with text: String) {
        // The right edge puts the cursor after the last digit.
        field.coordinate(withNormalizedOffset: CGVector(dx: 0.98, dy: 0.5)).tap()
        let current = typedText(of: field)
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: current.count) + text)
    }

    /// Reads the clipboard in Data Management, up to the question of what to do with it.
    func importFromClipboard(button label: String = "Import from Clipboard", merge: String = "Merge") {
        let button = app.buttons[label]
        XCTAssertTrue(button.waitForExistence(timeout: 5))
        button.tap()
        // iOS may ask before the app can read the clipboard.
        let allow = XCUIApplication(bundleIdentifier: "com.apple.springboard").buttons["Allow Paste"]
        if !app.buttons[merge].waitForExistence(timeout: 3), allow.exists { allow.tap() }
        XCTAssertTrue(app.buttons[merge].waitForExistence(timeout: 5))
    }

    /// Reads the alert that starts with `text`. Another one may follow.
    func dismissError(starting text: String) {
        let alert = app.alerts["Error"]
        let message = alert.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", text)).firstMatch
        XCTAssertTrue(message.waitForExistence(timeout: 5), text)
        alert.buttons["OK"].tap()
        XCTAssertTrue(message.waitForNonExistence(timeout: 5), text)
    }

    func keepPicture(_ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
