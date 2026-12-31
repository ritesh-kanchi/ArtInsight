// Prompt v4 for Apple Intelligence: the app's current prompt and output fields
// (../../generate_descriptions_apple_intelligence.swift), with three targeted
// sentences added and a response cap, after v2 and v3 changed too much at once.
//
// - Name plainly recognizable things; describe looks only when it's unclear.
//   (The current prompt's "do not say what an element might be" made the model
//   call hearts "outlined shapes".)
// - Quote only words written in the artwork, in single quotation marks. Guided
//   generation writes fields as JSON strings, and a double quotation mark ended a
//   field early in v2 and v3. v3's "quote text" also led it to quote color names.
// - Count repeated elements or words once instead of listing them. Listing them
//   ran 5 images out of context (8,192 tokens, about 3 minutes each) in v2.
// - maximumResponseTokens: 1,200, so any runaway generation fails fast.
//
// Run from anywhere:   swift generate_descriptions.swift
// Score:               python3 ../../description_scorer.py 5 \
//                        --descriptions iterations/apple_intelligence_prompt_v4/descriptions \
//                        --out iterations/apple_intelligence_prompt_v4/scores

import AppKit
import Foundation
import FoundationModels

// MARK: - Prompt v4

let instructions = """
    You help blind parents experience artwork made by their children. \
    You receive a photo of a child's artwork.

    Descriptive description: describe, never interpret, in precise, neutral \
    language a blind parent can easily picture. Paragraph 1: the medium, the \
    paper, and the overall layout. Paragraph 2: each main element once, with its \
    colors, shapes, lines, size, and position. Paragraph 3, only if needed: \
    background details, textures, and any visible text or numbers exactly as \
    written. Do not repeat information. Name things that are plainly \
    recognizable, such as a heart, a flower, a sun, a house, a tree, a person, an \
    animal, or letters; naming them is not interpreting. Only when it is unclear \
    what an element is, describe how it looks instead of guessing. Do not infer \
    emotions, intentions, or identities. Quote only words that are written in the \
    artwork, exactly, in single quotation marks, like 'Hello'. When an element or \
    word repeats, say once how many there are; never list them one by one.

    Creative description: you may interpret. Suggest what elements might be or \
    represent and what the piece conveys, while staying grounded in what is visible.

    Write both descriptions as paragraphs with no bullets, lists, headings, or \
    labels, and never use double quotation marks. Respect the young artist and keep a warm, encouraging tone. Never \
    call the work or its lines simple, rough, messy, basic, or childish; use \
    words like bold, thin, flowing, layered, or sketched instead.
    """

@Generable
struct ArtworkInsight {
    @Guide(description: "A short, warm title for the artwork, two to six words, without quotation marks.")
    var title: String

    @Guide(description: "A literal, objective description in two or three paragraphs, at most 200 words, mentioning each element once.")
    var descriptiveDescription: String

    @Guide(description: "An imaginative description in one paragraph, at most 120 words.")
    var creativeDescription: String
}

// MARK: - Run

struct Result: Encodable {
    let image: String
    let title: String
    let descriptiveDescription: String
    let creativeDescription: String
    let seconds: Double
}

struct Run: Encodable {
    let model = "Apple Intelligence (on-device Foundation Models), prompt v4"
    let macOS = ProcessInfo.processInfo.operatingSystemVersionString
    let date = ISO8601DateFormatter().string(from: Date())
    var results: [Result] = []
    var failures: [String: String] = [:]
}

let scriptDir = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
let imagesDir = scriptDir.appendingPathComponent("../../images").standardizedFileURL
let descriptionsDir = scriptDir.appendingPathComponent("descriptions")
try FileManager.default.createDirectory(at: descriptionsDir, withIntermediateDirectories: true)

guard case .available = SystemLanguageModel.default.availability else {
    print("Apple Intelligence isn't available: \(SystemLanguageModel.default.availability)")
    print("Turn it on in System Settings, under Apple Intelligence & Siri.")
    exit(1)
}

let allowed: Set<String> = ["jpg", "jpeg", "png", "bmp", "gif", "heic"]
let images = try FileManager.default.contentsOfDirectory(at: imagesDir, includingPropertiesForKeys: nil)
    .filter { allowed.contains($0.pathExtension.lowercased()) }
    .sorted { $0.lastPathComponent < $1.lastPathComponent }

var run = Run()
for (index, url) in images.enumerated() {
    let name = url.deletingPathExtension().lastPathComponent
    print("Processing image \(index + 1)/\(images.count): \(url.lastPathComponent)")
    guard let image = NSImage(contentsOf: url) else {
        run.failures[url.lastPathComponent] = "couldn't read image"
        continue
    }
    // A new session per image, as the app does.
    let session = LanguageModelSession(instructions: instructions)
    let start = Date()
    do {
        let insight = try await session.respond(
            to: Prompt {
                "Describe this artwork my child made."
                Attachment(image)
            },
            generating: ArtworkInsight.self,
            options: GenerationOptions(maximumResponseTokens: 1200)
        ).content
        let seconds = Date().timeIntervalSince(start)
        try insight.descriptiveDescription.write(
            to: descriptionsDir.appendingPathComponent("\(name)_5.txt"), atomically: true, encoding: .utf8)
        run.results.append(Result(
            image: url.lastPathComponent, title: insight.title,
            descriptiveDescription: insight.descriptiveDescription,
            creativeDescription: insight.creativeDescription, seconds: seconds))
        print(String(format: "  \"%@\" in %.1fs", insight.title, seconds))
    } catch {
        run.failures[url.lastPathComponent] = String(describing: error)
        print("  failed: \(error)")
    }
}

let encoder = JSONEncoder()
encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
try encoder.encode(run).write(to: scriptDir.appendingPathComponent("apple_intelligence_descriptions.json"))
print("Described \(run.results.count) of \(images.count) images; \(run.failures.count) failed.")
