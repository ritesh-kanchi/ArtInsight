//
//  CaptureZoomTests.swift
//  Mixed-Ability-ArtworkTests
//
//  Verifies that the camera's quick-zoom stops and lens choices come from the lenses a phone
//  actually has, on a tall screen and on a 3:4 one.
//

import XCTest
@testable import Mixed_Ability_Artwork

final class CaptureZoomTests: XCTestCase {

    /// iPhone 18 Pro Max: the 3:4 capture frame fills about 61% of the screen's height.
    private let tallFill = CaptureZoom.captureFill(
        frame: DataModel.captureFrameSize(in: CGSize(width: 440, height: 956)),
        screen: CGSize(width: 440, height: 956))
    /// A 3:4 screen: the capture frame fills it.
    private let squareFill = CaptureZoom.captureFill(
        frame: DataModel.captureFrameSize(in: CGSize(width: 600, height: 800)),
        screen: CGSize(width: 600, height: 800))

    private let singleLens = Camera.Lenses(wide: 1...10)
    private let ultraWideAndMain = Camera.Lenses(wide: 0.5...5, main: 1...10)
    private func ultraWideMainAndTelephoto(_ telephoto: CGFloat) -> Camera.Lenses {
        Camera.Lenses(wide: 0.5...5, main: 1...10, telephotos: [telephoto])
    }

    private func assertPresets(_ lenses: Camera.Lenses, fill: CGFloat, _ expected: [CGFloat],
                               file: StaticString = #filePath, line: UInt = #line) {
        let presets = CaptureZoom(lenses: lenses, captureFill: fill).presets
        XCTAssertEqual(presets.count, expected.count, "\(presets)", file: file, line: line)
        for (preset, value) in zip(presets, expected) {
            XCTAssertEqual(preset, value, accuracy: 0.01, "\(presets)", file: file, line: line)
        }
    }

    /// iPhone Duo's outer display: a little taller than 3:4, so the capture
    /// frame covers it, running a little past its sides.
    private let duoScreen = CGSize(width: 466, height: 678)
    private var duoFill: CGFloat {
        CaptureZoom.captureFill(frame: DataModel.captureFrameSize(in: duoScreen), screen: duoScreen)
    }

    func testCaptureFrameCoversANearly3By4Screen() {
        let frame = DataModel.captureFrameSize(in: duoScreen)
        XCTAssertEqual(frame.height, duoScreen.height, accuracy: 0.001, "As tall as the screen")
        XCTAssertEqual(frame.width, duoScreen.height * 3 / 4, accuracy: 0.001, "A little past the sides")
        // The inner display too.
        let inner = CGSize(width: 669, height: 951)
        XCTAssertEqual(DataModel.captureFrameSize(in: inner).height, inner.height, accuracy: 0.001)
        // A tall iPhone still fits the frame to its width.
        XCTAssertEqual(DataModel.captureFrameSize(in: CGSize(width: 440, height: 956)).width, 440, accuracy: 0.001)
    }

    func testUltraWideAndMainOnANearly3By4Screen() {
        // No strips: each lens fills the screen at its own zoom.
        let lenses = Camera.Lenses(wide: 0.532...5, main: 1...10)
        XCTAssertEqual(duoFill, 1)
        assertPresets(lenses, fill: duoFill, [0.532, 1, 2])
        let zoom = CaptureZoom(lenses: lenses, captureFill: duoFill)
        XCTAssertTrue(zoom.wideFeedFillsScreen(at: 0.532), "The ultra wide's whole frame fills the screen")
        XCTAssertEqual(zoom.wideDeviceZoom(at: 0.532), 0.532, accuracy: 0.001)
        XCTAssertEqual(zoom.mainDeviceZoom(at: 1), 1, "The main camera's whole frame at 1x")
        XCTAssertEqual(zoom.wideDeviceZoom(at: 1), 1, accuracy: 0.001, "Nothing of the ultra wide shows around it")
        XCTAssertFalse(zoom.blursAroundFeed(at: 0.532))
        XCTAssertFalse(zoom.blursAroundFeed(at: 1))
    }

    func testFills() {
        XCTAssertEqual(tallFill, 0.614, accuracy: 0.001)
        XCTAssertEqual(squareFill, 1)
    }

    // MARK: One lens (iPhone Air, 16e, SE)

    func testSingleLensOnATallScreenReachesOneTimesWithABlurredFill() {
        assertPresets(singleLens, fill: tallFill, [1, 2])
        let zoom = CaptureZoom(lenses: singleLens, captureFill: tallFill)
        XCTAssertEqual(zoom.range.lowerBound, 1)
        XCTAssertEqual(zoom.wideDeviceZoom(at: 1), 1)
        XCTAssertFalse(zoom.wideFeedFillsScreen(at: 1), "No wider lens, so a blur fills the screen")
        XCTAssertTrue(zoom.blursAroundFeed(at: 1))
        // Far enough in, the camera fills the screen again.
        XCTAssertTrue(zoom.wideFeedFillsScreen(at: 2))
    }

