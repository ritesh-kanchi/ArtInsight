//
//  RecordingFlowUITests.swift
//  Mixed-Ability-ArtworkUITests
//
//  Walks the artwork sheet's Recording tab through each recording state,
//  saving a screenshot and running an accessibility audit at each one.
//
//  Needs a saved artwork in the simulator, since the test can't take a photo:
//  put `artwork.json` and `image.jpg` in the app container's
//  `Documents/Mixed-Ability-Artwork/Descriptions/<id>/` (see ArtworkStorage.swift)
//  and pass its title in `TEST_RUNNER_RECORDING_ARTWORK`. Set
//  `TEST_RUNNER_RECORDING_SHOTS` to a folder to also write the screenshots there.
//  Grant the microphone and speech recognition first
//  (`xcrun simctl privacy <device> grant all edu.uw.chheda.ArtInsight`), and
//  turn off parallel testing so the run uses the seeded simulator, not a clone.
//

import XCTest

final class RecordingFlowUITests: XCTestCase {

    private var app: XCUIApplication!
    private var shotsFolder: URL?

    override func setUpWithError() throws {
        continueAfterFailure = false
        let env = ProcessInfo.processInfo.environment
        guard let artwork = env["RECORDING_ARTWORK"], !artwork.isEmpty else {
            throw XCTSkip("Set TEST_RUNNER_RECORDING_ARTWORK to the title of a seeded artwork.")
        }
        shotsFolder = env["RECORDING_SHOTS"].map { URL(fileURLWithPath: $0) }

        // In case permissions weren't granted up front, accept their prompts.
        addUIInterruptionMonitor(withDescription: "Permissions") { [unowned self] alert in
            guard self.autoAllow else { return false }
            for title in ["Allow", "OK", "Allow While Using App"] where alert.buttons[title].firstMatch.exists {
                alert.buttons[title].firstMatch.tap()
                return true
            }
            return false
        }

        self.artwork = artwork
    }

    private var artwork = ""
    /// Off in the permissions test, which answers the prompts itself.
    private var autoAllow = true

    /// Launches the app and opens the seeded artwork's sheet.
    private func openArtwork(extraArguments: [String] = []) {
        app = XCUIApplication()
        app.launchArguments += ["-StubCameraFeed", "-hasSeenWelcome", "YES"] + extraArguments
        app.launch()

        app.buttons["Artwork Library"].firstMatch.tap()
        sleep(2)
        if !app.buttons["Open \(artwork) Artwork"].firstMatch.exists {
            // The paging view sometimes leaves the Library blank until it's scrolled.
            app.swipeRight()
            sleep(1)
            app.swipeDown()
        }
        let open = app.buttons["Open \(artwork) Artwork"].firstMatch
        XCTAssertTrue(open.waitForExistence(timeout: 10))
        open.tap()
        XCTAssertTrue(app.buttons["Recording"].firstMatch.waitForExistence(timeout: 10))
        acceptSystemAlerts()
    }

    func testRecordingStates() throws {
        openArtwork()
        shot("01-descriptions")
        audit("descriptions")

        app.buttons["Recording"].firstMatch.tap()
        sleep(1)
        acceptSystemAlerts()
        shot("02-recording-initial")
        audit("recording-initial")

        let record = button("Start Recording")
        if !record.waitForExistence(timeout: 5) { print("TREE\n" + app.debugDescription) }
        XCTAssertTrue(record.exists)
        record.tap()
        // Permissions are asked for here, on the first Record, if not granted yet.
        acceptSystemAlerts()
        sleep(1)
        shot("03-recording-countdown")

        let stop = button("Stop Recording")
        XCTAssertTrue(stop.waitForExistence(timeout: 12))
        sleep(2)
        shot("04-recording-active")
        audit("recording-active")
        // Long enough that playback is still going after the playing-state audit.
        sleep(4)
        stop.tap()
        sleep(1)
        shot("05-recording-saved")
        audit("recording-saved")

        let play = button("Play", "Play recording")
        XCTAssertTrue(play.waitForExistence(timeout: 5))
        play.tap()
        sleep(1)
        shot("06-recording-playing")
        audit("recording-playing")

        let pause = button("Pause", "Stop playback")
        if pause.exists && pause.isHittable { pause.tap() }
        sleep(1)

        let transcript = app.descendants(matching: .any).matching(NSPredicate(format: "(elementType == %d OR elementType == %d OR elementType == %d) AND (label BEGINSWITH 'Transcript' OR label BEGINSWITH 'Show')", XCUIElement.ElementType.button.rawValue, XCUIElement.ElementType.switch.rawValue, XCUIElement.ElementType.disclosureTriangle.rawValue)).firstMatch
        if transcript.exists {
            transcript.tap()
            sleep(1)
            shot("07-recording-transcript")
        }

        app.buttons["Descriptions"].firstMatch.tap()
        sleep(1)
        app.buttons["Recording"].firstMatch.tap()
        sleep(1)
        shot("08-recording-back")

        let delete = button("Delete Recording", "Re-record voice recording")
        XCTAssertTrue(delete.waitForExistence(timeout: 5))
        delete.tap()
        sleep(1)
        let confirm = app.buttons.matching(NSPredicate(format: "label == 'Delete'")).firstMatch
        if confirm.waitForExistence(timeout: 2) {
            shot("09-delete-confirm")
            confirm.tap()
            sleep(1)
        }
        shot("10-recording-deleted")
        XCTAssertTrue(button("Start Recording").waitForExistence(timeout: 5))
    }

