/*
See the License.txt file for this sample’s licensing information.
*/

import AVFoundation
import SwiftUI

/// The camera, its live feeds, and the zoom, shared by the feed and the
/// camera's controls.
///
/// Observable, so a view redraws only for what it reads: each new frame
/// redraws the feed alone. It is also an `ObservableObject` only so that
/// `@StateObject` creates it once, lazily; it publishes nothing through
/// Combine.
@Observable
final class DataModel: ObservableObject {
    @ObservationIgnored let camera = Camera()
    
    /// The feed that fills the screen (see `Camera.Feed.wide`).
    var wideImage: Image?
    /// The main camera's feed, while it runs alongside the ultra wide.
    var mainImage: Image?
    
    /// Shown in place of the live feed when there is no camera (Xcode
    /// previews, and the simulator in debug builds launched with
    /// `-StubCameraFeed`). It stands for the camera's frame at its widest zoom.
    @ObservationIgnored let stubFeed: Image?
    
    /// A white flash over the feed as a photo is taken.
    var isFlashing = false
    
    /// How far the controls' glyphs turn to face the way the phone is held,
    /// like the Camera app's: the layout itself stays portrait. Accumulated,
    /// so each turn takes the short way round.
    var controlRotation: Angle = .zero
    @ObservationIgnored private var orientationObserver: NSObjectProtocol?
    
    /// The zoom people chose, kept as chosen while the screen size or the
    /// cameras settle; see `zoom` and `setZoom(_:)`.
    private var wantedZoom: CGFloat = 1
    /// The phone's lenses and the shape of the screen; see `CaptureZoom`.
    private var optics: CaptureZoom
    
    init(stubFeed: Image? = DataModel.launchStubFeed) {
        self.stubFeed = stubFeed
        optics = CaptureZoom(lenses: stubFeed != nil ? DataModel.stubLenses : camera.lenses)
        guard stubFeed == nil else {
            // No camera to track how the phone is held (the simulator), so
            // the device orientation stands in, ignoring the phone lying flat.
            orientationObserver = NotificationCenter.default.addObserver(
                forName: UIDevice.orientationDidChangeNotification, object: nil, queue: .main) { [weak self] _ in
                    let degrees: Double? = switch UIDevice.current.orientation {
                    case .portrait: 0
                    case .landscapeLeft: 90
                    case .landscapeRight: -90
                    case .portraitUpsideDown: 180
                    default: nil
                    }
                    if let degrees { self?.turnControls(toDegrees: degrees) }
                }
            return
        }
        // A photo needs 90 degrees of rotation when the phone is upright.
        camera.captureRotationDidChange = { [weak self] angle in
            self?.turnControls(toDegrees: 90 - angle)
        }
        camera.lensesDidChange = { [weak self] in
            guard let self else { return }
            optics.lenses = camera.lenses
            applyDeviceZoom()
        }
        Task {
            await handleCameraPreviews()
        }
    }
    
    /// Turns the controls' glyphs the short way round to `degrees`, with a
    /// short spring, or at once with Reduce Motion.
    private func turnControls(toDegrees degrees: Double) {
        var delta = (degrees - controlRotation.degrees).truncatingRemainder(dividingBy: 360)
        if delta > 180 { delta -= 360 } else if delta <= -180 { delta += 360 }
        guard abs(delta) > 0.5 else { return }
        let animation: Animation? = UIAccessibility.isReduceMotionEnabled ? nil : .spring(duration: 0.35, bounce: 0.15)
        withAnimation(animation) {
            controlRotation = .degrees(controlRotation.degrees + delta)
        }
    }
    
    func handleCameraPreviews() async {
        for await frame in camera.previewStream {
            let feed = frame.feed
            let image = frame.image.image
            Task { @MainActor in
                switch feed {
                case .wide: wideImage = image
                case .main: mainImage = image
                }
            }
        }
    }
}

// MARK: - Zoom and framing

