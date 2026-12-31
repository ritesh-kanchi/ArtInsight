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
    
    @Binding var author: String
    @Binding var date: Date
    
    let instanceID = LogManager.installID
    let formatter = DateFormatter();
    
    @State private var imageWrapper: ImageWrapper?
    
    @Environment(\.usesToolbarRail) private var usesToolbarRail
    
    var body: some View {
        HStack(alignment: .center) {
            // On iPhone Duo's outer display, Close and Options move to the rail (see toolbar below).
            if !usesToolbarRail {
                Button(action: close) {
                    Image(systemName: "chevron.left")
                        .font(.title3)
                        .fontWeight(.semibold)
                        .foregroundStyle(.white)
                        .frame(width: 44, height: 44)
                        .glassEffect(.regular.interactive(), in: .circle)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(closeLabel)
                .disabled(regenerating)
                .opacity(regenerating ? 0.5 : 1)
            }
            Spacer()
            
            if(!regenerating) {
                VStack(alignment: .center, spacing: 2) {
                    HStack {
                        Text(name.replacingOccurrences(of: "-", with: " "))
                        .font(imageDescription.author != nil && !imageDescription.author!.isEmpty ? .subheadline : .headline)
                        .foregroundStyle(.white)
                        .fontWeight(.semibold)
                        .accessibilityAddTraits(.isHeader)
                    }
                    if imageDescription.author != nil && !regenerating {
                        if !imageDescription.author!.isEmpty {
                            Text("By \(imageDescription.author!)")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                                .fontWeight(.medium)
                        }
                    }
                }
            }
            Spacer()
            if !usesToolbarRail {
                Menu {
                    optionsMenuItems
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.title3)
                        .fontWeight(.semibold)
                        .foregroundStyle(.white)
                        .frame(width: 44, height: 44)
                        .glassEffect(.regular.interactive(), in: .circle)
                }
                .accessibilityLabel("Options Menu")
            }
        }
        // On the HStack rather than the menu, so sharing works from either menu.
        .sheet(item: $imageWrapper, onDismiss: {
            sheetPresent = true
        }, content: { image in
            ActivityViewController(imageWrapper: image)
        })
        .toolbar {
            if usesToolbarRail {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Back", systemImage: "chevron.left", action: close)
                        .accessibilityLabel(closeLabel)
                        .disabled(regenerating)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Menu("Options", systemImage: "ellipsis") {
                        optionsMenuItems
                    }
                    .accessibilityLabel("Options Menu")
                }
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 2)
        .background(LinearGradient(colors: [.black, .black, .clear], startPoint: .top, endPoint: .bottom)).sheet(isPresented: $openEditView, onDismiss: {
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
        Button(action: {
            sheetPresent = false
            self.imageWrapper = ImageWrapper(text: descriptionTab == 0 ? currentDescriptive : currentCreative, image: imageDescription.uiImage)
            LogManager.shared.save(item: LogItem(name: "artworkShared", parameters: ["shared_button": "pressed; share method unknown", "user_id": instanceID]))
        }) {
            Label("Share", systemImage: "square.and.arrow.up")
        }
        .disabled(regenerating)
        
        Button(action: {
            withAnimation {
                openEditView = true
                formatter.dateFormat = "yyyy-MM-dd"
                LogManager.shared.save(item: LogItem(name: "artworkDetailsEditOpen", parameters: ["name": imageDescription.name ?? "none", "artist": imageDescription.author ?? "none", "date": formatter.string(from: imageDescription.dateTaken ?? Date()), "user_id": instanceID]))
            }
        }) {
            Label("Edit Information", systemImage: "pencil")
        }
        .disabled(regenerating)
        
        Button(action: {
            withAnimation {
                regenerating = true
                LogManager.shared.save(item: LogItem(name: "regenerationRequested", parameters: ["description_regeneration": "Requested", "user_id": instanceID]))
                addMessage(threadId: imageDescription.id)
            }
        }) {
            Label(regenerating ? "Regenerating..." : "Regenerate Content", systemImage: "arrow.triangle.2.circlepath")
        }
        .disabled(regenerating)
        Button(action: {
            isAlertPresented = true
        }) {
            Label("Delete Artwork", systemImage: "trash")
        }
        .disabled(regenerating)
    }
    
    private func close() {
        sheetPresent = false
        done()
        dismiss()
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
                print("Failed to regenerate artwork content: \(error.localizedDescription)")
                LogManager.shared.save(item: LogItem(name: "regenerationError", parameters: ["error": error.localizedDescription]))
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
            
            LogManager.shared.save(item: LogItem(name: "artworkUpdatedRegen", parameters: ["descriptive": currentDescriptive, "creative": currentCreative, "title": name]))
            
            regenerating = false
            usingRecording = false
            LogManager.shared.save(item: LogItem(name: "regenerationSuccessful", parameters: ["description_regeneration": "Successful", "user_id": instanceID]))
        }
    }
}

#Preview {
    ArtworkDetailView(imageDescription: ImageDescription(id: "Image-1", uiImage: UIImage(named: "Placeholder")!, descriptiveDescription: "Description 1", creativeDescription: "creative 1", lastTab: 0, name: "This is a sample name", author: "Max", dateTaken: Date()), showSave: true)
}



struct ActivityViewController: UIViewControllerRepresentable {
    let imageWrapper: ImageWrapper
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: [imageWrapper.text, imageWrapper.image], applicationActivities: nil)
    }
    
    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {
    }
}


struct ImageWrapper: Identifiable {
    let id = UUID()
    let text: String
    let image: UIImage
}


