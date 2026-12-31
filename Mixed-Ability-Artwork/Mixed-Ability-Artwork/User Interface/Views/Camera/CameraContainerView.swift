//
//  NewCameraView.swift
//  Mixed-Ability-Artwork
//
//  Created by Ritesh Kanchi on 7/13/24.
//

import SwiftUI

struct CameraContainerView: View {
    
    @State private var uiImage: UIImage?
    @State private var imageDescription: ImageDescription?
    
    @Binding var selectedTab: Int
    @Binding var artworks: [ImageDescription]
    
    /// The camera and its feed, owned by `TabInterfaceView`.
    let model: DataModel
    
    @Environment(\.showSettings) private var showSettings
    
    /// iPhone Duo's outer display: screen controls belong on the system rail.
    @Environment(\.usesToolbarRail) private var usesToolbarRail
    
    var body: some View {
        // The camera's controls exist only while the camera shows: under the
        // Library they'd still be in reach of VoiceOver. The modifiers below
        // stay, so photo analysis and the new artwork stay open meanwhile.
        ZStack {
            if selectedTab == 1 { controls }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .toolbar {
            // Only while the camera shows: it stays under the Library.
            if usesToolbarRail && selectedTab == 1 {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Settings", systemImage: "gearshape") {
                        showSettings()
                    }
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
                    self.imageDescription = imageDescription
                    selectedTab = 0
                }
            }
        }
        .navigationDestination(item: $imageDescription) { imageDescription in
            ArtworkDetailView(imageDescription:imageDescription, showSave: true)
                .onAppear {
                    withAnimation {
                        selectedTab = 0
                    }
                }
        }
        .onChange(of: selectedTab) {
            // Swiping to the camera moves VoiceOver to the top of the screen,
            // as swiping to the Library does.
            if selectedTab == 1 {
                AccessibilityNotification.ScreenChanged(nil).post()
            }
        }
        .onChange(of: AppRouter.shared.returnToRootCount) {
            // An App Intent opened another screen: close the analysis screen or new artwork.
            uiImage = nil
            imageDescription = nil
        }
    }

    /// The camera, edge to edge, and Settings floating over it like the
    /// Camera app's top controls.
    private var controls: some View {
        cameraView
        .overlay(alignment: .top) {
            // No title, like the Camera app: only Settings, top trailing. On
            // iPhone Duo's outer display Settings is on the rail instead.
            if !usesToolbarRail {
            HStack {
                Spacer()
                Button {
                    showSettings()
                } label: {
                    // Sized like a toolbar button, so it matches the Library's.
                    Image(systemName: "gearshape")
                        .font(.body)
                        .fontWeight(.medium)
                        .frame(width: 44, height: 44)
                        .contentShape([.interaction, .accessibility], .circle)
                        .glassEffect(.regular.interactive(), in: .circle)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Settings")
            }
            .frame(minHeight: 44)
            .padding(.horizontal)
            .padding(.top, 4)
            .foregroundStyle(.white)
            // Keeps the status bar and Settings legible over bright paper (low-vision users).
            .background(alignment: .top) {
                LinearGradient(stops: [.init(color: .black.opacity(0.7), location: 0),
                                       .init(color: .black.opacity(0.45), location: 0.5),
                                       .init(color: .clear, location: 1)],
                               startPoint: .top, endPoint: .bottom)
                    .padding(.bottom, -84)
                    .ignoresSafeArea(edges: [.top, .horizontal])
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
            }
        }
    }

    private var cameraView: CameraView {
        CameraView(model: model, didCapturePhoto: { uiImage in
            self.uiImage = uiImage
        }, selectedTab: $selectedTab, artworks: $artworks)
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
