//
//  Mixed_Ability_ArtworkTests.swift
//  Mixed-Ability-ArtworkTests
//
//  Created by Melanie Kneitmix on 5/3/24.
//
//  Library search and artist filtering.
//

import XCTest
import UIKit
@testable import Mixed_Ability_Artwork

final class LibraryFilterTests: XCTestCase {

    private func artwork(_ id: String, name: String, author: String?, description: String = "",
                         date: Date = Date(timeIntervalSince1970: 0)) -> ImageDescription {
        ImageDescription(id: id, uiImage: UIImage(), descriptiveDescription: description,
                         creativeDescription: "", lastTab: 0, name: name, author: author, dateTaken: date)
    }

    private lazy var library = [
        artwork("1", name: "Rainbow Garden", author: "Maya", description: "Tall flowers under a rainbow.",
                date: Date(timeIntervalSince1970: 2_000)),
        artwork("2", name: "Blue Monster", author: " maya ", description: "A friendly monster.",
                date: Date(timeIntervalSince1970: 1_000)),
        artwork("3", name: "Family at the Park", author: "Léo", description: "Four people and a cat."),
        artwork("4", name: "Untitled", author: "  "),
        artwork("5", name: "Boats", author: nil, description: "Boats on blue water."),
    ]

    private func ids(_ artworks: [ImageDescription]) -> [String] { artworks.map(\.id) }

    func testArtistsAreMergedIgnoringCaseSpacingAndAccents() {
        let artists = LibraryFilter.artists(in: library)
        XCTAssertEqual(artists.map(\.name), ["Léo", "Maya"])
        XCTAssertEqual(artists.map(\.count), [1, 2])
        // The spelling on the most recent artwork wins.
        XCTAssertEqual(artists.last?.name, "Maya")
        XCTAssertEqual(LibraryFilter.artistKey("LEO"), LibraryFilter.artistKey("Léo"))
    }

    func testBlankAuthorsHaveNoArtist() {
        XCTAssertNil(LibraryFilter.artistKey(nil))
        XCTAssertNil(LibraryFilter.artistKey("   "))
        XCTAssertEqual(ids(LibraryFilter.apply(to: library, search: "", artist: .unnamed)), ["4", "5"])
    }

    func testArtistFilter() {
        let maya = LibraryFilter.artistKey("Maya")!
        XCTAssertEqual(ids(LibraryFilter.apply(to: library, search: "", artist: .artist(maya))), ["1", "2"])
        XCTAssertEqual(LibraryFilter.apply(to: library, search: "", artist: .all).count, library.count)
    }

    func testSearchMatchesTitleArtistAndDescription() {
        XCTAssertEqual(ids(LibraryFilter.apply(to: library, search: "monster", artist: .all)), ["2"])
        XCTAssertEqual(ids(LibraryFilter.apply(to: library, search: "leo", artist: .all)), ["3"])
        XCTAssertEqual(ids(LibraryFilter.apply(to: library, search: "rainbow", artist: .all)), ["1"])
        XCTAssertEqual(ids(LibraryFilter.apply(to: library, search: "blue", artist: .all)), ["2", "5"])
    }

    func testEverySearchWordMustMatch() {
        XCTAssertEqual(ids(LibraryFilter.apply(to: library, search: "blue water", artist: .all)), ["5"])
        XCTAssertTrue(LibraryFilter.apply(to: library, search: "blue giraffe", artist: .all).isEmpty)
    }

    func testSearchAndArtistCombine() {
        let maya = LibraryFilter.artistKey("Maya")!
        XCTAssertEqual(ids(LibraryFilter.apply(to: library, search: "blue", artist: .artist(maya))), ["2"])
    }

    func testBlankSearchShowsEverything() {
        XCTAssertEqual(LibraryFilter.apply(to: library, search: "   ", artist: .all).count, library.count)
    }
}
