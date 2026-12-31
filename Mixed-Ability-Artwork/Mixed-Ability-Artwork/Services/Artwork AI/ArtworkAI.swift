//
//  ArtworkAI.swift
//  Mixed-Ability-Artwork
//
//  The single entry point views use to describe artwork, independent of which
//  model produces the content.
//

import Foundation
import FoundationModels
import UIKit

// MARK: - Content

/// The content the app shows for every artwork.
///
/// `@Generable` lets the on-device model fill this in directly via guided
/// generation, so there is no free-form text to parse. Properties generate in
/// declaration order; the title comes first (as in the assistant's format) so
/// the model doesn't write it into the end of a description.
@Generable
struct ArtworkInsight: Equatable {
    @Guide(description: "A short, warm title for the artwork, two to six words, without quotation marks.")
    var title: String

    @Guide(description: "A literal, objective description in two or three paragraphs, at most 200 words, mentioning each element once.")
    var descriptiveDescription: String

    @Guide(description: "An imaginative description in one paragraph, at most 120 words.")
    var creativeDescription: String
}

extension ImageDescription {
    mutating func apply(_ insight: ArtworkInsight) {
        name = insight.title
        descriptiveDescription = insight.descriptiveDescription
        creativeDescription = insight.creativeDescription
    }
}

// MARK: - Providers

/// Which model generates artwork content.
enum DescriptionProvider: String, CaseIterable, Identifiable {
    case appleIntelligence
    case openAI

    static let storageKey = "descriptionProvider"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .appleIntelligence: "Apple Intelligence (on device)"
        case .openAI: "OpenAI Assistant"
        }
    }

    /// The provider chosen in the Internal screen. Apple Intelligence unless changed.
    static var selected: DescriptionProvider {
        UserDefaults.standard.string(forKey: storageKey).flatMap(Self.init) ?? .appleIntelligence
    }

    /// The provider that runs: the selected one, falling back to OpenAI when the
    /// on-device model is unavailable (ineligible device, or model still downloading).
    static var active: DescriptionProvider {
        if selected == .appleIntelligence && !AppleIntelligenceDescriber.isAvailable {
            return .openAI
        }
        return selected
    }
}

protocol ArtworkDescriber {
    /// Describes a newly captured artwork. Returns the identifier to save it under and its content.
    /// Describers with distinct steps report percent complete through `progress`,
    /// which VoiceOver announces on the processing screen.
    func describe(_ image: UIImage, progress: @escaping @MainActor (Int) -> Void) async throws -> (id: String, insight: ArtworkInsight)

    /// Produces a fresh take on an artwork whose content the person wasn't satisfied with.
    func regenerate(_ artwork: ImageDescription) async throws -> ArtworkInsight

    /// Revises an artwork's content using a recorded conversation between parent and child.
    func incorporate(transcript: String, into artwork: ImageDescription) async throws -> ArtworkInsight
}

enum ArtworkAI {
    /// The describer for the active provider.
    static var current: any ArtworkDescriber {
        switch DescriptionProvider.active {
        case .appleIntelligence: AppleIntelligenceDescriber()
        case .openAI: OpenAIDescriber()
        }
    }
}
