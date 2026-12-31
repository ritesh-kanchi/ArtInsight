/*
 See the License.txt file for this sample’s licensing information.
 */

import SwiftUI
import UIKit

/// Full-screen capture with Liquid Glass controls, like the Camera app.
///
/// Draw it over the live feed (`ViewfinderView`), which runs edge to edge,
/// under iPhone Duo's rail too, and marks out the 3:4 photo. This view's
/// clear layer takes the pinch to zoom and is the "Camera Viewfinder" for
/// VoiceOver.
struct CameraView: View {

    /// Owned by `TabInterfaceView`.
    let model: DataModel

    @Binding var selectedTab: Int
    @Binding var artworks: [ImageDescription]

    @State var photoTaken = false
    
    @State private var pinchStartZoom: CGFloat?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast
    /// iPhone Duo's outer display, where the feed runs under the system rail.
    @Environment(\.usesToolbarRail) private var usesToolbarRail

    private var didCapturePhoto: ((UIImage?) -> ())?

    init(model: DataModel, didCapturePhoto: ((UIImage?) -> ())? = nil, selectedTab: Binding<Int>, artworks: Binding<[ImageDescription]>) {
        self.model = model
        self.didCapturePhoto = didCapturePhoto
        self._selectedTab = selectedTab
        self._artworks = artworks
    }

    var body: some View {
        // The controls float at the bottom like the Camera app's, inside the
        // safe area, so they clear the home indicator and iPhone Duo's rail.
        ZStack(alignment: .bottom) {
            if usesToolbarRail { RailScrim() }
            Rectangle()
                .fill(.clear)
                .contentShape(.rect)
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
                model.takePhoto()
                guard !reduceMotion else { return }
                withAnimation(.easeOut(duration: 0.08)) { model.isFlashing = true }
                withAnimation(.easeIn(duration: 0.25).delay(0.08)) { model.isFlashing = false }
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
    
    private var increasesContrast: Bool { colorSchemeContrast == .increased }
    
    /// Zoom as people see it in the capture frame (1 = main camera, 0.5 = ultra wide).
    private var zoom: CGFloat { model.zoom }
    
    private var zoomRange: ClosedRange<CGFloat> { model.zoomRange }
    
    /// Quick-zoom stops, like the Camera app: .5 (if the ultra wide exists), 1, 2.
    private var zoomPresets: [CGFloat] {
        [0.5, 1, 2].filter { zoomRange.contains($0) }
    }
    
    /// The preset that the current zoom falls under.
    private var activePreset: CGFloat {
        zoomPresets.last(where: { $0 <= zoom + 0.01 }) ?? zoomPresets.first ?? 1
    }
    
    private func setZoom(_ value: CGFloat) {
        model.setZoom(value)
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
                    // Headline size, bold: smaller text didn't hold enough
                    // contrast over bright paper for low-vision users.
                    Text(isActive ? zoomText(zoom) + "×" : zoomText(preset))
                        .font(.headline)
                        .fontWeight(.bold)
                        .monospacedDigit()
                        .foregroundStyle(isActive ? .yellow : .white)
                        .frame(width: 40, height: 40)
                        .background {
                            // A black disc behind the yellow selected zoom.
                            if isActive { Circle().fill(.black) }
                        }
                        .contentShape(.circle)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        // Dark glass over a dark fill keeps the numbers legible over bright
        // white paper (glass alone lets too much through). With Increase
        // Contrast, a solid black capsule instead.
        .glassEffect(increasesContrast ? .identity : .regular.tint(.black.opacity(0.6)).interactive(), in: .capsule)
        .background(.black.opacity(increasesContrast ? 1 : 0.7), in: .capsule)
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

/// Keeps iPhone Duo's rail (time, status, Settings) legible over bright
/// paper (low-vision users): dark under the rail, fading in just before it.
private struct RailScrim: View {
    var body: some View {
        GeometryReader { geometry in
            let railWidth = geometry.safeAreaInsets.trailing
            LinearGradient(stops: [.init(color: .clear, location: 0),
                                   .init(color: .black.opacity(0.6), location: 40 / (railWidth + 40)),
                                   .init(color: .black.opacity(0.6), location: 1)],
                           startPoint: .leading, endPoint: .trailing)
                .frame(width: railWidth + 40)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .trailing)
                .padding(.trailing, -railWidth)
        }
        .ignoresSafeArea(edges: .vertical)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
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
    let model = DataModel(stubFeed: Image(decorative: "preview-artwork"))
    CameraView(model: model, selectedTab: .constant(1), artworks: .constant([]))
        .background { ViewfinderView(model: model) }
        .environment(\.colorScheme, .dark)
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
