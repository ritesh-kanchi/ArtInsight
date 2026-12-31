//
//  ArtworkNavbar.swift
//  Mixed-Ability-Artwork
//
//  Created by Ritesh Kanchi on 8/5/24.
//

import SwiftUI


struct ArtworkNavbar: View {
    
    @Environment(\.dismiss) var dismiss
    
    @Binding var imageDescription: ImageDescription
    @Binding var name: String
    @Binding var isAlertPresented: Bool
    @Binding var regenError: Bool
    @Binding var sheetPresent: Bool
    
    @Binding var currentDescriptive: String
    @Binding var currentCreative: String
    
    @Binding var descriptionTab: Int
    
    @Binding var regenerating: Bool
    @Binding var usingRecording: Bool
    
    @FocusState var isFocused: Bool
    
    @Binding var openEditView: Bool
    @Binding var toDelete: Bool
    @Binding var detailsHidden: Bool
    
    @Binding var author: String
    @Binding var date: Date
    
    let formatter = DateFormatter();
    
    @State private var imageWrapper: ImageWrapper?
    
    @Environment(\.usesToolbarRail) private var usesToolbarRail
    
    @State private var isSavingToPhotos = false
    @State private var photoSaveResult: PhotoSaveResult?
    @AccessibilityFocusState private var isOptionsMenuFocused: Bool
    
    /// The title without the hyphens of older generated names, which VoiceOver reads aloud.
    private var displayName: String {
        name.replacingOccurrences(of: "-", with: " ")
    }

    private var byline: String {
        guard let author = imageDescription.author, !author.isEmpty else { return "" }
        return "By \(author)"
    }

    var body: some View {
        // The bar is the system navigation bar. This view only hosts its items
        // and the screen's sheets. On iPhone Duo's outer display the items move
        // to the rail, and the title stays here in the content instead.
        Group {
            if usesToolbarRail && !regenerating {
                VStack(spacing: 2) {
                    Text(displayName)
                        .font(.headline)
                        .accessibilityAddTraits(.isHeader)
                    if !byline.isEmpty {
                        Text(byline)
                            .font(.footnote)
                            .fontWeight(.medium)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 4)
            } else {
                Color.clear.frame(height: 0)
                    .accessibilityHidden(true)
            }
        }
        .navigationTitle(usesToolbarRail || regenerating ? "" : displayName)
        .navigationSubtitle(usesToolbarRail || regenerating ? "" : byline)
        .navigationBarTitleDisplayMode(.inline)
        // On the bar's host rather than the menu, so sharing works from the menu.
        .sheet(item: $imageWrapper, onDismiss: {
            sheetPresent = true
        }, content: { image in
            ActivityViewController(imageWrapper: image)
        })
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button("Back", systemImage: "chevron.left", action: close)
                    .accessibilityLabel(closeLabel)
                    .disabled(regenerating)
            }
            if let photoSaveResult, !regenerating {
                ToolbarItem(placement: .principal) {
                    PhotoSaveStatusView(result: photoSaveResult)
                        .transition(.opacity)
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                // Puts the details sheet away so the whole artwork shows, and brings it back.
                Button(
                    detailsHidden ? "Show Details" : "Hide Details",
                    systemImage: detailsHidden ? "rectangle.portrait" : "inset.filled.bottomthird.rectangle.portrait"
                ) {
                    withAnimation { detailsHidden.toggle() }
                }
                .accessibilityHint(detailsHidden ? "Shows the description and recording sheet." : "Hides the description and recording sheet so the whole artwork shows.")
                .disabled(regenerating)
            }
            ToolbarItem(placement: .topBarTrailing) {
                Menu("Options", systemImage: "ellipsis") {
                    optionsMenuItems
                }
                .accessibilityLabel("Options Menu")
                .accessibilityFocused($isOptionsMenuFocused)
            }
        }
        .sheet(isPresented: $openEditView, onDismiss: {
            openEditView = false
            sheetPresent = true
        }) {
            ArtworkEditView(openEditView: $openEditView, sheetPresent: $sheetPresent, imageDescription: $imageDescription, artworkName: $name, artworkArtist:$author, artworkDate: $date )
        }
    }
    
