/*
See the License.txt file for this sample’s licensing information.
*/

import SwiftUI
import UIKit

/// The live feed, edge to edge on the whole display (under the status bar,
/// the home indicator, and iPhone Duo's rail), like the Camera app.
///
/// The photo is the 3:4 capture frame: as wide as the screen, centred (on
/// iPhone Duo, whose screens are close to 3:4, as tall as the screen, so it
/// runs a little past the sides and every lens fills the screen). Each
/// camera's frame is drawn so that the capture frame shows exactly the zoom
/// people chose, and from about .8 the feed fills the screen, so on a tall
/// iPhone the screen shows a little more above and below than the photo
/// holds. From 1x, where the phone can run two cameras, the main camera's
/// feed (which takes the photo) is drawn over the ultra wide's, which fills
/// the rest of the screen. With no wider lens to fill with (a phone without
/// an ultra wide, or one camera on a telephoto), a heavily blurred copy of
/// the feed fills the screen around it instead, so nothing outside the
/// photo looks sharp. Below about .8 the ultra wide, the widest lens, can't
/// fill a tall screen, and the screen beyond it is black: at .5 the capture
/// frame holds the ultra wide's whole frame.
///
/// On iPhone Duo the frame takes the display's shape (see `CameraLayout`):
/// on the inner display sideways, a 3:4 frame as tall as the screen, black
/// either side, with the camera's controls on the right; upright, a 4:3
/// frame as wide as the screen, black above and below; on the outer display
/// sideways, a 4:3 frame covering the screen. Letterboxed, the frame shows
/// exactly the photo.
///
/// From the shutter until the photo is put away, the feed holds the frame
/// the photo was taken from (`DataModel.isFeedFrozen`): it is the picture
/// being described, under the scanning light, so the viewfinder stays put.
///
/// Decorative, so hidden from VoiceOver, which reads the camera's "Camera
/// Viewfinder" element instead (it also takes the pinch to zoom).
struct ViewfinderView: View {
    let model: DataModel
    
