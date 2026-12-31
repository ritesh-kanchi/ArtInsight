/*
See the License.txt file for this sample’s licensing information.
*/

import AVFoundation
import SwiftUI

/// The camera, its live feed, and the zoom, shared by the feed and the
/// camera's controls.
///
/// Observable, so a view redraws only for what it reads: each new frame
/// redraws the feed alone. It is also an `ObservableObject` only so that
/// `@StateObject` creates it once, lazily; it publishes nothing through
/// Combine.
@Observable
final class DataModel: ObservableObject {
    @ObservationIgnored let camera = Camera()
    
    var viewfinderImage: Image?
    
    /// Shown in place of the live feed when there is no camera (Xcode
    /// previews, and the simulator in debug builds launched with
    /// `-StubCameraFeed`). It stands for the camera's frame at its widest zoom.
    @ObservationIgnored let stubFeed: Image?
    
    /// A white flash over the feed as a photo is taken.
    var isFlashing = false
    
    /// The zoom people chose; see `zoom` and `setZoom(_:)`.
    private var wantedZoom: CGFloat = 1
    /// The capture frame's share of the screen; see `setScreenSize(_:)`.
    private var captureFill: CGFloat = 1
    
    init(stubFeed: Image? = DataModel.launchStubFeed) {
        self.stubFeed = stubFeed
        Task {
            await handleCameraPreviews()
        }
    }
    
    func handleCameraPreviews() async {
        let imageStream = camera.previewStream
            .map { $0.image }

        for await image in imageStream {
            Task { @MainActor in
                viewfinderImage = image
            }
        }
    }
}

// MARK: - Zoom and framing

/// Photos are 3:4 (portrait) with `AVCaptureSession.Preset.photo`. The
/// viewfinder marks out that capture frame, as wide as the screen and centred.
/// On a screen taller than 3:4 it holds the camera wider than the zoom people
/// chose, so real picture fills the screen above and below the frame, and the
/// photo is cropped back to the frame when it's taken.
extension DataModel {
    
    /// Debug builds launched with `-StubCameraFeed` (UI tests, screenshots on
    /// the simulator, which has no camera) show a sample artwork as the feed.
    static let launchStubFeed: Image? = {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-StubCameraFeed") {
            return Image(decorative: "preview-artwork")
        }
        #endif
        return nil
    }()
    
    var isStubFeed: Bool { stubFeed != nil }
    
    /// Zoom as people see it, inside the capture frame (1 = main camera, 0.5 = ultra wide).
    var zoom: CGFloat { wantedZoom }
    
    var zoomRange: ClosedRange<CGFloat> {
        // No camera (previews, simulator): pretend to have an ultra wide.
        isStubFeed ? 0.5...10 : camera.displayZoomRange
    }
    
    /// Sets the zoom people see in the capture frame, clamped to what the camera supports.
    func setZoom(_ value: CGFloat) {
        let range = zoomRange
        wantedZoom = min(max(value, range.lowerBound), range.upperBound)
        applyDeviceZoom()
    }
    
    /// Sizes the capture frame for a screen (the whole display, past the
    /// safe area): 3:4, as large as fits, centred.
    static func captureFrameSize(in screen: CGSize) -> CGSize {
        guard screen.width > 0, screen.height > 0 else { return .zero }
        let width = min(screen.width, screen.height * 3 / 4)
        return CGSize(width: width, height: width * 4 / 3)
    }
    
    /// Tells the model the size of the screen the feed fills.
    func setScreenSize(_ screen: CGSize) {
        let frame = Self.captureFrameSize(in: screen)
        guard frame != .zero else { return }
        // The share of the screen the capture frame fills, in its shorter
        // direction: 1 on a 3:4 screen, about 0.61 on a tall iPhone.
        let fill = min(frame.width / screen.width, frame.height / screen.height, 1)
        guard abs(fill - captureFill) > 0.001 else { return }
        captureFill = fill
        applyDeviceZoom()
    }
    
    /// The zoom the camera is set to: as wide as fills the screen while the
    /// capture frame still shows `zoom`, but never wider than the camera goes.
    ///
    /// At 0.5x on a tall iPhone the camera can't go wider, so the frame has
    /// black bars above and below. From a zoom at or past a telephoto's
    /// switch-over, the camera stays at least that long so it can change to
    /// the telephoto lens (sharper than a crop of the main camera), and the
    /// bars come back until the zoom is high enough to fill again.
    var deviceZoom: CGFloat {
        let range = zoomRange
        var target = wantedZoom * captureFill
        let telephotoSwitchOver = lensSwitchOverZooms
            .filter { $0 > 1.01 && $0 <= wantedZoom + 0.001 }
            .max()
        if let telephotoSwitchOver { target = max(target, telephotoSwitchOver) }
        return min(max(target, range.lowerBound), wantedZoom)
    }
    
    /// How much larger than the capture frame the camera's frame is drawn,
    /// so the capture frame shows exactly `zoom` (1 when the camera is at `zoom`).
    var frameScale: CGFloat { wantedZoom / deviceZoom }
    
    /// The stand-in feed has no lens: it is the frame at the widest zoom,
    /// magnified to look like the frame at `deviceZoom`.
    var stubFrameZoom: CGFloat {
        isStubFeed ? deviceZoom / zoomRange.lowerBound : 1
    }
    
    /// Takes a photo cropped to what the capture frame shows.
    func takePhoto() {
        camera.takePhoto(crop: deviceZoom / wantedZoom)
    }
    
    private var lensSwitchOverZooms: [CGFloat] {
        isStubFeed ? [] : camera.lensSwitchOverZooms
    }
    
    private func applyDeviceZoom() {
        guard !isStubFeed else { return }
        camera.setDisplayZoom(deviceZoom)
    }
}

fileprivate extension CIImage {
    var image: Image? {
        let ciContext = CIContext()
        guard let cgImage = ciContext.createCGImage(self, from: self.extent) else { return nil }
        return Image(decorative: cgImage, scale: 1, orientation: .up)
    }
}
