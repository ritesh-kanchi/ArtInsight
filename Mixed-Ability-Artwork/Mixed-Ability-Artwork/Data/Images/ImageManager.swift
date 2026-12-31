//
//  ImageManager.swift
//  Mixed-Ability-Artwork
//
//  Created by Melanie Kneitmix on 5/23/24.
//

import Foundation
import UIKit
import os

/// Stores artworks on disk. See `ArtworkStorage.swift` for the file formats.
///
/// All disk access runs on one serial background queue. Saves and deletes run in the order they
/// were requested, and a load always sees every save or delete requested before it.
///
/// Legacy artworks are migrated as they are loaded. Migration is per artwork, idempotent, and safe
/// if interrupted:
/// 1. Build the record: start from `artwork.json` if present, and lay any legacy text files over it
///    when they are newer than the JSON (or the JSON is missing).
/// 2. Write `artwork.json` atomically (temporary file plus rename), then decode it again to verify it.
/// 3. Only then delete the legacy text files. `image.jpg` and other files (such as `recording.m4a`)
///    are never moved or deleted by migration.
/// If the app stops after step 2, the leftover legacy files are older than the JSON and are cleaned up
/// on the next load. If a tool later writes legacy files into a migrated folder, they are newer than the
/// JSON, so they win and are migrated again.
final class ImageManager: @unchecked Sendable {

    // MARK: Properties

    static let shared = ImageManager()

    /// `Documents/Mixed-Ability-Artwork/Descriptions`
    let rootDirectory: URL

    private let descriptionsFile = "descriptions.txt"

    private let fileManager = FileManager.default

    /// Serial queue for every read and write. Mutable state below is only touched on it.
    private let queue = DispatchQueue(label: "ArtInsight.ImageManager", qos: .userInitiated)

    /// Ids deleted during this session, so a late save can't bring an artwork back.
    private var deletedIDs = Set<String>()

