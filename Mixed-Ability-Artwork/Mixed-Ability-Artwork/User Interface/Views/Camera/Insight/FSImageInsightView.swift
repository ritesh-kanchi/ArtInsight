//
//  FSImageInsightView.swift
//  Mixed-Ability-Artwork
//
//  Created by Ritesh Kanchi on 11/25/24.
//

import SwiftUI

/// The full-screen stage shown while Apple Intelligence describes a picture:
/// the picture under the scanning light, the status at the top, and the
/// title large over a frosted backdrop once it's done.
///
/// Used when a new picture is described and when an artwork is regenerated,
/// so both look and behave the same.
struct InsightStage: View {
    /// The picture, or `nil` when the camera's frozen feed under the stage
    /// is the picture (after a capture), which scans itself.
    let image: Image?
    /// The status pill's text, such as "Describing…" or "Described".
    let status: String
    /// The title to show once done, or `nil` while working.
    let finishedTitle: String?
    /// What VoiceOver reads for the status.
    let statusAccessibilityLabel: String
    /// Shows Cancel beside the status while working. `nil` where Cancel
    /// lives elsewhere, such as iPhone Duo's rail.
    let onCancel: (() -> Void)?
    /// Starts the picture where the camera's capture frame was, so the feed
    /// seems to freeze, then grows it to fill the screen.
    var growsFromCaptureFrame = false
    /// After a capture, the status drops in from just above as the stage
    /// appears: the stage's only movement, since the picture (the frozen
    /// feed) stays put. A fade alone with Reduce Motion. Animated here
    /// rather than as the stage's transition, which showed no animation
    /// over the camera.
    var dropsInStatus = false

    @State private var statusHasArrived = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var isDone: Bool { finishedTitle != nil }
    private var statusIsUp: Bool { !dropsInStatus || statusHasArrived }

    var body: some View {
        ZStack {
            if let image {
                FSImageInsightView(isScanning: !isDone, image: image, growsFromCaptureFrame: growsFromCaptureFrame)
            }
            if isDone {
                Rectangle()
                    .fill(.ultraThinMaterial)
                    .colorScheme(.dark)
                    .ignoresSafeArea()
                    .transition(.opacity)
            }
            VStack(alignment: .center, spacing: 0) {
                ProcessingStatus(
                    title: status,
                    isDone: isDone,
                    accessibilityLabel: statusAccessibilityLabel,
                    onCancel: onCancel
                )
                .opacity(statusIsUp ? 1 : 0)
                .offset(y: statusIsUp || reduceMotion ? 0 : -18)
                .accessibilitySortPriority(10)
                .frame(maxWidth: .infinity)
                .padding(.horizontal)
                .padding(.top, 70)
                // Top only, so the pill centers in the safe area with Cancel rather
                // than under iPhone Duo's trailing system-controls inset.
                .ignoresSafeArea(edges: .top)

                if let finishedTitle {
                    Spacer()
                    Text(finishedTitle)
                        .font(.system(size: 80, weight: .semibold))
                        .transition(.opacity)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 20)
                        .frame(maxWidth: .infinity)
                        .accessibilitySortPriority(5)
                        .padding(.top, -160)
                    Spacer()
                } else {
                    Spacer()
                }
                Color.clear
                    .frame(height: 50)
                    .ignoresSafeArea(edges: .bottom)
            }
        }
        // Over the camera the feed shows through: after a capture it's the
        // picture itself, and around an imported picture until it has grown
        // to fill the screen. Elsewhere (regenerating) it's black.
        .background(growsFromCaptureFrame || image == nil ? Color.clear : Color.black)
        .task {
            guard dropsInStatus else { return }
            withAnimation(.spring(duration: 0.55, bounce: 0.2)) { statusHasArrived = true }
        }
    }
}

/// The picture, filling the screen, with the scanning light over it while working.
struct FSImageInsightView: View {

    var isScanning: Bool

    var image: Image

    /// Starts the picture at the camera's capture frame, exactly over the
    /// feed it was taken from, then grows it to fill the screen. Without
    /// motion with Reduce Motion.
    var growsFromCaptureFrame = false

    @State private var hasGrown = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Tells iPhone Duo's displays apart, for the capture frame's place.
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    var body: some View {
        // Size to the scene's own bounds. UIScreen.main can describe the other
        // display on iPhone Duo, which left this backdrop short of the edges.
        // The same bounds `ViewfinderView` draws the capture frame in.
        // Read inside the safe area for its insets, then drawn past it.
        GeometryReader { proxy in
            let insets = proxy.safeAreaInsets
            let screen = CGSize(width: proxy.size.width + insets.leading + insets.trailing,
                                height: proxy.size.height + insets.top + insets.bottom)
            let fills = !growsFromCaptureFrame || hasGrown || reduceMotion
            let frame = fills ? CGRect(origin: .zero, size: screen)
                : DataModel.captureFrame(in: screen, safeArea: insets,
                                         layout: CameraLayout(screen: screen, horizontalSizeClass: horizontalSizeClass))
            image
                .resizable()
                .aspectRatio(contentMode: .fill)
                .frame(width: frame.width, height: frame.height)
                .clipped()
                .scanningLight(isScanning, period: 4)
                .accessibilityAddTraits(.isImage)
                .accessibilityValue("Image")
                .position(x: frame.midX - insets.leading, y: frame.midY - insets.top)
        }
        .accessibilityAddTraits(.isImage)
        .task {
            guard growsFromCaptureFrame, !reduceMotion else { return }
            // A beat on the frozen frame while the stage fades in, then grow.
            try? await Task.sleep(for: .milliseconds(250))
            withAnimation(.smooth(duration: 0.7)) { hasGrown = true }
        }
    }
}

#Preview("Working") {
    InsightStage(image: Image("preview-artwork"), status: "Regenerating…", finishedTitle: nil,
                 statusAccessibilityLabel: "Regenerating", onCancel: {})
        .environment(\.colorScheme, .dark)
}

#Preview("Done") {
    InsightStage(image: Image("preview-artwork"), status: "Regenerated", finishedTitle: "A Sunny Family Journey",
                 statusAccessibilityLabel: "A Sunny Family Journey", onCancel: {})
        .environment(\.colorScheme, .dark)
}

#Preview("After a capture") {
    // Run it to watch the picture grow out of the capture frame.
    InsightStage(image: Image("preview-artwork"), status: "Describing…", finishedTitle: nil,
                 statusAccessibilityLabel: "Describing artwork", onCancel: {}, growsFromCaptureFrame: true)
        .environment(\.colorScheme, .dark)
}
