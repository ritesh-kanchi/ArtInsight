//
//  PhotoLibraryImport.swift
//  Mixed-Ability-Artwork
//
//  Reusable "import a picture from Photos" UI. Hand the picked image to `PhotoInsightView`,
//  the same flow the camera uses.
//
//  Easiest: a ready-made button
//
//      PhotoLibraryImportButton { image in self.uiImage = image }
//          .buttonStyle(.glass)
//
//  Or attach the picker to any view and control it yourself:
//
//      .photoLibraryImporter(isPresented: $showPicker) { image in self.uiImage = image }
//

import PhotosUI
import SwiftUI

// MARK: - Modifier

extension View {
    /// Presents the system Photos picker (no library permission needed) and calls `onImport` on the
    /// main actor with an upright, downsampled `UIImage`. Handles HEIC and orientation, shows an alert
    /// if the photo can't be read, and posts VoiceOver announcements for loading and failure.
    ///
    /// - Parameters:
    ///   - isPresented: Shows the picker while `true`.
    ///   - isLoading: Optional. `true` while the picked photo is being decoded.
    ///   - onCancel: Called when the picker closes without a photo, or after a failure alert closes.
    ///     Use it to put VoiceOver focus back on the control that opened the picker.
    ///   - onImport: Receives the picture.
    func photoLibraryImporter(
        isPresented: Binding<Bool>,
        isLoading: Binding<Bool> = .constant(false),
        onCancel: (() -> Void)? = nil,
        onImport: @escaping (UIImage) -> Void
    ) -> some View {
        modifier(PhotoLibraryImporter(isPresented: isPresented, isLoading: isLoading, onCancel: onCancel, onImport: onImport))
    }
}

private struct PhotoLibraryImporter: ViewModifier {
    @Binding var isPresented: Bool
    @Binding var isLoading: Bool
    let onCancel: (() -> Void)?
    let onImport: (UIImage) -> Void

    @State private var selection: PhotosPickerItem?
    @State private var failureMessage: String?

    // Qualified as `Self.Content` so a top-level `Content` type can't shadow it.
    func body(content: Self.Content) -> some View {
        content
            .photosPicker(isPresented: $isPresented, selection: $selection, matching: .images)
            .onChange(of: selection) { _, item in
                guard let item else { return }
                load(item)
            }
            .onChange(of: isPresented) { wasPresented, presented in
                guard wasPresented, !presented else { return }
                // The picker can close just before the selection arrives, so wait briefly before
                // deciding the person cancelled.
                Task { @MainActor in
                    try? await Task.sleep(for: .milliseconds(400))
                    if selection == nil, !isLoading {
                        onCancel?()
                    }
                }
            }
            .alert(
                "Couldn't Open Photo",
                isPresented: Binding(
                    get: { failureMessage != nil },
                    set: { if !$0 { failureMessage = nil } }
                ),
                actions: {
                    Button("OK", role: .cancel) { onCancel?() }
                },
                message: {
                    Text(failureMessage ?? "")
                }
            )
    }

    private func load(_ item: PhotosPickerItem) {
        isLoading = true
        AccessibilityAnnouncer.announce("Opening photo")
        Task { @MainActor in
            defer {
                isLoading = false
                selection = nil
            }
            do {
                let image = try await PhotoLibraryImageLoader.loadImage(from: item)
                onImport(image)
            } catch {
                let message = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
                failureMessage = message
                AccessibilityAnnouncer.announce("Couldn't open photo. \(message)")
            }
        }
    }
}

// MARK: - Button

/// A button that opens the Photos picker and returns the chosen picture. Style it like any button,
/// for example `.buttonStyle(.glass)`. VoiceOver focus returns to it if the person cancels.
struct PhotoLibraryImportButton: View {
    var title: LocalizedStringKey = "Import"
    var systemImage: String = "photo.on.rectangle.angled"
    let onImport: (UIImage) -> Void

    @State private var isPresented = false
    @State private var isLoading = false
    @AccessibilityFocusState private var isFocused: Bool
    /// Set by the camera, whose glyphs turn to face the way the phone is held.
    @Environment(\.controlRotation) private var controlRotation

    var body: some View {
        Button {
            isPresented = true
        } label: {
            Label {
                Text(title)
            } icon: {
                if isLoading {
                    ProgressView()
                        .controlSize(.small)
                } else {
                    Image(systemName: systemImage)
                        .rotationEffect(controlRotation)
                }
            }
        }
        .disabled(isLoading)
        .accessibilityLabel(isLoading ? "Opening photo" : "Import from Photos")
        .accessibilityHint("Choose a picture of artwork from your photo library to get a description.")
        .accessibilityFocused($isFocused)
        .photoLibraryImporter(
            isPresented: $isPresented,
            isLoading: $isLoading,
            onCancel: { isFocused = true },
            onImport: onImport
        )
    }
}

#Preview {
    PhotoLibraryImportButton { _ in }
        .font(.subheadline)
        .fontWeight(.medium)
        .buttonStyle(.glass)
        .padding()
}
