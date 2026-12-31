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
    
    @State private var isAlertPresented = false
    
    // MARK: User-inputted Properties
    @State private var artworkName: String = ""
    @State private var artworkArtist: String = ""
    @State private var artworkDate: Date = Date()
    
    @State private var addedArtworkInfo = false
    @State private var progress = 0
    
    
    @State private var animate = false
    
    @State private var newImageDescription: ImageDescription? = nil
    
    private let provider = DescriptionProvider.active
    
    let uiImage: UIImage
    let completion: Completion?
    
    init(uiImage: UIImage, completion: Completion? = nil) {
        self.uiImage = uiImage
        self.completion = completion
    }
    
    var body: some View {
        ZStack {
            FSImageInsightView(animate: $animate, newImageDescription: $newImageDescription, image: Image(uiImage: uiImage))
            if (newImageDescription != nil) {
                Rectangle()
                    .fill(.ultraThinMaterial)
                    .colorScheme(.dark)
                    .frame(width: UIScreen.main.bounds.width, height: UIScreen.main.bounds.height)
                    .edgesIgnoringSafeArea(.all)
                    .transition(.opacity)
            }
            toolbar
        }
        .background(.black)
        .onAppear { sendRequest() }
        .onDisappear() { dismiss() }
        .alert(isPresented: $isAlertPresented, content: { alert })
        .environment(\.colorScheme, .dark)
        .sensoryFeedback(.impact(flexibility: .soft, intensity: 0.5), trigger: newImageDescription != nil)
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
                    Text(newImageDescription != nil ? "Image Analyzed!" : provider == .appleIntelligence ? "Analyzing on device" : "Analyzing Image")
                        .font(.headline)
                        .accessibilitySortPriority(10.0)
                }
                .fontWeight(.semibold)
                .padding(.vertical, 16)
                .padding(.horizontal, 28)
                .glassEffect(in: .capsule)
                .accessibility(addTraits: [.updatesFrequently])
                .accessibilityLabel(progress < 100 || newImageDescription == nil ? (provider == .appleIntelligence ? "Analyzing image on device" : "Image \(progress) percent analyzed") : newImageDescription!.name!.replacingOccurrences(of: "-", with: " "))
            }
            .frame(maxWidth: .infinity)
            .padding(.horizontal)
            .padding(.top, 70)
            .edgesIgnoringSafeArea(.all)
            
            if(newImageDescription != nil) {
                Spacer()
                Text(newImageDescription!.name!.replacingOccurrences(of: "-", with: " "))
                    .font(.system(size: 80, weight: .semibold))
                    .fontWeight(.semibold)
                    .transition(.opacity)
                    .multilineTextAlignment(.center)
                    .frame(width: UIScreen.main.bounds.width-40)
                    .fixedSize(horizontal: true, vertical: false)
                    .accessibilitySortPriority(5)
                    .padding(.top, -160)
                Spacer()
            } else {
                Spacer()
            }
            VStack(alignment: .center) {
                if(newImageDescription == nil) {
                    Button(action: {
                        withAnimation {
                            dismiss()
                        }
                    }) {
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
    
    private func sendRequest() {
        withAnimation { progress = 10 }
        Task {
            do {
                let (id, insight) = try await ArtworkAI.current.describe(uiImage) { percent in
                    withAnimation { progress = percent }
                }
                requestCompleted(id: id, insight: insight)
            } catch {
                isAlertPresented = true
                print("Failed to describe artwork: \(error.localizedDescription)")
                LogManager.shared.save(item: LogItem(name: "describeArtworkError", parameters: ["error": error.localizedDescription, "provider": provider.rawValue]))
            }
        }
    }
    
    private func requestCompleted(id: String, insight: ArtworkInsight) {
        withAnimation {
            progress = 100
            
            LogManager.shared.save(item: LogItem(name: "artworkGenerated", parameters: ["descriptive": insight.descriptiveDescription, "creative": insight.creativeDescription, "title": insight.title, "provider": provider.rawValue]))
            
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
