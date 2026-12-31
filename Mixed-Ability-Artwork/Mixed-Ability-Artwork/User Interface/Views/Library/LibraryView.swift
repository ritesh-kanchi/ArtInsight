//
//  LibraryView.swift
//  Mixed-Ability-Artwork
//
//  Created by Ritesh Kanchi on 7/22/24.
//

import SwiftUI


/// The saved artworks. Uses its own `NavigationStack` (in `TabInterfaceView`) for its
/// large title, subtitle, and toolbar, so VoiceOver gets the system header and button semantics.
struct LibraryView: View {
    
    @Binding var selectedTab: Int
    @Binding var artworks: [ImageDescription]
    
    /// A picture chosen with Import, waiting to be described.
    @State private var importedImage: UIImage?
    /// The artwork created from an imported picture, shown once it is described.
    @State private var importedArtwork: ImageDescription?
    
    @AppStorage(LibraryLayout.storageKey) private var layout: LibraryLayout = .list
    @Environment(\.showSettings) private var showSettings
    
    @State private var searchText = ""
    @State private var artistFilter: ArtistFilter = .all
    
    // Long-press menu actions.
    @State private var sharing: ImageWrapper?
    @State private var photoSaveResult: PhotoSaveResult?
    
    private var artists: [LibraryFilter.Artist] { LibraryFilter.artists(in: artworks) }
    
    private var shownArtworks: [ImageDescription] {
        LibraryFilter.apply(to: artworks, search: searchText, artist: artistFilter)
    }
    
    private var isFiltering: Bool {
        artistFilter != .all || !searchText.trimmingCharacters(in: .whitespaces).isEmpty
    }
    
    private var countText: String {
        let total = "\(artworks.count) artwork\(artworks.count == 1 ? "" : "s")"
        guard isFiltering else { return total }
        var text = "\(shownArtworks.count) of \(total)"
        if let name = artistName(for: artistFilter) { text += " · \(name)" }
        return text
    }
    
    /// The name shown for a filter, or nil for All Artists.
    private func artistName(for filter: ArtistFilter) -> String? {
        switch filter {
        case .all: nil
        case .unnamed: "No Artist Name"
        case .artist(let key): artists.first { $0.key == key }?.name
        }
    }
    
