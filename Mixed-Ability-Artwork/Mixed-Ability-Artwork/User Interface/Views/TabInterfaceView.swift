//
//  TabInterfaceView.swift
//  Mixed-Ability-Artwork
//
//  Created by Ritesh Kanchi on 7/23/24.
//

import SwiftUI

struct TabInterfaceView: View {
    
    @State private var selectedTab = 1
    @State private var artworks: [ImageDescription]
    /// An artwork opened by an App Intent (Siri, Shortcuts, or Spotlight).
    @State private var routedArtwork: ImageDescription?

    private let router = AppRouter.shared
    
    @Environment(\.usesToolbarRail) private var usesToolbarRail
    
    init() {
        artworks = ImageManager.shared.getAllImageDescriptions()
    }
    
    var body: some View {
        NavigationStack {
            TabView(selection: $selectedTab) {
                LibraryView(selectedTab: $selectedTab, artworks: $artworks)
                    .tag(0)
                    .navigationBarHiddenOffRail()
                    .navigationTitleOffRail("Library")
                CameraContainerView(selectedTab: $selectedTab, artworks: $artworks)
                    // Each page is hosted separately, so the camera can only
                    // run edge to edge if the page itself ignores safe areas.
                    .ignoresSafeArea()
                    .tag(1)
                    .navigationBarHiddenOffRail()
                    .navigationTitleOffRail("Capture")
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            // Vertical only. iPhone Duo's outer display puts system controls in a
            // trailing inset, and a paging TabView that ignores horizontal insets
            // shifts its pages, clipping the library's leading edge.
            .ignoresSafeArea(.all, edges: .vertical)
            .background(.black)
            .foregroundStyle(.white)
            // Shown only where the bar is iPhone Duo's rail, which holds each
            // page's toolbar items; everywhere else the pages draw their own.
            .navigationBarHidden(!usesToolbarRail)
            .navigationDestination(item: $routedArtwork) { artwork in
                ArtworkDetailView(imageDescription: artwork, showSave: false)
            }
        }
        .onChange(of: router.pendingDestination, initial: true) { oldValue, newValue in
            // On the initial call (old == new) the interface was just created, so
            // nothing is open on top of the tabs yet.
            handlePendingDestination(isInitial: oldValue == newValue)
        }
    }

    /// Carries out a navigation request from an App Intent or the Capture Artwork control.
    private func handlePendingDestination(isInitial: Bool) {
        guard let destination = router.takePendingDestination() else { return }

        // Close any open artwork, sheet, or photo analysis before switching screens.
        let hadOpenContent = !isInitial
        if hadOpenContent {
            routedArtwork = nil
            router.returnToRoot()
        }

        switch destination {
        case .camera:
            selectedTab = 1
            announceScreenChange()
        case .library:
            artworks = ImageManager.shared.getAllImageDescriptions()
            selectedTab = 0
            announceScreenChange()
        case .artwork(let id):
            artworks = ImageManager.shared.getAllImageDescriptions()
            selectedTab = 0
            guard let artwork = ImageManager.shared.getImageDescription(fileName: id) else { return }
            Task {
                // Let any closing navigation finish before pushing the artwork.
                if hadOpenContent { try? await Task.sleep(for: .milliseconds(600)) }
                routedArtwork = artwork
            }
        }
    }

    /// Moves VoiceOver to the top of the new screen, as when someone switches tabs themselves.
    private func announceScreenChange() {
        Task {
            try? await Task.sleep(for: .milliseconds(600))
            UIAccessibility.post(notification: .screenChanged, argument: nil)
        }
    }
}

#Preview {
    TabInterfaceView()
}
