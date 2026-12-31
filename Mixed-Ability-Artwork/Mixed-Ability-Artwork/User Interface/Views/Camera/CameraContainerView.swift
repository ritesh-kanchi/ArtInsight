//
//  NewCameraView.swift
//  Mixed-Ability-Artwork
//
//  Created by Ritesh Kanchi on 7/13/24.
//

import SwiftUI

struct CameraContainerView: View {
    
    @State private var uiImage: UIImage?
    
    @Binding var selectedTab: Int
    @Binding var artworks: [ImageDescription]
    
    /// The camera and its feed, owned by `TabInterfaceView`.
    let model: DataModel
    
    /// Opens a newly described artwork in the Library.
    var showNewArtwork: (ImageDescription) -> Void = { _ in }
    
    /// The camera stays in the window under the Library, so its controls
    /// go once the Library has grown over them (VoiceOver could otherwise
    /// reach them, and hiding them in place didn't take). Set by
    /// `TabInterfaceView`, which brings them back before the Library
    /// shrinks into the Library button.
    var showsControls = true
    
    @Environment(\.showSettings) private var showSettings
    
    /// iPhone Duo's outer display: screen controls belong on the system rail.
    @Environment(\.usesToolbarRail) private var usesToolbarRail
    /// Glyphs turn to face the way the phone is held; the layout stays portrait.
    @Environment(\.controlRotation) private var controlRotation
    
    /// Returns VoiceOver to the Library button when the Library closes.
    @AccessibilityFocusState private var isLibraryButtonFocused: Bool
    
    var body: some View {
        // The Library is presented over the camera and grows out of the
        // Library button among these controls.
        controls
        .toolbar {
            // On iPhone Duo's rail, like the Library's: Settings, then Import.
            if usesToolbarRail && showsControls {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        showSettings()
                    } label: {
                        Label {
                            Text("Settings")
                        } icon: {
                            // The rail on iPhone Duo's outer display redraws
                            // the symbol upright; elsewhere it turns.
                            Image(systemName: "gearshape")
                                .rotationEffect(controlRotation)
                        }
                    }
                    .modifier(RailButtonStyle())
                }
                ToolbarItem(placement: .topBarTrailing) {
                    // Imported photos take the same path as captured ones.
                    PhotoLibraryImportButton(systemImage: "photo.badge.plus") { image in
                        uiImage = image
                    }
                    .modifier(RailButtonStyle())
                }
            }
        }
        // Always dark, like the Camera app, whatever the system appearance:
        // glass over a live feed reads best as dark glass.
        .environment(\.colorScheme, .dark)
        .fullScreenCover(item: $uiImage) { uiImage in
            PhotoInsightView(uiImage: uiImage) { imageDescription in
                self.uiImage = nil
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                    showNewArtwork(imageDescription)
                }
            }
        }
        .onChange(of: selectedTab) {
            guard selectedTab == 1 else { return }
            // Closing the Library returns VoiceOver to the Library button,
            // once the Library has shrunk back into it.
            Task {
                try? await Task.sleep(for: .milliseconds(500))
                guard selectedTab == 1 else { return }
                isLibraryButtonFocused = true
            }
        }
        .onChange(of: AppRouter.shared.returnToRootCount) {
            // An App Intent opened another screen: close the analysis screen.
            uiImage = nil
        }
    }

    /// The camera, edge to edge, and Settings floating over it like the
    /// Camera app's top controls.
    private var controls: some View {
        cameraView
        .overlay(alignment: .top) {
            // No title, like the Camera app: only Settings, top leading,
            // exactly where the Library's toolbar has it, so it stays put
            // between the two. On iPhone Duo's outer display Settings is on
            // the rail instead.
            if !usesToolbarRail && showsControls {
            HStack {
                Button {
                    showSettings()
                } label: {
                    // Sized like a toolbar button, so it matches the Library's.
                    Image(systemName: "gearshape")
                        .font(.body)
                        .fontWeight(.medium)
                        .rotationEffect(controlRotation)
                        .frame(width: 44, height: 44)
                        .contentShape([.interaction, .accessibility], .circle)
                        .glassEffect(.regular.interactive(), in: .circle)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Settings")
                Spacer()
            }
            .frame(minHeight: 44)
            .padding(.horizontal, 20)
            .foregroundStyle(.white)
            }
        }
    }

    private var cameraView: CameraView {
        CameraView(model: model, didCapturePhoto: { uiImage in
            self.uiImage = uiImage
        }, selectedTab: $selectedTab, artworks: $artworks, libraryButtonFocus: $isLibraryButtonFocused,
           showsControls: showsControls)
    }
}

#Preview("Capture") {
    let model = DataModel(stubFeed: Image(decorative: "preview-artwork"))
    NavigationStack {
        CameraContainerView(selectedTab: .constant(1), artworks: .constant(samples), model: model)
            .background { ViewfinderView(model: model) }
    }
}

#Preview("App") {
    TabInterfaceView()
}

extension EnvironmentValues {
    /// Opens Settings, presented from the app's root so it isn't drawn in the
    /// camera's dark appearance.
    @Entry var showSettings: () -> Void = {}
}

/// The camera's buttons on iPhone Duo's rail: dark grey glass with white
/// glyphs, so they hold their contrast over bright paper in the feed.
private struct RailButtonStyle: ViewModifier {
    func body(content: Content) -> some View {
        content
            .buttonStyle(.glassProminent)
            .tint(Color(white: 0.2))
            .foregroundStyle(.white)
    }
}
