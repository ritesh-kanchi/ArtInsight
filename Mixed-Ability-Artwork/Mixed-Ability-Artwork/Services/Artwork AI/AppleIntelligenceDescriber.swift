//
//  AppleIntelligenceDescriber.swift
//  Mixed-Ability-Artwork
//
//  Describes artwork with the Foundation Models framework. By default that's
//  the on-device Apple Foundation Model, and the photo, attached to the prompt
//  directly (multimodal prompting), never leaves the device. People who choose
//  their own model in Settings get the same prompts and guided generation,
//  sent to their server through `CustomEndpointModel`.
//

import Foundation
import FoundationModels
import UIKit

struct AppleIntelligenceDescriber: ArtworkDescriber {

    /// Which model the session runs on. Only the session's model changes; the
    /// prompts, `ArtworkInsight` schema, and retry are the same for both.
    var model: DescriptionModel = .appleIntelligence

    /// A condensed version of the description prompts in the project README.
    /// On-device models follow short, specific instructions more reliably than
    /// the long prompts written for server models.
    private static let instructions = """
        You help blind parents experience artwork made by their children. \
        You receive a photo of a child's artwork.

        Descriptive description: describe, never interpret, in precise, neutral \
        language a blind parent can easily picture. Paragraph 1: the medium, the \
        paper, and the overall layout. Paragraph 2: each main element once, with its \
        colors, shapes, lines, size, and position. Paragraph 3, only if needed: \
        background details, textures, and any visible text or numbers exactly as \
        written. Do not repeat information. Do not infer emotions, intentions, or \
        identities, and do not say what an element might be or represent; describe \
        how it looks instead.

        Creative description: you may interpret. Suggest what elements might be or \
        represent and what the piece conveys, while staying grounded in what is visible.

        Write both descriptions as paragraphs with no bullets, lists, headings, or \
        labels. Respect the young artist and keep a warm, encouraging tone. Never \
        call the work or its lines simple, rough, messy, basic, or childish; use \
        words like bold, thin, flowing, layered, or sketched instead.
        """

    /// A single model call with no intermediate steps, so `progress` isn't used.
    func describe(_ image: UIImage, progress: @escaping @MainActor (Int) -> Void) async throws -> (id: String, insight: ArtworkInsight) {
        let insight = try await respond(to: Prompt {
            "Describe this artwork my child made."
            Attachment(image)
        })
        return (UUID().uuidString, insight)
    }

    func regenerate(_ artwork: ImageDescription) async throws -> ArtworkInsight {
        // A higher temperature so a regenerated description reads differently.
        try await respond(to: Prompt {
            """
            I'm not satisfied with the earlier description of my child's artwork. \
            Describe it again from a fresh perspective, including details the earlier \
            version missed.
            """
            Attachment(artwork.uiImage)
            "Earlier descriptive description: \(artwork.descriptiveDescription)"
        }, temperature: 1.0)
    }

    func incorporate(transcript: String, into artwork: ImageDescription) async throws -> ArtworkInsight {
        try await respond(to: Prompt {
            """
            Here is my child's artwork, the earlier description of it, and a transcript \
            of a conversation between me, a blind parent, and my child about it. Revise \
            the title and both descriptions using what my child said about their \
            intentions.
            """
            Attachment(artwork.uiImage)
            "Earlier title: \(artwork.name ?? "")"
            "Earlier descriptive description: \(artwork.descriptiveDescription)"
            "Earlier creative description: \(artwork.creativeDescription)"
            "Transcript:\n\(transcript)"
        })
    }

    /// Added to the instructions only when retrying after a failed generation.
    /// Guided generation writes each field as a JSON string, so a double quotation
    /// mark the model writes to quote text ends the field early and the response
    /// can't be decoded. Saying so up front fixes that, but cost about half a point
    /// on the scoring rubric (Artwork-Description-Scoring/README.md), so it's
    /// only used for the rare retry.
    private static let retryNote = """
        Quote any text in single quotation marks; never use double quotation marks.
        """

    /// The most a response may run to. A full response (title and both descriptions)
    /// is about 500 tokens; without a cap, a model that starts listing a repeated
    /// element one by one keeps going until it fills the context window, which took
    /// about 3 minutes before failing in the scoring experiments.
    private static let maximumResponseTokens = 1200

    /// Throws `ArtworkAIUnavailable` when the model can't be used, so callers can
    /// say why instead of showing a generic failure.
    private func respond(to prompt: Prompt, temperature: Double? = nil) async throws -> ArtworkInsight {
        if let reason = ArtworkAIUnavailable.reason(for: model) {
            throw reason
        }
        do {
            return try await generate(prompt, instructions: Self.instructions, temperature: temperature)
        } catch where Self.isWorthRetrying(error) {
            // Rare, and usually a response that was cut short (see `retryNote`) or
            // ran past `maximumResponseTokens`.
            return try await generate(prompt, instructions: Self.instructions + "\n\n" + Self.retryNote, temperature: temperature)
        }
    }

    /// Whether trying again could succeed: not when the model is unavailable, the
    /// request was cancelled, or the model declined or was rate limited.
    private static func isWorthRetrying(_ error: any Error) -> Bool {
        if error is ArtworkAIUnavailable || error is CancellationError {
            return false
        }
        if let error = error as? URLError {
            return error.code != .cancelled
        }
        if let error = error as? CustomEndpointError {
            return error.isWorthRetrying
        }
        if let error = error as? LanguageModelError {
            switch error {
            case .guardrailViolation, .refusal, .rateLimited:
                return false
            default:
                return true
            }
        }
        return true
    }

    private func generate(_ prompt: Prompt, instructions: String, temperature: Double?) async throws -> ArtworkInsight {
        // A new session per request: each one carries the image and any earlier
        // content it needs, so nothing depends on a session surviving app launches.
        let session = try makeSession(instructions: instructions)
        do {
            let response = try await session.respond(
                to: prompt,
                generating: ArtworkInsight.self,
                options: GenerationOptions(temperature: temperature, maximumResponseTokens: Self.maximumResponseTokens)
            )
            return response.content
        } catch SystemLanguageModel.Error.assetsUnavailable {
            // The model reported available but its assets went away, for example
            // while an update downloads.
            throw ArtworkAIUnavailable.reason(for: model) ?? .modelNotReady
        }
    }

    private func makeSession(instructions: String) throws -> LanguageModelSession {
        switch model {
        case .appleIntelligence:
            return LanguageModelSession(instructions: instructions)
        case .customEndpoint:
            guard let endpoint = CustomEndpoint.current else {
                throw ArtworkAIUnavailable.endpointNotSetUp
            }
            return LanguageModelSession(model: CustomEndpointModel(endpoint: endpoint), instructions: instructions)
        }
    }
}
