//
//  CustomEndpointModel.swift
//  Mixed-Ability-Artwork
//
//  A Foundation Models `LanguageModel` that sends requests to a server the
//  person chooses, for people who'd rather not use Apple Intelligence or whose
//  device doesn't support it. It speaks the OpenAI-compatible Chat Completions
//  API, which most hosted and local model servers offer. Because it plugs into
//  `LanguageModelSession`, the describer's prompts, guided generation into
//  `ArtworkInsight`, and retry logic are the same for every model.
//

import Foundation
import FoundationModels
import Security
import UIKit

// MARK: - Settings

/// The server, model, and key the person entered in Settings.
struct CustomEndpoint: Hashable, Sendable {
    /// The API's base address, such as `https://api.openai.com/v1`, or its full
    /// Chat Completions address.
    var address: String
    /// The model name the server expects, such as `gpt-5-mini`.
    var model: String
    /// Sent as a bearer token. Local servers often don't need one, so it can be empty.
    var apiKey: String

    static let addressKey = "customEndpointAddress"
    static let modelKey = "customEndpointModel"
    static let defaultAddress = "https://api.openai.com/v1"

    /// The saved settings, or `nil` when they're incomplete.
    static var current: CustomEndpoint? {
        let defaults = UserDefaults.standard
        let endpoint = CustomEndpoint(
            address: defaults.string(forKey: addressKey) ?? defaultAddress,
            model: defaults.string(forKey: modelKey) ?? "",
            apiKey: APIKeyStore.apiKey
        )
        return endpoint.isComplete ? endpoint : nil
    }

    var isComplete: Bool {
        chatCompletionsURL != nil && !model.trimmingCharacters(in: .whitespaces).isEmpty
    }

    /// Accepts either the base address or the full Chat Completions address.
    var chatCompletionsURL: URL? {
        var text = address.trimmingCharacters(in: .whitespacesAndNewlines)
        while text.hasSuffix("/") { text.removeLast() }
        guard let url = URL(string: text), let scheme = url.scheme?.lowercased(),
              scheme == "https" || scheme == "http", url.host() != nil else {
            return nil
        }
        return text.hasSuffix("/chat/completions") ? url : url.appending(path: "chat/completions")
    }
}

/// Keeps the API key in the Keychain rather than in UserDefaults, which is
/// stored unencrypted in the app's container and included in unencrypted backups.
enum APIKeyStore {
    private static let account = "customEndpointAPIKey"

    private static var query: [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: Bundle.main.bundleIdentifier ?? "ArtInsight",
            kSecAttrAccount as String: account,
        ]
    }

    static var apiKey: String {
        get {
            var search = query
            search[kSecReturnData as String] = true
            search[kSecMatchLimit as String] = kSecMatchLimitOne
            var result: AnyObject?
            guard SecItemCopyMatching(search as CFDictionary, &result) == errSecSuccess,
                  let data = result as? Data else {
                return ""
            }
            return String(decoding: data, as: UTF8.self)
        }
        set {
            let key = newValue.trimmingCharacters(in: .whitespacesAndNewlines)
            SecItemDelete(query as CFDictionary)
            guard !key.isEmpty else { return }
            var item = query
            item[kSecValueData as String] = Data(key.utf8)
            // Readable after the first unlock, so Siri and Shortcuts can describe
            // artwork while the device is locked, and never restored to another device.
            item[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
            SecItemAdd(item as CFDictionary, nil)
        }
    }
}

// MARK: - Errors

/// A failed request the person can't fix from Settings. Server errors and
/// malformed responses are worth one retry; the rest aren't.
struct CustomEndpointError: LocalizedError {
    let statusCode: Int?
    let serverMessage: String?

    var isWorthRetrying: Bool {
        guard let statusCode else { return true }
        return statusCode >= 500
    }

    var errorDescription: String? {
        if let serverMessage, !serverMessage.isEmpty {
            return serverMessage
        }
        if let statusCode {
            return String(localized: "The server responded with error \(statusCode).")
        }
        return String(localized: "The server's response couldn't be read.")
    }
}

