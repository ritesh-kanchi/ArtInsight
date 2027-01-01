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
    
    /// How far the controls' glyphs turn to face the way the phone is held,
    /// like the Camera app's, where the interface doesn't turn with it.
    /// Accumulated, so each turn takes the short way round.
    var controlRotation: Angle = .zero
    @ObservationIgnored private var orientationObserver: NSObjectProtocol?
    
    /// How far the live feed's frames turn to be upright in the interface:
    /// none while it's portrait, a quarter turn when it turns to landscape
    /// (iPhone Duo's inner display), when the feed is landscape on screen.
    var feedRotation: Angle = .zero
    
    /// Whether the feed is landscape on screen, so the 3:4 capture frame
    /// shows a portrait part of it (see `feedRotation`).
    var isFeedSideways: Bool { abs(abs(feedRotation.degrees) - 90) < 1 }

    /// The layout the feed was last drawn in; the photo is cropped to its
    /// capture frame's shape. Read only when a photo is taken.
    @ObservationIgnored private(set) var layout: CameraLayout = .portrait
    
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
            // The stand-in feed is already upright, whichever way the
            // interface is turned.
            orientationObserver = NotificationCenter.default.addObserver(
                forName: UIDevice.orientationDidChangeNotification, object: nil, queue: .main) { [weak self] _ in
                    let degrees: Double? = switch UIDevice.current.orientation {
                    case .portrait: 0
                    case .landscapeLeft: 90
                    case .landscapeRight: -90
                    case .portraitUpsideDown: 180
                    default: nil
                    }
                    guard let degrees else { return }
                    let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene
                    let interface: Double = switch scene?.effectiveGeometry.interfaceOrientation {
                    case .landscapeRight: 90
                    case .landscapeLeft: -90
                    case .portraitUpsideDown: 180
                    default: 0
                    }
                    self?.turnControls(toDegrees: degrees - interface)
                }
            return
        }
        // A photo needs 90 degrees of rotation when the phone is upright,
        // and the feed 90 while the interface is portrait: the difference is
        // how far the phone is turned from the interface.
        camera.rotationDidChange = { [weak self] capture, preview in
            guard let self else { return }
            turnControls(toDegrees: preview - capture)
            let feed = Angle.degrees(preview - Camera.previewRotation)
            if feed != feedRotation {
                feedRotation = feed
                // The frame shows a different part of the feed: settle the zoom.
                applyDeviceZoom()
            }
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
    
    /// Set at the shutter, until the picture is put away: the feed holds
    /// the frame the photo was taken from, and stands in for the photo
    /// while it's described, so nothing replaces the viewfinder.
    var isFeedFrozen = false
    /// The scanning light over the frozen feed's capture frame, while the
    /// photo is described.
    var isScanningFeed = false
    
    /// Runs the feed again after a capture, and stops its scanning light.
    /// The controls come back and the frozen frame gives way to the live
    /// feed with the same soft fade they went with.
    func unfreezeFeed() {
        withAnimation(Self.freezeAnimation) {
            isFeedFrozen = false
            isScanningFeed = false
        }
    }
    
    /// How the camera's controls fade as the feed freezes and runs again.
    static let freezeAnimation = Animation.smooth(duration: 0.45)
    
    func handleCameraPreviews() async {
        for await frame in camera.previewStream {
            let feed = frame.feed
            let image = frame.image.image
            Task { @MainActor in
                // Frames already on their way when the feed froze are dropped.
                guard !isFeedFrozen else { return }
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
    
    /// Where the capture frame is on the whole display (`screen`, past the
    /// safe area, which is `safeArea` in from its edges), for `layout`:
    ///
    /// - `.portrait`: 3:4, centred (see `captureFrameSize(in:)`).
    /// - `.sideBySide`: 3:4, as tall as the screen and centred too, unless
    ///   that leaves the controls' column too little room on its right,
    ///   when it moves left as far as it must.
    /// - `.letterbox`: 4:3, as wide as the screen, centred, unless that
    ///   leaves the controls too little room below, when it moves up.
    /// - `.landscapeFill`: 4:3, covering the screen, centred.
    static func captureFrame(in screen: CGSize, safeArea: EdgeInsets, layout: CameraLayout) -> CGRect {
        guard screen.width > 0, screen.height > 0 else { return .zero }
        switch layout {
        case .portrait:
            let size = captureFrameSize(in: screen)
            return CGRect(origin: CGPoint(x: (screen.width - size.width) / 2, y: (screen.height - size.height) / 2),
                          size: size)
        case .sideBySide:
            let width = min(screen.height * 3 / 4, screen.width - safeArea.leading - safeArea.trailing - sideBySideControlsWidth)
            let height = width * 4 / 3
            let centred = (screen.width - width) / 2
            let leftmostForControls = screen.width - safeArea.trailing - sideBySideControlsWidth - width
            return CGRect(x: max(safeArea.leading, min(centred, leftmostForControls)), y: (screen.height - height) / 2,
                          width: width, height: height)
        case .letterbox:
            let width = screen.width
            let height = width * 3 / 4
            let centred = (screen.height - height) / 2
            let highestForControls = screen.height - safeArea.bottom - letterboxControlsHeight - height
            return CGRect(x: 0, y: max(safeArea.top, min(centred, highestForControls)), width: width, height: height)
        case .landscapeFill:
            let width = max(screen.width, screen.height * 4 / 3)
            let height = width * 3 / 4
            return CGRect(x: (screen.width - width) / 2, y: (screen.height - height) / 2, width: width, height: height)
        }
    }

    /// The room the controls take beside the capture frame, side by side:
    /// the upright zoom and the gap before it, then the shutter's column
    /// with a margin either side.
    static let sideBySideControlsWidth: CGFloat =
        CameraView.zoomControlGap + CameraView.zoomControlWidth + 116

    /// The room the controls take below the capture frame, letterboxed:
    /// the zoom, the capture row, and a margin.
    static let letterboxControlsHeight: CGFloat = 46 + 20 + 84 + 18

    /// Tells the model the size of the screen the feed fills, and its layout.
    func setScreenSize(_ screen: CGSize, layout: CameraLayout) {
        self.layout = layout
        let frame = Self.captureFrameSize(in: screen)
        guard frame != .zero else { return }
        // Outside portrait, the capture frame shows the feed alone (the
        // black around it) or covers the screen: nothing around it for
        // the camera to fill by being held wider.
        let fill = layout == .portrait ? CaptureZoom.captureFill(frame: frame, screen: screen) : 1
        guard abs(fill - optics.captureFill) > 0.001 else { return }
        optics.captureFill = fill
        applyDeviceZoom()
    }

    /// Whether the phone is held a quarter turn from the interface (an
    /// iPhone, its interface kept portrait, held sideways), so its photos
    /// come out the other way round from the capture frame.
    private var isTurnedFromInterface: Bool {
        let degrees = abs(controlRotation.degrees.truncatingRemainder(dividingBy: 180))
        return abs(degrees - 90) < 1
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
    
    /// The layer the feed is drawn in, for the camera to tell how the
    /// interface is turned (see `feedRotation`).
    func setPreviewLayer(_ layer: CALayer) {
        camera.setPreviewLayer(layer)
    }
    
    /// Takes a photo cropped to what the capture frame shows, from the main
    /// camera from 1x where it runs alongside the ultra wide.
    func takePhoto() {
        // One photo at a time: the feed is frozen on the last one.
        guard !isFeedFrozen else { return }
        // At the press, not when the photo arrives a moment later: the
        // controls start fading now, and the stage's status follows once
        // the photo is in, so the change is spread out rather than sudden.
        withAnimation(Self.freezeAnimation) { isFeedFrozen = true }
        if isStubFeed {
            // No camera to take it (the simulator): the stand-in artwork
            // arrives as the photo, about as late as a real one.
            Task { @MainActor [camera] in
                try? await Task.sleep(for: .milliseconds(400))
                camera.didCapturePhoto?(UIImage(named: "preview-artwork"))
            }
            return
        }
        // Cropped to the capture frame's shape, as the world sees it. In
        // portrait the photo is already 3:4 (or, the phone held sideways,
        // 4:3 like the Camera app's), so it keeps its shape.
        var aspect: CGFloat?
        if layout != .portrait {
            aspect = isTurnedFromInterface ? 1 / layout.frameAspect : layout.frameAspect
        }
        if showsMainFeed {
            camera.takePhoto(from: .main, crop: mainDeviceZoom / zoom, aspect: aspect)
        } else {
            camera.takePhoto(from: .wide, crop: wideDeviceZoom / zoom, aspect: aspect)
        }
    }
    
    private func applyDeviceZoom() {
        // A stale main camera frame would flash up when it next shows.
        if !showsMainFeed { mainImage = nil }
        guard !isStubFeed else { return }
        camera.setDisplayZooms(wide: wideDeviceZoom, main: showsMainFeed ? mainDeviceZoom : nil)
    }
}

/// How the camera lays out for the shape of the screen and its size class,
/// which tells iPhone Duo's displays apart: the outer one is compact
/// across either way up, the inner one regular.
enum CameraLayout: Equatable {
    /// A 3:4 capture frame filling a tall screen, the controls below (an
    /// iPhone, and iPhone Duo's outer display upright).
    case portrait
    /// A 4:3 capture frame as wide as the screen, black above and below,
    /// the controls below (iPhone Duo's inner display upright).
    case letterbox
    /// A 3:4 capture frame as tall as the screen, black either side, the
    /// controls in a column on its right (iPhone Duo's inner display
    /// sideways).
    case sideBySide
    /// A 4:3 capture frame covering the screen, the controls in a column
    /// over its right (iPhone Duo's outer display sideways).
    case landscapeFill

    init(screen: CGSize, horizontalSizeClass: UserInterfaceSizeClass?) {
        let isRegular = horizontalSizeClass == .regular
        if screen.width > screen.height {
            self = isRegular ? .sideBySide : .landscapeFill
        } else {
            self = isRegular ? .letterbox : .portrait
        }
    }

    /// The capture frame's width over its height.
    var frameAspect: CGFloat {
        switch self {
        case .portrait, .sideBySide: 3 / 4
        case .letterbox, .landscapeFill: 4 / 3
        }
    }

    /// Whether the controls stand in a column on the right, Settings and
    /// Import among them, rather than in a row below.
    var hasControlColumn: Bool { self == .sideBySide || self == .landscapeFill }

    /// Whether the screen around the capture frame is black, so the feed
    /// shows exactly the photo.
    var clipsFeed: Bool { self == .sideBySide || self == .letterbox }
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
