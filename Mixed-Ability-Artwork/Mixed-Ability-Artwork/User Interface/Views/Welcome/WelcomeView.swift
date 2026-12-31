//
//  WelcomeView.swift
//  Mixed-Ability-Artwork
//
//  What ArtInsight does, shown over the camera on the first launch and
//  again from Settings.
//

import SwiftUI

/// Whether the welcome sheet has been seen. Stored in `UserDefaults` via `@AppStorage`.
///
/// UI tests skip the sheet by launching with `-hasSeenWelcome YES`: launch
/// arguments override `UserDefaults` for that run.
enum Welcome {
    static let storageKey = "hasSeenWelcome"
}

struct WelcomeView: View {

    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    /// On the first launch the camera asks for access as soon as the sheet
    /// closes, so the sheet says so. Not when it's opened from Settings.
    var isFirstLaunch = true

    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                header
                VStack(alignment: .leading, spacing: 20) {
                    ForEach(Self.features) { feature in
                        WelcomeFeatureRow(feature: feature)
                    }
                }
            }
            .padding(.horizontal, 28)
            .padding(.top, dynamicTypeSize.isAccessibilitySize ? 24 : 32)
            .padding(.bottom, 24)
            .frame(maxWidth: 520)
            .frame(maxWidth: .infinity)
        }
        .scrollBounceBehavior(.basedOnSize)
        // The button stays in reach at the largest text sizes, where the
        // features scroll under it.
        .safeAreaBar(edge: .bottom) {
            footer
        }
        // The app icon's yellow, like the Descriptions tab.
        .tint(.yellow)
    }

    private var header: some View {
        VStack(spacing: 12) {
            // The Liquid Glass app icon (AppIcon.icon), rendered by Icon
            // Composer, shape and all: an app can't load its own icon.
            //   ictool AppIcon.icon --export-image --output-file WelcomeIcon-Light.png
            //     --platform iOS --rendition Default --width 120 --height 120 --scale 3
            // and --rendition Dark for WelcomeIcon-Dark.png. Export again
            // when the icon changes.
            Image("WelcomeIcon")
                .resizable()
                .frame(width: 84, height: 84)
                // Lifts the light icon off the white sheet.
                .shadow(color: .black.opacity(0.14), radius: 10, y: 4)
                .padding(.bottom, 4)
                .accessibilityHidden(true)
            Text("Welcome to ArtInsight")
                .font(.largeTitle.bold())
                .multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)
            Text("Explore your child's drawings and paintings together.")
                .font(.title3)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
    }

    private var footer: some View {
        VStack(spacing: 14) {
            if isFirstLaunch {
                Text("ArtInsight will ask to use your camera next.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            Button {
                dismiss()
            } label: {
                Text(isFirstLaunch ? "Get Started" : "Done")
                    .font(.headline)
                    // Black on yellow, like the Descriptions tab: white
                    // on yellow is far too faint.
                    .foregroundStyle(.black)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.glassProminent)
            .buttonSizing(.flexible)
            .controlSize(.large)
        }
        .padding(.horizontal, 28)
        .padding(.top, 12)
        .padding(.bottom, 8)
        .frame(maxWidth: 520)
    }

    fileprivate static let features: [WelcomeFeature] = [
        WelcomeFeature(
            image: Image("camera.macro.sparkles"),
            // Its own colors, like the app icon: a yellow lens and sparkles.
            renderingMode: .multicolor,
            title: "Capture Artwork",
            detail: "Photograph a drawing or painting, or import one from Photos."
        ),
        WelcomeFeature(
            image: Image(systemName: "text.viewfinder"),
            // The names the artwork screen's picker and Siri use.
            title: "Descriptive and Creative",
            detail: "Descriptive tells you what's in the artwork, literally. Creative offers an imaginative take on it."
        ),
        WelcomeFeature(
            image: Image(systemName: "waveform.and.mic"),
            title: "Make Them Yours",
            detail: "Edit the descriptions together, or refine them with a voice recording."
        ),
        WelcomeFeature(
            image: Image(systemName: "lock.shield"),
            title: "Private on This Device",
            detail: "Apple Intelligence writes descriptions on your iPhone. Nothing is sent anywhere."
        ),
    ]
}

fileprivate struct WelcomeFeature: Identifiable {
    let image: Image
    var renderingMode: SymbolRenderingMode = .palette
    let title: String
    let detail: String
    var id: String { title }
}

fileprivate struct WelcomeFeatureRow: View {

    let feature: WelcomeFeature

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    /// Keeps the symbols in one column, whichever is widest, at any text size.
    @ScaledMetric(relativeTo: .title) private var symbolWidth = 44

    /// The symbol beside its text, or above it at accessibility text sizes,
    /// so the text keeps the sheet's full width.
    private var layout: AnyLayout {
        dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
            : AnyLayout(HStackLayout(alignment: .center, spacing: 16))
    }

    var body: some View {
        layout {
            // Two tones, like the app icon: the label color carries the
            // shape, since yellow alone all but disappears on the light
            // sheet, and the accents are yellow.
            feature.image
                .symbolRenderingMode(feature.renderingMode)
                .foregroundStyle(.primary, .tint)
                .font(.title.weight(.medium))
                .frame(width: dynamicTypeSize.isAccessibilitySize ? nil : symbolWidth)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(feature.title)
                    .font(.headline)
                Text(feature.detail)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        // One stop for VoiceOver: the title, then the detail.
        .accessibilityElement(children: .combine)
    }
}

#Preview("First Launch") {
    Color.black
        .ignoresSafeArea()
        .sheet(isPresented: .constant(true)) {
            WelcomeView()
        }
}

#Preview("From Settings") {
    NavigationStack {
        WelcomeView(isFirstLaunch: false)
    }
}