    /// Tells iPhone Duo's displays apart (see `CameraLayout`).
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    var body: some View {
        // Read inside the safe area for its insets, then drawn past it.
        GeometryReader { safe in
            let insets = safe.safeAreaInsets
            let screen = CGSize(width: safe.size.width + insets.leading + insets.trailing,
                                height: safe.size.height + insets.top + insets.bottom)
            let layout = CameraLayout(screen: screen, horizontalSizeClass: horizontalSizeClass)
            let frame = DataModel.captureFrame(in: screen, safeArea: insets, layout: layout)
            ZStack(alignment: .topLeading) {
                Color.black
                feeds(in: frame.size, blursAround: model.blursAroundFeed && layout == .portrait)
                .frame(width: frame.width, height: frame.height)
                // Letterboxed, nothing of the feed outside the photo.
                .modifier(ClippedIf(isOn: layout.clipsFeed))
                .overlay {
                    // While the photo is described, the frozen feed is the
                    // picture: the scanning light crosses the capture frame,
                    // on a copy of it clipped to the frame (the light is
                    // drawn from the pixels under it, and drawn in a layer
                    // of the frame's size, which would cut off the feed
                    // around it).
                    if model.isFeedFrozen {
                        feeds(in: frame.size, blursAround: false)
                            .frame(width: frame.width, height: frame.height)
                            .clipped()
                            .scanningLight(model.isScanningFeed, period: 4)
                    }
                }
                .offset(x: frame.minX, y: frame.minY)
                ShutterBlink(isFrozen: model.isFeedFrozen)
            }
            .frame(width: screen.width, height: screen.height)
            .clipped()
            // The layer the camera measures the interface's turn from.
            .background { PreviewLayerReporter(model: model) }
            .offset(x: -insets.leading, y: -insets.top)
            .onChange(of: screen, initial: true) { _, screen in
                model.setScreenSize(screen, layout: layout)
            }
            .onChange(of: layout) { _, layout in
                model.setScreenSize(screen, layout: layout)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// The cameras' frames, drawn so the capture frame shows the zoom:
    /// the screen-filling feed (over a blurred copy of itself, with
    /// `blursAround`), and from 1x the main camera's over it.
    @ViewBuilder
    private func feeds(in captureFrame: CGSize, blursAround: Bool) -> some View {
        ZStack {
            if let image = model.stubFeed ?? model.wideImage {
                let magnification = model.stubMagnification(atDeviceZoom: model.wideDeviceZoom)
                if blursAround {
                    feed(image, in: captureFrame, magnifiedBy: magnification, scale: 1 / model.captureFill)
                        .blur(radius: 40, opaque: true)
                }
                feed(image, in: captureFrame, magnifiedBy: magnification, scale: model.wideFrameScale)
            }
            if model.showsMainFeed, let image = model.stubFeed ?? model.mainImage {
                feed(image, in: captureFrame, magnifiedBy: model.stubMagnification(atDeviceZoom: model.mainDeviceZoom),
                     scale: model.mainFrameScale)
            }
        }
    }

    /// A camera's frame, drawn to fill the capture frame (showing its
    /// middle when their shapes differ), `scale` times its size, and turned
    /// upright for the interface (`DataModel.feedRotation`).
    private func feed(_ image: Image, in captureFrame: CGSize, magnifiedBy magnification: CGFloat, scale: CGFloat) -> some View {
        // Turned a quarter, the camera's frame is landscape on screen: drawn
        // in the capture frame turned the other way, it covers the frame once
        // turned, and the frame shows the middle of it.
        let box = model.isFeedSideways ? CGSize(width: captureFrame.height, height: captureFrame.width) : captureFrame
        return image
            .resizable()
            .scaledToFill()
            .frame(width: box.width, height: box.height)
            .scaleEffect(magnification)
            .clipped()
            .rotationEffect(model.feedRotation)
            .frame(width: captureFrame.width, height: captureFrame.height)
            .scaleEffect(scale)
    }
}

/// A soft dim across the screen as the feed freezes at the shutter, like a
/// blink: the picture itself doesn't move, so this marks the moment it's
/// taken. Not a white flash, which glared over bright paper.
private struct ShutterBlink: View {
    let isFrozen: Bool

    var body: some View {
        Color.black
            .keyframeAnimator(initialValue: 0.0, trigger: isFrozen) { content, dim in
                // Only as the feed freezes, not as it runs again.
                content.opacity(isFrozen ? dim : 0)
            } keyframes: { _ in
                CubicKeyframe(0.4, duration: 0.06)
                CubicKeyframe(0, duration: 0.4)
            }
    }
}

/// Clips to the view's bounds only when on.
private struct ClippedIf: ViewModifier {
    let isOn: Bool

    func body(content: Content) -> some View {
        if isOn { content.clipped() } else { content }
    }
}

/// An empty view in the feed's place whose layer the camera's rotation
/// coordinator measures, to tell how far the interface is turned.
private struct PreviewLayerReporter: UIViewRepresentable {
    let model: DataModel

    func makeUIView(context: Context) -> ReportingView {
        let view = ReportingView()
        view.isUserInteractionEnabled = false
        view.onWindow = { [weak model] layer in model?.setPreviewLayer(layer) }
        return view
    }

    func updateUIView(_ view: ReportingView, context: Context) {}

    final class ReportingView: UIView {
        var onWindow: ((CALayer) -> Void)?

        override func didMoveToWindow() {
            super.didMoveToWindow()
            // The coordinator measures the layer's place in a window.
            guard window != nil else { return }
            onWindow?(layer)
        }
    }
}

#Preview {
    let model = DataModel(stubFeed: Image(decorative: "preview-artwork"))
    return ViewfinderView(model: model)
        .onAppear { model.setZoom(1) }
}

#Preview("Describing a capture") {
    // The feed frozen at the shutter, under the scanning light.
    let model = DataModel(stubFeed: Image(decorative: "preview-artwork"))
    return ViewfinderView(model: model)
        .onAppear {
            model.isFeedFrozen = true
            model.isScanningFeed = true
        }
}
