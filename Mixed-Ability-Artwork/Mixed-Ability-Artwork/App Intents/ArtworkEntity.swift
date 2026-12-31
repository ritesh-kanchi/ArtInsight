//
//  ArtworkEntity.swift
//  Mixed-Ability-Artwork
//
//  A saved artwork as Siri, Shortcuts, and Spotlight see it. Artworks are read
//  only through ImageManager's public API, so this doesn't depend on how
//  ImageManager stores them.
//

import AppIntents
import CoreSpotlight
import UIKit

struct ArtworkEntity: AppEntity, IndexedEntity {

    static let typeDisplayRepresentation = TypeDisplayRepresentation(
        name: "Artwork",
        numericFormat: "\(placeholder: .int) artworks"
    )

    static let defaultQuery = ArtworkQuery()

    /// The artwork's `ImageDescription.id`.
    let id: String

    @Property(title: "Title")
    var title: String

    @Property(title: "Artist")
    var artist: String

    @Property(title: "Date Taken")
    var dateTaken: Date

    @Property(title: "Descriptive Description")
    var descriptiveDescription: String

    @Property(title: "Creative Description")
    var creativeDescription: String

    /// A small JPEG for Shortcuts and Spotlight; not exposed as a property.
    private let thumbnail: Data?

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(
            title: "\(title)",
            subtitle: "\(subtitle)",
            image: thumbnail.map { .init(data: $0) }
        )
    }

    /// "By Sam, March 3, 2026", or just the date when there is no artist.
    private var subtitle: String {
        let date = dateTaken.formatted(date: .long, time: .omitted)
        return artist.isEmpty ? date : "By \(artist), \(date)"
    }

    init(_ artwork: ImageDescription) {
        id = artwork.id
        thumbnail = artwork.uiImage
            .preparingThumbnail(of: CGSize(width: 120, height: 160))?
            .jpegData(compressionQuality: 0.7)
        title = Self.displayTitle(for: artwork.name)
        artist = artwork.author ?? ""
        dateTaken = artwork.dateTaken ?? .distantPast
        descriptiveDescription = artwork.descriptiveDescription
        creativeDescription = artwork.creativeDescription
    }

    /// The title as the library shows it (ArtworkListItem replaces hyphens with spaces).
    static func displayTitle(for name: String?) -> String {
        let title = (name ?? "").replacingOccurrences(of: "-", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return title.isEmpty ? String(localized: "Untitled artwork") : title
    }
}

// MARK: - Query

struct ArtworkQuery: EntityStringQuery {

    func entities(for identifiers: [ArtworkEntity.ID]) async throws -> [ArtworkEntity] {
        identifiers
            .compactMap { ImageManager.shared.getImageDescription(fileName: $0) }
            .map(ArtworkEntity.init)
    }

    /// Matches the title, artist, or either description, so "the rainbow one" finds
    /// an artwork whose description mentions a rainbow even if its title doesn't.
    func entities(matching string: String) async throws -> [ArtworkEntity] {
        let query = string.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return Self.allArtworks() }
        let all = Self.allArtworks()
        let byTitle = all.filter { $0.title.localizedStandardContains(query) || $0.artist.localizedStandardContains(query) }
        if !byTitle.isEmpty { return byTitle }
        return all.filter {
            $0.descriptiveDescription.localizedStandardContains(query)
                || $0.creativeDescription.localizedStandardContains(query)
        }
    }

    func suggestedEntities() async throws -> [ArtworkEntity] {
        Self.allArtworks()
    }

    /// Every saved artwork, newest first (the library's order).
    static func allArtworks() -> [ArtworkEntity] {
        ImageManager.shared.getAllImageDescriptions()
            .sorted { ($0.dateTaken ?? .distantPast) > ($1.dateTaken ?? .distantPast) }
            .map(ArtworkEntity.init)
    }
}

// MARK: - System integration

enum ArtworkIndex {
    /// Refreshes everything the system knows about saved artworks: the Spotlight
    /// index, and the artwork names Siri accepts in App Shortcut phrases.
    /// Call after launch and after artworks are added.
    static func refresh() async {
        ArtInsightShortcuts.updateAppShortcutParameters()
        let index = CSSearchableIndex.default()
        do {
            // Delete first so artworks removed in the app disappear from Spotlight too.
            try await index.deleteAppEntities(ofType: ArtworkEntity.self)
            try await index.indexAppEntities(ArtworkQuery.allArtworks())
        } catch {
            print("Failed to index artworks in Spotlight: \(error)")
        }
    }
}
