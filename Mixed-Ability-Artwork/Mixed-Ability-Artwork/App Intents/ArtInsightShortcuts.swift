//
//  ArtInsightShortcuts.swift
//  Mixed-Ability-Artwork
//
//  The App Shortcuts Siri and Spotlight offer without any setup. Every phrase
//  names the app, as Siri requires. The app's display name is "Art Insight".
//

import AppIntents

struct ArtInsightShortcuts: AppShortcutsProvider {

    static let shortcutTileColor: ShortcutTileColor = .orange

    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: OpenScreenIntent(screen: .camera),
            phrases: [
                "Capture artwork with \(.applicationName)",
                "Capture artwork in \(.applicationName)",
                "Take a photo of artwork with \(.applicationName)",
                "Open the \(.applicationName) camera",
            ],
            shortTitle: "Capture Artwork",
            systemImageName: "camera.viewfinder"
        )

        AppShortcut(
            intent: DescribeArtworkIntent(),
            phrases: [
                "Describe artwork with \(.applicationName)",
                "Describe a photo with \(.applicationName)",
                "Describe my child's artwork with \(.applicationName)",
            ],
            shortTitle: "Describe Artwork",
            systemImageName: "text.below.photo"
        )

        AppShortcut(
            intent: ReadArtworkIntent(),
            phrases: [
                "Read my latest artwork in \(.applicationName)",
                "Read my latest \(.applicationName) artwork",
                "Read \(\.$artwork) in \(.applicationName)",
                "What's my latest artwork in \(.applicationName)",
            ],
            shortTitle: "Read Artwork",
            systemImageName: "speaker.wave.2"
        )

        AppShortcut(
            intent: OpenArtworkIntent(),
            phrases: [
                "Open \(\.$target) in \(.applicationName)",
                "Show \(\.$target) in \(.applicationName)",
                "Open an artwork in \(.applicationName)",
            ],
            shortTitle: "Open Artwork",
            systemImageName: "photo"
        )

        AppShortcut(
            intent: OpenScreenIntent(screen: .library),
            phrases: [
                "Open my \(.applicationName) library",
                "Show my artworks in \(.applicationName)",
            ],
            shortTitle: "Open Library",
            systemImageName: "photo.on.rectangle"
        )
    }
}
