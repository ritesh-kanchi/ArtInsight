//
//  ArtworkIntents.swift
//  Mixed-Ability-Artwork
//
//  Intents that describe new artwork and open or read saved artwork.
//

import AppIntents
import FoundationModels
import UIKit

// MARK: - Shared

/// Which description Siri reads aloud.
enum DescriptionReading: String, AppEnum {
    case descriptive
    case creative
    case both

    static let typeDisplayRepresentation = TypeDisplayRepresentation(
        name: "Description",
        numericFormat: "\(placeholder: .int) descriptions"
    )

    static let caseDisplayRepresentations: [DescriptionReading: DisplayRepresentation] = [
        .descriptive: DisplayRepresentation(title: "Descriptive", subtitle: "What's in the artwork, described literally"),
        .creative: DisplayRepresentation(title: "Creative", subtitle: "An imaginative take on what the artwork shows"),
        .both: DisplayRepresentation(title: "Descriptive and Creative", subtitle: "Both descriptions, descriptive first"),
    ]

    /// The spoken dialog: always the title first, then the chosen description.
    func dialog(title: String, descriptive: String, creative: String, suffix: String? = nil) -> IntentDialog {
        var parts = [title.hasSuffix(".") ? title : "\(title)."]
        switch self {
        case .descriptive: parts.append(descriptive)
        case .creative: parts.append(creative)
        case .both: parts += [descriptive, creative]
        }
        if let suffix { parts.append(suffix) }
        return IntentDialog(stringLiteral: parts.joined(separator: " "))
    }
}

enum ArtInsightIntentError: Error, CustomLocalizedStringResourceConvertible {
    case unreadableImage
    case noArtworks
    case artworkNotFound
    case describeFailed

    var localizedStringResource: LocalizedStringResource {
        switch self {
        case .unreadableImage: "Art Insight couldn't read that file as an image. Try a photo instead."
        case .noArtworks: "You don't have any saved artworks yet. Open Art Insight to photograph one."
        case .artworkNotFound: "Art Insight couldn't find that artwork. It may have been deleted."
        case .describeFailed: "Art Insight couldn't describe that artwork. Try again in a moment."
        }
    }
}

// MARK: - Describe artwork

/// The result of describing an artwork, returned to Shortcuts so later actions
/// can use the title and each description separately.
struct DescribedArtwork: TransientAppEntity {
    static let typeDisplayRepresentation = TypeDisplayRepresentation(
        name: "Artwork Description",
        numericFormat: "\(placeholder: .int) artwork descriptions"
    )

    @Property(title: "Title")
    var title: String

    @Property(title: "Descriptive Description")
    var descriptiveDescription: String

    @Property(title: "Creative Description")
    var creativeDescription: String

    @Property(title: "Saved to Library")
    var isSaved: Bool

    init() {
        title = ""
        descriptiveDescription = ""
        creativeDescription = ""
        isSaved = false
    }

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(title)", subtitle: "\(descriptiveDescription)")
    }
}

struct DescribeArtworkIntent: AppIntent {
    static let title: LocalizedStringResource = "Describe Artwork"

    static let description = IntentDescription(
        "Describes a photo of your child's artwork with a title, a literal descriptive description, and an imaginative creative description, then reads the title and description aloud. Uses Apple Intelligence on device, so it needs Apple Intelligence turned on.",
        categoryName: "Artwork",
        searchKeywords: ["describe", "drawing", "painting", "picture", "photo", "artwork"]
    )

    /// Runs in the background so Siri can answer without opening the app. If the
    /// on-device model limits background use, the intent asks to continue in the app.
    static let supportedModes: IntentModes = [.background, .foreground(.dynamic)]

    @Parameter(
        title: "Image",
        description: "A photo of the artwork to describe.",
        supportedContentTypes: [.image],
        requestValueDialog: "Which photo of the artwork should I describe?",
        inputConnectionBehavior: .connectToPreviousIntentResult
    )
    var image: IntentFile

    @Parameter(
        title: "Read Aloud",
        description: "Which description to read after the title.",
        default: .descriptive
    )
    var reading: DescriptionReading

    @Parameter(
        title: "Save to Library",
        description: "Also save the artwork and its descriptions to your Art Insight library.",
        default: false
    )
    var saveToLibrary: Bool

    static var parameterSummary: some ParameterSummary {
        Summary("Describe \(\.$image)") {
            \.$reading
            \.$saveToLibrary
        }
    }

    init() {}

    init(image: IntentFile, reading: DescriptionReading = .descriptive, saveToLibrary: Bool = false) {
        self.image = image
        self.reading = reading
        self.saveToLibrary = saveToLibrary
    }

