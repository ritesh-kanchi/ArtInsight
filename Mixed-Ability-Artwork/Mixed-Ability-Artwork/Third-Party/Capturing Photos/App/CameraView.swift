/*
 See the License.txt file for this sample’s licensing information.
 */

import SwiftUI
import UIKit

/// Full-screen capture with Liquid Glass controls, like the Camera app.
///
/// The live feed fills the screen. The session still captures full 3:4
/// photos, so a photo holds a little more at the sides than the screen
/// shows: for this audience that errs toward never cutting the artwork off.
struct CameraView: View {

    @StateObject private var model = DataModel()

    @Binding var selectedTab: Int
    @Binding var artworks: [ImageDescription]

    @State var photoTaken = false
    @State private var flash = false
    
    /// Zoom as people see it (1 = main camera, 0.5 = ultra wide).
    @State private var zoom: CGFloat = 1
    @State private var pinchStartZoom: CGFloat?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Captured photos are 3:4 (portrait) with `AVCaptureSession.Preset.photo`.
    private static let captureAspect: CGFloat = 3.0 / 4.0

    private var didCapturePhoto: ((UIImage?) -> ())?
    
    /// Stand-in for the live feed in Xcode previews, which have no camera.
    var previewFeed: Image? = nil
    
    private var feed: Binding<Image?> {
        if let stand = previewFeed ?? Self.stubFeed { return .constant(stand) }
        return $model.viewfinderImage
    }
    
    /// Debug builds launched with `-StubCameraFeed` (UI tests, screenshots on
    /// the simulator, which has no camera) show a sample artwork as the feed.
    private static let stubFeed: Image? = {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-StubCameraFeed") {
            return Image("preview-artwork")
        }
        #endif
        return nil
    }()


    init(didCapturePhoto: ((UIImage?) -> ())? = nil, selectedTab: Binding<Int>, artworks: Binding<[ImageDescription]>) {
        self.didCapturePhoto = didCapturePhoto
        self._selectedTab = selectedTab
        self._artworks = artworks
    }

    var body: some View {
        // The feed fills the display, past the safe area (sized by layout,
        // never UIScreen, so it is right on both iPhone Duo displays). The
        // controls float at the bottom like the Camera app's, inside the safe
        // area, so they clear the home indicator and iPhone Duo's rail.
        ZStack(alignment: .bottom) {
            ViewfinderView(image: feed)
                // The stand-in feed has no lens, so show zoom by scaling it.
                .scaleEffect(isStubFeed ? max(zoom, 1) : 1)
                .clipped()
                .overlay(.white.opacity(flash ? 0.9 : 0))
                .background(.black)
                .accessibilityElement()
                .accessibilityLabel("Camera Viewfinder")
                .accessibilityAddTraits([.isImage])
                .gesture(
                    MagnifyGesture()
                        .onChanged { value in
                            let start = pinchStartZoom ?? zoom
                            pinchStartZoom = start
                            setZoom(start * value.magnification)
                        }
                        .onEnded { _ in pinchStartZoom = nil }
                )
                .ignoresSafeArea()
            controls()
                .padding(.horizontal, 28)
                .padding(.bottom, 6)
        }
            .task {
                await model.camera.start()
                await model.loadPhotos()
                await model.loadThumbnail()
            }
            .onAppear() {
                model.camera.didCapturePhoto = didCapturePhoto
            }
    }
    
    private func controls() -> some View {
        VStack(spacing: 20) {
            zoomControl
            captureRow
        }
    }
    
    private var captureRow: some View {
        HStack {
            LibraryButton(selectedTab: $selectedTab, artworks: $artworks)
            Spacer()
            ShutterButton {
                photoTaken.toggle()
                model.camera.takePhoto()
                guard !reduceMotion else { return }
                withAnimation(.easeOut(duration: 0.08)) { flash = true }
                withAnimation(.easeIn(duration: 0.25).delay(0.08)) { flash = false }
            }
            .sensoryFeedback(.impact(weight: .medium), trigger: photoTaken)
            Spacer()
            // Imported photos take the same path as captured ones.
            PhotoLibraryImportButton(systemImage: "photo.badge.plus") { image in
                didCapturePhoto?(image)
            }
            .labelStyle(.iconOnly)
            .buttonStyle(CaptureGlassButtonStyle())
        }
    }
}

// MARK: - Zoom

extension CameraView {
    
    private var isStubFeed: Bool { previewFeed != nil || Self.stubFeed != nil }
    
    private var zoomRange: ClosedRange<CGFloat> {
        // No camera (previews, simulator): pretend to have an ultra wide.
        isStubFeed ? 0.5...10 : model.camera.displayZoomRange
    }
    
    /// Quick-zoom stops, like the Camera app: .5 (if the ultra wide exists), 1, 2.
    private var zoomPresets: [CGFloat] {
        [0.5, 1, 2].filter { zoomRange.contains($0) }
    }
    
