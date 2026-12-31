//
//  LibraryView.swift
//  Mixed-Ability-Artwork
//
//  Created by Ritesh Kanchi on 7/22/24.
//

import SwiftUI


struct LibraryView: View {
    
    @State private var searchText = ""
    @State private var searchToggled = false
    
    @Binding var selectedTab: Int
    @Binding var artworks: [ImageDescription]
    
    var body: some View {
        ZStack {
            if searchToggled {
                SearchView(searchText: $searchText, searchToggled: $searchToggled, artworks: $artworks)
            } else {
                ArtworkList(artworks: $artworks)
            }
            LibraryNavbar(searchText: $searchText, searchToggled: $searchToggled, selectedTab: $selectedTab, count: artworks.count)
        }
        .refreshable {
            self.refreshArtworks()
        }
        .onAppear(perform: {
            self.refreshArtworks()
        })
    }
    
    private func refreshArtworks() {
        artworks = ImageManager.shared.getAllImageDescriptions()
    }
}

#Preview {
    // Mirrors TabInterfaceView's container, without the camera tab.
    NavigationStack {
        TabView {
            // ArtworkListItem builds ArtworkDetailView eagerly, which unwraps `author`.
            LibraryView(selectedTab: .constant(0), artworks: .constant(samples.map { sample in
                var artwork = sample
                artwork.author = "Artist"
                return artwork
            }))
            .navigationBarHidden(true)
        }
        .tabViewStyle(.page(indexDisplayMode: .never))
        .ignoresSafeArea(.all, edges: .vertical)
        .background(.black)
        .foregroundStyle(.white)
        .navigationBarHidden(true)
    }
    .environment(\.colorScheme, .dark)
}


struct LibraryNavbar: View {
    
    // TODO: Update to fix focus system
    
    @Binding var searchText: String
    @Binding var searchToggled: Bool
    @Binding var selectedTab: Int
    
    var count: Int
    
    @AccessibilityFocusState private var isHeaderFocused: Bool
    
    var body: some View {
        VStack {
            VStack(spacing: 10) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading) {
                        Text(searchToggled ? "Search" : "Library")
                            .font(.largeTitle)
                            .fontWeight(.bold)
                            .accessibilityAddTraits(.isHeader)
                            .accessibilityFocused($isHeaderFocused)
                        Text("\(count) artwork\(count == 1 ? "" : "s")")
                            .font(.subheadline)
                            .fontWeight(.semibold)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    if searchToggled {
                        Button("Done") {
                            withAnimation {
                                searchToggled = false
                            }
                        }
                        .fontWeight(.medium)
                        .foregroundStyle(.accent)
                        .buttonStyle(.glass)
                    } else {
                        Button(action: {
                            withAnimation {
                                selectedTab = 1
                                searchText = ""
                            }
                        }) {
                            Label("Capture", systemImage: "camera.fill")
                        }
                        .font(.subheadline)
                        .fontWeight(.medium)
                        .foregroundStyle(.white)
                        .buttonStyle(.glass)
                        
                    }
                }
//                SearchBar(searchText: $searchText, searchToggled: $searchToggled)
            }
            .padding()
            .background(LinearGradient(gradient: Gradient(colors: [.black, .black, .clear]), startPoint: .top, endPoint: .bottom))
            Spacer()
                .onDisappear {
                    searchToggled = false
                }
        }
        .onChange(of: selectedTab) {
            if (selectedTab == 0) {
                isHeaderFocused = true
            }
        }
    }
}

struct SearchBar: View {
    
    @Binding var searchText: String
    @Binding var searchToggled: Bool
    
    var body: some View {
        HStack {
            TextField("", text: $searchText, prompt: Text("Search your library...").foregroundStyle(.white.opacity(0.25)))
                .padding(10)
                .padding(.leading, 24)
                .foregroundStyle(.white)
                .glassEffect(.regular.interactive(), in: .capsule)
                .overlay(
                    HStack {
                        Image(systemName: "magnifyingglass")
                            .foregroundStyle(.gray)
                            .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
                            .padding(.leading, 8)
                    })
                .onTapGesture {
                    withAnimation {
                        searchToggled = true
                    }
                }
            
        }
    }
}
