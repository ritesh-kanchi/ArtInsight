//
//  CaptureArtworkControl.swift
//  ArtInsightControls
//
//  A control for Control Center, the Lock Screen, and the Action button that
//  opens Art Insight straight to the camera.
//

import AppIntents
import SwiftUI
import WidgetKit

struct CaptureArtworkControl: ControlWidget {
    static let kind = "edu.uw.chheda.ArtInsight.CaptureArtworkControl"

    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: Self.kind) {
            // An OpenIntent action makes the system launch the app, which runs the
            // intent and routes to the camera. On a locked device the system asks
            // to unlock first; capturing without unlocking would need a separate
            // LockedCameraCapture extension with its own camera UI.
            ControlWidgetButton(action: OpenScreenIntent(screen: .camera)) {
                // Art Insight's custom symbol, from this extension's asset catalog.
                Label("Capture Artwork", image: "camera.macro.sparkles")
                    // VoiceOver and the Action button read this as "Hold to open the Art Insight camera".
                    .controlWidgetActionHint("Open the Art Insight camera")
            }
        }
        .displayName("Capture Artwork")
        .description("Opens Art Insight to the camera so you can photograph and describe your child's artwork.")
    }
}
