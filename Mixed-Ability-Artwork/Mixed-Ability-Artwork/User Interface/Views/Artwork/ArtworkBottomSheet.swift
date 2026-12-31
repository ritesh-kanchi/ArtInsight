//
//  ArtworkBottomSheet.swift
//  Mixed-Ability-Artwork
//
//  Created by Ritesh Kanchi on 7/26/24.
//

import SwiftUI

struct ArtworkBottomSheet: View {
    @Environment(\.dismiss) var dismiss
    
    @State private var sheetTab = 0
    
    @State private var selectedDetent: PresentationDetent = .medium
    
    /// Owned here rather than by the Recording page, so a recording keeps
    /// going (and playback keeps its place) when you switch tabs.
    @State private var recording: RecordingSession
    
    @Binding private var isAlertPresented: Bool
    @Binding private var regenError: Bool
    @Binding private var imageDescription: ImageDescription
    @Binding var name: String
    
    @Binding var currentDescriptive: String
    @Binding var currentCreative: String
    
    @Binding var descriptionTab: Int
    
    @Binding var regenerating: Bool
    @Binding var usingRecording: Bool
    @Binding var toDelete: Bool
    /// Where this sheet's top edge is on screen, so the artwork can sit in the
    /// space above it.
    @Binding var sheetTop: CGFloat
    
    /// The full-screen stage shown while the artwork is regenerated, the same
    /// one shown when it was first described. Presented from here, the topmost
    /// presentation, so it covers this sheet too while the sheet (and any
    /// recording) stays alive underneath. `nil` when it isn't up.
    @State private var stage: RegenerationPhase?
    /// The description when regeneration began, to tell a finished regeneration
    /// (which changes it) from a cancelled one.
    @State private var descriptiveAtStart = ""
    /// Whether this regeneration uses a recording, kept for the finished state
    /// after `usingRecording` has been cleared.
    @State private var stageUsesRecording = false
    
    private enum RegenerationPhase { case working, done }
    
    
    init(isAlertPresented: Binding<Bool>, regenError: Binding<Bool>, imageDescription: Binding<ImageDescription>, name: Binding<String>, currentDescriptive: Binding<String>, currentCreative: Binding<String>, descriptionTab: Binding<Int>, regenerating: Binding<Bool>, usingRecording: Binding<Bool>, toDelete: Binding<Bool>, sheetTop: Binding<CGFloat> = .constant(.infinity)){
        _isAlertPresented = isAlertPresented
        _regenError = regenError
        _imageDescription = imageDescription
        _name = name
        _currentDescriptive = currentDescriptive
        _currentCreative = currentCreative
        _descriptionTab = descriptionTab
        _regenerating = regenerating
        _usingRecording = usingRecording
        _toDelete = toDelete
        _sheetTop = sheetTop
        _recording = State(initialValue: RecordingSession(artworkID: imageDescription.wrappedValue.id))
    }
    
    
    var body: some View {
        TabViewContainer(sheetTab: $sheetTab,
                         recording: recording,
                         isAlertPresented: $isAlertPresented,
                         regenError: $regenError,
                         imageDescription: $imageDescription,
                         name: $name,
                         currentDescriptive: $currentDescriptive,
                         currentCreative: $currentCreative,
                         descriptionTab: $descriptionTab,
                         regenerating: $regenerating,
                         usingRecording: $usingRecording)
        // A safe-area bar insets the pages' scroll views and gives them the
        // system scroll edge effect, so content blurs out under the glass tabs.
        .safeAreaBar(edge: .top) {
            SheetHeader(sheetTab: $sheetTab)
        }
        .presentationDragIndicator(.visible)
        .presentationBackgroundInteraction(.enabled)
        .interactiveDismissDisabled()
        .accessibilityAddTraits(.isModal)
        .padding(.top, 30)
        .onGeometryChange(for: CGFloat.self) { proxy in
            proxy.frame(in: .global).minY
        } action: { top in
            sheetTop = top
        }
        .presentationDetents(detents, selection: $selectedDetent)
        // No custom background or corner radius: the system sheet renders as
        // Liquid Glass with corners concentric to the device.
        .task {
            recording.load()
        }
        .onDisappear(perform: {
            recording.tearDown()
            withAnimation {
                dismiss()
            }
        })
        .fullScreenCover(isPresented: stagePresented) { regenerationStage }
        .onChange(of: regenerating) { _, isRegenerating in
            stageRegeneration(isRegenerating)
        }
        // While the stage is up it shows a failure itself: this sheet can't
        // present an alert under it.
        .alert(isPresented: sheetAlertPresented, content: {
            if regenError{
                regenAlert
            }
            else{
                deleteAlert
            }
        })
    }
    
    // MARK: Regeneration stage

    private var stagePresented: Binding<Bool> {
        Binding(get: { stage != nil }, set: { if !$0 { stage = nil } })
    }

    private var sheetAlertPresented: Binding<Bool> {
        Binding(get: { isAlertPresented && stage == nil }, set: { isAlertPresented = $0 })
    }

    private var stageAlertPresented: Binding<Bool> {
        Binding(get: { isAlertPresented && regenError }, set: { if !$0 { isAlertPresented = false } })
    }

    /// The title once done, as the processing screen shows it.
    private var finishedTitle: String? {
        stage == .done ? name.replacingOccurrences(of: "-", with: " ") : nil
    }

    private var regenerationStatus: String {
        switch (stage == .done, stageUsesRecording) {
        case (false, false): "Regenerating…"
        case (false, true): "Updating…"
        case (true, false): "Regenerated"
        case (true, true): "Updated"
        }
    }

    private var regenerationAnnouncement: String {
        stageUsesRecording ? "Updating, please wait" : "Regenerating, please wait"
    }

