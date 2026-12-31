/*
See the License.txt file for this sample’s licensing information.
*/

import SwiftUI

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
/// Decorative, so hidden from VoiceOver, which reads the camera's "Camera
/// Viewfinder" element instead (it also takes the pinch to zoom).
struct ViewfinderView: View {
    let model: DataModel

    var body: some View {
        GeometryReader { geometry in
            let screen = geometry.size
            let captureFrame = DataModel.captureFrameSize(in: screen)
            ZStack {
                Color.black
                if let image = model.stubFeed ?? model.wideImage {
                    let magnification = model.stubMagnification(atDeviceZoom: model.wideDeviceZoom)
                    if model.blursAroundFeed {
                        feed(image, in: captureFrame, magnifiedBy: magnification, scale: 1 / model.captureFill)
                            .blur(radius: 40, opaque: true)
                    }
                    feed(image, in: captureFrame, magnifiedBy: magnification, scale: model.wideFrameScale)
                }
                if model.showsMainFeed, let image = model.stubFeed ?? model.mainImage {
                    feed(image, in: captureFrame, magnifiedBy: model.stubMagnification(atDeviceZoom: model.mainDeviceZoom),
                         scale: model.mainFrameScale)
                }
                Color.white.opacity(model.isFlashing ? 0.9 : 0)
            }
            .frame(width: screen.width, height: screen.height)
            .clipped()
            .onChange(of: screen, initial: true) { _, screen in
                model.setScreenSize(screen)
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// A camera's frame, 3:4 like the capture frame, drawn `scale` times its size.
    private func feed(_ image: Image, in captureFrame: CGSize, magnifiedBy magnification: CGFloat, scale: CGFloat) -> some View {
        image
            .resizable()
            .scaledToFill()
            .frame(width: captureFrame.width, height: captureFrame.height)
            .scaleEffect(magnification)
            .clipped()
            .scaleEffect(scale)
    }
}

#Preview {
    let model = DataModel(stubFeed: Image(decorative: "preview-artwork"))
    return ViewfinderView(model: model)
        .onAppear { model.setZoom(1) }
}
