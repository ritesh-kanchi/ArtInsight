//
//  FSImageInsightView.swift
//  Mixed-Ability-Artwork
//
//  Created by Ritesh Kanchi on 11/25/24.
//

import SwiftUI

struct FSImageInsightView: View {

    @Binding var animate: Bool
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
                    .accessibilityAddTraits(.isImage)
                    .accessibilityValue("Image")
                if newImageDescription == nil {
                    Rectangle()
                        .fill(.white)
                        .frame(width: proxy.size.width + 50)
                        .frame(height: 100)
                        .position(x: proxy.size.width / 2, y: animate ? 0 : proxy.size.height - 50)
                        .onAppear {
                            animate = true
                        }
                        .animation(
                            .easeInOut(duration: 2)
                            .repeatForever(autoreverses: true),
                            value: animate
                        )
                        .blur(radius: 20)
                        .blendMode(.overlay)
                        .opacity(0.75)
                        .accessibilityHidden(true)
                        .transition(.opacity)
                }
            }
        }
        .ignoresSafeArea()
        .accessibilityAddTraits(.isImage)
    }
}

//#Preview {
//    FSImageInsightView()
//}