/// Photos are 3:4 (portrait): the capture frame, as wide as the screen and
/// centred (or, on a screen close to 3:4, as tall as it; see
/// `captureFrameSize(in:)`). The feed fills the whole screen, so on a tall
/// screen the camera is held wider than the zoom people chose where it can, the
/// screen shows more above and below than the photo holds, and the photo is
/// cropped back to the frame when it's taken. The maths is in `CaptureZoom`.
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
    
    /// The lenses the stand-in feed pretends to have: the ultra wide and the
    /// main camera, or with `-StubLenses single` one lens (a phone without an
    /// ultra wide) or with `-StubLenses triple` a 5x telephoto too.
    static var stubLenses: Camera.Lenses {
        #if DEBUG
        let arguments = ProcessInfo.processInfo.arguments
        if let index = arguments.firstIndex(of: "-StubLenses"), index + 1 < arguments.count {
            switch arguments[index + 1] {
            case "single": return Camera.Lenses(wide: 1...10)
            case "triple": return Camera.Lenses(wide: 0.5...5, main: 1...10, telephotos: [5])
            default: break
            }
        }
        #endif
        return Camera.Lenses(wide: 0.5...5, main: 1...10)
    }
    
    var isStubFeed: Bool { stubFeed != nil }
    
    /// Zoom as people see it, inside the capture frame (1 = main camera, 0.5 = ultra wide).
    var zoom: CGFloat { optics.clamped(wantedZoom) }
    
    var zoomRange: ClosedRange<CGFloat> { optics.range }
    
    /// Quick-zoom stops for the lenses the phone has; see `CaptureZoom.presets`.
    var zoomPresets: [CGFloat] { optics.presets }
    
    /// Sets the zoom people see in the capture frame, clamped to what the camera supports.
    func setZoom(_ value: CGFloat) {
        wantedZoom = optics.clamped(value)
        applyDeviceZoom()
    }
    
    /// Sizes the capture frame for a screen (the whole display, past the
    /// safe area): 3:4, centred. As large as fits, except on a screen close
    /// to 3:4 (iPhone Duo's, either display), where it covers the screen
    /// instead, running a little past its sides: fitted, it left strips
    /// too thin to show anything but a seam, and covering, each camera
    /// fills the screen at its own zoom (.5 and 1x included).
    static func captureFrameSize(in screen: CGSize) -> CGSize {
        guard screen.width > 0, screen.height > 0 else { return .zero }
        let fitWidth = min(screen.width, screen.height * 3 / 4)
        let coverWidth = max(screen.width, screen.height * 3 / 4)
        let width = fitWidth / coverWidth >= nearly3By4 ? coverWidth : fitWidth
        return CGSize(width: width, height: width * 4 / 3)
    }

    /// How much of the capture frame a screen can show, at least, for the
    /// frame to cover it: a screen within a tenth of 3:4. iPhone Duo's are
    /// within about 8% (outer) and 6% (inner); a tall iPhone's, 39%.
    private static let nearly3By4: CGFloat = 0.9
    
    /// Tells the model the size of the screen the feed fills.
    func setScreenSize(_ screen: CGSize) {
        let frame = Self.captureFrameSize(in: screen)
        guard frame != .zero else { return }
        let fill = CaptureZoom.captureFill(frame: frame, screen: screen)
        guard abs(fill - optics.captureFill) > 0.001 else { return }
        optics.captureFill = fill
        applyDeviceZoom()
    }
    
    /// The capture frame's share of the screen; see `CaptureZoom.captureFill`.
    var captureFill: CGFloat { optics.captureFill }
    
    /// From 1x, when the main camera runs alongside the ultra wide, the
    /// main camera's feed covers the capture frame and takes the photo.
    var showsMainFeed: Bool { optics.showsMainFeed(at: zoom) }
    
    var wideDeviceZoom: CGFloat { optics.wideDeviceZoom(at: zoom) }
    var mainDeviceZoom: CGFloat { optics.mainDeviceZoom(at: zoom) }
    
    /// How much larger than the capture frame each feed's frame is drawn,
    /// so the capture frame shows exactly `zoom`.
    var wideFrameScale: CGFloat { zoom / wideDeviceZoom }
    var mainFrameScale: CGFloat { zoom / mainDeviceZoom }
    
    /// Whether a blurred copy of the screen-filling feed fills the screen
    /// around it; elsewhere the screen is black. See `CaptureZoom.blursAroundFeed(at:)`.
    var blursAroundFeed: Bool { optics.blursAroundFeed(at: zoom) }
    
    /// The stand-in feed has no lens: it is the frame at the widest zoom,
    /// magnified to look like the frame at `deviceZoom`.
    func stubMagnification(atDeviceZoom deviceZoom: CGFloat) -> CGFloat {
        isStubFeed ? deviceZoom / optics.lenses.wide.lowerBound : 1
    }
    
    /// Takes a photo cropped to what the capture frame shows, from the main
    /// camera from 1x where it runs alongside the ultra wide.
    func takePhoto() {
        if showsMainFeed {
            camera.takePhoto(from: .main, crop: mainDeviceZoom / zoom)
        } else {
            camera.takePhoto(from: .wide, crop: wideDeviceZoom / zoom)
        }
    }
    
    private func applyDeviceZoom() {
        // A stale main camera frame would flash up when it next shows.
        if !showsMainFeed { mainImage = nil }
        guard !isStubFeed else { return }
        camera.setDisplayZooms(wide: wideDeviceZoom, main: showsMainFeed ? mainDeviceZoom : nil)
    }
}

