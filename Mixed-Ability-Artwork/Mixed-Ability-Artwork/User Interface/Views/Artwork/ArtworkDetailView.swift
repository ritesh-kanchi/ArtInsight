//
//  ArtworkDetailView.swift
//  Mixed-Ability-Artwork
//
//  Created by Ritesh Kanchi on 7/22/24.
//

import SwiftUI

struct ArtworkDetailView: View {
    
    @State private var sheetPresent = false
    /// Whether the person has put the details sheet away to see the whole
    /// artwork (on iPhone Duo the sheet otherwise covers most of it). Kept
    /// apart from `sheetPresent`, which Share and Edit hide and restore.
    @State private var detailsHidden = false
    
    @Environment(\.dismiss) var dismiss
    
    @State private var imageDescription: ImageDescription
    @State private var name: String
    @State private var author: String
    @State private var date: Date
    @State private var isAlertPresented = false
    @State private var regenError = false
    
    @State private var currentDescriptive: String
    @State private var currentCreative: String
    @State private var descriptionTab: Int
    
    @State private var regenerating = false
    @State private var usingRecording = false
    
    @State private var openEditView: Bool = false
    @State private var toDelete: Bool = false
    
    @State private var cancelRegen = false
    
    init(imageDescription: ImageDescription, showSave: Bool) {
        _imageDescription = .init(initialValue: imageDescription)
        _name = .init(initialValue: imageDescription.name!)
        _author = .init(initialValue: imageDescription.author!)
        _date = .init(initialValue: imageDescription.dateTaken!)
        
        _currentDescriptive = .init(initialValue:  imageDescription.descriptiveDescription)
        _currentCreative = .init(initialValue:  imageDescription.creativeDescription)
        _descriptionTab = .init(initialValue:  imageDescription.lastTab)
    }
    
    var body: some View {
        GeometryReader { proxy in
            VStack {
                ArtworkNavbar(imageDescription: $imageDescription, name: $name, isAlertPresented: $isAlertPresented, regenError: $regenError, sheetPresent: $sheetPresent, currentDescriptive: $currentDescriptive, currentCreative: $currentCreative, descriptionTab: $descriptionTab, regenerating: $regenerating, usingRecording: $usingRecording, openEditView: $openEditView, toDelete: $toDelete, detailsHidden: $detailsHidden, author: $author, date: $date)
                ArtworkImage(regenerating: $regenerating, image: imageDescription.image)
                    .layoutPriority(1)
                    .sheet(isPresented: detailsSheetPresented) {
                        ArtworkBottomSheet(isAlertPresented: $isAlertPresented, regenError: $regenError, imageDescription: $imageDescription, name: $name, currentDescriptive: $currentDescriptive, currentCreative: $currentCreative, descriptionTab: $descriptionTab, regenerating: $regenerating, usingRecording: $usingRecording, toDelete: $toDelete)
                            .onDisappear {
                                if !openEditView {
                                    sheetPresent = true
                                }
                                if toDelete{
                                    dismiss()
                                }
                            }
                            .disabled(regenerating)
                        //                .onDisappear { dismiss() }
                    }
                Spacer()
            }
            // On a partially open iPhone Duo, keep the artwork above the fold
            // instead of letting the hinge cut through it. The sheet adapts itself.
            .frame(maxHeight: foldTop(in: proxy))
        }
        .onAppear(perform: {
            sheetPresent = true
            ImageManager.shared.createDirIfNeeded(for: imageDescription.id)
            ImageManager.shared.save(item: imageDescription)
        })
        .onChange(of: AppRouter.shared.returnToRootCount) {
            // An App Intent opened another screen: close like the back button does.
            sheetPresent = false
            dismiss()
        }
        .background { ArtworkBackdrop(image: imageDescription.image) }
        .navigationBarBackButtonHidden(true)
        .overlay(content: {
            if (regenerating) {
                Color.black.opacity(0.5)
                    .ignoresSafeArea()
                    .zIndex(1)
                VStack(alignment: .center, spacing: 10) {
                    HStack(spacing: 10) {
                        ProgressView()
                            .controlSize(.regular)
                        Text(regenerating && usingRecording ? "Updating..." : "Regenerating...")
                            .font(.headline)
                            .accessibilityLabel("\(regenerating && usingRecording ? "Updating" : "Regenerating"), please wait")
                            .onAppear {
                                var buf = 3.0
                                Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { timer in
                                    buf -= 0.5
                                    if buf <= 0 {
                                        timer.invalidate()
                                        UIAccessibility.post(notification: .announcement, argument: "\(regenerating && usingRecording ? "Updating" : "Regenerating"), please wait")
                                    }
                                }
                            }
//                            .alert(isPresented: $cancelRegen) {
//                                Alert(
//                                    title: Text("Cancel \(regenerating && usingRecording ? "Update" : "Regeneration")"),
//                                    message: Text("Are you sure you want to cancel the \(regenerating && usingRecording ? "update" : "regeneration process?")"),
//                                    primaryButton: .default(Text("No"), action:{
//                                        cancelRegen = false
//                                    }),
//                                    secondaryButton: .destructive(Text("Cancel"), action: {
//                                        regenerating = false
//                                        usingRecording = false
//                                        cancelRegen = false
//                                    }))
//                            }
                    }
                    .fontWeight(.semibold)
                    .padding(.vertical, 16)
                    .padding(.horizontal, 28)
                    .glassEffect(in: .capsule)
                    .accessibilitySortPriority(3)
                    Button(action: {
//                        cancelRegen = true
                        regenerating = false
                        usingRecording = false
                    }) {
                        Text("Cancel")
                            .font(.footnote)
                            .foregroundStyle(Color.primary)
                    }
                    .buttonStyle(.glass)
                    Spacer()
                }
                .zIndex(2)
            }
        })
    }

