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
            ContentView()
                // preferredColorScheme (not just the environment value) so the window
                // and its presentations resolve Liquid Glass in dark appearance too.
                .preferredColorScheme(.dark)
                // Keep Spotlight and Siri's artwork names in step with the library.
                .task(priority: .utility) { await ArtworkIndex.refresh() }
        }
    }
}
