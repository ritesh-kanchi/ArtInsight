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
    
    @State private var loading = false
    @State private var messageAdded = false
    @State private var threadID = ""
    @State private var imageID = ""
    @State private var runID = ""
    
    @State private var animate = false
    
    @State private var newImageDescription: ImageDescription? = nil
    
    let uiImage: UIImage
    let completion: Completion?
    
    init(uiImage: UIImage, completion: Completion? = nil) {
        self.uiImage = uiImage
        self.completion = completion
    }
    
    var body: some View {
        // A navigation bar is what moves Cancel onto iPhone Duo's rail. The stack
        // is always present, and its bar hidden elsewhere, so folding or
        // unfolding mid-analysis keeps this view's state.
        NavigationStack {
            ZStack {
                FSImageInsightView(animate: $animate, newImageDescription: $newImageDescription, image: Image(uiImage: uiImage))
                if (newImageDescription != nil) {
                    Rectangle()
                        .fill(.ultraThinMaterial)
                        .colorScheme(.dark)
                        .ignoresSafeArea()
                        .transition(.opacity)
                }
                toolbar
            }
            .background(.black)
            .toolbar {
                if usesToolbarRail && newImageDescription == nil {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel", systemImage: "xmark", role: .cancel, action: cancel)
                    }
                }
            }
            .navigationBarHiddenOffRail()
        }
        .onAppear { sendRequest() }
        .onDisappear() { dismiss() }
        .alert(isPresented: $isAlertPresented, content: { alert })
        .environment(\.colorScheme, .dark)
        .sensoryFeedback(.impact(flexibility: .soft, intensity: 0.5), trigger: newImageDescription != nil)
    }
    
    private func cancel() {
        withAnimation {
            dismiss()
        }
    }
    
    @ViewBuilder
    private var toolbar: some View {
        VStack(alignment: .center, spacing: 0) {
            VStack {
                HStack(spacing: 10) {
                    if newImageDescription != nil {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundColor(.white)
                            .imageScale(.medium)
                    } else {
                        ProgressView()  .progressViewStyle(CircularProgressViewStyle(tint: .white))
                            .controlSize(.regular)
                    }
                    Text(newImageDescription != nil ? "Image Analyzed!" : "Analyzing Image")
                        .font(.headline)
                        .accessibilitySortPriority(10.0)
                }
                .fontWeight(.semibold)
                .padding(.vertical, 16)
                .padding(.horizontal, 28)
                .glassEffect(in: .capsule)
                .accessibility(addTraits: [.updatesFrequently])
                .accessibilityLabel(progress < 100 || newImageDescription == nil ? "Image \(progress) percent analyzed" : newImageDescription!.name!.replacingOccurrences(of: "-", with: " "))
            }
            .frame(maxWidth: .infinity)
            .padding(.horizontal)
            .padding(.top, 70)
            // Top only, so the pill centers in the safe area with Cancel rather
            // than under iPhone Duo's trailing system-controls inset.
            .ignoresSafeArea(edges: .top)
            
            if(newImageDescription != nil) {
                Spacer()
                Text(newImageDescription!.name!.replacingOccurrences(of: "-", with: " "))
                    .font(.system(size: 80, weight: .semibold))
                    .fontWeight(.semibold)
                    .transition(.opacity)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 20)
                    .frame(maxWidth: .infinity)
                    .accessibilitySortPriority(5)
                    .padding(.top, -160)
                Spacer()
            } else {
                Spacer()
            }
            VStack(alignment: .center) {
                // On iPhone Duo's outer display, Cancel is on the rail instead.
                if(newImageDescription == nil && !usesToolbarRail) {
                    Button(action: cancel) {
                        Text("Cancel")
                    }
                    .padding(.vertical, 12)
                    .padding(.horizontal, 20)
                    .foregroundStyle(.white)
                    .glassEffect(.regular.interactive(), in: .capsule)
                    .fontWeight(.medium)
                    .disabled(newImageDescription != nil)
                    .opacity(newImageDescription != nil ? 0.5 : 1)
                    
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.horizontal)
            .padding(.bottom, 50)
            // Pad from the display's bottom edge, but keep horizontal insets.
            .ignoresSafeArea(edges: .bottom)
        }

    }
    
    
    private var dismissButton: Alert.Button {
        let label = Text("Dismiss")
        return Alert.Button.default(label) {
            //requestCompleted(description: "Failed to generate description")
            dismiss()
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
        let title = Text("Oops! Something went wrong")
        let message = Text("Try again later")
        
        return Alert(title: title, message: message, dismissButton: dismissButton)
    }
    
    private func sendRequest(){
        createThread { success in
            guard success else { return }
            self.uploadImage(uiImage: self.uiImage) { success in
                guard success else { return }
                self.addMessage(threadId: self.threadID, imageId: self.imageID, userMessage: "Describe this artwork") { success in
                    guard success else { return }
                    self.runThread(threadId: self.threadID)
                }
            }
        }
    }
    
    private func createThread(completion: @escaping (Bool) -> Void) {
        withAnimation {
            loading = true
            progress = 10
            OpenAIHelpers.shared.createThread { threadId in
                loading = false
                threadID = threadId
                completion(true)
            } failure: { error in
                isAlertPresented = true
                print("Failed to create thread: \(error.localizedDescription)")
                LogManager.shared.save(item: LogItem(name: "createThreadError", parameters: ["error" : error.localizedDescription]));
                completion(false)
            }
        }
    }
    
    private func uploadImage(uiImage: UIImage, completion: @escaping (Bool) -> Void) {
        withAnimation {
            loading = true
            progress = 20
            OpenAIHelpers.shared.uploadImage(uiImage: uiImage) { imageId in
                loading = false
                imageID = imageId
                completion(true)
            } failure: { error in
                isAlertPresented = true
                print("Failed to upload image: \(error.localizedDescription)")
                LogManager.shared.save(item: LogItem(name: "uploadImageError", parameters: ["error" : error.localizedDescription]));
                completion(false)
            }
        }
    }
    
    private func addMessage(threadId: String, imageId: String = "", userMessage: String, completion: @escaping (Bool) -> Void) {
        withAnimation {
            messageAdded = false
            loading = true
            progress = 30
            OpenAIHelpers.shared.addMessage(threadId: threadId, message: userMessage, imageId: imageId) {
                messageAdded = true
                loading = false
                completion(true)
            } failure: { error in
                isAlertPresented = true
                print("Failed to add message: \(error.localizedDescription)")
                LogManager.shared.save(item: LogItem(name: "addMessageError", parameters: ["error" : error.localizedDescription]));
                completion(false)
            }
        }
    }
    
    private func runThread(threadId: String) {
        withAnimation {
            loading = true
            progress = 50
            OpenAIHelpers.shared.runThread(threadId: threadId) { runId in
                runID = runId
                OpenAIHelpers.shared.pollForResult(threadId: threadId, runId: runId, messages: { _ in
                    progress = 70
                    getMessages(threadId: threadId)
                }, failure: { error in
                    isAlertPresented = true
                    print("Failed to poll for result: \(error.localizedDescription)")
                    LogManager.shared.save(item: LogItem(name: "pollResultError", parameters: ["error" : error.localizedDescription]));
                })
            } failure: { error in
                isAlertPresented = true
                print("Failed to run thread: \(error.localizedDescription)")
                LogManager.shared.save(item: LogItem(name: "runThreadError", parameters: ["error" : error.localizedDescription]));
            }
        }
    }
    
    private func getMessages(threadId: String) {
        withAnimation {
            OpenAIHelpers.shared.getMessages(threadId: threadId) { message in
                loading = false
                progress = 90
                self.requestCompleted(description: message)
            } failure: { error in
                isAlertPresented = true
                print("Failed to get messages: \(error.localizedDescription)")
                LogManager.shared.save(item: LogItem(name: "getMessagesError", parameters: ["error" : error.localizedDescription]));
            }
        }
    }
    
    private func requestCompleted(description: String) {
        withAnimation {
            progress = 100
            // Print the raw response for debugging
            print("Raw response: \(description)")
            
            // Split the description into components
            let components = description.components(separatedBy: "%%%")
            guard components.count == 3 else {
                isAlertPresented = true
                return print("Description content format is incorrect.")
                //fatalError("Description content format is incorrect.")
            }
            
            // Extract and format each component
            let title = components[0].replacingOccurrences(of: "Title: ", with: "").trimmingCharacters(in: .whitespacesAndNewlines)
            let descriptiveDescription = components[1].replacingOccurrences(of: "Descriptive Description: ", with: "").trimmingCharacters(in: .whitespacesAndNewlines)
            let creativeDescription = components[2].replacingOccurrences(of: "Creative Description: ", with: "").trimmingCharacters(in: .whitespacesAndNewlines)
            
            LogManager.shared.save(item: LogItem(name: "artworkGenerated", parameters: ["descriptive": descriptiveDescription, "creative":creativeDescription, "title": title]))
            
            withAnimation {
                // Create an ImageDescription instance
                
                let result = ImageDescription(
                    id: threadID,
                    uiImage: uiImage,
                    descriptiveDescription: descriptiveDescription,
                    creativeDescription: creativeDescription,
                    lastTab: 0,
                    name: title,
                    author: artworkArtist,
                    dateTaken: artworkDate
                )
                
                newImageDescription = result
                
            }
            
            
            
            // Call the completion handler with the result
            finishInsight()
        }
        
    }
}

#Preview {
    PhotoInsightView(uiImage: UIImage(named: "Placeholder")!)
}
