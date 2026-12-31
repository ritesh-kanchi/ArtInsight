//
//  ArtworkStorage.swift
//  Mixed-Ability-Artwork
//
//  On-disk formats for saved artworks.
//
//  Every artwork lives in its own folder, `Documents/Mixed-Ability-Artwork/Descriptions/<id>/`,
//  where `<id>` is a UUID string. Folders created by older versions of the app use `thread_...`
//  ids instead, and load and migrate the same way. The folder is shared with other features
//  (for example `recording.m4a` from `AudioRecorder`), so only the files listed here belong to
//  the artwork store.
//
//  Current format (schema 1):
//      artwork.json   – `ArtworkRecord`, written atomically
//      image.jpg      – the photo, written atomically, only when missing
//
//  Legacy format (read and migrated, never written by the app):
//      image.jpg, name.txt, author.txt, date.txt ("yyyy-MM-dd HH:mm:ss"),
//      descriptiveDescription.txt, creativeDescription.txt, lastTab.txt
//

import Foundation
import UIKit

// MARK: - Errors

enum ArtworkStorageError: LocalizedError {
    case imageEncodingFailed(id: String)
    case imageMissing(id: String)
    case incompleteLegacyArtwork(id: String)
    case migrationVerificationFailed(id: String)
    case artworkWasDeleted(id: String)
    case directoryUnreadable(URL, underlying: Error)

    var errorDescription: String? {
        switch self {
        case .imageEncodingFailed(let id):
            return "Couldn't encode the picture for artwork \(id) as JPEG."
        case .imageMissing(let id):
            return "The picture for artwork \(id) is missing or unreadable."
        case .incompleteLegacyArtwork(let id):
            return "Artwork \(id) is in the old format but is missing its descriptions, so it was left as is."
        case .migrationVerificationFailed(let id):
            return "Artwork \(id) couldn't be verified after converting it to the new format. The old files were kept."
        case .artworkWasDeleted(let id):
            return "Artwork \(id) was deleted, so it wasn't saved again."
        case .directoryUnreadable(let url, let underlying):
            return "Couldn't read the artwork folder at \(url.path): \(underlying.localizedDescription)"
        }
    }
}

// MARK: - Current format

/// The metadata for one artwork, stored as `artwork.json` next to `image.jpg`.
///
/// Decoding is lenient: unknown keys are ignored and missing optional keys fall back to defaults,
/// so records written by newer or older builds still load. When you add a stored property to
/// `ImageDescription`, add it here as an optional and map it in `init(_:)` / `imageDescription(id:image:)`.
struct ArtworkRecord: Codable, Equatable {
    static let currentSchemaVersion = 1

    var schemaVersion: Int
    var id: String
    var name: String?
    var author: String?
    var dateTaken: Date?
    var descriptiveDescription: String
    var creativeDescription: String
    var lastTab: Int

    init(
        id: String,
        name: String?,
        author: String?,
        dateTaken: Date?,
        descriptiveDescription: String,
        creativeDescription: String,
        lastTab: Int
    ) {
        self.schemaVersion = Self.currentSchemaVersion
        self.id = id
        self.name = name
        self.author = author
        self.dateTaken = dateTaken
        self.descriptiveDescription = descriptiveDescription
        self.creativeDescription = creativeDescription
        self.lastTab = lastTab
    }

    init(_ item: ImageDescription) {
        self.init(
            id: item.id,
            name: item.name,
            author: item.author,
            dateTaken: item.dateTaken,
            descriptiveDescription: item.descriptiveDescription,
            creativeDescription: item.creativeDescription,
            lastTab: item.lastTab
        )
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        schemaVersion = try container.decodeIfPresent(Int.self, forKey: .schemaVersion) ?? Self.currentSchemaVersion
        id = try container.decodeIfPresent(String.self, forKey: .id) ?? ""
        name = try container.decodeIfPresent(String.self, forKey: .name)
        author = try container.decodeIfPresent(String.self, forKey: .author)
        dateTaken = try container.decodeIfPresent(Date.self, forKey: .dateTaken)
        descriptiveDescription = try container.decode(String.self, forKey: .descriptiveDescription)
        creativeDescription = try container.decode(String.self, forKey: .creativeDescription)
        lastTab = try container.decodeIfPresent(Int.self, forKey: .lastTab) ?? 0
    }