    func testSingleLensOnA3By4Screen() {
        assertPresets(singleLens, fill: squareFill, [1, 2])
        XCTAssertTrue(CaptureZoom(lenses: singleLens, captureFill: squareFill).wideFeedFillsScreen(at: 1))
    }

    func testFrontCameraHasJustItsOwnRange() {
        assertPresets(Camera.Lenses(wide: 1...5), fill: tallFill, [1, 2])
    }

    // MARK: Ultra wide and main camera

    func testUltraWideAndMainOnATallScreen() {
        // .5, the ultra wide's own zoom, even though it fills a tall screen only from about .8.
        assertPresets(ultraWideAndMain, fill: tallFill, [0.5, 1, 2])
        let zoom = CaptureZoom(lenses: ultraWideAndMain, captureFill: tallFill)
        XCTAssertEqual(zoom.range.lowerBound, 0.5)
        XCTAssertTrue(zoom.showsMainFeed(at: 1))
        XCTAssertEqual(zoom.mainDeviceZoom(at: 1), 1, "1x photos come from the main camera")
        XCTAssertTrue(zoom.wideFeedFillsScreen(at: 1))
    }

    func testUltraWideAtPointFiveOnATallScreenIsTheWholeFrameWithBlackAround() {
        let zoom = CaptureZoom(lenses: ultraWideAndMain, captureFill: tallFill)
        // At .5 the photo is the ultra wide's whole frame (no crop)...
        XCTAssertEqual(zoom.wideDeviceZoom(at: 0.5), 0.5, accuracy: 0.001)
        // ...and the screen above and below it is black, not blurred.
        XCTAssertFalse(zoom.wideFeedFillsScreen(at: 0.5))
        XCTAssertFalse(zoom.blursAroundFeed(at: 0.5))
        XCTAssertFalse(zoom.blursAroundFeed(at: 0.7))
        // From about .81 (0.5 / 0.614) the ultra wide fills the screen again.
        XCTAssertFalse(zoom.wideFeedFillsScreen(at: 0.8))
        XCTAssertTrue(zoom.wideFeedFillsScreen(at: 0.82))
    }

    func testUltraWideAndMainOnA3By4Screen() {
        assertPresets(ultraWideAndMain, fill: squareFill, [0.5, 1, 2])
    }

    // MARK: Ultra wide, main camera and telephoto

    func testTelephotoAddsItsOwnStop() {
        assertPresets(ultraWideMainAndTelephoto(5), fill: tallFill, [0.5, 1, 2, 5])
        assertPresets(ultraWideMainAndTelephoto(5), fill: squareFill, [0.5, 1, 2, 5])
        assertPresets(ultraWideMainAndTelephoto(3), fill: tallFill, [0.5, 1, 2, 3])
        assertPresets(ultraWideMainAndTelephoto(4), fill: tallFill, [0.5, 1, 2, 4])
        // A telephoto below 3x stands in for the 2x crop.
        assertPresets(ultraWideMainAndTelephoto(2.5), fill: tallFill, [0.5, 1, 2.5])
    }

    func testTelephotoTakesThePhotoFromItsOwnZoom() {
        let zoom = CaptureZoom(lenses: ultraWideMainAndTelephoto(5), captureFill: tallFill)
        // Not a crop of the main camera held at 5 x 0.61.
        XCTAssertEqual(zoom.mainDeviceZoom(at: 5), 5)
        XCTAssertEqual(zoom.mainDeviceZoom(at: 4.9), 4.9 * tallFill, accuracy: 0.001)
        XCTAssertTrue(zoom.wideFeedFillsScreen(at: 5), "The ultra wide still fills around it")
    }

    // MARK: One virtual camera (no multi-camera session)

    func testMainAndTelephotoAsOneCamera() {
        // iPhone XS: the telephoto is the 2x.
        let lenses = Camera.Lenses(wide: 1...10, telephotos: [2])
        assertPresets(lenses, fill: tallFill, [1, 2])
        let zoom = CaptureZoom(lenses: lenses, captureFill: tallFill)
        XCTAssertEqual(zoom.wideDeviceZoom(at: 2), 2)
        XCTAssertFalse(zoom.wideFeedFillsScreen(at: 2))
        XCTAssertTrue(zoom.blursAroundFeed(at: 2), "Staying on the telephoto, so a blur fills the rest")
    }

    func testUltraWideMainAndTelephotoAsOneCamera() {
        let lenses = Camera.Lenses(wide: 0.5...10, telephotos: [3])
        assertPresets(lenses, fill: tallFill, [0.5, 1, 2, 3])
        let zoom = CaptureZoom(lenses: lenses, captureFill: tallFill)
        // Below 1x the ultra wide fills the screen; from 1x the camera stays
        // on the main lens and a blur fills the rest.
        XCTAssertTrue(zoom.wideFeedFillsScreen(at: 0.9))
        XCTAssertEqual(zoom.wideDeviceZoom(at: 1), 1)
        XCTAssertFalse(zoom.wideFeedFillsScreen(at: 1))
        XCTAssertTrue(zoom.blursAroundFeed(at: 1))
        XCTAssertEqual(zoom.wideDeviceZoom(at: 3), 3)
    }
}