// MARK: - Model

struct CustomEndpointModel: LanguageModel {
    typealias Executor = CustomEndpointExecutor

    let endpoint: CustomEndpoint

    /// Describing artwork needs the photo (vision) and a structured
    /// `ArtworkInsight` (guided generation, through the API's JSON schema output).
    var capabilities: LanguageModelCapabilities {
        LanguageModelCapabilities([.guidedGeneration, .vision])
    }

    var executorConfiguration: CustomEndpoint { endpoint }
}

struct CustomEndpointExecutor: LanguageModelExecutor {
    typealias Model = CustomEndpointModel

    private let endpoint: CustomEndpoint

    init(configuration: CustomEndpoint) {
        endpoint = configuration
    }

    /// Photos are scaled down before sending: past this many points on the long
    /// side, servers resize them anyway, and a full camera photo would be several
    /// megabytes of base64 on every request.
    private static let maximumImageDimension: CGFloat = 1536

    func respond(
        to request: LanguageModelExecutorGenerationRequest,
        model: CustomEndpointModel,
        streamingInto channel: LanguageModelExecutorGenerationChannel
    ) async throws {
        guard let url = endpoint.chatCompletionsURL else {
            throw ArtworkAIUnavailable.endpointNotSetUp
        }

        var urlRequest = URLRequest(url: url, timeoutInterval: 120)
        urlRequest.httpMethod = "POST"
        urlRequest.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if !endpoint.apiKey.isEmpty {
            urlRequest.setValue("Bearer \(endpoint.apiKey)", forHTTPHeaderField: "Authorization")
        }
        urlRequest.httpBody = try JSONSerialization.data(withJSONObject: try body(for: request))

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await URLSession.shared.data(for: urlRequest)
        } catch let error as URLError where error.code != .cancelled {
            throw ArtworkAIUnavailable.endpointUnreachable
        }

        let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        if let status = (response as? HTTPURLResponse)?.statusCode, !(200..<300).contains(status) {
            switch status {
            case 401, 403, 404:
                // A wrong key, or an address or model name the server doesn't know.
                throw ArtworkAIUnavailable.endpointRejected
            default:
                let error = json?["error"] as? [String: Any]
                throw CustomEndpointError(statusCode: status, serverMessage: error?["message"] as? String)
            }
        }

        guard let choice = (json?["choices"] as? [[String: Any]])?.first,
              let message = choice["message"] as? [String: Any] else {
            throw CustomEndpointError(statusCode: nil, serverMessage: nil)
        }
        guard let content = message["content"] as? String, !content.isEmpty else {
            // The model declined; trying again won't change its mind.
            let refusal = message["refusal"] as? String
            throw CustomEndpointError(statusCode: 400, serverMessage: refusal)
        }