    /// Builds the in-memory model. The folder name is the source of truth for `id`.
    ///
    /// Views force-unwrap `name`, `author`, and `dateTaken`, so they are always filled in,
    /// the same way the legacy writer stored `""` and the current date for missing values.
    func imageDescription(id: String, image: UIImage, fallbackDate: Date) -> ImageDescription {
        ImageDescription(
            id: id,
            uiImage: image,
            descriptiveDescription: descriptiveDescription,
            creativeDescription: creativeDescription,
            lastTab: lastTab,
            name: name ?? "",
            author: author ?? "",
            dateTaken: dateTaken ?? fallbackDate
        )
    }

    static let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return encoder
    }()

    static let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }()
}

// MARK: - File names

enum ArtworkFiles {
    static let metadata = "artwork.json"
    static let image = "image.jpg"
}

// MARK: - Legacy format

/// Reads the original one-text-file-per-field layout.
///
/// The app no longer writes this layout, but it must keep reading it: existing installs have it,
/// and screenshot tooling writes it straight into simulator containers.
struct LegacyArtworkLayout {
    static let name = "name.txt"
    static let author = "author.txt"
    static let date = "date.txt"
    static let descriptive = "descriptiveDescription.txt"
    static let creative = "creativeDescription.txt"
    static let lastTab = "lastTab.txt"

    /// Text files that only the legacy layout uses. `image.jpg` is shared with the current format.
    static let textFiles = [name, author, date, descriptive, creative, lastTab]

    /// The legacy writer used `DateFormatter()` with this format and the device's locale and time zone.
    static let dateFormat = "yyyy-MM-dd HH:mm:ss"

    let directory: URL

    private func url(_ file: String) -> URL { directory.appendingPathComponent(file) }

    /// Legacy text files that exist in the folder.
    func presentTextFiles(fileManager: FileManager = .default) -> [URL] {
        Self.textFiles.map(url).filter { fileManager.fileExists(atPath: $0.path) }
    }

    /// The newest modification date among the legacy text files, or `nil` if there are none.
    func newestModificationDate(fileManager: FileManager = .default) -> Date? {
        presentTextFiles(fileManager: fileManager)
            .compactMap { try? $0.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate }
            .max()
    }

    /// Lays the legacy fields over `base` (or over defaults when `base` is `nil`).
    ///
    /// Each field comes from its text file when that file exists and is readable, and from `base`
    /// otherwise. Returns `nil` when neither source has both descriptions, the minimum for an artwork.
    func record(id: String, overlaying base: ArtworkRecord?) -> ArtworkRecord? {
        func text(_ file: String) -> String? { try? String(contentsOf: url(file), encoding: .utf8) }

        guard let descriptive = text(Self.descriptive) ?? base?.descriptiveDescription,
              let creative = text(Self.creative) ?? base?.creativeDescription else {
            return nil
        }

        let lastTab = text(Self.lastTab)
            .flatMap { Int($0.trimmingCharacters(in: .whitespacesAndNewlines)) }
            ?? base?.lastTab ?? 0
        let dateTaken = text(Self.date).flatMap(Self.parseDate) ?? base?.dateTaken

        return ArtworkRecord(
            id: id,
            name: text(Self.name) ?? base?.name,
            author: text(Self.author) ?? base?.author,
            dateTaken: dateTaken,
            descriptiveDescription: descriptive,
            creativeDescription: creative,
            lastTab: lastTab
        )
    }

    /// Parses a legacy date. Tries the device settings first (what the legacy writer used), then a
    /// fixed POSIX locale so files written by tools on another machine also parse.
    static func parseDate(_ raw: String) -> Date? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        for formatter in dateFormatters {
            if let date = formatter.date(from: trimmed) { return date }
        }
        return nil
    }

    private static let dateFormatters: [DateFormatter] = {
        let device = DateFormatter()
        device.dateFormat = dateFormat

        let posix = DateFormatter()
        posix.locale = Locale(identifier: "en_US_POSIX")
        posix.calendar = Calendar(identifier: .gregorian)
        posix.dateFormat = dateFormat

        return [device, posix]
    }()
}