    func perform() async throws -> some IntentResult & ReturnsValue<DescribedArtwork> & ProvidesDialog {
        guard let uiImage = UIImage(data: image.data) else {
            throw ArtInsightIntentError.unreadableImage
        }

        let (id, insight) = try await describe(uiImage)

        LogManager.shared.save(item: LogItem(name: "artworkGenerated", parameters: [
            "descriptive": insight.descriptiveDescription,
            "creative": insight.creativeDescription,
            "title": insight.title,
            "provider": "appleIntelligence",
            "source": "appIntent",
        ]))

        if saveToLibrary {
            let artwork = ImageDescription(
                id: id,
                uiImage: uiImage,
                descriptiveDescription: insight.descriptiveDescription,
                creativeDescription: insight.creativeDescription,
                lastTab: reading == .creative ? 1 : 0,
                name: insight.title,
                author: "",
                dateTaken: Date()
            )
            ImageManager.shared.createDirIfNeeded(for: id)
            ImageManager.shared.save(item: artwork)
            await ArtworkIndex.refresh()
        }

        let result = DescribedArtwork()
        result.title = ArtworkEntity.displayTitle(for: insight.title)
        result.descriptiveDescription = insight.descriptiveDescription
        result.creativeDescription = insight.creativeDescription
        result.isSaved = saveToLibrary

        return .result(
            value: result,
            dialog: reading.dialog(
                title: result.title,
                descriptive: insight.descriptiveDescription,
                creative: insight.creativeDescription,
                suffix: saveToLibrary ? String(localized: "Saved to your library.") : nil
            )
        )
    }

    private func describe(_ uiImage: UIImage) async throws -> (id: String, insight: ArtworkInsight) {
        do {
            return try await ArtworkAI.current.describe(uiImage) { _ in }
        } catch LanguageModelError.rateLimited where systemContext.currentMode.canContinueInForeground {
            // The on-device model limits background use; finish in the app instead.
            try await continueInForeground("Art Insight needs to open to finish describing this artwork.")
            return try await ArtworkAI.current.describe(uiImage) { _ in }
        } catch let error as ArtInsightIntentError {
            throw error
        } catch let reason as ArtworkAIUnavailable {
            // Siri speaks the reason, including how to turn Apple Intelligence on.
            throw reason
        } catch {
            print("Describe Artwork intent failed: \(error)")
            LogManager.shared.save(item: LogItem(name: "describeArtworkError", parameters: [
                "error": error.localizedDescription,
                "provider": "appleIntelligence",
                "source": "appIntent",
            ]))
            throw ArtInsightIntentError.describeFailed
        }
    }
}

// MARK: - Open artwork

struct OpenArtworkIntent: OpenIntent {
    static let title: LocalizedStringResource = "Open Artwork"

    static let description = IntentDescription(
        "Opens a saved artwork in Art Insight, with its title and descriptions.",
        categoryName: "Artwork",
        searchKeywords: ["open", "show", "artwork", "drawing", "painting"]
    )

    @Parameter(
        title: "Artwork",
        description: "The saved artwork to open.",
        requestValueDialog: "Which artwork should I open?"
    )
    var target: ArtworkEntity

    static var parameterSummary: some ParameterSummary {
        Summary("Open \(\.$target)")
    }

    init() {}

    init(artwork: ArtworkEntity) {
        self.target = artwork
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        AppRouter.shared.navigate(to: .artwork(id: target.id))
        return .result()
    }
}

// MARK: - Read artwork

struct ReadArtworkIntent: AppIntent {
    static let title: LocalizedStringResource = "Read Artwork"

    static let description = IntentDescription(
        "Reads a saved artwork's title and description aloud without opening the app. Reads your most recent artwork unless you choose one.",
        categoryName: "Artwork",
        searchKeywords: ["read", "latest", "recent", "last", "artwork", "description"]
    )

    static let supportedModes: IntentModes = .background

    @Parameter(
        title: "Artwork",
        description: "The saved artwork to read. Leave empty to read your most recent artwork."
    )
    var artwork: ArtworkEntity?

    @Parameter(
        title: "Read Aloud",
        description: "Which description to read after the title.",
        default: .descriptive
    )
    var reading: DescriptionReading

    static var parameterSummary: some ParameterSummary {
        Summary("Read \(\.$artwork)") {
            \.$reading
        }
    }

    init() {}

    init(artwork: ArtworkEntity?, reading: DescriptionReading = .descriptive) {
        self.artwork = artwork
        self.reading = reading
    }

    func perform() async throws -> some IntentResult & ReturnsValue<ArtworkEntity> & ProvidesDialog {
        let entity: ArtworkEntity
        if let artwork {
            // Re-read so the descriptions are current if the artwork was edited since it was chosen.
            guard let current = try await ArtworkQuery().entities(for: [artwork.id]).first else {
                throw ArtInsightIntentError.artworkNotFound
            }
            entity = current
        } else {
            guard let latest = ArtworkQuery.allArtworks().first else {
                throw ArtInsightIntentError.noArtworks
            }
            entity = latest
        }

        return .result(
            value: entity,
            dialog: reading.dialog(
                title: entity.title,
                descriptive: entity.descriptiveDescription,
                creative: entity.creativeDescription
            )
        )
    }
}
