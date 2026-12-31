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
    
    /// - Parameter initialTab: 0 for the Library, 1 for the camera (the default).
    init(initialTab: Int = 1) {
        _selectedTab = State(initialValue: initialTab)
    }
    
    var body: some View {
        NavigationStack {
            TabView(selection: $selectedTab) {
                // The Library supplies its own title and toolbar to this stack.
                LibraryView(selectedTab: $selectedTab, artworks: $artworks)
                    .tag(0)
                // The camera stays dark in both appearances, like the system Camera app.
                CameraContainerView(selectedTab: $selectedTab, artworks: $artworks)
                    .tag(1)
                    .background(.black)
                    .foregroundStyle(.white)
                    .environment(\.colorScheme, .dark)
                    .ignoresSafeArea(.all)
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            // The navigation bar belongs to the Library; the camera page stays full-bleed.
            .toolbar(selectedTab == 0 ? .visible : .hidden, for: .navigationBar)
        }
        .task {
            // Load (and migrate) the library off the main thread instead of blocking launch.
            if let loaded = try? await ImageManager.shared.loadAllArtworks() {
                artworks = loaded
            }
        }
    }
}

#Preview {
    TabInterfaceView()
}