    var body: some View {
        let shown = shownArtworks
        Group {
            if artworks.isEmpty {
                ContentUnavailableView {
                    Label("No Artwork Yet", systemImage: "photo.on.rectangle.angled")
                } description: {
                    Text("Capture or import a picture of artwork to get a description.")
                }
            } else if shown.isEmpty {
                noResults
            } else {
                switch layout {
                case .list:
                    ArtworkList(artworks: .constant(shown))
                case .grid:
                    ArtworkGrid(artworks: .constant(shown))
                }
            }
        }
            .environment(\.artworkActions, artworkActions)
            .overlay(alignment: .bottom) {
                if let photoSaveResult {
                    PhotoSaveStatusView(result: photoSaveResult)
                        .padding(.bottom, 12)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .sheet(item: $sharing) { wrapper in
                ActivityViewController(imageWrapper: wrapper)
            }
            .navigationTitle("Library")
            .navigationSubtitle(countText)
            .searchable(text: $searchText, prompt: "Titles, artists, descriptions")
            .onChange(of: artistFilter) {
                announceFilter()
            }
            .onChange(of: artists) {
                // The filtered artist's last artwork was deleted or renamed.
                if case .artist(let key) = artistFilter, !artists.contains(where: { $0.key == key }) {
                    artistFilter = .all
                } else if artistFilter == .unnamed, !artworks.contains(where: { LibraryFilter.artistKey($0.author) == nil }) {
                    artistFilter = .all
                }
            }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        showSettings()
                    } label: {
                        Label("Settings", systemImage: "gearshape")
                    }
                    .accessibilityHint("Library layout, Apple Intelligence, and export.")
                }
                ToolbarItemGroup(placement: .topBarTrailing) {
                    // Only worth offering with more than one artist (or while a filter is on).
                    if artists.count + (hasUnnamed ? 1 : 0) > 1 || artistFilter != .all {
                        artistMenu
                    }
                    PhotoLibraryImportButton(onImport: { importedImage = $0 })
                    Button {
                        // The Library shrinks back into the camera's Library button.
                        selectedTab = 1
                    } label: {
                        Label("Capture", systemImage: "camera")
                    }
                    .accessibilityHint("Opens the camera to take a picture of artwork.")
                }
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
    
    private var artworkActions: ArtworkActions {
        ArtworkActions(
            share: { artwork in
                sharing = ImageWrapper(text: artwork.currentDescription, image: artwork.uiImage)
            },
            saveToPhotos: saveToPhotos,
            delete: delete
        )
    }
    
    private func delete(_ artwork: ImageDescription) {
        ImageManager.shared.deleteDirIfExists(for: artwork.id)
        withAnimation {
            artworks.removeAll { $0.id == artwork.id }
        }
        AccessibilityAnnouncer.announce("Deleted \(artwork.displayName).")
        // Take it out of Spotlight and Siri too. Runs after the delete on the store's queue.
        Task { await ArtworkIndex.refresh() }
    }
    
    private func saveToPhotos(_ artwork: ImageDescription) {
        let fileURL = ImageManager.shared.imageFileURL(for: artwork.id)
        Task { @MainActor in
            let result: PhotoSaveResult
            do {
                try await PhotoLibrarySaver.save(image: artwork.uiImage, fileURL: fileURL)
                result = .saved
            } catch {
                result = .failed(error as? PhotoSaveError ?? .saveFailed(underlying: error))
            }
            withAnimation { photoSaveResult = result }
            AccessibilityAnnouncer.announce(result.announcement)
            // Same timing as the artwork screen: failures stay up longer so there's time to read them.
            try? await Task.sleep(for: result.isSuccess ? .seconds(3) : .seconds(8))
            if photoSaveResult == result {
                withAnimation { photoSaveResult = nil }
            }
        }
    }
    
    private var hasUnnamed: Bool {
        artworks.contains { LibraryFilter.artistKey($0.author) == nil }
    }
    
    private var artistMenu: some View {
        Menu {
            Picker("Artist", selection: $artistFilter) {
                Text("All Artists").tag(ArtistFilter.all)
                ForEach(artists) { artist in
                    Text(artist.name).tag(ArtistFilter.artist(artist.key))
                }
                if hasUnnamed {
                    Text("No Artist Name").tag(ArtistFilter.unnamed)
                }
            }
            .pickerStyle(.inline)
        } label: {
            Label("Filter by Artist",
                  systemImage: artistFilter == .all ? "line.3.horizontal.decrease" : "line.3.horizontal.decrease.circle.fill")
        }
        // A toolbar menu drops accessibility values, so the label carries the
        // current artist: "Filter by Artist, Maya".
        .accessibilityLabel(artistName(for: artistFilter).map { "Filter by Artist, \($0)" } ?? "Filter by Artist")
        .accessibilityIdentifier("artistFilter")
    }
    
    @ViewBuilder
    private var noResults: some View {
        let query = searchText.trimmingCharacters(in: .whitespaces)
        if !query.isEmpty {
            ContentUnavailableView.search(text: query)
        } else {
            ContentUnavailableView {
                Label("No Artwork", systemImage: "line.3.horizontal.decrease")
            } description: {
                Text("No artwork matches this filter.")
            } actions: {
                Button("Show All Artists") { artistFilter = .all }
            }
        }
    }
    
    /// The list changes without moving VoiceOver, so say what it now shows.
    private func announceFilter() {
        let count = shownArtworks.count
        let noun = "artwork\(count == 1 ? "" : "s")"
        let message: String
        switch artistFilter {
        case .all: message = "Showing all artists, \(count) \(noun)."
        case .unnamed: message = "Showing \(count) \(noun) with no artist name."
        case .artist: message = "Showing \(count) \(noun) by \(artistName(for: artistFilter) ?? "")."
        }
        AccessibilityNotification.Announcement(message).post()
    }
    
    private func refreshArtworks() async {
        do {
            artworks = try await ImageManager.shared.loadAllArtworks()
        } catch {
            // Keep showing what we have; the store already logged the cause.
        }
    }
}

/// Which artist's artworks the Library shows.
enum ArtistFilter: Hashable {
    case all
    /// Artworks with no artist name.
    case unnamed
    /// One artist, by `LibraryFilter.artistKey`.
    case artist(String)
}

/// Search and artist filtering for the Library, kept free of views so it can be tested.
enum LibraryFilter {
    
    struct Artist: Identifiable, Hashable {
        /// Case- and accent-folded, so "Maya" and "maya " are one artist.
        let key: String
        /// The spelling on the most recent artwork.
        let name: String
        let count: Int
        var id: String { key }
    }
    
    /// Nil when the artwork has no artist name.
    static func artistKey(_ author: String?) -> String? {
        let trimmed = (author ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        return trimmed.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
    }
    
    /// Every named artist, alphabetical.
    static func artists(in artworks: [ImageDescription]) -> [Artist] {
        var names: [String: (name: String, date: Date, count: Int)] = [:]
        for artwork in artworks {
            guard let key = artistKey(artwork.author) else { continue }
            let name = artwork.author!.trimmingCharacters(in: .whitespacesAndNewlines)
            let date = artwork.dateTaken ?? .distantPast
            if let existing = names[key] {
                let newer = date > existing.date
                names[key] = (newer ? name : existing.name, max(date, existing.date), existing.count + 1)
            } else {
                names[key] = (name, date, 1)
            }
        }
        return names
            .map { Artist(key: $0.key, name: $0.value.name, count: $0.value.count) }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }
    
    /// The artworks by `artist` that match every word of `search`, in any of title,
    /// artist, description, or the month and year they were taken.
    static func apply(to artworks: [ImageDescription], search: String, artist: ArtistFilter) -> [ImageDescription] {
        let words = search.split(whereSeparator: \.isWhitespace).map(String.init)
        return artworks.filter { artwork in
            switch artist {
            case .all: break
            case .unnamed: guard artistKey(artwork.author) == nil else { return false }
            case .artist(let key): guard artistKey(artwork.author) == key else { return false }
            }
            guard !words.isEmpty else { return true }
            let fields = searchableText(of: artwork)
            return words.allSatisfy { word in fields.contains { $0.localizedStandardContains(word) } }
        }
    }
    
    private static func searchableText(of artwork: ImageDescription) -> [String] {
        var fields = [artwork.name ?? "", artwork.author ?? "", artwork.descriptiveDescription, artwork.creativeDescription]
        if let date = artwork.dateTaken {
            fields.append(date.formatted(.dateTime.month(.wide).year()))
        }
        return fields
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