    private let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "ArtInsight", category: "ArtworkStorage")

    private let exportDateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = LegacyArtworkLayout.dateFormat
        return formatter
    }()

    // MARK: Initialization

    private convenience init() {
        let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        self.init(rootDirectory: documents.appendingPathComponent("Mixed-Ability-Artwork/Descriptions", isDirectory: true))
    }

    /// Creates a store rooted at `rootDirectory`. The app uses `shared`; tests pass a temporary folder.
    init(rootDirectory: URL) {
        self.rootDirectory = rootDirectory
        createDirIfNeeded(for: "")
    }

    // MARK: Loading

    /// Loads every artwork off the main thread, migrating legacy folders as it goes.
    ///
    /// Artworks that can't be read are logged and skipped. Throws only if the library folder itself
    /// can't be listed, so callers can keep what they already show instead of clearing it.
    func loadAllArtworks() async throws -> [ImageDescription] {
        try await withCheckedThrowingContinuation { continuation in
            queue.async {
                continuation.resume(with: Result { try self.loadAllOnQueue() })
            }
        }
    }

    /// Loads one artwork off the main thread, migrating it if needed.
    func loadArtwork(id: String) async throws -> ImageDescription? {
        try await withCheckedThrowingContinuation { continuation in
            queue.async {
                continuation.resume(with: Result { try self.loadOnQueue(id: id) })
            }
        }
    }

    /// Blocking version of `loadAllArtworks()`. Prefer the async version from UI code.
    func getAllImageDescriptions() -> [ImageDescription] {
        queue.sync {
            do {
                return try loadAllOnQueue()
            } catch {
                logger.error("Couldn't list artworks: \(error.localizedDescription, privacy: .public)")
                return []
            }
        }
    }

    /// Blocking load of one artwork. Prefer `loadArtwork(id:)` from UI code.
    func getImageDescription(fileName: String) -> ImageDescription? {
        queue.sync {
            do {
                return try loadOnQueue(id: fileName)
            } catch {
                logger.error("Couldn't load artwork \(fileName, privacy: .public): \(error.localizedDescription, privacy: .public)")
                return nil
            }
        }
    }

    // MARK: Saving

    /// Saves an artwork off the main thread. The metadata is rewritten atomically; the picture is
    /// written only when it isn't on disk yet, because an artwork's picture never changes.
    func save(_ item: ImageDescription) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            queue.async {
                continuation.resume(with: Result { try self.saveOnQueue(item) })
            }
        }
    }

    /// Fire-and-forget save for UI call sites. Failures are logged.
    func save(item: ImageDescription) {
        queue.async {
            do {
                try self.saveOnQueue(item)
            } catch {
                self.logger.error("Couldn't save artwork \(item.id, privacy: .public): \(error.localizedDescription, privacy: .public)")
            }
        }
    }

    // MARK: Deleting

    /// Deletes an artwork's folder (picture, metadata, and recording) after any pending saves.
    func deleteDirIfExists(for filename: String) {
        guard !filename.isEmpty else { return }
        queue.async {
            self.deletedIDs.insert(filename)
            let dir = self.directory(for: filename)
            guard self.fileManager.fileExists(atPath: dir.path) else { return }
            do {
                try self.fileManager.removeItem(at: dir)
            } catch {
                self.logger.error("Couldn't delete artwork \(filename, privacy: .public): \(error.localizedDescription, privacy: .public)")
            }
        }
    }

    // MARK: Folders and files

    /// Creates the artwork's folder. Saving creates it too, so calling this first is optional.
    func createDirIfNeeded(for filename: String) {
        do {
            try fileManager.createDirectory(at: directory(for: filename), withIntermediateDirectories: true)
        } catch {
            logger.error("Couldn't create folder for \(filename, privacy: .public): \(error.localizedDescription, privacy: .public)")
        }
    }

    /// The artwork's picture on disk, or `nil` if it hasn't been written yet.
    func imageFileURL(for id: String) -> URL? {
        let url = directory(for: id).appendingPathComponent(ArtworkFiles.image)
        return fileManager.fileExists(atPath: url.path) ? url : nil
    }

    // MARK: Export

    /// Writes `descriptions.txt` (a plain-text dump of every artwork) and returns its URL.
    /// Used by Internal ▸ Share Descriptions.
    func getDescriptionsFileURL() -> URL? {
        queue.sync {
            do {
                let url = try generateDescriptionsOnQueue()
                return fileManager.fileExists(atPath: url.path) ? url : nil
            } catch {
                logger.error("Couldn't write descriptions export: \(error.localizedDescription, privacy: .public)")
                return nil
            }
        }
    }

    func generateDescriptions() {
        _ = getDescriptionsFileURL()
    }

    private func generateDescriptionsOnQueue() throws -> URL {
        dispatchPrecondition(condition: .onQueue(queue))
        let fileURL = rootDirectory.appendingPathComponent(descriptionsFile)
        var entries = ""
        for image in try loadAllOnQueue() {
            guard let name = image.name, let dateTaken = image.dateTaken else { continue }
            entries.append("""
            Image ID: \(image.id)
            Name: \(name)
            Date Taken: \(exportDateFormatter.string(from: dateTaken))
            Descriptive: \(image.descriptiveDescription)
            Creative: \(image.creativeDescription)
            ------------------------------

            """)
        }
        try Data(entries.utf8).write(to: fileURL, options: .atomic)
        return fileURL
    }

    // MARK: - Queue-confined implementation

    private func directory(for id: String) -> URL {
        id.isEmpty ? rootDirectory : rootDirectory.appendingPathComponent(id, isDirectory: true)
    }

    private func metadataURL(for id: String) -> URL {
        directory(for: id).appendingPathComponent(ArtworkFiles.metadata)
    }

    private func loadAllOnQueue() throws -> [ImageDescription] {
        dispatchPrecondition(condition: .onQueue(queue))

        let folders: [URL]
        do {
            folders = try fileManager.contentsOfDirectory(
                at: rootDirectory,
                includingPropertiesForKeys: [.isDirectoryKey],
                options: [.skipsHiddenFiles]
            )
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            return []
        } catch {
            throw ArtworkStorageError.directoryUnreadable(rootDirectory, underlying: error)
        }

        var artworks: [ImageDescription] = []
        for folder in folders where (try? folder.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true {
            let id = folder.lastPathComponent
            do {
                if let artwork = try loadOnQueue(id: id) {
                    artworks.append(artwork)
                }
            } catch {
                logger.error("Skipping artwork \(id, privacy: .public): \(error.localizedDescription, privacy: .public)")
            }
        }
        return artworks.sorted { ($0.dateTaken ?? .distantPast) > ($1.dateTaken ?? .distantPast) }
    }

    /// Loads one folder. Returns `nil` for folders that hold no artwork (for example a folder that
    /// only has a recording). Migrates legacy files as described on the type.
    private func loadOnQueue(id: String) throws -> ImageDescription? {
        dispatchPrecondition(condition: .onQueue(queue))

        let dir = directory(for: id)
        let jsonURL = metadataURL(for: id)
        let legacy = LegacyArtworkLayout(directory: dir)

        let jsonDate = modificationDate(of: jsonURL)
        let legacyDate = legacy.newestModificationDate(fileManager: fileManager)

        var storedRecord: ArtworkRecord?
        var storedRecordError: Error?
        if jsonDate != nil {
            do {
                storedRecord = try readRecord(at: jsonURL)
            } catch {
                storedRecordError = error
            }
        }

        // Legacy files win when they are newer than a readable JSON, or when there is no readable JSON.
        let legacyIsSourceOfTruth: Bool = {
            guard let legacyDate else { return false }
            guard storedRecord != nil, let jsonDate else { return true }
            return legacyDate > jsonDate
        }()

        let record: ArtworkRecord
        if legacyIsSourceOfTruth {
            guard let migrated = legacy.record(id: id, overlaying: storedRecord) else {
                // Not enough data to build an artwork. Leave every file untouched.
                throw storedRecordError ?? ArtworkStorageError.incompleteLegacyArtwork(id: id)
            }
            try migrate(id: id, to: migrated, legacy: legacy)
            record = migrated
        } else if let storedRecord {
            record = storedRecord
            // Older legacy files next to the JSON are leftovers from an interrupted migration.
            if legacyDate != nil {
                removeLegacyTextFiles(legacy, id: id)
            }
        } else if let storedRecordError {
            throw storedRecordError
        } else {
            return nil
        }

        return try makeDescription(id: id, record: record)
    }

    private func makeDescription(id: String, record: ArtworkRecord) throws -> ImageDescription {
        let imageURL = directory(for: id).appendingPathComponent(ArtworkFiles.image)
        guard let image = UIImage(contentsOfFile: imageURL.path) else {
            throw ArtworkStorageError.imageMissing(id: id)
        }
        let fallbackDate = modificationDate(of: imageURL) ?? Date()
        return record.imageDescription(id: id, image: image, fallbackDate: fallbackDate)
    }

    private func migrate(id: String, to record: ArtworkRecord, legacy: LegacyArtworkLayout) throws {
        let jsonURL = metadataURL(for: id)
        try writeRecord(record, to: jsonURL)
        // Verify before removing anything. Compare canonical encodings, because ISO 8601 dates
        // drop fractional seconds.
        guard let readBack = try? readRecord(at: jsonURL),
              let expected = try? ArtworkRecord.encoder.encode(record),
              (try? ArtworkRecord.encoder.encode(readBack)) == expected else {
            throw ArtworkStorageError.migrationVerificationFailed(id: id)
        }
        removeLegacyTextFiles(legacy, id: id)
        logger.info("Migrated artwork \(id, privacy: .public) to \(ArtworkFiles.metadata, privacy: .public)")
    }

    private func saveOnQueue(_ item: ImageDescription) throws {
        dispatchPrecondition(condition: .onQueue(queue))
        guard !deletedIDs.contains(item.id) else {
            throw ArtworkStorageError.artworkWasDeleted(id: item.id)
        }

        let dir = directory(for: item.id)
        try fileManager.createDirectory(at: dir, withIntermediateDirectories: true)

        let imageURL = dir.appendingPathComponent(ArtworkFiles.image)
        if !fileManager.fileExists(atPath: imageURL.path) {
            guard let data = item.uiImage.jpegData(compressionQuality: 1.0) else {
                throw ArtworkStorageError.imageEncodingFailed(id: item.id)
            }
            try data.write(to: imageURL, options: .atomic)
        }

        try writeRecord(ArtworkRecord(item), to: metadataURL(for: item.id))
        // The JSON now holds the latest data, so any legacy text files are stale.
        removeLegacyTextFiles(LegacyArtworkLayout(directory: dir), id: item.id)
    }

    private func readRecord(at url: URL) throws -> ArtworkRecord {
        try ArtworkRecord.decoder.decode(ArtworkRecord.self, from: Data(contentsOf: url))
    }

    private func writeRecord(_ record: ArtworkRecord, to url: URL) throws {
        let data = try ArtworkRecord.encoder.encode(record)
        try data.write(to: url, options: .atomic)
    }

    private func removeLegacyTextFiles(_ legacy: LegacyArtworkLayout, id: String) {
        for url in legacy.presentTextFiles(fileManager: fileManager) {
            do {
                try fileManager.removeItem(at: url)
            } catch {
                // Harmless: the files are older than the JSON, so the next load removes them.
                logger.error("Couldn't remove legacy file \(url.lastPathComponent, privacy: .public) for \(id, privacy: .public): \(error.localizedDescription, privacy: .public)")
            }
        }
    }

    private func modificationDate(of url: URL) -> Date? {
        guard fileManager.fileExists(atPath: url.path) else { return nil }
        return try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
    }
}
