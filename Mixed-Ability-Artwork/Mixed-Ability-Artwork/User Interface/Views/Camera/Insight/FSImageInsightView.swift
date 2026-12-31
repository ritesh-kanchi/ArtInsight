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
        ZStack {
            image
                .resizable()
                .aspectRatio(contentMode: .fill)
                .accessibilityAddTraits(.isImage)
                .frame(width: UIScreen.main.bounds.width, height:  UIScreen.main.bounds.height)
                .edgesIgnoringSafeArea(.top)
                .accessibilityValue("Image")
            if newImageDescription == nil {
                Rectangle()
                    .fill(.white)
                    .frame(width: UIScreen.main.bounds.width+50)
                    .frame(height: 100)
                    .position(x: UIScreen.main.bounds.width/2, y: animate ? 0 : UIScreen.main.bounds.height-50)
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
        .accessibilityAddTraits(.isImage)
        .frame(width: UIScreen.main.bounds.width, height:  UIScreen.main.bounds.height)
       
    }
}

//#Preview {
//    FSImageInsightView()
//}