    private var closeLabel: String {
        "Close \(imageDescription.name ?? "") Artwork"
    }
    
    @ViewBuilder
    private var optionsMenuItems: some View {
        Menu {
            Button {
                share(text: nil)
            } label: {
                Label("Photo", systemImage: "photo")
            }
            .accessibilityHint("Shares the picture on its own.")

            Button {
                share(text: currentCreative)
            } label: {
                Label("Creative", systemImage: "paintbrush")
            }
            .accessibilityHint("Shares the picture with its creative description.")

            Button {
                share(text: currentDescriptive)
            } label: {
                Label("Descriptive", systemImage: "text.alignleft")
            }
            .accessibilityHint("Shares the picture with its descriptive description.")
        } label: {
            Label("Share", systemImage: "square.and.arrow.up")
        }
        .disabled(regenerating)
        
        Button(action: saveToPhotos) {
            Label(isSavingToPhotos ? "Saving to Photos…" : "Save to Photos", systemImage: "square.and.arrow.down")
        }
        .disabled(regenerating || isSavingToPhotos)
        .accessibilityHint("Adds this artwork's picture to your Photos library.")
        
        Button(action: {
            withAnimation {
                openEditView = true
                formatter.dateFormat = "yyyy-MM-dd"
            }
        }) {
            Label("Edit Information", systemImage: "pencil")
        }
        .disabled(regenerating)
        
        Button(action: {
            withAnimation {
                regenerating = true
                regenerate()
            }
        }) {
            Label(regenerating ? "Regenerating..." : "Regenerate Content", systemImage: "arrow.triangle.2.circlepath")
        }
        .disabled(regenerating)
        // Destructive: the menu shows it in red, set apart from the other actions.
        Button(role: .destructive) {
            isAlertPresented = true
        } label: {
            Label("Delete Artwork", systemImage: "trash")
        }
        .disabled(regenerating)
    }
    
    /// Opens the share sheet with the picture, and the given description when there is one.
    private func share(text: String?) {
        sheetPresent = false
        imageWrapper = ImageWrapper(text: text, image: imageDescription.uiImage)
    }

    private func close() {
        sheetPresent = false
        done()
        dismiss()
    }
    
    private func saveToPhotos() {
        guard !isSavingToPhotos else { return }
        isSavingToPhotos = true
        let image = imageDescription.uiImage
        let fileURL = ImageManager.shared.imageFileURL(for: imageDescription.id)
        Task { @MainActor in
            let result: PhotoSaveResult
            do {
                try await PhotoLibrarySaver.save(image: image, fileURL: fileURL)
                result = .saved
            } catch {
                let saveError = error as? PhotoSaveError ?? .saveFailed(underlying: error)
                result = .failed(saveError)
            }
            isSavingToPhotos = false
            withAnimation { photoSaveResult = result }
            // Return focus to the menu the person used, then speak the outcome. A high-priority
            // announcement isn't cut off by the focus change.
            isOptionsMenuFocused = true
            AccessibilityAnnouncer.announce(result.announcement)
            
            // Failures stay up longer so there's time to read them.
            try? await Task.sleep(for: result.isSuccess ? .seconds(3) : .seconds(8))
            if photoSaveResult == result {
                withAnimation { photoSaveResult = nil }
            }
        }
    }
    
    private func done() {
        ImageManager.shared.createDirIfNeeded(for: imageDescription.id)
        ImageManager.shared.save(item: imageDescription)
    }
    
    private func regenerate() {
        Task {
            do {
                let insight = try await ArtworkAI.current.regenerate(imageDescription)
                // The person can cancel while this runs; drop a late result.
                if regenerating { requestCompleted(insight) }
            } catch {
                regenError = true
                isAlertPresented = true
            }
        }
    }
    
