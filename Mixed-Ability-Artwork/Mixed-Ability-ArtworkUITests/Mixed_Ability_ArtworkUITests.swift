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
        app.launchArguments += ["-StubCameraFeed", "-hasSeenWelcome", "YES"]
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

    /// Long-presses a Library artwork, checks its menu, and backs out of Delete without deleting.
    /// Needs at least one saved artwork in the simulator (see RecordingFlowUITests for seeding).
    func testLibraryArtworkContextMenu() throws {
        try checkLibraryContextMenu(layout: "list")
    }

    func testLibraryArtworkContextMenuGrid() throws {
        try checkLibraryContextMenu(layout: "grid")
    }

    /// Swipes a list row to Delete and backs out at the confirmation.
    func testLibrarySwipeToDelete() throws {
        let (app, artwork) = try openLibrary(layout: "list")
        let count = artworkCount(app)

        artwork.swipeLeft()
        // A long swipe runs the action at once; a short one shows the Delete button.
        let message = app.staticTexts[Self.deleteMessage]
        if !message.waitForExistence(timeout: 2) {
            app.buttons["Delete"].firstMatch.tap()
        }
        XCTAssertTrue(message.waitForExistence(timeout: 5))
        attachScreenshot(app, named: "Swipe delete confirmation")
        dismissConfirmation(app)
        XCTAssertEqual(artworkCount(app), count, "Backing out of the confirmation must not delete")
    }

    private static let deleteMessage = "The picture, its descriptions, and any recording will be deleted."

    private func checkLibraryContextMenu(layout: String) throws {
        let (app, artwork) = try openLibrary(layout: layout)
        let count = artworkCount(app)

        artwork.press(forDuration: 1.2)
        for item in ["Share", "Copy Description", "Save to Photos", "Delete Artwork"] {
            XCTAssertTrue(app.buttons[item].waitForExistence(timeout: 5), "Missing menu item \(item)")
        }
        attachScreenshot(app, named: "Library context menu, \(layout)")

        app.buttons["Copy Description"].tap()
        for item in ["Descriptive Description", "Creative Description"] {
            XCTAssertTrue(app.buttons[item].waitForExistence(timeout: 5), "Missing copy item \(item)")
        }
        attachScreenshot(app, named: "Copy submenu, \(layout)")
        app.buttons["Descriptive Description"].tap()

        artwork.press(forDuration: 1.2)
        app.buttons["Delete Artwork"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts[Self.deleteMessage].waitForExistence(timeout: 5))
        attachScreenshot(app, named: "Delete confirmation, \(layout)")
        dismissConfirmation(app)
        XCTAssertEqual(artworkCount(app), count, "Backing out of the confirmation must not delete")
    }

    private func openLibrary(layout: String) throws -> (XCUIApplication, XCUIElement) {
        let app = XCUIApplication()
        app.launchArguments += ["-StubCameraFeed", "-hasSeenWelcome", "YES", "-libraryLayout", layout]
        app.launch()

        app.buttons["Artwork Library"].firstMatch.tap()
        let artwork = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Open ' AND label ENDSWITH ' Artwork'")).firstMatch
        guard artwork.waitForExistence(timeout: 10) else {
            throw XCTSkip("Seed an artwork in the simulator's Library first.")
        }
        return (app, artwork)
    }

    /// The Library's "N artworks" subtitle.
    private func artworkCount(_ app: XCUIApplication) -> String {
        app.staticTexts.matching(NSPredicate(format: "label MATCHES '^[0-9]+ artworks?$'")).firstMatch.label
    }

    /// Closes the delete confirmation without deleting: Cancel when it's a sheet, otherwise
    /// a tap in the empty space beside the Library title, well away from the popover's Delete
    /// button. (The status bar doesn't pass taps to the app.)
    private func dismissConfirmation(_ app: XCUIApplication) {
        let cancel = app.buttons["Cancel"].firstMatch
        if cancel.exists {
            cancel.tap()
        } else {
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.17)).tap()
        }
        XCTAssertTrue(app.staticTexts[Self.deleteMessage].waitForNonExistence(timeout: 5))
    }

    private func attachScreenshot(_ app: XCUIApplication, named name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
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
