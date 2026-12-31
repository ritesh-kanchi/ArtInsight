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
    
    @AccessibilityFocusState private var isHeaderFocused: Bool
    @State private var isSettingsPresented = false
    @Environment(\.systemColorScheme) private var systemColorScheme
    
    /// iPhone Duo's outer display: screen controls belong on the system rail.
    @Environment(\.usesToolbarRail) private var usesToolbarRail
    
    /// Stand-in camera feed for Xcode previews.
    var previewFeed: Image? = nil
    
    var body: some View {
        // The camera runs edge to edge; the header floats over it, like the
        // Camera app's top controls.
        cameraView
        .ignoresSafeArea()
        .overlay(alignment: .top) {
            HStack(alignment: .center) {
                Text("Capture")
                    .font(.title2)
                    .fontWeight(.bold)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityFocused($isHeaderFocused)
                Spacer()
                if !usesToolbarRail {
                Button {
                    isSettingsPresented = true
                } label: {
                    Image(systemName: "gearshape")
                        .font(.title3)
                        .fontWeight(.semibold)
                        .frame(width: 44, height: 44)
                        .contentShape([.interaction, .accessibility], .circle)
                        .glassEffect(.regular.interactive(), in: .circle)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Settings")
                }
            }
            .padding(.horizontal)
            .padding(.top, 4)
            .foregroundStyle(.white)
            // Keeps the title legible over bright paper (low-vision users).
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
        .toolbar {
            if usesToolbarRail {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Settings", systemImage: "gearshape") {
                        isSettingsPresented = true
                    }
                }
            }
        }
        // Always dark, like the Camera app, whatever the system appearance:
        // glass over a live feed reads best as dark glass.
        .environment(\.colorScheme, .dark)
        .sheet(isPresented: $isSettingsPresented) {
            SettingsView()
                // Settings follow the system appearance, not the camera's dark one.
                .environment(\.colorScheme, systemColorScheme)
                .presentationDetents([.medium, .large])
        }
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
            if (selectedTab == 1) {
                isHeaderFocused = true
            }
        }
        .onChange(of: AppRouter.shared.returnToRootCount) {
            // An App Intent opened another screen: close the analysis screen or new artwork.
            uiImage = nil
            imageDescription = nil
        }
    }

    private var cameraView: CameraView {
        var view = CameraView(didCapturePhoto: { uiImage in
            self.uiImage = uiImage
        }, selectedTab: $selectedTab, artworks: $artworks)
        view.previewFeed = previewFeed
        return view
    }
}

#Preview("Capture") {
    NavigationStack {
        CameraContainerView(selectedTab: .constant(1), artworks: .constant(samples), previewFeed: Image("preview-artwork"))
    }
}

#Preview("App") {
    TabInterfaceView()
}

extension EnvironmentValues {
    /// The system appearance, kept for screens presented from the always-dark camera.
    @Entry var systemColorScheme: ColorScheme = .light
}
