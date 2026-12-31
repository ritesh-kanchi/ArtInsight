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

// MARK: - Model choice

/// Which model writes descriptions, chosen in Settings.
enum DescriptionModel: String, CaseIterable, Identifiable {
    /// Apple Intelligence, on device. Pictures and recordings stay on the device.
    case appleIntelligence
    /// A server the person sets up (`CustomEndpoint`). Pictures and transcripts are sent to it.
    case customEndpoint

    static let storageKey = "descriptionModel"

    var id: Self { self }

    var title: String {
        switch self {
        case .appleIntelligence: String(localized: "Apple Intelligence")
        case .customEndpoint: String(localized: "Your Own Model")
        }
    }

    static var current: DescriptionModel {
        UserDefaults.standard.string(forKey: storageKey).flatMap(DescriptionModel.init) ?? .appleIntelligence
    }
}

// MARK: - Availability

/// Why the chosen model can't describe artwork right now.
///
/// Every place that generates a description shows `message` instead of failing
/// silently. The text is written to be read by VoiceOver and spoken by Siri, so
/// it spells out the Settings path in words rather than with symbols.
enum ArtworkAIUnavailable: LocalizedError, Equatable, CustomLocalizedStringResourceConvertible {
    /// This device doesn't support Apple Intelligence.
    case deviceNotEligible
    /// The device supports Apple Intelligence, but it's turned off in Settings.
    case appleIntelligenceNotEnabled
    /// Apple Intelligence is on, but the model is still downloading or getting ready.
    case modelNotReady
    /// The system reported a reason this version of the app doesn't know about.
    case other
    /// The person chose their own model but hasn't entered its address and name.
    case endpointNotSetUp
    /// The server turned the request down: a wrong API key, address, or model name.
    case endpointRejected
    /// The server couldn't be reached.
    case endpointUnreachable

    /// The reason the model chosen in Settings is unavailable, or `nil` when it's ready to use.
    static var current: ArtworkAIUnavailable? {
        reason(for: .current)
    }

    /// For a server this only checks the settings; connection problems surface
    /// when a request is made.
    static func reason(for model: DescriptionModel) -> ArtworkAIUnavailable? {
        switch model {
        case .appleIntelligence:
            appleIntelligence
        case .customEndpoint:
            CustomEndpoint.current == nil ? .endpointNotSetUp : nil
        }
    }

    /// The reason Apple Intelligence is unavailable, or `nil` when it's ready to use.
    private static var appleIntelligence: ArtworkAIUnavailable? {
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
        case .endpointNotSetUp: String(localized: "Your Model Isn't Set Up")
        case .endpointRejected: String(localized: "Your Model Didn't Accept the Request")
        case .endpointUnreachable: String(localized: "Can't Reach Your Model")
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
        case .endpointNotSetUp:
            String(localized: "Art Insight is set to describe artwork with your own model, but it needs the server's address and the model's name. Open Settings in Art Insight, then fill them in under Descriptions.")
        case .endpointRejected:
            String(localized: "The server turned down the request. Open Settings in Art Insight, then check the address, model name, and API key under Descriptions.")
        case .endpointUnreachable:
            String(localized: "Art Insight couldn't connect to the server for your model. Check your internet connection and the address in Art Insight's Settings, then try again.")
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
    /// The describer that makes every artwork's content, with the model chosen in
    /// Settings. Its methods throw `ArtworkAIUnavailable` when the model can't be used.
    static var current: any ArtworkDescriber {
        #if DEBUG
        if let stub = StubDescriber.fromLaunchArguments { return stub }
        #endif
        return AppleIntelligenceDescriber(model: DescriptionModel.current)
    }
}

#if DEBUG
/// Debug builds launched with `-StubDescriber` (screen recordings and UI tests)
/// skip the model: every request returns fixed content after a short wait, so
/// a recording isn't spent watching it work. The content comes from the
/// launch environment: `STUB_TITLE`, `STUB_DESCRIPTIVE`, `STUB_CREATIVE`, and
/// `STUB_SECONDS` for the wait (1.5 by default).
struct StubDescriber: ArtworkDescriber {
    let insight: ArtworkInsight
    let delay: Duration

    static var fromLaunchArguments: StubDescriber? {
        let process = ProcessInfo.processInfo
        guard process.arguments.contains("-StubDescriber") else { return nil }
        let environment = process.environment
        let insight = ArtworkInsight(
            title: environment["STUB_TITLE"] ?? "A Sample Artwork",
            descriptiveDescription: environment["STUB_DESCRIPTIVE"] ?? "A stand-in descriptive description.",
            creativeDescription: environment["STUB_CREATIVE"] ?? "A stand-in creative description."
        )
        let seconds = environment["STUB_SECONDS"].flatMap(Double.init) ?? 1.5
        return StubDescriber(insight: insight, delay: .seconds(seconds))
    }

    func describe(_ image: UIImage, progress: @escaping @MainActor (Int) -> Void) async throws -> (id: String, insight: ArtworkInsight) {
        try await Task.sleep(for: delay)
        return (UUID().uuidString, insight)
    }

    func regenerate(_ artwork: ImageDescription) async throws -> ArtworkInsight {
        try await Task.sleep(for: delay)
        return insight
    }

    func incorporate(transcript: String, into artwork: ImageDescription) async throws -> ArtworkInsight {
        try await Task.sleep(for: delay)
        return insight
    }
}
#endif
