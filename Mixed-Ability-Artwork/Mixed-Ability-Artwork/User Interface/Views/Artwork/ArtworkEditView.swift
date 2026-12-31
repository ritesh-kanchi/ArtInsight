//
//  ArtworkEditView.swift
//  Mixed-Ability-Artwork
//
//  Created by Ritesh Kanchi on 11/25/24.
//

import SwiftUI

struct ArtworkEditView: View {
    
    
    @Binding var openEditView: Bool
    @Binding var sheetPresent: Bool
    @Binding var imageDescription: ImageDescription
    @Binding var artworkName: String
    @Binding var artworkArtist: String
    @Binding var artworkDate: Date
    
    let instanceID = LogManager.installID
    let formatter = DateFormatter();
    
    var body: some View {
        NavigationStack {
            Form {
                Section(header: Text("Edit artwork information"), footer: Text("If you regenerate the artwork's descriptions, the title will be updated.")) {
                    LabeledContent {
                        TextField("Artwork name", text: $artworkName, prompt: Text("What is the artwork called?"))
                    } label: {
                        Text("Name")
                    }
                    
                    
                    LabeledContent {
                        TextField("Artist", text: $artworkArtist, prompt: Text("Who made the artwork?"))
                            .accessibilityHint("Add the name of the artist here")
                    } label: {
                        Text("Artist")
                    }
                    DatePicker(selection: $artworkDate, label: { Text("Date") })
                        .accessibilityHint("When was the artwork made?")
                }
            }
            .environment(\.colorScheme, .dark)
            .navigationTitle("Edit Artwork")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Cancel") {
                        openEditView = false
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Save") {
                        imageDescription.name = artworkName
                        imageDescription.author = artworkArtist
                        imageDescription.dateTaken = artworkDate
                        ImageManager.shared.createDirIfNeeded(for: imageDescription.id)
                        ImageManager.shared.save(item: imageDescription)
                        formatter.dateFormat = "yyyy-MM-dd"
                        LogManager.shared.save(item: LogItem(name: "artworkDetailsEdited", parameters: ["name": artworkName, "artist": artworkArtist, "date": formatter.string(from: artworkDate), "user_id": instanceID]))
                        openEditView = false
                    }
                }
            }
        }
    }
}

#Preview {
    ArtworkEditView(openEditView: .constant(true ), sheetPresent: .constant(false), imageDescription: .constant(ImageDescription(id: "Image-1", uiImage: UIImage(named: "Placeholder")!, descriptiveDescription: "Description 1", creativeDescription: "creative 1", lastTab: 0, name: "This is a sample name", dateTaken: Date())), artworkName: .constant("Test"), artworkArtist: .constant("Steve"), artworkDate: .constant(Date()))
}
