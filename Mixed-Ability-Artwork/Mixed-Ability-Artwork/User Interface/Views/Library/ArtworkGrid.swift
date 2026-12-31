//
//  ArtworkGrid.swift
//  Mixed-Ability-Artwork
//
//  The grid layout for the Library, chosen in Library Settings.
//

import SwiftUI

/// How the Library shows artworks. Stored in `UserDefaults` via `@AppStorage`.
enum LibraryLayout: String, CaseIterable, Identifiable {
    case list
    case grid

    static let storageKey = "libraryLayout"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .list: return "List"
        case .grid: return "Grid"
        }
    }

    var systemImage: String {
        switch self {
        case .list: return "list.bullet"
        case .grid: return "square.grid.2x2"
        }
    }
}

struct ArtworkGrid: View {

    @Binding var artworks: [ImageDescription]

    /// Two columns on iPhone, more on wider screens. Grows with Dynamic Type so tiles stay readable.
    @ScaledMetric(relativeTo: .headline) private var minimumTileWidth: CGFloat = 150

    private var sortedArtworks: [ImageDescription] {
        artworks.sorted { ($0.dateTaken ?? .distantPast) > ($1.dateTaken ?? .distantPast) }
    }

    var body: some View {
        ScrollView(.vertical) {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: minimumTileWidth), spacing: 12, alignment: .top)],
                      alignment: .leading, spacing: 20) {
                ForEach(sortedArtworks, id: \.id) { artwork in
                    ArtworkGridItem(imageDescription: artwork)
                }
            }
            .padding(.horizontal)
            .foregroundStyle(Color.primary)
        }
    }
}

struct ArtworkGridItem: View {

    var imageDescription: ImageDescription


    private var name: String {
        (imageDescription.name ?? "").replacingOccurrences(of: "-", with: " ")
    }

    private var author: String? {
        guard let author = imageDescription.author, !author.isEmpty else { return nil }
        return author
    }

    var body: some View {
        NavigationLink(destination: ArtworkDetailView(imageDescription: imageDescription, showSave: false)) {
            VStack(alignment: .leading, spacing: 6) {
                Color.clear
                    .aspectRatio(3 / 4, contentMode: .fit)
                    .overlay {
                        imageDescription.image
                            .resizable()
                            .scaledToFill()
                    }
                    .clipShape(.rect(cornerRadius: 12, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(Color.primary.opacity(0.1), lineWidth: 1)
                    }
                Text(name)
                    .font(.headline)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                if let author {
                    Text("By \(author)")
                        .font(.caption)
                        .fontWeight(.medium)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .contentShape(.contextMenuPreview, .rect(cornerRadius: 12, style: .continuous))
        .artworkContextMenu(imageDescription, cornerRadius: 12)
        // The link is already one VoiceOver button; just replace what it reads, like the list rows.
        .accessibilityLabel("Open \(name) Artwork")
        .accessibilityValue(author.map { "By \($0)" } ?? "")
        .simultaneousGesture(TapGesture().onEnded {
            let formatter = DateFormatter()
            formatter.dateFormat = "yyyy-MM-dd"
        })
    }
}

/// Library settings, presented as a sheet from the Library toolbar.
#Preview("Grid") {
    NavigationStack {
        ArtworkGrid(artworks: .constant(samples.map { sample in
            var sample = sample
            sample.author = sample.author ?? "Artist"
            return sample
        }))
        .navigationTitle("Library")
    }
}
