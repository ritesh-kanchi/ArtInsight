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
    let image: Image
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

    private var isDone: Bool { finishedTitle != nil }

    var body: some View {
        ZStack {
            FSImageInsightView(isScanning: !isDone, image: image, growsFromCaptureFrame: growsFromCaptureFrame)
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
        // After a capture the camera's feed shows around the picture until it
        // has grown to fill the screen, so only the capture frame seems to
        // freeze, with no black around it. Elsewhere (regenerating) it's black.
        .background(growsFromCaptureFrame ? Color.clear : Color.black)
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

    var body: some View {
        // Size to the scene's own bounds. UIScreen.main can describe the other
        // display on iPhone Duo, which left this backdrop short of the edges.
        // The same bounds `ViewfinderView` draws the capture frame in.
        GeometryReader { proxy in
            let screen = proxy.size
            let fills = !growsFromCaptureFrame || hasGrown || reduceMotion
            let size = fills ? screen : DataModel.captureFrameSize(in: screen)
            ZStack {
                image
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(width: size.width, height: size.height)
                    .clipped()
                    .scanningLight(isScanning, period: 4)
                    .accessibilityAddTraits(.isImage)
                    .accessibilityValue("Image")
            }
            .frame(width: screen.width, height: screen.height)
        }
        .ignoresSafeArea()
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
