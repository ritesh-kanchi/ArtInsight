//
//  OpenScreenIntent.swift
//  Mixed-Ability-Artwork
//
//  Opens the app to the camera or the library. Used by the "Capture artwork"
//  shortcut and by the Capture Artwork control in Control Center, on the Lock
//  Screen, and on the Action button.
//
//  Member of both the app and the ArtInsightControls extension: a control can
//  only open its app when the `OpenIntent` it runs belongs to both targets.
//

import AppIntents

/// The parts of the app an intent can open.
enum AppScreen: String, AppEnum {
    case camera
    case library

    static let typeDisplayRepresentation = TypeDisplayRepresentation(
        name: "Art Insight Screen",
        numericFormat: "\(placeholder: .int) screens"
    )

    static let caseDisplayRepresentations: [AppScreen: DisplayRepresentation] = [
        .camera: DisplayRepresentation(
            title: "Camera",
            subtitle: "Photograph a new artwork",
            image: .init(systemName: "camera")
        ),
        .library: DisplayRepresentation(
            title: "Library",
            subtitle: "Your saved artworks",
            image: .init(systemName: "photo.on.rectangle")
        ),
    ]
}

struct OpenScreenIntent: OpenIntent {
    static let title: LocalizedStringResource = "Open Art Insight"

    static let description = IntentDescription(
        "Opens Art Insight to the camera, ready to photograph your child's artwork, or to your library of saved artworks.",
        categoryName: "Navigation",
        searchKeywords: ["camera", "capture", "photo", "library", "artwork"]
    )

    @Parameter(
        title: "Screen",
        description: "Which part of Art Insight to open.",
        default: .camera
    )
    var target: AppScreen

    static var parameterSummary: some ParameterSummary {
        Summary("Open \(\.$target)")
    }

    init() {}

    init(screen: AppScreen) {
        self.target = screen
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        switch target {
        case .camera: AppRouter.shared.navigate(to: .camera)
        case .library: AppRouter.shared.navigate(to: .library)
        }
        return .result()
    }
}
