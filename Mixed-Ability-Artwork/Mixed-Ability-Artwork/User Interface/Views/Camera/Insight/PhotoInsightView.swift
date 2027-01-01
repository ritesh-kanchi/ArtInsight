//
//  PhotoInsightView.swift
//  Mixed-Ability-Artwork
//
//  Created by Ritesh Kanchi on 7/23/24.
//

import SwiftUI

struct PhotoInsightView: View {
    
    typealias Completion = (ImageDescription) -> Void
    
    // MARK: Properties
    
    @Environment(\.dismiss) var dismiss
    @Environment(\.usesToolbarRail) private var usesToolbarRail
    
    @State private var isAlertPresented = false
    
    // MARK: User-inputted Properties
    @State private var artworkName: String = ""
    @State private var artworkArtist: String = ""
    @State private var artworkDate: Date = Date()
    
    @State private var addedArtworkInfo = false
    @State private var progress = 0
    
    @State private var newImageDescription: ImageDescription? = nil
    
    /// Set when Apple Intelligence can't be used, so the alert can say why.
    @State private var unavailable: ArtworkAIUnavailable? = nil
    /// Set when saving the undescribed picture to Photos fails.
    @State private var photoSaveError: PhotoSaveError? = nil
    /// Settings' Save Captures to Photos.
    @AppStorage(PhotoAutoSave.storageKey) private var savesCapturesToPhotos = false
    /// Set once the picture is in Photos, so a failed description doesn't offer to save it again.
    @State private var isInPhotos = false
    
    let uiImage: UIImage
    /// Whether to offer saving the picture to Photos when it can't be described.
    /// Off for pictures imported from Photos, which are already there.
    let offersSaveToPhotos: Bool
    /// Set when this is drawn in place over the camera instead of presented:
    /// it closes by calling this, and its picture grows out of the camera's
    /// capture frame, so the feed seems to freeze into the picture.
    let closeInPlace: (() -> Void)?
    /// After a capture, the camera whose feed, frozen at the shutter, is
    /// the picture: the stage draws none over it, so the viewfinder stays
    /// as it was, and the feed takes the scanning light.
    let frozenFeed: DataModel?
    let completion: Completion?
    
    init(uiImage: UIImage, offersSaveToPhotos: Bool = true, closeInPlace: (() -> Void)? = nil,
         frozenFeed: DataModel? = nil, completion: Completion? = nil) {
        self.uiImage = uiImage
        self.offersSaveToPhotos = offersSaveToPhotos
        self.closeInPlace = closeInPlace
        self.frozenFeed = frozenFeed
        self.completion = completion
    }
    
    private var isInPlace: Bool { closeInPlace != nil }
    
    var body: some View {
        Group {
            if isInPlace {
                // Already in the camera's navigation stack, whose rail takes
                // Cancel on iPhone Duo.
                stage
                    .accessibilityAddTraits(.isModal)
            } else {
                // A navigation bar is what moves Cancel onto iPhone Duo's rail. The stack
                // is always present, and its bar hidden elsewhere, so folding or
                // unfolding mid-analysis keeps this view's state.
                NavigationStack {
                    stage
                        .navigationBarHiddenOffRail()
                }
            }
        }
        .onAppear {
            saveCaptureIfOn()
            sendRequest()
            if isInPlace {
                // A presented screen moves VoiceOver itself; this one is drawn in place.
                AccessibilityNotification.ScreenChanged(nil).post()
            }
        }
        .onDisappear() {
            if !isInPlace { dismiss() }
        }
        .alert(isPresented: $isAlertPresented, content: { alert })
        .environment(\.colorScheme, .dark)
        .sensoryFeedback(.impact(flexibility: .soft, intensity: 0.5), trigger: newImageDescription != nil)
        // The frozen feed scans until the picture is described.
        .onChange(of: newImageDescription == nil, initial: true) { _, isDescribing in
            frozenFeed?.isScanningFeed = isDescribing
        }
    }
    