    private var regenerationStage: some View {
        InsightStage(
            image: imageDescription.image,
            status: regenerationStatus,
            finishedTitle: finishedTitle,
            statusAccessibilityLabel: finishedTitle ?? regenerationAnnouncement,
            onCancel: stage == .working ? cancelRegeneration : nil
        )
        .environment(\.colorScheme, .dark)
        // The same soft tap as when a new picture is described.
        .sensoryFeedback(.impact(flexibility: .soft, intensity: 0.5), trigger: stage == .done)
        .task {
            // After the menu that started it has closed, so it isn't cut off.
            try? await Task.sleep(for: .seconds(1))
            AccessibilityAnnouncer.announce(regenerationAnnouncement)
        }
        .alert(isPresented: stageAlertPresented) { stageFailureAlert }
    }

    /// Puts the stage up when regeneration starts. When it ends, shows the new
    /// title for a moment if it finished, or closes straight away if it was
    /// cancelled or failed.
    private func stageRegeneration(_ isRegenerating: Bool) {
        if isRegenerating {
            descriptiveAtStart = currentDescriptive
            stageUsesRecording = usingRecording
            stage = .working
        } else if stage == .working {
            guard currentDescriptive != descriptiveAtStart else {
                stage = nil
                return
            }
            withAnimation { stage = .done }
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(2.5))
                if stage == .done { stage = nil }
            }
        }
    }

    private func cancelRegeneration() {
        withAnimation {
            regenerating = false
            usingRecording = false
        }
    }

    /// Why regeneration failed, shown on the stage. Closing it closes the stage.
    private var stageFailureAlert: Alert {
        let title: Text
        let message: Text
        if let unavailable = ArtworkAIUnavailable.current {
            title = Text(unavailable.title)
            message = Text(unavailable.message)
        } else {
            title = Text("Oops! Something went wrong")
            message = Text("Try again later")
        }
        return Alert(title: title, message: message, dismissButton: .default(Text("Dismiss")) {
            regenError = false
            usingRecording = false
            regenerating = false
        })
    }

    /// Shown when Regenerate or Use recording fails. Says why when Apple Intelligence
    /// can't be used; the artwork itself is already saved and stays as it was.
    private var regenAlert: Alert {
        regenerating = false
        if let unavailable = ArtworkAIUnavailable.current {
            return Alert(title: Text(unavailable.title), message: Text(unavailable.message), dismissButton: dismissButton)
        }
        let title = Text("Oops! Something went wrong")
        let message = Text("Try again later")
        return Alert(title: title, message: message, dismissButton: dismissButton)
    }
    
    private var dismissButton: Alert.Button {
        let label = Text("Dismiss")
        return Alert.Button.default(label){
            isAlertPresented = false
            regenError = false
            usingRecording = false
            regenerating = false
        }
    }
    
    private var deleteAlert: Alert {
        let title = Text("Confirm Deletion")
        let message = Text("Are you sure you want to delete your artwork?")
        regenerating = false
        return Alert(title: title, message: message, primaryButton: keepButton, secondaryButton: discardButton)
    }
    
    private var discardButton: Alert.Button {
        let label = Text("Delete")
        
        return Alert.Button.destructive(label) {
            ImageManager.shared.deleteDirIfExists(for: imageDescription.id)
            toDelete = true
            dismiss()
        }
    }
    
    private var keepButton: Alert.Button {
        let label = Text("Keep")
        
        return Alert.Button.cancel(label)
    }
}


struct TabViewContainer: View {
    @Binding var sheetTab: Int
    var recording: RecordingSession
    @Binding var isAlertPresented: Bool
    @Binding var regenError: Bool
    @Binding var imageDescription: ImageDescription
    @Binding var name: String
    @Binding var currentDescriptive: String
    @Binding var currentCreative: String
    @Binding var descriptionTab: Int
    @Binding var regenerating: Bool
    @Binding var usingRecording: Bool
    
    var body: some View {
        // Bound directly: a swipe animates the page itself, and the header
        // animates on `sheetTab`. Wrapping the setter in `withAnimation` as well
        // ran a second, different animation on top of the swipe.
        TabView(
            selection: $sheetTab,
            content: {
                ForEach(0..<buttons.count, id: \.self) { index in
                    ScrollView {
                        viewForIndex(index)
                            .padding(.top, 10)
                            .padding(.bottom, 40)
                    }
                    .tag(index)
                }
            }
        )
        .tabViewStyle(.page(indexDisplayMode: .never))
        .ignoresSafeArea(.container, edges: .bottom)
    }
    
    // Separate view logic based on index
    @ViewBuilder
    private func viewForIndex(_ index: Int) -> some View {
        if index == 1 {
            RecordingView(
                session: recording,
                name: $name,
                usingRecording: $usingRecording,
                sheetTab: $sheetTab,
                isAlertPresented: $isAlertPresented,
                regenError: $regenError,
                currentDescriptive: $currentDescriptive,
                currentCreative: $currentCreative,
                imageDescription: $imageDescription,
                regenerating: $regenerating
            )
        } else {
            DescriptionView(
                imageDescription: $imageDescription,
                descriptionTab: $descriptionTab,
                regenerating: $regenerating,
                currentDescriptive: $currentDescriptive,
                currentCreative: $currentCreative
            )
        }
    }
}


#Preview {
    ArtworkDetailView(imageDescription: ImageDescription(id: "Image-1", uiImage: UIImage(named: "Placeholder")!, descriptiveDescription: "Description 1", creativeDescription: "creative 1", lastTab: 0, name: "demo1", author: "Max", dateTaken: Date()), showSave: true)
}