    /// The recorder and the player at the largest accessibility text size.
    func testRecordingStatesLargeText() throws {
        openArtwork(extraArguments: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
        app.buttons["Recording"].firstMatch.tap()
        sleep(1)
        shot("L1-recording-initial")
        audit("large-initial")
        button("Start Recording").tap()
        acceptSystemAlerts()
        let stop = button("Stop Recording")
        XCTAssertTrue(stop.waitForExistence(timeout: 12))
        sleep(2)
        shot("L2-recording-active")
        stop.tap()
        sleep(1)
        let player = button("Play")
        if !player.isHittable { app.swipeUp() }
        shot("L3-recording-saved")
        audit("large-saved")
        app.swipeUp()
        sleep(1)
        shot("L4-recording-saved-scrolled")
        let delete = button("Delete Recording")
        if delete.exists {
            delete.tap()
            let confirm = app.buttons.matching(NSPredicate(format: "label == 'Delete'")).firstMatch
            if confirm.waitForExistence(timeout: 2) { confirm.tap() }
        }
    }

    /// Opening an artwork must not ask for anything; the first Record asks for
    /// the microphone and speech recognition. Run after resetting permissions
    /// (`xcrun simctl privacy <device> reset all edu.uw.chheda.ArtInsight`).
    /// Denies speech recognition and checks the recording still saves.
    func testPermissionsAskedOnFirstRecord() throws {
        autoAllow = false
        app = XCUIApplication()
        app.launchArguments += ["-StubCameraFeed", "-hasSeenWelcome", "YES"]
        app.launch()
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        // The camera may ask at launch; that's not what this test is about.
        if springboard.alerts.firstMatch.waitForExistence(timeout: 3) {
            springboard.alerts.firstMatch.buttons["Allow"].firstMatch.tap()
        }

        app.buttons["Artwork Library"].firstMatch.tap()
        sleep(2)
        if !app.buttons["Open \(artwork) Artwork"].firstMatch.exists {
            app.swipeRight()
            sleep(1)
            app.swipeDown()
        }
        app.buttons["Open \(artwork) Artwork"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Recording"].firstMatch.waitForExistence(timeout: 10))
        app.buttons["Recording"].firstMatch.tap()
        sleep(2)
        XCTAssertFalse(springboard.alerts.firstMatch.exists, "Opening an artwork asked for a permission")
        shot("P1-no-prompt-on-open")

        button("Start Recording").tap()
        // Microphone first, then speech recognition.
        let micAlert = springboard.alerts.firstMatch
        XCTAssertTrue(micAlert.waitForExistence(timeout: 5), "Record didn't ask for the microphone")
        shot("P2-microphone-prompt")
        micAlert.buttons["Allow"].firstMatch.tap()
        let speechAlert = springboard.alerts.firstMatch
        XCTAssertTrue(speechAlert.waitForExistence(timeout: 10), "Record didn't ask for speech recognition")
        shot("P3-speech-prompt")
        speechAlert.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Don'")).firstMatch.tap()

        let message = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Speech recognition is off'")).firstMatch
        XCTAssertTrue(message.waitForExistence(timeout: 5))
        let stop = button("Stop Recording")
        XCTAssertTrue(stop.waitForExistence(timeout: 15))
        sleep(2)
        shot("P4-recording-speech-off")
        stop.tap()
        XCTAssertTrue(button("Play").waitForExistence(timeout: 5), "The recording didn't save")
        sleep(1)
        shot("P5-saved-speech-off")
        audit("speech-off-saved")

        button("Delete Recording").tap()
        let confirm = app.buttons.matching(NSPredicate(format: "label == 'Delete'")).firstMatch
        if confirm.waitForExistence(timeout: 2) { confirm.tap() }
    }

    /// Switches tabs back and forth so a screen recording can catch the transition.
    func testTabSwitch() throws {
        openArtwork()
        for _ in 0..<3 {
            sleep(1)
            app.buttons["Recording"].firstMatch.tap()
            acceptSystemAlerts()
            sleep(2)
            app.buttons["Descriptions"].firstMatch.tap()
        }
        sleep(1)
    }

    // MARK: - Helpers

    private func button(_ labels: String...) -> XCUIElement {
        let matches = labels.map { NSPredicate(format: "label ==[c] %@", $0) }
        return app.buttons.matching(NSCompoundPredicate(orPredicateWithSubpredicates: matches)).firstMatch
    }

    private func acceptSystemAlerts() {
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        for _ in 0..<2 {
            let alert = springboard.alerts.firstMatch
            guard alert.waitForExistence(timeout: 1) else { return }
            for title in ["Allow", "OK"] where alert.buttons[title].firstMatch.exists {
                alert.buttons[title].firstMatch.tap()
                break
            }
        }
    }

    private func shot(_ name: String) {
        let screenshot = XCUIScreen.main.screenshot()
        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
        if let folder = shotsFolder {
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try? screenshot.pngRepresentation.write(to: folder.appendingPathComponent("\(name).png"))
        }
    }

    private func audit(_ state: String) {
        do {
            try app.performAccessibilityAudit { issue in
                let element = issue.element.map { "\($0.elementType.rawValue) '\($0.label)' \($0.frame)" } ?? "no element"
                print("AUDIT [\(state)] \(issue.auditType): \(issue.compactDescription) — \(element)")
                return true
            }
        } catch {
            print("AUDIT [\(state)] failed to run: \(error)")
        }
    }
}
