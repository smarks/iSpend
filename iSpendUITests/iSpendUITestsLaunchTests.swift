//
//  iSpendUITestsLaunchTests.swift
//  iSpendUITests
//
//  Created by Spencer Marks on 3/8/24.
//

import XCTest
// swiftlint:disable type_name
final class iSpendUITestsLaunchTests: XCTestCase {

    override class var runsForEachTargetApplicationUIConfiguration: Bool {
        true
    }

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    override func tearDownWithError() throws {
        // Each UI configuration rotates the shared simulator; put it back in
        // portrait for the classes that run after this one.
        XCUIDevice.shared.orientation = .portrait
    }

    func testLaunch() throws {
        let app = XCUIApplication()
        app.launchArguments = ISpendUITestCase.freshStore
        app.launch()

        // Insert steps here to perform after app launch but before taking a screenshot,
        // such as logging into a test account or navigating somewhere in the app

        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = "Launch Screen"
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
