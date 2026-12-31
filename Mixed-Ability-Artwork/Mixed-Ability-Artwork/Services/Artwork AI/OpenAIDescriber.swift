//
//  OpenAIDescriber.swift
//  Mixed-Ability-Artwork
//
//  Describes artwork with the OpenAI Assistant configured in OpenAI+Request.swift.
//  Each artwork's id is its assistant thread, which follow-up requests reuse.
//

import Foundation
import UIKit

struct OpenAIDescriber: ArtworkDescriber {

    enum Failure: LocalizedError {
        case unexpectedFormat
        case noThread

        var errorDescription: String? {
            switch self {
            case .unexpectedFormat: "The assistant's response wasn't in the expected three-part format."
            case .noThread: "This artwork wasn't described by the OpenAI assistant, so it has no thread to continue."
            }
        }
    }

    /// Reports the same progress steps the processing screen announced before.
    func describe(_ image: UIImage, progress: @escaping @MainActor (Int) -> Void) async throws -> (id: String, insight: ArtworkInsight) {
        let threadId: String = try await bridge { OpenAIHelpers.shared.createThread(completion: $0, failure: $1) }
        await progress(20)
        let imageId: String = try await bridge { OpenAIHelpers.shared.uploadImage(uiImage: image, completion: $0, failure: $1) }
        let insight = try await send("Describe this artwork", imageId: imageId, to: threadId, progress: progress)
        return (threadId, insight)
    }

    func regenerate(_ artwork: ImageDescription) async throws -> ArtworkInsight {
        try await send("I'm not satisifed with your description. Redescribe this artwork", to: try thread(of: artwork))
    }

    func incorporate(transcript: String, into artwork: ImageDescription) async throws -> ArtworkInsight {
        try await send(transcriptionPrompt + transcript, to: try thread(of: artwork))
    }

    // MARK: Helpers

    private func thread(of artwork: ImageDescription) throws -> String {
        guard artwork.id.hasPrefix("thread_") else { throw Failure.noThread }
        return artwork.id
    }

    /// Adds a message to the thread, runs the assistant, and parses its reply.
    private func send(
        _ message: String,
        imageId: String = "",
        to threadId: String,
        progress: (@MainActor (Int) -> Void)? = nil
    ) async throws -> ArtworkInsight {
        await progress?(30)
        let _: Void = try await bridge { done, fail in
            OpenAIHelpers.shared.addMessage(threadId: threadId, message: message, imageId: imageId, completion: { done(()) }, failure: fail)
        }
        await progress?(50)
        let runId: String = try await bridge { OpenAIHelpers.shared.runThread(threadId: threadId, completion: $0, failure: $1) }
        let _: String = try await bridge { OpenAIHelpers.shared.pollForResult(threadId: threadId, runId: runId, messages: $0, failure: $1) }
        await progress?(70)
        let reply: String = try await bridge { OpenAIHelpers.shared.getMessages(threadId: threadId, completion: $0, failure: $1) }
        await progress?(90)
        return try Self.parse(reply)
    }

    /// Adapts one of `OpenAIHelpers`' success/failure callback pairs to async/await.
    private func bridge<T>(
        _ start: (@escaping (T) -> Void, @escaping OpenAIHelpers.FailureCompletion) -> Void
    ) async throws -> T {
        try await withCheckedThrowingContinuation { continuation in
            start({ continuation.resume(returning: $0) }, { continuation.resume(throwing: $0) })
        }
    }

    /// Parses the assistant's `Title %%% Descriptive %%% Creative` reply.
    static func parse(_ reply: String) throws -> ArtworkInsight {
        let parts = reply.components(separatedBy: "%%%")
        guard parts.count == 3 else {
            LogManager.shared.save(item: LogItem(name: "descriptionContentError", parameters: ["components": "\(parts.count)"]))
            throw Failure.unexpectedFormat
        }

        func clean(_ text: String, removing label: String) -> String {
            text.replacingOccurrences(of: label, with: "").trimmingCharacters(in: .whitespacesAndNewlines)
        }

        return ArtworkInsight(
            title: clean(parts[0], removing: "Title: "),
            descriptiveDescription: clean(parts[1], removing: "Descriptive Description: "),
            creativeDescription: clean(parts[2], removing: "Creative Description: ")
        )
    }
}
