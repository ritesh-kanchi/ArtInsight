//
//  ArtworkContextMenu.swift
//  Mixed-Ability-Artwork
//
//  The long-press menu on Library artworks, shared by the list and the grid.
//

import SwiftUI
import UIKit

/// What the Library can do to one artwork. `LibraryView` provides these, since it owns
/// the artworks, the share sheet, and the Save to Photos status.
struct ArtworkActions {
    var share: (ImageDescription) -> Void
    var saveToPhotos: (ImageDescription) -> Void
    /// Deletes right away. The menu asks first.
    var delete: (ImageDescription) -> Void
}

extension EnvironmentValues {
    /// Nil outside the Library (and in previews), where artworks get no menu.
    @Entry var artworkActions: ArtworkActions?
}

extension ImageDescription {
    /// The description the person last read: descriptive or creative. Share sends this one,
    /// as Share on the artwork screen does.
    var currentDescription: String {
        lastTab == 0 ? descriptiveDescription : creativeDescription
    }

    /// The title without the hyphens of older generated names.
    var displayName: String {
        (name ?? "").replacingOccurrences(of: "-", with: " ")
    }
}

extension View {
    /// Adds the artwork's long-press menu, with the same items as VoiceOver actions.
    /// - Parameter swipeToDelete: Also adds a Delete swipe action. Use only on `List` rows,
    ///   the only place swipe actions work.
    func artworkContextMenu(_ artwork: ImageDescription, cornerRadius: CGFloat, swipeToDelete: Bool = false) -> some View {
        modifier(ArtworkContextMenu(artwork: artwork, cornerRadius: cornerRadius, swipeToDelete: swipeToDelete))
    }
}

/// The two descriptions, named as the artwork screen's picker names them.
private enum DescriptionKind: CaseIterable {
    case descriptive, creative

    var title: String {
        switch self {
        case .descriptive: "Descriptive"
        case .creative: "Creative"
        }
    }

    func text(of artwork: ImageDescription) -> String {
        switch self {
        case .descriptive: artwork.descriptiveDescription
        case .creative: artwork.creativeDescription
        }
    }
}

private struct ArtworkContextMenu: ViewModifier {

    let artwork: ImageDescription
    let cornerRadius: CGFloat
    let swipeToDelete: Bool

    @Environment(\.artworkActions) private var actions
    @State private var confirmingDelete = false

    func body(content: Content) -> some View {
        if let actions {
            content
                .contextMenu {
                    menuItems(actions)
                } preview: {
                    preview
                }
                .swipeActions(edge: .trailing) {
                    if swipeToDelete {
                        // Not `.destructive`: that removes the row at once, before the person confirms.
                        Button {
                            confirmingDelete = true
                        } label: {
                            Label("Delete", systemImage: "trash")
                        }
                        .tint(.red)
                    }
                }
                // A long-press menu is hard to find with VoiceOver, so its items are also
                // actions (swipe up or down). Swipe actions already are, so Delete isn't repeated.
                .accessibilityActions {
                    Button("Share") { actions.share(artwork) }
                    ForEach(DescriptionKind.allCases, id: \.self) { kind in
                        Button("Copy \(kind.title) Description") { copy(kind) }
                    }
                    Button("Save to Photos") { actions.saveToPhotos(artwork) }
                    if !swipeToDelete {
                        Button("Delete Artwork") { confirmingDelete = true }
                    }
                }
                // On the artwork itself, so on iPad and wide iPhones the popover points at it.
                .confirmationDialog("Delete \(artwork.displayName)?", isPresented: $confirmingDelete, titleVisibility: .visible) {
                    Button("Delete Artwork", role: .destructive) {
                        actions.delete(artwork)
                    }
                } message: {
                    Text("The picture, its descriptions, and any recording will be deleted.")
                }
        } else {
            content
        }
    }

    @ViewBuilder
    private func menuItems(_ actions: ArtworkActions) -> some View {
        Button {
            actions.share(artwork)
        } label: {
            Label("Share", systemImage: "square.and.arrow.up")
        }

        Menu {
            ForEach(DescriptionKind.allCases, id: \.self) { kind in
                Button("\(kind.title) Description") { copy(kind) }
            }
        } label: {
            Label("Copy Description", systemImage: "doc.on.doc")
        }

        Button {
            actions.saveToPhotos(artwork)
        } label: {
            Label("Save to Photos", systemImage: "square.and.arrow.down")
        }

        Divider()

        Button(role: .destructive) {
            confirmingDelete = true
        } label: {
            Label("Delete Artwork", systemImage: "trash")
        }
    }

    private func copy(_ kind: DescriptionKind) {
        UIPasteboard.general.string = kind.text(of: artwork)
        AccessibilityAnnouncer.announce("\(kind.title) description copied.")
    }

    /// The whole picture, uncropped, so the person can see it without opening it.
    private var preview: some View {
        artwork.image
            .resizable()
            .scaledToFit()
            .frame(idealWidth: 360, maxWidth: 360, maxHeight: 480)
            .clipShape(.rect(cornerRadius: cornerRadius, style: .continuous))
            .accessibilityLabel(artwork.displayName)
    }
}
