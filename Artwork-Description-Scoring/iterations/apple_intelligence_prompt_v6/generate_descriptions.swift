// Prompt v6 for Apple Intelligence: two passes, both with the app's fixed prompt (v5).
//
// The on-device model ignores length instructions, and its lost points are all on
// detail and completeness. So pass 1 makes the coverage part of the output format:
// a structured inventory of the artwork (3 to 10 elements, each with a plain name,
// colors, position and details, plus any written words), with bounded counts so it
// can't loop. Pass 2 writes the usual title and descriptions from the image and
// that inventory. This is two model calls, so about twice as slow as the app now.
//
// Run:    swift generate_descriptions.swift
// Score:  python3 ../../description_scorer.py 5 --descriptions iterations/apple_intelligence_prompt_v6/descriptions \
//           --out iterations/apple_intelligence_prompt_v6/scores

import AppKit
import Foundation
import FoundationModels

// MARK: - Pass 2: the app's fixed prompt (v5)

let instructions = """
    You help blind parents experience artwork made by their children. \
    You receive a photo of a child's artwork.

    Descriptive description: describe, never interpret, in precise, neutral \
    language a blind parent can easily picture. Paragraph 1: the medium, the \
    paper, and the overall layout. Paragraph 2: each main element once, with its \
    colors, shapes, lines, size, and position. Paragraph 3, only if needed: \
    background details, textures, and any visible text or numbers exactly as \
    written, in single quotation marks. Do not repeat information. Do not infer emotions, intentions, or \
    identities, and do not say what an element might be or represent; describe \
    how it looks instead.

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

// MARK: - Pass 1: inventory

let inventoryInstructions = """
    You list what is in a photo of a child's artwork, for a blind parent. Describe, \
    never interpret. Name things that are plainly recognizable, such as a heart, a \
    flower, a house, a tree, a person, an animal, or letters; when it is unclear what \
    something is, give its shape instead. Never use double quotation marks.
    """

@Generable
struct ArtworkElement {
    @Guide(description: "What it is, named plainly if recognizable, otherwise its shape. For repeated elements, include how many there are.")
    var name: String

    @Guide(description: "Its colors.")
    var colors: String

    @Guide(description: "Where it is on the page, and its size compared with the page.")
    var position: String

    @Guide(description: "Its shapes, lines, texture, and any smaller parts, in one sentence.")
    var details: String
}

@Generable
struct ArtworkInventory {
    @Guide(description: "The materials and the paper or surface, in one sentence.")
    var materials: String

    @Guide(description: "The overall layout, in one sentence.")
    var layout: String

    @Guide(description: "Every distinct element, from the most prominent to the smallest, including background elements and small ones near the edges. Repeated elements are one entry.", .count(3...10))
    var elements: [ArtworkElement]

    @Guide(description: "Each different word or number written in the artwork, exactly as written. Empty if nothing is written.", .maximumCount(6))
    var writtenText: [String]

    var asText: String {
        var lines = ["Materials: \(materials)", "Layout: \(layout)"]
        for element in elements {
            lines.append("- \(element.name): \(element.colors); \(element.position); \(element.details)")
        }
        if !writtenText.isEmpty {
            lines.append("Written in the artwork: " + writtenText.map { "'\($0)'" }.joined(separator: ", "))
        }
        return lines.joined(separator: "\n")
    }
}

// MARK: - Run

struct Result: Encodable {
    let image: String
    let title: String
    let descriptiveDescription: String
    let creativeDescription: String
    let inventory: String
    let seconds: Double
}

struct Run: Encodable {
    let model = "Apple Intelligence (on-device Foundation Models), prompt v6 (inventory, then describe)"
    let macOS = ProcessInfo.processInfo.operatingSystemVersionString
    let date = ISO8601DateFormatter().string(from: Date())
    var results: [Result] = []
    var failures: [String: String] = [:]
}

let scriptDir = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
let imagesDir = scriptDir.appendingPathComponent("../../images").standardizedFileURL
let outputName = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "descriptions"
let descriptionsDir = scriptDir.appendingPathComponent(outputName)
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
    let start = Date()
    do {
        let inventory = try await LanguageModelSession(instructions: inventoryInstructions).respond(
            to: Prompt {
                "List what is in this artwork my child made."
                Attachment(image)
            },
            generating: ArtworkInventory.self,
            options: GenerationOptions(maximumResponseTokens: 1200)
        ).content
        let insight = try await LanguageModelSession(instructions: instructions).respond(
            to: Prompt {
                "Describe this artwork my child made."
                Attachment(image)
                "Here is a list of everything in it. Mention every item in the descriptive description:\n\(inventory.asText)"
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
            creativeDescription: insight.creativeDescription, inventory: inventory.asText, seconds: seconds))
        print(String(format: "  \"%@\" in %.1fs", insight.title, seconds))
    } catch {
        run.failures[url.lastPathComponent] = String(describing: error)
        print("  failed: \(error)")
    }
}

let encoder = JSONEncoder()
encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
try encoder.encode(run).write(to: scriptDir.appendingPathComponent("\(outputName).json"))
print("Described \(run.results.count) of \(images.count) images; \(run.failures.count) failed.")
