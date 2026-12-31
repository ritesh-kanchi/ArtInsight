/*
See the License.txt file for this sample’s licensing information.
*/

import SwiftUI

/// The live feed, edge to edge on the whole display (under the status bar,
/// the home indicator, and iPhone Duo's rail), like the Camera app.
///
/// The photo is the 3:4 capture frame: as wide as the screen, centred. The
/// camera's frame is drawn so that the capture frame shows exactly the zoom
/// people chose. Where the camera reaches past the capture frame (above and
/// below it on a tall iPhone) the picture is real but gently dimmed, so
/// sighted helpers can see what the photo will hold. Where it can't (0.5x on
/// a tall iPhone) there are black bars.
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
                if let image = model.stubFeed ?? model.viewfinderImage {
                    image
                        .resizable()
                        // The camera's frame is 3:4, the shape of the capture frame.
                        .scaledToFill()
                        .frame(width: captureFrame.width, height: captureFrame.height)
                        .scaleEffect(model.stubFrameZoom)
                        .clipped()
                        .scaleEffect(model.frameScale)
                }
                OutsideCaptureFrameDimming(captureFrame: captureFrame)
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
}

/// Dims the picture outside the capture frame, like the Camera app does
/// outside a 3:4 photo.
private struct OutsideCaptureFrameDimming: View {
    let captureFrame: CGSize

    var body: some View {
        GeometryReader { geometry in
            let bounds = CGRect(origin: .zero, size: geometry.size)
            let frame = CGRect(x: bounds.midX - captureFrame.width / 2,
                               y: bounds.midY - captureFrame.height / 2,
                               width: captureFrame.width, height: captureFrame.height)
            Path { path in
                path.addRect(bounds)
                path.addRect(frame)
            }
            .fill(.black.opacity(0.35), style: FillStyle(eoFill: true))
        }
    }
}

#Preview {
    let model = DataModel(stubFeed: Image(decorative: "preview-artwork"))
    return ViewfinderView(model: model)
        .onAppear { model.setZoom(1) }
}
