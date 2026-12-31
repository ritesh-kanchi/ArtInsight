//
//  ArtworkImage.swift
//  Mixed-Ability-Artwork
//
//  Created by Ritesh Kanchi on 8/10/24.
//

import SwiftUI

struct ArtworkImage: View {

    var image: Image

    var body: some View {
        image
            .resizable()
            .aspectRatio(contentMode: .fit)
            .accessibilityAddTraits(.isImage)
            // As large as fits the space the parent offers, centred in it. The
            // detail screen offers the space above its sheet, so the picture
            // sits in the middle of what's visible and follows the sheet.
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

#Preview {
    VStack {
        Spacer()
        ArtworkImage(image: Image("Placeholder"))
        Spacer()
    }
    .foregroundStyle(.white)
    .background(.black)
}
