//
//  ArtworkStorageMigrationTests.swift
//  Mixed-Ability-ArtworkTests
//
//  Verifies that artworks saved in the legacy one-text-file-per-field layout load, migrate to
//  `artwork.json`, and survive interruptions and re-runs.
//

import XCTest
import UIKit
@testable import Mixed_Ability_Artwork

final class ArtworkStorageMigrationTests: XCTestCase {

    private var root: URL!
    private var store: ImageManager!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory
            .appendingPathComponent("ArtworkStorageTests-\(UUID().uuidString)", isDirectory: true)
            .appendingPathComponent("Mixed-Ability-Artwork/Descriptions", isDirectory: true)
        store = ImageManager(rootDirectory: root)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: root.deletingLastPathComponent().deletingLastPathComponent())
    }

    // MARK: Fixtures

    /// Writes an artwork exactly the way the original `ImageManager.save(item:)` did.
    private func writeLegacyFixture(
        id: String,
        name: String = "Sunny Day",
        author: String = "Sam",
        date: String = "2024-07-22 14:05:09",
        descriptive: String = "A yellow sun over green hills.",
        creative: String = "The sun is smiling at the hills!",
        lastTab: String = "1",
        omit: Set<String> = []
    ) throws {
        let dir = root.appendingPathComponent(id, isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try XCTUnwrap(Self.sampleImage().jpegData(compressionQuality: 1.0)).write(to: dir.appendingPathComponent("image.jpg"))
        let files = [
            "name.txt": name,
            "descriptiveDescription.txt": descriptive,
            "creativeDescription.txt": creative,
            "lastTab.txt": lastTab,
            "author.txt": author,
            "date.txt": date,
        ]
        for (file, contents) in files where !omit.contains(file) {
            try contents.write(to: dir.appendingPathComponent(file), atomically: true, encoding: .utf8)
        }
    }

    private static func sampleImage(size: CGSize = CGSize(width: 40, height: 30)) -> UIImage {
        // Scale 1 so point size equals pixel size.
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            UIColor.systemYellow.setFill()
            context.fill(CGRect(origin: .zero, size: size))
        }
    }

    private func legacyDate(_ string: String) -> Date {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return formatter.date(from: string)!
    }

    private func dir(_ id: String) -> URL { root.appendingPathComponent(id, isDirectory: true) }

    private func exists(_ id: String, _ file: String) -> Bool {
        FileManager.default.fileExists(atPath: dir(id).appendingPathComponent(file).path)
    }

    private func legacyTextFilesRemaining(_ id: String) -> [String] {
        LegacyArtworkLayout.textFiles.filter { exists(id, $0) }
    }

    private func setModificationDate(_ date: Date, id: String, files: [String]) throws {
        for file in files {
            try FileManager.default.setAttributes([.modificationDate: date], ofItemAtPath: dir(id).appendingPathComponent(file).path)
        }
    }

    // MARK: Tests

    func testLegacyArtworksLoadAndMigrate() async throws {
        let threadID = "thread_abc123XYZ"
        let uuidID = UUID().uuidString
        try writeLegacyFixture(id: threadID)
        try writeLegacyFixture(id: uuidID, name: "Rocket", author: "", date: "2023-01-02 03:04:05",
                               descriptive: "A red rocket.", creative: "Zoom!", lastTab: "0")
        // Files that belong to other features must survive migration.
        try Data("audio".utf8).write(to: dir(threadID).appendingPathComponent("recording.m4a"))
        // descriptions.txt sits in the root folder and isn't an artwork.
        try Data("export".utf8).write(to: root.appendingPathComponent("descriptions.txt"))

        let artworks = try await store.loadAllArtworks()

        XCTAssertEqual(artworks.count, 2)
        let sunny = try XCTUnwrap(artworks.first { $0.id == threadID })
        XCTAssertEqual(sunny.name, "Sunny Day")
        XCTAssertEqual(sunny.author, "Sam")
        XCTAssertEqual(sunny.dateTaken, legacyDate("2024-07-22 14:05:09"))
        XCTAssertEqual(sunny.descriptiveDescription, "A yellow sun over green hills.")
        XCTAssertEqual(sunny.creativeDescription, "The sun is smiling at the hills!")
        XCTAssertEqual(sunny.lastTab, 1)
        XCTAssertEqual(sunny.uiImage.size, CGSize(width: 40, height: 30))

        let rocket = try XCTUnwrap(artworks.first { $0.id == uuidID })
        XCTAssertEqual(rocket.name, "Rocket")
        XCTAssertEqual(rocket.author, "")
        XCTAssertEqual(rocket.lastTab, 0)

        // Newest first.
        XCTAssertEqual(artworks.map(\.id), [threadID, uuidID])

        for id in [threadID, uuidID] {
            XCTAssertTrue(exists(id, ArtworkFiles.metadata), "artwork.json written for \(id)")
            XCTAssertTrue(exists(id, ArtworkFiles.image), "image.jpg kept for \(id)")
            XCTAssertEqual(legacyTextFilesRemaining(id), [], "legacy text files removed for \(id)")
        }
        XCTAssertTrue(exists(threadID, "recording.m4a"))
    }

    func testMigrationIsIdempotent() async throws {
        let id = "thread_idempotent"
        try writeLegacyFixture(id: id)

        let first = try await store.loadAllArtworks()
        let jsonURL = dir(id).appendingPathComponent(ArtworkFiles.metadata)
        let jsonAfterFirst = try Data(contentsOf: jsonURL)
        let modifiedAfterFirst = try jsonURL.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate

        // A fresh store (like a relaunch) and a second pass on the same store.
        let second = try await ImageManager(rootDirectory: root).loadAllArtworks()
        let third = try await store.loadAllArtworks()

        XCTAssertEqual(first.map(ArtworkRecord.init), second.map(ArtworkRecord.init))
        XCTAssertEqual(first.map(ArtworkRecord.init), third.map(ArtworkRecord.init))
        XCTAssertEqual(try Data(contentsOf: jsonURL), jsonAfterFirst)
        XCTAssertEqual(try jsonURL.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate,
                       modifiedAfterFirst, "already-migrated artworks aren't rewritten")
    }

    func testInterruptedAfterJSONWriteUsesJSONAndCleansUp() async throws {
        // Simulate: migration wrote artwork.json, then the app was killed before removing legacy files.
        let id = "thread_interrupted"
        try writeLegacyFixture(id: id, name: "Old Name")
        let record = ArtworkRecord(id: id, name: "Old Name", author: "Sam", dateTaken: legacyDate("2024-07-22 14:05:09"),
                                   descriptiveDescription: "A yellow sun over green hills.",
                                   creativeDescription: "The sun is smiling at the hills!", lastTab: 1)
        try ArtworkRecord.encoder.encode(record).write(to: dir(id).appendingPathComponent(ArtworkFiles.metadata), options: .atomic)
        try setModificationDate(Date(timeIntervalSinceNow: -60), id: id, files: LegacyArtworkLayout.textFiles)

        let artworks = try await store.loadAllArtworks()

        XCTAssertEqual(artworks.count, 1)
        XCTAssertEqual(artworks.first?.name, "Old Name")
        XCTAssertEqual(legacyTextFilesRemaining(id), [])
    }

    func testInterruptedBeforeJSONWriteMigratesOnNextLoad() async throws {
        // Simulate: the app was killed mid-write. Atomic writes leave only a stray temporary file,
        // never a half-written artwork.json.
        let id = "thread_beforewrite"
        try writeLegacyFixture(id: id)
        try Data("{ half".utf8).write(to: dir(id).appendingPathComponent(".dat.nosync1234.tmp"))

        let artworks = try await store.loadAllArtworks()

        XCTAssertEqual(artworks.map(\.id), [id])
        XCTAssertTrue(exists(id, ArtworkFiles.metadata))
        XCTAssertEqual(legacyTextFilesRemaining(id), [])
    }

    func testLegacyFilesWrittenAfterMigrationWin() async throws {
        // Screenshot tooling writes the legacy layout straight into a simulator that may already be migrated.
        let id = "thread_tooling"
        try writeLegacyFixture(id: id, name: "Before")
        _ = try await store.loadAllArtworks()
        try setModificationDate(Date(timeIntervalSinceNow: -120), id: id, files: [ArtworkFiles.metadata])

        try writeLegacyFixture(id: id, name: "After", descriptive: "New descriptive text")
        let artworks = try await store.loadAllArtworks()

        XCTAssertEqual(artworks.first?.name, "After")
        XCTAssertEqual(artworks.first?.descriptiveDescription, "New descriptive text")
        XCTAssertEqual(legacyTextFilesRemaining(id), [])
    }

    func testPartialLegacyFilesAreFilledInNotDropped() async throws {
        // The old loader skipped artworks missing any file. Now they load with defaults.
        let id = UUID().uuidString
        try writeLegacyFixture(id: id, omit: ["author.txt", "date.txt", "lastTab.txt"])

        let loaded = try await store.loadAllArtworks()
        let artwork = try XCTUnwrap(loaded.first)

        XCTAssertEqual(artwork.name, "Sunny Day")
        XCTAssertEqual(artwork.author, "")
        XCTAssertNotNil(artwork.dateTaken)
        XCTAssertEqual(artwork.lastTab, 0)
    }

    func testLegacyWithoutDescriptionsIsLeftUntouched() async throws {
        let id = "thread_incomplete"
        try writeLegacyFixture(id: id, omit: ["descriptiveDescription.txt", "creativeDescription.txt"])

        let artworks = try await store.loadAllArtworks()

        XCTAssertTrue(artworks.isEmpty)
        XCTAssertFalse(exists(id, ArtworkFiles.metadata))
        XCTAssertEqual(Set(legacyTextFilesRemaining(id)), ["name.txt", "author.txt", "date.txt", "lastTab.txt"])
    }

    func testFoldersWithoutArtworkAreIgnored() async throws {
        try FileManager.default.createDirectory(at: dir("empty"), withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: dir("recordingOnly"), withIntermediateDirectories: true)
        try Data("audio".utf8).write(to: dir("recordingOnly").appendingPathComponent("recording.m4a"))

        let artworks = try await store.loadAllArtworks()
        XCTAssertTrue(artworks.isEmpty)
    }

    func testSaveRoundTripAndExport() async throws {
        let item = ImageDescription(id: "thread_new", uiImage: Self.sampleImage(), descriptiveDescription: "D",
                                    creativeDescription: "C", lastTab: 1, name: "New", author: "Ari",
                                    dateTaken: legacyDate("2025-03-04 05:06:07"))
        try await store.save(item)

        XCTAssertTrue(exists("thread_new", ArtworkFiles.metadata))
        XCTAssertTrue(exists("thread_new", ArtworkFiles.image))
        XCTAssertEqual(legacyTextFilesRemaining("thread_new"), [])

        let loadedOptional = try await store.loadArtwork(id: "thread_new")
        var loaded = try XCTUnwrap(loadedOptional)
        XCTAssertEqual(loaded.name, "New")
        XCTAssertEqual(loaded.dateTaken, item.dateTaken)

        loaded.lastTab = 0
        store.save(item: loaded) // fire-and-forget, ordered before the next load
        let reloaded = try await store.loadArtwork(id: "thread_new")
        XCTAssertEqual(reloaded?.lastTab, 0)

        let export = try XCTUnwrap(store.getDescriptionsFileURL())
        let text = try String(contentsOf: export, encoding: .utf8)
        XCTAssertTrue(text.contains("Image ID: thread_new"))
        XCTAssertTrue(text.contains("Date Taken: 2025-03-04 05:06:07"))
    }

    func testDeletedArtworkIsNotResurrectedByLateSave() async throws {
        let item = ImageDescription(id: "thread_deleted", uiImage: Self.sampleImage(), descriptiveDescription: "D",
                                    creativeDescription: "C", lastTab: 0, name: "N", author: "A", dateTaken: Date())
        try await store.save(item)
        store.deleteDirIfExists(for: item.id)
        store.save(item: item)

        let artworks = try await store.loadAllArtworks()
        XCTAssertTrue(artworks.isEmpty)
        XCTAssertFalse(FileManager.default.fileExists(atPath: dir(item.id).path))
    }

    func testImportDecoderAppliesOrientationAndDownsamples() throws {
        // A 200×100 landscape bitmap tagged "rotate 90°" (EXIF 6) must come back upright as 100×200,
        // and a cap of 50 px must bound the longest edge.
        let base = Self.sampleImage(size: CGSize(width: 200, height: 100))
        let rotated = UIImage(cgImage: base.cgImage!, scale: 1, orientation: .right)
        let data = try XCTUnwrap(rotated.jpegData(compressionQuality: 0.9))

        let upright = try PhotoLibraryImageLoader.decodeImage(from: data)
        XCTAssertEqual(upright.imageOrientation, .up)
        XCTAssertEqual(upright.size, CGSize(width: 100, height: 200))

        let small = try PhotoLibraryImageLoader.decodeImage(from: data, maxPixelSize: 50)
        XCTAssertEqual(max(small.size.width, small.size.height), 50)

        XCTAssertThrowsError(try PhotoLibraryImageLoader.decodeImage(from: Data("not an image".utf8)))
    }
}
