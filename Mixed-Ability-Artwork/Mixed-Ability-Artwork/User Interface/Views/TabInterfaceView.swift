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
    
    /// An artwork just described from a camera photo, opened in the Library.
    @State private var newArtwork: ImageDescription?
    /// Settings opened from the Library, which is presented over the camera.
    @State private var isLibrarySettingsPresented = false
    /// The Library grows out of the camera's Library button.
    @Namespace private var libraryTransition
    /// The camera's controls, removed while the Library covers them (see
    /// `CameraContainerView.showsControls`).
    @State private var showsCameraControls = true

    @AppStorage(Welcome.storageKey) private var hasSeenWelcome = false
    /// What ArtInsight does, over the camera on the first launch.
    @State private var isWelcomePresented = false

    /// - Parameter initialTab: 0 for the Library, 1 for the camera (the default).
    init(initialTab: Int = 1) {
        _selectedTab = State(initialValue: initialTab)
    }
    
    private var isLibraryPresented: Binding<Bool> {
        Binding(get: { selectedTab == 0 }, set: { $0 ? (selectedTab = 0) : closeLibrary() })
    }
    
    /// The Library's view of the selected screen: its Capture button closes it.
    private var librarySelectedTab: Binding<Int> {
        Binding(get: { selectedTab }, set: { $0 == 1 ? closeLibrary() : (selectedTab = $0) })
    }
    
    /// Brings the camera's controls back, then closes the Library, so it
    /// has the Library button to shrink into.
    private func closeLibrary() {
        showsCameraControls = true
        Task {
            try? await Task.sleep(for: .milliseconds(50))
            selectedTab = 1
        }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                // The live feed, edge to edge, under iPhone Duo's rail too.
                ViewfinderView(model: cameraModel)
                // Dark in both appearances, like the system Camera app.
                CameraContainerView(selectedTab: $selectedTab, artworks: $artworks, model: cameraModel,
                                    showNewArtwork: showNewArtwork, showsControls: showsCameraControls)
                    .environment(\.controlRotation, cameraModel.controlRotation)
                    // The camera's access prompt waits for the welcome sheet.
                    .environment(\.isCameraOnHold, !hasSeenWelcome)
                    .foregroundStyle(.white)
                    .environment(\.colorScheme, .dark)
            }
            .navigationTitleOffRail("Capture")
            // Light status bar and rail text over the camera in both appearances.
            .toolbarColorScheme(.dark, for: .navigationBar)
            // The camera draws its own floating controls and stays
            // full-bleed, except on iPhone Duo's rail, where its toolbar
            // items live in the bar.
            .toolbar(usesToolbarRail ? .visible : .hidden, for: .navigationBar)
        }
        .environment(\.libraryTransition, libraryTransition)
        // The Library grows out of the camera's Library button and shrinks
        // back into it, like Photos from the Camera app's thumbnail, with
        // its title, toolbar and status bar. A crossfade with Reduce Motion.
        // No swiping between the screens: a swipe while aiming at artwork
        // could leave the camera by accident. The camera's Library button
        // and the Library's Capture button switch screens.
        .fullScreenCover(isPresented: isLibraryPresented) {
            NavigationStack {
                LibraryView(selectedTab: librarySelectedTab, artworks: $artworks)
                    .navigationDestination(item: $routedArtwork) { artwork in
                        ArtworkDetailView(imageDescription: artwork, showSave: false)
                    }
                    .navigationDestination(item: $newArtwork) { artwork in
                        ArtworkDetailView(imageDescription: artwork, showSave: true)
                    }
            }
            .environment(\.showSettings, { isLibrarySettingsPresented = true })
            .sheet(isPresented: $isLibrarySettingsPresented) {
                SettingsView()
            }
            .interactiveDismissDisabled()
            .navigationTransition(reduceMotion
                ? AnyNavigationTransition(.crossFade)
                : AnyNavigationTransition(.zoom(sourceID: LibraryButton.transitionID, in: libraryTransition)))
        }
        .environment(\.showSettings, { isSettingsPresented = true })
        .sheet(isPresented: $isSettingsPresented) {
            SettingsView()
        }
        // Closing it any way counts as seen, and lets the camera start.
        .sheet(isPresented: $isWelcomePresented, onDismiss: { hasSeenWelcome = true }) {
            WelcomeView()
        }
        .onChange(of: selectedTab) {
            // Once the Library has grown over the camera's controls.
            guard selectedTab == 0 else { return }
            Task {
                try? await Task.sleep(for: .milliseconds(700))
                if selectedTab == 0 { showsCameraControls = false }
            }
        }
        .task {
            // Over the camera only: not when Siri or Shortcuts opened the
            // Library or an artwork, which would have to close it first.
            if !hasSeenWelcome && selectedTab == 1 {
                isWelcomePresented = true
            } else {
                hasSeenWelcome = true
            }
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
        isWelcomePresented = false
        if hadOpenContent {
            routedArtwork = nil
            newArtwork = nil
            router.returnToRoot()
        }

        switch destination {
        case .camera:
            closeLibrary()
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

    /// Opens a newly described artwork: the Library grows out of the Library
    /// button, then the artwork slides in over it.
    private func showNewArtwork(_ artwork: ImageDescription) {
        selectedTab = 0
        Task {
            try? await Task.sleep(for: .milliseconds(500))
            newArtwork = artwork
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

extension EnvironmentValues {
    /// Where the Library's zoom transition is defined (see `LibraryButton`).
    @Entry var libraryTransition: Namespace.ID?
    /// Keeps the camera off until the first-launch welcome sheet closes, so
    /// its access prompt doesn't cover the sheet.
    @Entry var isCameraOnHold = false
}

#Preview("Camera") {
    TabInterfaceView()
}

#Preview("Library") {
    TabInterfaceView(initialTab: 0)
}