    /// The sheet shows when the screen wants it and the person hasn't hidden it.
    /// While hidden, writes are ignored, so the sheet re-presenting itself on
    /// dismissal (or Share and Edit restoring it) can't bring it back.
    private var detailsSheetPresented: Binding<Bool> {
        Binding(
            get: { sheetPresent && !detailsHidden },
            set: { if !detailsHidden { sheetPresent = $0 } }
        )
    }

    /// The top of an active horizontal fold, or `nil` when the display is flat.
    /// The app is portrait-only, and a folded iPhone Duo in portrait divides
    /// top from bottom, so only horizontal divisions matter here.
    private func foldTop(in proxy: GeometryProxy) -> CGFloat? {
        // Reserved regions arrived in iOS 27.1. Earlier systems have no fold.
        guard #available(iOS 27.1, *) else { return nil }
        return proxy.reservedRegions(kind: .division)
            .first { $0.frame.width > $0.frame.height }
            .map(\.frame.minY)
    }
}

/// The artwork, blurred and enlarged, filling the screen behind the sharp
/// picture, so the space around it takes on its colors instead of a blank band.
private struct ArtworkBackdrop: View {
    let image: Image

    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        if reduceTransparency {
            Color(.systemBackground).ignoresSafeArea()
        } else {
            // Clear sizes to the screen; the overflowing fill is clipped to it.
            Color.clear
                .overlay {
                    image
                        .resizable()
                        .scaledToFill()
                        .blur(radius: 50, opaque: true)
                }
                .overlay(Color(.systemBackground).opacity(colorScheme == .dark ? 0.45 : 0.3))
                .clipped()
                .ignoresSafeArea()
                .accessibilityHidden(true)
        }
    }
}

#Preview {
    // Pushed onto a stack whose root hides its bar, as from the library.
    NavigationStack(path: .constant([0])) {
        Color.black
            .navigationBarHidden(true)
            .navigationDestination(for: Int.self) { _ in
                ArtworkDetailView(imageDescription: ImageDescription(id: "Image-1", uiImage: UIImage(named: "preview-artwork")!, descriptiveDescription: "Description 1", creativeDescription: "creative 1", lastTab: 0, name: "This is a sample name", author: "Artist", dateTaken: Date()), showSave: true)
            }
    }
}
