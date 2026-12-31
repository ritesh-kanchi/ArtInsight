//
//  LibraryView.swift
//  Mixed-Ability-Artwork
//
//  Created by Ritesh Kanchi on 7/22/24.
//

import SwiftUI


/// The saved artworks. Uses the enclosing `NavigationStack` (in `TabInterfaceView`) for its
/// large title, subtitle, and toolbar, so VoiceOver gets the system header and button semantics.
struct LibraryView: View {
    
    @Binding var selectedTab: Int
    @Binding var artworks: [ImageDescription]
    
    /// A picture chosen with Import, waiting to be described.
    @State private var importedImage: UIImage?
    /// The artwork created from an imported picture, shown once it is described.
    @State private var importedArtwork: ImageDescription?
    
    @AppStorage(LibraryLayout.storageKey) private var layout: LibraryLayout = .list
    @State private var isSettingsPresented = false
    
    private var countText: String {
        "\(artworks.count) artwork\(artworks.count == 1 ? "" : "s")"
    }
    
    var body: some View {
        Group {
            if artworks.isEmpty {
                ContentUnavailableView {
                    Label("No Artwork Yet", systemImage: "photo.on.rectangle.angled")
                } description: {
                    Text("Capture or import a picture of artwork to get a description.")
                }
            } else {
                switch layout {
                case .list:
                    ArtworkList(artworks: $artworks)
                case .grid:
                    ArtworkGrid(artworks: $artworks)
                }
            }
        }
            .navigationTitle("Library")
            .navigationSubtitle(countText)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        isSettingsPresented = true
                    } label: {
                        Label("Library Settings", systemImage: "gearshape")
                    }
                    .accessibilityHint("Choose whether your library shows a list or a grid.")
                }
                ToolbarItemGroup(placement: .topBarTrailing) {
                    PhotoLibraryImportButton(onImport: { importedImage = $0 })
                    Button {
                        withAnimation {
                            selectedTab = 1
                        }
                    } label: {
                        Label("Capture", systemImage: "camera")
                    }
                    .accessibilityHint("Opens the camera to take a picture of artwork.")
                }
            }
            .sheet(isPresented: $isSettingsPresented) {
                LibrarySettingsView()
                    .presentationDetents([.medium, .large])
            }
            .refreshable {
                await refreshArtworks()
            }
            .onAppear {
                Task { await refreshArtworks() }
            }
            .onChange(of: selectedTab) {
                // Swiping to the Library moves VoiceOver to the top of the screen (the title).
                if selectedTab == 0 {
                    AccessibilityNotification.ScreenChanged(nil).post()
                }
            }
            // Same flow as a camera capture: describe the picture, then open the new artwork.
            .fullScreenCover(item: $importedImage) { uiImage in
                PhotoInsightView(uiImage: uiImage, offersSaveToPhotos: false) { imageDescription in
                    importedImage = nil
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                        importedArtwork = imageDescription
                    }
                }
            }
            .navigationDestination(item: $importedArtwork) { imageDescription in
                ArtworkDetailView(imageDescription: imageDescription, showSave: true)
            }
    }
    
    private func refreshArtworks() async {
        do {
            artworks = try await ImageManager.shared.loadAllArtworks()
        } catch {
            // Keep showing what we have; the store already logged the cause.
        }
    }
}

#Preview {
    TabInterfaceView(initialTab: 0)
}

#Preview("Library") {
    NavigationStack {
        // ArtworkDetailView force-unwraps `author`, which the shared samples leave nil.
        LibraryView(selectedTab: .constant(0), artworks: .constant(samples.map { sample in
            var sample = sample
            sample.author = sample.author ?? "Artist"
            return sample
        }))
    }
}

#Preview("Library, empty") {
    NavigationStack {
        LibraryView(selectedTab: .constant(0), artworks: .constant([]))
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