        let usage = json?["usage"] as? [String: Any]
        let outputTokens = usage?["completion_tokens"] as? Int ?? 0
        // The framework parses this text into the requested `Generable` type.
        await channel.send(.response(action: .appendText(Self.removingCodeFence(content), tokenCount: outputTokens)))
        if let usage {
            await channel.send(.response(action: .updateUsage(
                input: .init(totalTokenCount: usage["prompt_tokens"] as? Int ?? 0, cachedTokenCount: 0),
                output: .init(totalTokenCount: outputTokens, reasoningTokenCount: 0)
            )))
        }
    }

    // MARK: Request

    private func body(for request: LanguageModelExecutorGenerationRequest) throws -> [String: Any] {
        var messages: [[String: Any]] = []
        var systemText: [String] = []

        for entry in request.transcript {
            switch entry {
            case .instructions(let instructions):
                systemText.append(Self.text(in: instructions.segments))
            case .prompt(let prompt):
                messages.append(["role": "user", "content": try Self.contentParts(prompt.segments)])
            case .response(let response):
                messages.append(["role": "assistant", "content": Self.text(in: response.segments)])
            default:
                // Tool calls and reasoning aren't used by this app.
                break
            }
        }

        var body: [String: Any] = ["model": endpoint.model]

        if let schema = request.schema {
            let schemaObject = Self.removingOrderKeys(try JSONSerialization.jsonObject(with: JSONEncoder().encode(schema)))
            body["response_format"] = [
                "type": "json_schema",
                "json_schema": ["name": "ArtworkInsight", "schema": schemaObject, "strict": false],
            ]
            // Also in the instructions, for servers that ignore `response_format`.
            if request.contextOptions.includeSchemaInPrompt != false {
                let schemaText = String(decoding: try JSONSerialization.data(withJSONObject: schemaObject, options: .sortedKeys), as: UTF8.self)
                systemText.append("Respond only with a JSON object that matches this JSON schema, with no other text:\n\(schemaText)")
            }
        }

        if !systemText.isEmpty {
            messages.insert(["role": "system", "content": systemText.joined(separator: "\n\n")], at: 0)
        }
        body["messages"] = messages

        // Only the temperature is passed on. The on-device model's response cap
        // (`maximumResponseTokens`) is left out: reasoning models count their
        // thinking against it, and servers disagree on what the parameter is called.
        if let temperature = request.generationOptions.temperature {
            body["temperature"] = temperature
        }
        return body
    }

    private static func text(in segments: [Transcript.Segment]) -> String {
        segments.compactMap { segment in
            switch segment {
            case .text(let text): text.content
            case .structure(let structure): structure.content.jsonString
            default: nil
            }
        }.joined(separator: "\n")
    }

    /// Text and images in the order the prompt gives them.
    private static func contentParts(_ segments: [Transcript.Segment]) throws -> [[String: Any]] {
        try segments.compactMap { segment in
            switch segment {
            case .text(let text):
                return ["type": "text", "text": text.content]
            case .structure(let structure):
                return ["type": "text", "text": structure.content.jsonString]
            case .attachment(let attachment):
                guard case .image(let image) = attachment.content else { return nil }
                return ["type": "image_url", "image_url": ["url": try dataURL(for: image)]]
            default:
                return nil
            }
        }
    }

    /// A JPEG data URL, drawn upright and scaled down to `maximumImageDimension`.
    private static func dataURL(for attachment: Transcript.ImageAttachment) throws -> String {
        let image = UIImage(cgImage: attachment.cgImage, scale: 1, orientation: UIImage.Orientation(attachment.orientation))
        let scale = min(1, maximumImageDimension / max(image.size.width, image.size.height))
        let size = CGSize(width: (image.size.width * scale).rounded(), height: (image.size.height * scale).rounded())
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let jpeg = UIGraphicsImageRenderer(size: size, format: format).jpegData(withCompressionQuality: 0.8) { _ in
            image.draw(in: CGRect(origin: .zero, size: size))
        }
        return "data:image/jpeg;base64,\(jpeg.base64EncodedString())"
    }

    /// `GenerationSchema` adds a nonstandard `x-order` key, which strict JSON
    /// Schema validators on some servers reject.
    private static func removingOrderKeys(_ value: Any) -> Any {
        if let object = value as? [String: Any] {
            return object.filter { $0.key != "x-order" }.mapValues(removingOrderKeys)
        }
        if let array = value as? [Any] {
            return array.map(removingOrderKeys)
        }
        return value
    }

    /// Some models wrap JSON in a Markdown code block even when asked not to.
    private static func removingCodeFence(_ text: String) -> String {
        var text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard text.hasPrefix("```") else { return text }
        if let newline = text.firstIndex(of: "\n") {
            text = String(text[text.index(after: newline)...])
        }
        if text.hasSuffix("```") {
            text.removeLast(3)
        }
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

private extension UIImage.Orientation {
    init(_ orientation: CGImagePropertyOrientation) {
        switch orientation {
        case .up: self = .up
        case .upMirrored: self = .upMirrored
        case .down: self = .down
        case .downMirrored: self = .downMirrored
        case .left: self = .left
        case .leftMirrored: self = .leftMirrored
        case .right: self = .right
        case .rightMirrored: self = .rightMirrored
        @unknown default: self = .up
        }
    }
}
