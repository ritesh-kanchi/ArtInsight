// Prompt v3 for Apple Intelligence. Builds on v2 (../apple_intelligence_prompt_v2),
// which asked the model to name what is plainly recognizable, read all text, and
// cover every element. v2 named more, but still wrote one short paragraph, and on
// 5 of 30 images with repeated elements or text it kept listing them until it ran
// out of context (8,192 tokens, about 3 minutes each). v3:
// - asks for repeated elements and text to be counted once, not listed;
// - generates the descriptive description as three paragraph fields, joined with
//   blank lines, so its structure and length are part of the output format;
// - caps the response at 1,200 tokens so a runaway generation fails fast;
// - asks for single quotation marks only. Guided generation writes each field as a
//   JSON string, and a double quotation mark the model writes to quote text ended
//   the field early: 3 images lost the rest of their response after 'The word "',
//   and a v2 description stopped mid-sentence the same way.
//
// Run from anywhere:   swift generate_descriptions.swift
// Score:               python3 ../../description_scorer.py 5 \
//                        --descriptions iterations/apple_intelligence_prompt_v3/descriptions \
//                        --out iterations/apple_intelligence_prompt_v3/scores
//
// Writes descriptions/[image_name]_5.txt and apple_intelligence_descriptions.json
// in this folder, reading images from ../../images.

import AppKit
import Foundation
import FoundationModels

// MARK: - Prompt v3

let instructions = """
    You help blind parents experience artwork made by their children. \
    You receive a photo of a child's artwork.

    Descriptive description, in three paragraphs: describe, never interpret, in \
    precise, neutral language a blind parent can easily picture. Name things that \
    are plainly recognizable, such as a heart, a flower, a sun, a house, a person, \
    an animal, pom-poms, or a pipe cleaner; naming them is description, not \
    interpretation. Only when it is genuinely unclear what an element is, describe \
    how it looks instead of guessing. Quote each different word or number once, \
    exactly as written, in single quotation marks, like 'Hello'. When an element or word repeats, such as a row of hearts \
    or a word written many times, say once how many there are and how they are \
    arranged; never list them one by one. Cover every kind of element, including \
    small ones near the edges, and do not repeat information. Do not infer \
    emotions, intentions, or who anyone is.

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

    @Guide(description: "Descriptive paragraph 1, two or three sentences: the materials, the paper, and the overall layout.")
    var layoutParagraph: String

    @Guide(description: "Descriptive paragraph 2, three to five sentences: each main element, with its colors, shapes, lines, size, and position.")
    var elementsParagraph: String

    @Guide(description: "Descriptive paragraph 3, two to four sentences: smaller details, any text quoted exactly, the background, and textures.")
    var detailsParagraph: String

    /// The three descriptive paragraphs, as the app would show them.
    var descriptiveDescription: String {
        [layoutParagraph, elementsParagraph, detailsParagraph]
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .joined(separator: "\n\n")
    }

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
    let model = "Apple Intelligence (on-device Foundation Models), prompt v3"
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
