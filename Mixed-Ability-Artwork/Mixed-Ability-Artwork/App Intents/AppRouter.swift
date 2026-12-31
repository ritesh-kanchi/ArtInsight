//
//  AppRouter.swift
//  Mixed-Ability-Artwork
//
//  App-level navigation requests from outside the view hierarchy: App Intents,
//  Siri, Spotlight, and the Control Center control. Intents record where the
//  app should go, and `TabInterfaceView` carries the request out.
//
//  Member of both the app and the ArtInsightControls extension, because the
//  shared `OpenScreenIntent` refers to it. In the extension it is never read.
//

import Foundation
import Observation

@MainActor
@Observable
final class AppRouter {

    /// One instance per process, so an intent's `perform()` and the views see the same requests.
    static let shared = AppRouter()

    enum Destination: Hashable {
        /// The capture screen, ready to photograph an artwork.
        case camera
        /// The library of saved artworks.
        case library
        /// A saved artwork's detail screen, by its `ImageDescription.id`.
        case artwork(id: String)
    }

    /// The latest request the interface hasn't handled yet.
    ///
    /// Stored rather than delivered as an event, so a request made while the app
    /// is still launching (before any view exists) is handled once the interface appears.
    private(set) var pendingDestination: Destination?

    /// Increments when the interface should close whatever is open on top of the
    /// tabs (an artwork, its sheets, or the photo analysis screen). Views that
    /// present that content watch this with `onChange` and close themselves.
    private(set) var returnToRootCount = 0

    func navigate(to destination: Destination) {
        pendingDestination = destination
    }

    /// Returns the pending request and clears it, so each request is handled once.
    func takePendingDestination() -> Destination? {
        defer { pendingDestination = nil }
        return pendingDestination
    }

    func returnToRoot() {
        returnToRootCount += 1
    }
}