/// The zoom maths for the 3:4 capture frame on a screen of any shape, from
/// the lenses the phone actually has. Apart from the camera, so it can be
/// tested.
///
/// Zooms are display zooms, as people see them in the capture frame: 1 is
/// the main camera, 0.5 the ultra wide, and 2 to 5 a telephoto. Each feed's
/// camera is held as wide as fills the screen while the capture frame shows
/// the chosen zoom, except that from 1x, or from a telephoto's own zoom, the
/// camera taking the photo stays on that lens rather than cropping a wider
/// one. Wherever that leaves the screen uncovered, a wider feed fills it:
/// the ultra wide's, running alongside, or a blurred copy of the same feed
/// when there's no wider lens to fill with. Below 1x the ultra wide is the
/// widest there is, so where it doesn't reach (from .5 to about .8 on a tall
/// iPhone) the screen is black.
struct CaptureZoom: Equatable {
    var lenses: Camera.Lenses
    /// The capture frame's share of the screen in its shorter direction: 1
    /// on a 3:4 screen (and iPhone Duo's, which it covers), about 0.61 on a
    /// tall iPhone.
    var captureFill: CGFloat = 1
    
    static func captureFill(frame: CGSize, screen: CGSize) -> CGFloat {
        min(frame.width / screen.width, frame.height / screen.height, 1)
    }
    
    /// From the widest lens's own zoom: .5 with an ultra wide, whatever the
    /// screen's shape, so the photo at .5 is the ultra wide's whole frame.
    /// On a tall iPhone the ultra wide fills the screen only from about .8;
    /// below that, the screen is black above and below its feed.
    var range: ClosedRange<CGFloat> {
        let widest = lenses.wide.lowerBound
        let upper = lenses.main?.upperBound ?? lenses.wide.upperBound
        return widest...max(widest, upper)
    }
    
    func clamped(_ zoom: CGFloat) -> CGFloat {
        min(max(zoom, range.lowerBound), range.upperBound)
    }
    
    /// Quick-zoom stops, like the Camera app's: the widest zoom, 1x, each
    /// telephoto's own zoom, and a 2x crop of the main camera unless a
    /// telephoto sits below 3x. A phone with one lens gets 1 and 2; a
    /// telephoto at 2x (iPhone XS) is the 2.
    var presets: [CGFloat] {
        let range = range
        let telephotos = lenses.telephotos.filter { range.contains($0) }
        var stops = [range.lowerBound, 1] + telephotos
        if !telephotos.contains(where: { $0 < 2.95 }) { stops.append(2) }
        var presets: [CGFloat] = []
        for stop in stops.sorted() where range.contains(stop) {
            if let last = presets.last, stop < last + 0.05 { continue }
            presets.append(stop)
        }
        return presets
    }
    
    /// With two cameras, the main camera's feed shows, and takes the
    /// photo, from 1x.
    func showsMainFeed(at zoom: CGFloat) -> Bool {
        guard let main = lenses.main else { return false }
        return zoom >= main.lowerBound - 0.001
    }
    
    /// The camera taking the photo at `zoom` is held no wider than this:
    /// the lens `zoom` is on (1x, or a telephoto from its own zoom), so it
    /// isn't a crop of a wider lens. Nil below 1x.
    private func lensZoom(at zoom: CGFloat) -> CGFloat? {
        ([1] + lenses.telephotos).filter { $0 <= zoom + 0.001 }.max()
    }
    
    /// The zoom of the camera whose feed fills the screen.
    func wideDeviceZoom(at zoom: CGFloat) -> CGFloat {
        var target = zoom * captureFill
        // With one camera, it also takes the photo.
        if lenses.main == nil, let lens = lensZoom(at: zoom) { target = max(target, lens) }
        return min(max(target, lenses.wide.lowerBound), lenses.wide.upperBound)
    }
    
    /// The zoom of the main camera, running alongside the ultra wide.
    func mainDeviceZoom(at zoom: CGFloat) -> CGFloat {
        guard let main = lenses.main else { return wideDeviceZoom(at: zoom) }
        var target = zoom * captureFill
        if let lens = lensZoom(at: zoom) { target = max(target, lens) }
        return min(max(target, main.lowerBound), main.upperBound)
    }
    
    /// Whether the screen-filling feed, drawn so the capture frame shows
    /// `zoom`, reaches the screen's edges. It doesn't when its camera can't
    /// zoom out far enough (no ultra wide) or stays on a lens.
    func wideFeedFillsScreen(at zoom: CGFloat) -> Bool {
        wideDeviceZoom(at: zoom) <= zoom * captureFill + 0.001
    }

    /// Whether a blurred copy of the screen-filling feed fills the screen
    /// around it: from 1x, when its camera stays on a lens on purpose (no
    /// ultra wide, or a telephoto from its own zoom). Below 1x the ultra
    /// wide is already as wide as the phone sees, so the screen beyond it
    /// is black: a blur there would suggest more picture than there is.
    func blursAroundFeed(at zoom: CGFloat) -> Bool {
        !wideFeedFillsScreen(at: zoom) && zoom >= 1 - 0.001
    }
}

/// One rendering context for every frame: creating one per frame is costly.
private let previewContext = CIContext()

fileprivate extension CIImage {
    var image: Image? {
        guard let cgImage = previewContext.createCGImage(self, from: self.extent) else { return nil }
        return Image(decorative: cgImage, scale: 1, orientation: .up)
    }
}
