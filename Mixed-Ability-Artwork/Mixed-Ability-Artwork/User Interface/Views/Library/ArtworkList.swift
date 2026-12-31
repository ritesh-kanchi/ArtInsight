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
    
    var body: some View {
        ScrollView(.vertical) {
            VStack {
                ForEach(sortedArtworks, id: \.id) { imageDesc in
                    ArtworkListItem(imageDescription: imageDesc)
                }
            }
            .padding(.horizontal)
            // Rows are NavigationLinks; use the label color rather than the accent tint.
            .foregroundStyle(Color.primary)
        }
    }
}

#Preview {
    ArtworkList(artworks: .constant(samples))
}
