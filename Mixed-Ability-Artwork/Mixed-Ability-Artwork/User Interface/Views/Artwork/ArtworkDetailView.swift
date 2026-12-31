//
//  ArtworkDetailView.swift
//  Mixed-Ability-Artwork
//
//  Created by Ritesh Kanchi on 7/22/24.
//

import SwiftUI

struct ArtworkDetailView: View {
    
    @State private var sheetPresent = false
    
    @Environment(\.dismiss) var dismiss
    
    @State private var imageDescription: ImageDescription
    @State private var name: String
    @State private var author: String
    @State private var date: Date
    @State private var isAlertPresented = false
    @State private var regenError = false
    
    @StateObject private var audioRecorder = AudioRecorder()
    @StateObject private var audioPlayer = AudioPlayer()
    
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
        VStack {
            ArtworkNavbar(imageDescription: $imageDescription, name: $name, isAlertPresented: $isAlertPresented, regenError: $regenError, sheetPresent: $sheetPresent, currentDescriptive: $currentDescriptive, currentCreative: $currentCreative, descriptionTab: $descriptionTab, regenerating: $regenerating, usingRecording: $usingRecording, openEditView: $openEditView, toDelete: $toDelete, author: $author, date: $date)
                .toolbarColorScheme(.dark)
            ArtworkImage(regenerating: $regenerating, image: imageDescription.image)
                .sheet(isPresented: $sheetPresent) {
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
        .background(.black)
        .navigationBarBackButtonHidden(true)
        .overlay(content: {
            if (regenerating) {
                Color.black.opacity(0.5)
                    .ignoresSafeArea()
                    .zIndex(1)
                VStack(alignment: .center, spacing: 10) {
                    HStack(spacing: 10) {
                        ProgressView()
                            .progressViewStyle(CircularProgressViewStyle(tint: .white))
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
                            .foregroundStyle(.white)
                    }
                    .buttonStyle(.glass)
                    Spacer()
                }
                .zIndex(2)
            }
        })
    }
}

#Preview {
    ArtworkDetailView(imageDescription: ImageDescription(id: "Image-1", uiImage: UIImage(named: "preview-artwork")!, descriptiveDescription: "Description 1", creativeDescription: "creative 1", lastTab: 0, name: "This is a sample name", author: "Artist", dateTaken: Date()), showSave: true)
}
