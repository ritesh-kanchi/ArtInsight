//
//  TabInterfaceView.swift
//  Mixed-Ability-Artwork
//
//  Created by Ritesh Kanchi on 7/23/24.
//

import SwiftUI

struct TabInterfaceView: View {

    @State private var selectedTab: Int
    @State private var artworks: [ImageDescription] = []
    /// An artwork opened by an App Intent (Siri, Shortcuts, or Spotlight).
    @State private var routedArtwork: ImageDescription?

    private let router = AppRouter.shared

    @Environment(\.usesToolbarRail) private var usesToolbarRail
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isSettingsPresented = false
    
    /// The camera and its live feed, shared by the camera's controls and
    /// the feed it draws.
    @StateObject private var cameraModel = DataModel()

    /// - Parameter initialTab: 0 for the Library, 1 for the camera (the default).
    init(initialTab: Int = 1) {
        _selectedTab = State(initialValue: initialTab)
    }

    var body: some View {
        NavigationStack {
            // No swiping between the screens: a swipe while aiming at artwork
            // could leave the camera by accident. The camera's Library button
            // and the Library's Capture button switch screens.
            ZStack {
                // The live feed, edge to edge, under iPhone Duo's rail too.
                // It keeps running under the Library.
                ViewfinderView(model: cameraModel)
                // Always there, so the screens the camera opens (photo
                // analysis, the new artwork) stay open while the Library
                // shows; it draws its controls only while the camera shows.
                // Dark in both appearances, like the system Camera app.
                CameraContainerView(selectedTab: $selectedTab, artworks: $artworks, model: cameraModel)
                    .foregroundStyle(.white)
                    .environment(\.colorScheme, .dark)
                if selectedTab == 0 {
                    // The Library supplies its own title and toolbar to this stack,
                    // and covers the camera, bars and all.
                    LibraryView(selectedTab: $selectedTab, artworks: $artworks)
                        .background(Color(.systemBackground))
                        .transition(reduceMotion ? .opacity : .move(edge: .leading))
                }
            }
            // The camera's title, set out here: the camera stays under the
            // Library, and a title set on it would hide the Library's own.
            .navigationTitleOffRail("Capture")
            // Light status bar and rail text over the camera in both appearances.
            .toolbarColorScheme(selectedTab == 1 ? .dark : nil, for: .navigationBar)
            // The bar belongs to the Library. The camera draws its own
            // floating controls and stays full-bleed, except on iPhone Duo's
            // rail, where its toolbar items live in the bar.
            .toolbar(selectedTab == 0 || usesToolbarRail ? .visible : .hidden, for: .navigationBar)
            .navigationDestination(item: $routedArtwork) { artwork in
                ArtworkDetailView(imageDescription: artwork, showSave: false)
            }
            .onChange(of: selectedTab) {
                // Opening the Library moves VoiceOver to the top of the screen
                // (its title), as opening the camera does. The Library can't
                // post this itself: it is created as it opens.
                if selectedTab == 0 {
                    AccessibilityNotification.ScreenChanged(nil).post()
                }
            }
        }
        .environment(\.showSettings, { isSettingsPresented = true })
        .sheet(isPresented: $isSettingsPresented) {
            SettingsView()
        }
        .task {
            // Load (and migrate) the library off the main thread instead of blocking launch.
            if let loaded = try? await ImageManager.shared.loadAllArtworks() {
                artworks = loaded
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
            selectedTab = 0
            Task { await reloadArtworks() }
            announceScreenChange()
        case .artwork(let id):
            selectedTab = 0
            Task {
                await reloadArtworks()
                guard let artwork = try? await ImageManager.shared.loadArtwork(id: id) else { return }
                // Let any closing navigation finish before pushing the artwork.
                if hadOpenContent { try? await Task.sleep(for: .milliseconds(600)) }
                routedArtwork = artwork
            }
        }
    }

    private func reloadArtworks() async {
        if let loaded = try? await ImageManager.shared.loadAllArtworks() {
            artworks = loaded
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

#Preview("Camera") {
    TabInterfaceView()
}

#Preview("Library") {
    TabInterfaceView(initialTab: 0)
}
