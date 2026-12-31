//
//  Mixed_Ability_ArtworkUITests.swift
//  Mixed-Ability-ArtworkUITests
//
//  Created by Melanie Kneitmix on 5/3/24.
//

import XCTest

final class Mixed_Ability_ArtworkUITests: XCTestCase {

    override func setUpWithError() throws {
        // Put setup code here. This method is called before the invocation of each test method in the class.

        // In UI tests it is usually best to stop immediately when a failure occurs.
        continueAfterFailure = false

        // In UI tests it’s important to set the initial state - such as interface orientation - required for your tests before they run. The setUp method is a good place to do this.
    }

    override func tearDownWithError() throws {
        // Put teardown code here. This method is called after the invocation of each test method in the class.
    }

    func testExample() throws {
        // UI tests must launch the application that they test.
        let app = XCUIApplication()
        app.launch()

        // Use XCTAssert and related functions to verify your tests produce the correct results.
    }

    /// Audits the camera screen (the default tab) with the stand-in feed.
    /// Each issue is reported as its own failure, so the log lists them all.
    func testCameraScreenAccessibilityAudit() throws {
        continueAfterFailure = true
        let app = XCUIApplication()
        app.launchArguments += ["-StubCameraFeed"]
        app.launch()
        XCTAssertTrue(app.buttons["Take Picture"].waitForExistence(timeout: 10))

        // The accessibility tree in its order, to compare reading order.
        let tree = XCTAttachment(string: app.debugDescription)
        tree.name = "Camera accessibility tree"
        tree.lifetime = .keepAlways
        add(tree)

        try app.performAccessibilityAudit { issue in
            let element = issue.element.map { "\($0.elementType.rawValue) '\($0.label)' id '\($0.identifier)' \($0.frame)" } ?? "(no element)"
            XCTFail("Audit issue [\(issue.auditType.rawValue)] on \(element): \(issue.compactDescription)")
            return true
        }
    }

    func testLaunchPerformance() throws {
        if #available(macOS 10.15, iOS 13.0, tvOS 13.0, watchOS 7.0, *) {
            // This measures how long it takes to launch your application.
            measure(metrics: [XCTApplicationLaunchMetric()]) {
                XCUIApplication().launch()
            }
        }
    }
}
