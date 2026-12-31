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
    @State private var isSettingsPresented = false
    /// Whether the Library's navigation bar shows. It trails `selectedTab`:
    /// changing bar visibility while the pager is still moving changes the
    /// pager's safe area mid-scroll, and the page it's moving to never draws.
    @State private var showsLibraryBar: Bool

    /// - Parameter initialTab: 0 for the Library, 1 for the camera (the default).
    init(initialTab: Int = 1) {
        _selectedTab = State(initialValue: initialTab)
        _showsLibraryBar = State(initialValue: initialTab == 0)
    }

    var body: some View {
        GeometryReader { window in
        NavigationStack {
            TabView(selection: $selectedTab) {
                // The Library supplies its own title and toolbar to this stack.
                LibraryView(selectedTab: $selectedTab, artworks: $artworks)
                    .tag(0)
                // The camera stays dark in both appearances, like the system Camera app.
                CameraContainerView(selectedTab: $selectedTab, artworks: $artworks)
                    // A paging TabView lays its pages out inside the safe area
                    // whatever they ask for, so reach past it into the status bar
                    // and home indicator areas to run the feed edge to edge, and
                    // hand the camera's controls those insets back.
                    .safeAreaPadding(.top, window.safeAreaInsets.top)
                    .safeAreaPadding(.bottom, window.safeAreaInsets.bottom)
                    .padding(.top, -window.safeAreaInsets.top)
                    .padding(.bottom, -window.safeAreaInsets.bottom)
                    .ignoresSafeArea()
                    .background(.black)
                    .foregroundStyle(.white)
                    .environment(\.colorScheme, .dark)
                    .tag(1)
                    .navigationTitleOffRail("Capture")
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            // Vertical only. iPhone Duo's outer display puts system controls in a
            // trailing inset, and a paging TabView that ignores horizontal insets
            // shifts its pages, clipping the library's leading edge.
            .ignoresSafeArea(.all, edges: .vertical)
            // Fills the status bar, home indicator, and Duo rail areas behind the
            // pages: black behind the camera, the system background behind the Library.
            .background {
                (selectedTab == 1 ? Color.black : Color(.systemBackground))
                    .ignoresSafeArea()
            }
            // Light status bar and rail text over the camera in both appearances.
            .toolbarColorScheme(selectedTab == 1 ? .dark : nil, for: .navigationBar)
            // The bar belongs to the Library. The camera page draws its own
            // floating controls and stays full-bleed, except on iPhone Duo's
            // rail, where its toolbar items live in the bar.
            .toolbar(showsLibraryBar || usesToolbarRail ? .visible : .hidden, for: .navigationBar)
            .onChange(of: selectedTab) { _, tab in
                Task {
                    // Hide at once for the camera; show once the Library page has landed.
                    if tab == 0 { try? await Task.sleep(for: .milliseconds(450)) }
                    guard selectedTab == tab else { return }
                    withAnimation(.easeOut(duration: 0.2)) { showsLibraryBar = tab == 0 }
                }
            }
            .navigationDestination(item: $routedArtwork) { artwork in
                ArtworkDetailView(imageDescription: artwork, showSave: false)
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
