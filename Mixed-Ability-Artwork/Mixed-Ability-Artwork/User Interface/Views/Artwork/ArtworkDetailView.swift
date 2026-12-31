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
    /// The details sheet's top edge on screen, as the sheet reports it.
    @State private var sheetTop: CGFloat = .infinity
    @State private var usingRecording = false
    
    @State private var openEditView: Bool = false
    @State private var toDelete: Bool = false
    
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
                ArtworkImage(image: imageDescription.image)
                    .layoutPriority(1)
                    .sheet(isPresented: detailsSheetPresented) {
                        ArtworkBottomSheet(isAlertPresented: $isAlertPresented, regenError: $regenError, imageDescription: $imageDescription, name: $name, currentDescriptive: $currentDescriptive, currentCreative: $currentCreative, descriptionTab: $descriptionTab, regenerating: $regenerating, usingRecording: $usingRecording, toDelete: $toDelete, sheetTop: $sheetTop)
                            .onDisappear {
                                if !openEditView {
                                    sheetPresent = true
                                }
                                if toDelete{
                                    dismiss()
                                }
                            }
                        // Not disabled while regenerating: the regeneration stage
                        // covers the sheet, and it's presented from here, so a
                        // disabled sheet would disable its Cancel too.
                        //                .onDisappear { dismiss() }
                    }
            }
            // The picture centres in the space the sheet leaves, and follows the
            // sheet as it moves or hides, like a photo above its info panel.
            .padding(.bottom, sheetInset(in: proxy))
            .animation(.smooth(duration: 0.35), value: sheetInset(in: proxy))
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

    /// How much of the screen's bottom the details sheet covers. It stops
    /// growing a little past the medium detent, so a large sheet slides over
    /// the picture rather than shrinking it to a thumbnail.
    ///
    /// Until the sheet first reports where it is, the picture is placed as if
    /// the sheet were already at its medium detent. The sheet is presented
    /// once the artwork has slid in and reports its place before it shows,
    /// so starting from no sheet made the picture jump up on its own, just
    /// before the sheet arrived. This way it's already in place.
    private func sheetInset(in proxy: GeometryProxy) -> CGFloat {
        let frame = proxy.frame(in: .global)
        let top: CGFloat
        if sheetTop.isFinite {
            guard detailsSheetPresented.wrappedValue else { return 0 }
            top = sheetTop
        } else {
            guard !detailsHidden else { return 0 }
            top = (frame.maxY + proxy.safeAreaInsets.bottom) * Self.mediumSheetTop
        }
        let covered = max(0, frame.maxY - top)
        return min(covered, frame.height * 0.55)
    }

    /// Where the sheet's top sits at the medium detent, as a share of the
    /// screen's height (450 of 956 points on iPhone 18 Pro Max). Only a
    /// starting guess: the sheet's own report replaces it.
    private static let mediumSheetTop: CGFloat = 0.47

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