    private func requestCompleted(_ insight: ArtworkInsight) {
        withAnimation {
            imageDescription.apply(insight)
            ImageManager.shared.save(item: imageDescription)
            
            name = insight.title
            currentDescriptive = insight.descriptiveDescription
            currentCreative = insight.creativeDescription
            
            
            regenerating = false
            usingRecording = false
        }
    }
}

#Preview {
    ArtworkDetailView(imageDescription: ImageDescription(id: "Image-1", uiImage: UIImage(named: "Placeholder")!, descriptiveDescription: "Description 1", creativeDescription: "creative 1", lastTab: 0, name: "This is a sample name", author: "Max", dateTaken: Date()), showSave: true)
}



struct ActivityViewController: UIViewControllerRepresentable {
    let imageWrapper: ImageWrapper
    func makeUIViewController(context: Context) -> UIActivityViewController {
        // A photo-only share leaves the text out, so apps don't get an empty text item.
        var items: [Any] = [imageWrapper.image]
        if let text = imageWrapper.text, !text.isEmpty {
            items.insert(text, at: 0)
        }
        return UIActivityViewController(activityItems: items, applicationActivities: nil)
    }
    
    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {
    }
}


/// The outcome of "Save to Photos", shown briefly in place of the title.
enum PhotoSaveResult: Equatable {
    case saved
    case failed(PhotoSaveError)
    
    var isSuccess: Bool { self == .saved }
    
    var announcement: String {
        switch self {
        case .saved:
            return "Saved to Photos."
        case .failed(let error):
            return "Couldn't save to Photos. \(error.localizedDescription)"
        }
    }
    
    static func == (lhs: PhotoSaveResult, rhs: PhotoSaveResult) -> Bool {
        switch (lhs, rhs) {
        case (.saved, .saved): return true
        case (.failed(let a), .failed(let b)): return a.localizedDescription == b.localizedDescription
        default: return false
        }
    }
}

/// A short status capsule for the Save to Photos result. Offers Open Settings when access is off.
struct PhotoSaveStatusView: View {
    let result: PhotoSaveResult
    
    @Environment(\.openURL) private var openURL
    
    var body: some View {
        switch result {
        case .saved:
            statusLabel("Saved to Photos", systemImage: "checkmark.circle.fill")
                .statusCapsule()
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Saved to Photos")
        case .failed(let error) where error.canOpenSettings:
            Button {
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    openURL(url)
                }
            } label: {
                statusLabel("Allow in Settings", systemImage: "exclamationmark.triangle.fill")
                    .statusCapsule()
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Couldn't save to Photos. Open Settings")
            .accessibilityHint("Opens Settings so you can let Art Insight add photos.")
        case .failed:
            statusLabel("Couldn't Save", systemImage: "exclamationmark.triangle.fill")
                .statusCapsule()
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Couldn't save to Photos")
        }
    }
}

/// A label whose icon is hidden from VoiceOver. The checkmark symbol would otherwise read "Selected".
private func statusLabel(_ title: String, systemImage: String) -> some View {
    Label {
        Text(title)
    } icon: {
        Image(systemName: systemImage)
            .accessibilityHidden(true)
    }
    // Otherwise a button's label in the toolbar (Allow in Settings) shows only its icon.
    .labelStyle(.titleAndIcon)
}

private extension View {
    func statusCapsule() -> some View {
        self
            .font(.subheadline)
            .fontWeight(.semibold)
            .foregroundStyle(Color.primary)
            .padding(.vertical, 10)
            .padding(.horizontal, 16)
            .glassEffect(in: .capsule)
    }
}

struct ImageWrapper: Identifiable {
    let id = UUID()
    /// Nil shares the picture alone.
    let text: String?
    let image: UIImage
}