    /// The preset that the current zoom falls under.
    private var activePreset: CGFloat {
        zoomPresets.last(where: { $0 <= zoom + 0.01 }) ?? zoomPresets.first ?? 1
    }
    
    private func setZoom(_ value: CGFloat) {
        let clamped = min(max(value, zoomRange.lowerBound), zoomRange.upperBound)
        zoom = clamped
        model.camera.setDisplayZoom(clamped)
    }
    
    /// "0.5" reads as ".5", whole numbers drop the decimal, like the Camera app.
    private func zoomText(_ value: CGFloat) -> String {
        let rounded = (value * 10).rounded() / 10
        if rounded == rounded.rounded() { return String(Int(rounded)) }
        let text = String(format: "%.1f", rounded)
        return text.hasPrefix("0") ? String(text.dropFirst()) : text
    }
    
    private func stepZoom(up: Bool) {
        let presets = zoomPresets
        if up, let next = presets.first(where: { $0 > zoom + 0.01 }) {
            withAnimation(.snappy) { setZoom(next) }
        } else if !up, let previous = presets.last(where: { $0 < zoom - 0.01 }) {
            withAnimation(.snappy) { setZoom(previous) }
        }
    }
    
    var zoomControl: some View {
        HStack(spacing: 2) {
            ForEach(zoomPresets, id: \.self) { preset in
                let isActive = preset == activePreset
                Button {
                    withAnimation(.snappy) { setZoom(preset) }
                } label: {
                    Text(isActive ? zoomText(zoom) + "×" : zoomText(preset))
                        .font(.footnote)
                        .fontWeight(.semibold)
                        .monospacedDigit()
                        .foregroundStyle(isActive ? .yellow : .white)
                        .frame(width: 40, height: 40)
                        .background {
                            if isActive { Circle().fill(.black.opacity(0.5)) }
                        }
                        .contentShape(.circle)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        // A dark tint keeps the numbers legible over bright paper.
        .glassEffect(.regular.tint(.black.opacity(0.6)).interactive(), in: .capsule)
        .sensoryFeedback(.selection, trigger: activePreset)
        // One adjustable control for VoiceOver: swipe up or down to zoom,
        // since pinching isn't available with VoiceOver on.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Zoom")
        .accessibilityValue("\(zoomText(zoom)) times")
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: stepZoom(up: true)
            case .decrement: stepZoom(up: false)
            @unknown default: break
            }
        }
    }
}

/// A 64-point glass circle, matching the library thumbnail across the shutter.
private struct CaptureGlassButtonStyle: ButtonStyle {
    /// Smaller than the 64pt library thumbnail and shutter, like the Camera
    /// app's secondary button, and dark-tinted like the zoom control so it
    /// stays visible over white paper.
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.title3)
            .fontWeight(.medium)
            .foregroundStyle(.white)
            .frame(width: 52, height: 52)
            .contentShape([.interaction, .accessibility], .circle)
            .glassEffect(.regular.tint(.black.opacity(0.6)).interactive(), in: .circle)
            // Keeps the row's spacing the same as the 64pt library button.
            .frame(width: 64, height: 64)
    }
}

/// The Camera app's shutter: a white disc in a Liquid Glass ring.
private struct ShutterButton: View {
    let action: () -> Void
    
    var body: some View {
        Button(action: action) {
            Circle()
                .fill(.white)
                .frame(width: 72, height: 72)
                .padding(6)
                .glassEffect(.regular.interactive(), in: .circle)
                .contentShape(.circle)
        }
        .buttonStyle(ShutterPressStyle())
        .accessibilityLabel("Take Picture")
        .accessibilityHint(Text("Take a photo of artwork to generate an AI description"))
    }
}

private struct ShutterPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.92 : 1)
            .animation(.spring(duration: 0.2), value: configuration.isPressed)
    }
}

#Preview {
    var view = CameraView(selectedTab: .constant(1), artworks: .constant([]))
    view.previewFeed = Image("preview-artwork")
    return view
}

struct LibraryButton: View {
    
    @Binding var selectedTab: Int
    @Binding var artworks: [ImageDescription]
    
    var body: some View {
        Button(action: {
            withAnimation {
                selectedTab = 0
            }
        }) {
            Group {
                if let latest = artworks.first {
                    // Like the Camera app: the latest artwork in a circle.
                    latest.image
                        .resizable()
                        .scaledToFill()
                } else {
                    Image(systemName: "photo.stack.fill")
                        .font(.title3)
                        .foregroundStyle(.white)
                }
            }
            .frame(width: 56, height: 56)
            .clipShape(.circle)
            .padding(4)
            .glassEffect(.regular.interactive(), in: .circle)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Artwork Library")
    }
}
