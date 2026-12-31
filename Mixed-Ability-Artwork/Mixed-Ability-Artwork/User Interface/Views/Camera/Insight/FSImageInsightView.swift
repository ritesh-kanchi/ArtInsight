//
//  FSImageInsightView.swift
//  Mixed-Ability-Artwork
//
//  Created by Ritesh Kanchi on 11/25/24.
//

import SwiftUI

struct FSImageInsightView: View {

    @Binding var newImageDescription: ImageDescription?

    var image: Image

    var body: some View {
        // Size to the scene's own bounds. UIScreen.main can describe the other
        // display on iPhone Duo, which left this backdrop short of the edges.
        GeometryReader { proxy in
            ZStack {
                image
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(width: proxy.size.width, height: proxy.size.height)
                    .clipped()
                    .scanningLight(newImageDescription == nil, period: 4)
                    .accessibilityAddTraits(.isImage)
                    .accessibilityValue("Image")
            }
        }
        .ignoresSafeArea()
        .accessibilityAddTraits(.isImage)
    }
}

//#Preview {
//    FSImageInsightView()
//}
