//
//  ArtworkImage.swift
//  Mixed-Ability-Artwork
//
//  Created by Ritesh Kanchi on 8/10/24.
//

import SwiftUI

struct ArtworkImage: View {

    @Binding var regenerating: Bool

    var image: Image

    var body: some View {
        image
            .resizable()
            .aspectRatio(contentMode: .fit)
            .scanningLight(regenerating, period: 5)
            .accessibilityAddTraits(.isImage)
            // A 3:4 portrait frame, the capture format, sized to the space the
            // parent offers rather than to a screen. On iPhone Duo's wider, shorter
            // displays it shrinks to fit the height instead of overflowing.
            // Top-aligned, so a landscape picture sits just under the navigation
            // bar instead of floating mid-frame above the sheet.
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .aspectRatio(3 / 4, contentMode: .fit)
    }
}

#Preview {
    VStack {
        Spacer()
        ArtworkImage(regenerating: .constant(true), image: Image("Placeholder"))
        Spacer()
    }
    .foregroundStyle(.white)
    .background(.black)
}
