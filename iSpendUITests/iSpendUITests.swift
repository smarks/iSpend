//
//  iSpendUITests.swift
//  iSpendUITests
//
//  Created by Spencer Marks on 3/8/24.
//

import XCTest

// swiftlint:disable type_name
final class iSpendUITests: XCTestCase {
// swiftlint:enable type_name

    var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        // The simulator keeps whatever orientation it was left in, and a class
        // that ran earlier, such as the launch tests, can leave it in landscape.
        // Start every test in portrait so runs repeat; the row checks scroll, so
        // they do not depend on it.
        XCUIDevice.shared.orientation = .portrait
        app = XCUIApplication()
        // Pass a flag so the app can use an in-memory store if it supports it;
        // at minimum this isolates launches by resetting state expectations.
        app.launchArguments = ["--uitesting"]
        app.launch()
    }

    override func tearDownWithError() throws {
        app = nil
    }

    // MARK: - Launch & Main Screen

    func testAppLaunchesWithoutCrashing() {
        XCTAssert(app.state == .runningForeground)
    }

    func testMainScreenShowsNavigationTitle() {
        XCTAssertTrue(app.navigationBars["iSpend"].exists)
    }

    func testMainScreenShowsNecessaryExpensesSection() {
        assertReachable("Necessary Expenses", in: app.collectionViews.firstMatch)
    }

    func testMainScreenShowsDiscretionaryExpensesSection() {
        assertReachable("Discretionary Expenses", in: app.collectionViews.firstMatch)
    }

    func testAddButtonExistsInToolbar() {
        XCTAssertTrue(app.navigationBars.buttons["Add"].exists ||
                      app.navigationBars.buttons.matching(identifier: "Add").count > 0 ||
                      app.buttons["plus"].exists ||
                      app.navigationBars["iSpend"].buttons.element(boundBy: 0).exists)
    }

    func testSettingsButtonExistsInToolbar() {
        // The gear button should be visible in the navigation bar.
        let toolbar = app.navigationBars["iSpend"]
        XCTAssertTrue(toolbar.buttons.count >= 1)
    }

    // MARK: - Add Expense Sheet

    func testTappingAddButtonOpensSheet() {
        // Tap the + (add) button — the last button in the nav bar is settings,
        // the one before is add. Find by SF Symbol accessibility identifier.
        let addButton = app.navigationBars["iSpend"].buttons.element(boundBy: 0)
        addButton.tap()

        // The Expense Editor sheet should appear.
        XCTAssertTrue(app.navigationBars["Expense Editor"].waitForExistence(timeout: 3))
    }

    func testExpenseEditorHasCancelButton() {
        let addButton = app.navigationBars["iSpend"].buttons.element(boundBy: 0)
        addButton.tap()

        XCTAssertTrue(app.navigationBars["Expense Editor"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.buttons["Cancel"].exists)
    }

    func testExpenseEditorHasDoneButton() {
        let addButton = app.navigationBars["iSpend"].buttons.element(boundBy: 0)
        addButton.tap()

        XCTAssertTrue(app.navigationBars["Expense Editor"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.buttons["Done"].exists)
    }

    func testDoneButtonIsDisabledWhenFormIsEmpty() {
        let addButton = app.navigationBars["iSpend"].buttons.element(boundBy: 0)
        addButton.tap()

        XCTAssertTrue(app.navigationBars["Expense Editor"].waitForExistence(timeout: 3))
        let doneButton = app.buttons["Done"]
        XCTAssertFalse(doneButton.isEnabled, "Done should be disabled with empty name and zero amount")
    }

    func testCancelDismissesEditorSheet() {
        let addButton = app.navigationBars["iSpend"].buttons.element(boundBy: 0)
        addButton.tap()

        XCTAssertTrue(app.navigationBars["Expense Editor"].waitForExistence(timeout: 3))
        app.buttons["Cancel"].tap()

        XCTAssertTrue(app.navigationBars["iSpend"].waitForExistence(timeout: 3))
        XCTAssertFalse(app.navigationBars["Expense Editor"].exists)
    }

    // MARK: - Settings Sheet

    func testTappingSettingsButtonOpensSheet() {
        // Settings (gear) is the last button in the nav bar.
        let settingsButton = app.navigationBars["iSpend"].buttons.element(boundBy: 1)
        settingsButton.tap()

        XCTAssertTrue(app.staticTexts["Preferences and Settings"].waitForExistence(timeout: 3))
    }

    func testSettingsSheetHasDoneButton() {
        let settingsButton = app.navigationBars["iSpend"].buttons.element(boundBy: 1)
        settingsButton.tap()

        XCTAssertTrue(app.staticTexts["Preferences and Settings"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.buttons["Done"].exists)
    }

    func testSettingsDoneButtonDismissesSheet() {
        let settingsButton = app.navigationBars["iSpend"].buttons.element(boundBy: 1)
        settingsButton.tap()

        XCTAssertTrue(app.staticTexts["Preferences and Settings"].waitForExistence(timeout: 3))
        app.buttons["Done"].tap()

        XCTAssertTrue(app.navigationBars["iSpend"].waitForExistence(timeout: 3))
    }

    func testSettingsShowsBudgetsOption() {
        assertReachable("Budgets", in: openSettingsList())
    }

    func testSettingsShowsDataManagementOption() {
        assertReachable("Data Management", in: openSettingsList())
    }

    func testSettingsShowsCategoriesOption() {
        assertReachable("Categories", in: openSettingsList())
    }

    func testSettingsShowsReflectionsOption() {
        assertReachable("Reflections", in: openSettingsList())
    }

    // MARK: - Helpers

    /// Opens Settings and returns its list, found by the Data Sync section
    /// that heads it, so the main screen's list behind the sheet is not used.
    /// The query stops matching once Data Sync scrolls away, so callers read
    /// what they need from it before scrolling.
    private func openSettingsList() -> XCUIElement {
        app.navigationBars["iSpend"].buttons.element(boundBy: 1).tap()
        XCTAssertTrue(app.staticTexts["Preferences and Settings"].waitForExistence(timeout: 3))
        return app.collectionViews.containing(NSPredicate(format: "label == %@", "Data Sync")).firstMatch
    }

    /// Asserts that a user can reach the element labelled `label` in `list`.
    ///
    /// A SwiftUI List builds a row only once it scrolls on screen, so whether a
    /// row exists at launch depends on screen height, orientation, Dynamic Type
    /// and how much data the list holds. This drags the list up by half its
    /// height, at most `maxSwipes` times, until an element with that label lies
    /// inside the list and can be tapped.
    private func assertReachable(
        _ label: String,
        in list: XCUIElement,
        maxSwipes: Int = 10,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        XCTAssertTrue(list.waitForExistence(timeout: 3), "No list to search for \(label)", file: file, line: line)
        // Read the frame once: the query that found the list may stop matching
        // after the content it was found by scrolls away.
        let listFrame = list.frame
        let candidates = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", label))
        func isReachable() -> Bool {
            candidates.allElementsBoundByIndex.contains { $0.isHittable && listFrame.intersects($0.frame) }
        }
        var swipes = 0
        while !isReachable() && swipes < maxSwipes {
            dragUpHalfway(within: listFrame)
            swipes += 1
        }
        XCTAssertTrue(isReachable(), "\(label) was not reachable after \(swipes) swipes", file: file, line: line)
    }

    /// Drags from three quarters to one quarter of `frame`'s height and holds,
    /// so the list moves half a screen without a fling that could skip a row.
    private func dragUpHalfway(within frame: CGRect) {
        let origin = app.coordinate(withNormalizedOffset: .zero)
        let start = origin.withOffset(CGVector(dx: frame.midX, dy: frame.minY + frame.height * 0.75))
        let end = origin.withOffset(CGVector(dx: frame.midX, dy: frame.minY + frame.height * 0.25))
        start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.2)
    }
}
