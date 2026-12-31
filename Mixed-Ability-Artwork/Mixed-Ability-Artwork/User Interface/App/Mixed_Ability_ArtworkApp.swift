//
//  Mixed_Ability_ArtworkApp.swift
//  Mixed-Ability-Artwork
//
//  Created by Melanie Kneitmix on 5/3/24.
//

import SwiftUI

@main
struct Mixed_Ability_ArtworkApp: App {
    var body: some Scene {
        WindowGroup {
            // Follows the system Light/Dark setting. Only the camera and the full-screen
            // photo analysis stay dark, like the system Camera app.
            ContentView()
                // Keep Spotlight and Siri's artwork names in step with the library.
                .task(priority: .utility) { await ArtworkIndex.refresh() }
        }
    }
}