    private var stage: some View {
        InsightStage(
            image: frozenFeed == nil ? Image(uiImage: uiImage) : nil,
            status: newImageDescription != nil ? "Described" : "Describing…",
            finishedTitle: describedName,
            statusAccessibilityLabel: describedName ?? "Describing artwork",
            // On iPhone Duo's outer display, Cancel is on the rail instead.
            onCancel: usesToolbarRail ? nil : cancel,
            growsFromCaptureFrame: isInPlace,
            dropsInStatus: frozenFeed != nil
        )
        .toolbar {
            if usesToolbarRail && newImageDescription == nil {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", systemImage: "xmark", role: .cancel, action: cancel)
                }
            }
        }
    }
    
    private func cancel() {
        withAnimation {
            close()
        }
    }
    
    /// Back to the camera, or the Library, that this was shown over.
    private func close() {
        if let closeInPlace {
            closeInPlace()
        } else {
            dismiss()
        }
    }
    
    /// The new artwork's title, once it's described.
    private var describedName: String? {
        newImageDescription?.name?.replacingOccurrences(of: "-", with: " ")
    }
    
    
    private var dismissButton: Alert.Button {
        let label = Text("Dismiss")
        return Alert.Button.default(label) {
            //requestCompleted(description: "Failed to generate description")
            close()
        }
    }
    
    private func finishInsight() {
        withAnimation {
            if newImageDescription != nil {
                DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
                    completion?(newImageDescription!)
                }
            }
        }
    }
    
    private var alert: Alert {
        if let photoSaveError {
            return Alert(title: Text("Couldn't Save to Photos"), message: Text(photoSaveError.localizedDescription), dismissButton: dismissButton)
        }
        
        if let unavailable {
            let title = Text(unavailable.title)
            let message = Text(unavailable.message)
            guard offersSaveToPhotos, !isInPhotos else {
                return Alert(title: title, message: message, dismissButton: dismissButton)
            }
            // Without a description there's no artwork to add to the library, so
            // offer to keep the picture in Photos instead of losing it.
            return Alert(
                title: title,
                message: message,
                primaryButton: .default(Text("Save to Photos"), action: savePhotoWithoutDescription),
                secondaryButton: .cancel(Text("Dismiss")) { close() }
            )
        }
        
        let title = Text("Oops! Something went wrong")
        let message = Text("Try again later")
        
        return Alert(title: title, message: message, dismissButton: dismissButton)
    }
    
    /// Adds a camera picture to Photos when Settings says to, before it's described,
    /// so it's kept even if describing fails. Imported pictures are already there.
    private func saveCaptureIfOn() {
        guard offersSaveToPhotos, savesCapturesToPhotos else { return }
        Task { @MainActor in
            do {
                try await PhotoLibrarySaver.save(image: uiImage, fileURL: nil)
                isInPhotos = true
            } catch {
                AccessibilityAnnouncer.announce("Couldn't save to Photos.")
            }
        }
    }

    private func savePhotoWithoutDescription() {
        Task { @MainActor in
            do {
                try await PhotoLibrarySaver.save(image: uiImage, fileURL: nil)
                AccessibilityAnnouncer.announce("Saved to Photos.")
                close()
            } catch {
                photoSaveError = error as? PhotoSaveError ?? .saveFailed(underlying: error)
                isAlertPresented = true
            }
        }
    }
    
    private func sendRequest() {
        withAnimation { progress = 10 }
        Task {
            do {
                let (id, insight) = try await ArtworkAI.current.describe(uiImage) { percent in
                    withAnimation { progress = percent }
                }
                requestCompleted(id: id, insight: insight)
            } catch {
                unavailable = error as? ArtworkAIUnavailable
                isAlertPresented = true
            }
        }
    }
    
    private func requestCompleted(id: String, insight: ArtworkInsight) {
        withAnimation {
            progress = 100
            
            
            newImageDescription = ImageDescription(
                id: id,
                uiImage: uiImage,
                descriptiveDescription: insight.descriptiveDescription,
                creativeDescription: insight.creativeDescription,
                lastTab: 0,
                name: insight.title,
                author: artworkArtist,
                dateTaken: artworkDate
            )
            
            finishInsight()
        }
    }
}

#Preview {
    PhotoInsightView(uiImage: UIImage(named: "preview-artwork")!)
}
