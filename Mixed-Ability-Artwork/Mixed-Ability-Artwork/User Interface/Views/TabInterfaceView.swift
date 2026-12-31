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
                    .tag(1)
                    .navigationBarHidden(true)
                    .navigationTitleOffRail("Capture")
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            // Vertical only. iPhone Duo's outer display puts system controls in a
            // trailing inset, and a paging TabView that ignores horizontal insets
            // shifts its pages, clipping the library's leading edge.
            .ignoresSafeArea(.all, edges: .vertical)
            .background(.black)
            .foregroundStyle(.white)
            // On iPhone Duo's outer display, the library's bar is the rail that
            // holds its controls. The camera has none there, and an empty bar
            // would fall back to a horizontal one, so it stays hidden.
            .navigationBarHidden(!(usesToolbarRail && selectedTab == 0))
        }
    }
}

#Preview {
    TabInterfaceView()
}
