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
/// declaration order; the title comes first so the model doesn't write it into
/// the end of a description.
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

// MARK: - Availability

/// Why Apple Intelligence can't describe artwork right now.
///
/// Apple Intelligence is the only way the app makes descriptions, so every place
/// that generates one shows `message` instead of failing silently. The text is
/// written to be read by VoiceOver and spoken by Siri, so it spells out the
/// Settings path in words rather than with symbols.
enum ArtworkAIUnavailable: LocalizedError, Equatable, CustomLocalizedStringResourceConvertible {
    /// This device doesn't support Apple Intelligence.
    case deviceNotEligible
    /// The device supports Apple Intelligence, but it's turned off in Settings.
    case appleIntelligenceNotEnabled
    /// Apple Intelligence is on, but the model is still downloading or getting ready.
    case modelNotReady
    /// The system reported a reason this version of the app doesn't know about.
    case other

    /// The reason Apple Intelligence is unavailable, or `nil` when it's ready to use.
    static var current: ArtworkAIUnavailable? {
        switch SystemLanguageModel.default.availability {
        case .available:
            return nil
        case .unavailable(let reason):
            switch reason {
            case .deviceNotEligible: return .deviceNotEligible
            case .appleIntelligenceNotEnabled: return .appleIntelligenceNotEnabled
            case .modelNotReady: return .modelNotReady
            @unknown default: return .other
            }
        }
    }

    /// A short alert title.
    var title: String {
        switch self {
        case .deviceNotEligible: String(localized: "Apple Intelligence Isn't Supported")
        case .appleIntelligenceNotEnabled: String(localized: "Apple Intelligence Is Turned Off")
        case .modelNotReady: String(localized: "Apple Intelligence Isn't Ready Yet")
        case .other: String(localized: "Apple Intelligence Isn't Available")
        }
    }

    /// What happened and what the person can do about it.
    var message: String {
        switch self {
        case .deviceNotEligible:
            String(localized: "Art Insight describes artwork with Apple Intelligence, which this device doesn't support, so it can't make a description here.")
        case .appleIntelligenceNotEnabled:
            String(localized: "Art Insight describes artwork with Apple Intelligence. To turn it on, open Settings, choose Apple Intelligence & Siri, then turn on Apple Intelligence.")
        case .modelNotReady:
            String(localized: "Apple Intelligence is still getting ready, which can take a while after it's turned on. Keep your device connected to Wi-Fi and power, then try again later.")
        case .other:
            String(localized: "Art Insight can't use Apple Intelligence right now. Try again later.")
        }
    }

    var errorDescription: String? { title }
    var recoverySuggestion: String? { message }

    /// What Siri says when an App Intent stops for this reason.
    var localizedStringResource: LocalizedStringResource {
        "\(title). \(message)"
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
    /// The describer that makes every artwork's content: Apple Intelligence, on device.
    /// Its methods throw `ArtworkAIUnavailable` when the model can't be used.
    static var current: any ArtworkDescriber {
        AppleIntelligenceDescriber()
    }
}
