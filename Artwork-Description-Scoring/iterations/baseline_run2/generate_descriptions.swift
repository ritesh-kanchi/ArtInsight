// A second run of the original app prompt (../../generate_descriptions_apple_intelligence.swift),
// unchanged, to measure run-to-run variation against the first run's 14.30.

// Generates descriptions of every image in `images` with Apple Intelligence,
// the on-device Foundation Models model the ArtInsight app uses. No API key or
// network is needed; it runs on a Mac with Apple Intelligence turned on.
//
// Run from anywhere:   swift generate_descriptions_apple_intelligence.swift
//
// It uses the app's own instructions, prompt, and output fields, copied from
// Mixed-Ability-Artwork/Services/Artwork AI/AppleIntelligenceDescriber.swift and
// ArtworkAI.swift. Keep them in step when the app's prompt changes.
//
// Writes:
// - descriptions/[image_name]_5.txt: the descriptive description, the one the
//   rubric in description_scorer.py judges (5 = Apple Intelligence).
// - apple_intelligence_descriptions.json: the title and both descriptions for
//   every image, with the macOS version, since the on-device model changes with OS updates.

import AppKit
import Foundation
import FoundationModels

// MARK: - Copied from the app

let instructions = """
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
    let model = "Apple Intelligence (on-device Foundation Models)"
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
            generating: ArtworkInsight.self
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
