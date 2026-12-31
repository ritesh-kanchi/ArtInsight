//
//  ArtworkList.swift
//  Mixed-Ability-Artwork
//
//  Created by Ritesh Kanchi on 7/22/24.
//

import SwiftUI

struct ArtworkList: View {
    
    @Binding var artworks: [ImageDescription]
    
    private var sortedArtworks: [ImageDescription] {
        artworks.sorted { $0.dateTaken! > $1.dateTaken! }
    }
    
    /// A `List` rather than a stack, for swipe to delete. Styled to look like the stack it replaced.
    var body: some View {
        List(sortedArtworks, id: \.id) { imageDesc in
            ArtworkListItem(imageDescription: imageDesc)
                .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16))
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        // Rows are NavigationLinks; use the label color rather than the accent tint.
        .foregroundStyle(Color.primary)
    }
}

#Preview {
    ArtworkList(artworks: .constant(samples))
}
