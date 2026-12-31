//
//  DescriptionView.swift
//  Mixed-Ability-Artwork
//
//  Created by Ritesh Kanchi on 7/22/24.
//

import SwiftUI

struct DescriptionView: View {
    @Binding var imageDescription: ImageDescription
    @Binding private var descriptionTab: Int
    @Binding var regenerating: Bool
    @Binding var currentDescriptive: String
    @Binding var currentCreative: String
        
    let pasteboard = UIPasteboard.general
    
    /// Shows "Copied" on the button for a moment after copying.
    @State private var copied = false
    
    init(imageDescription: Binding<ImageDescription>, descriptionTab: Binding<Int>, regenerating: Binding<Bool>, currentDescriptive: Binding<String>, currentCreative: Binding<String>) {
        _imageDescription = imageDescription
        _descriptionTab = descriptionTab
        _regenerating = regenerating
        _currentDescriptive = currentDescriptive
        _currentCreative = currentCreative
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Picker("Description options", selection: $descriptionTab) {
                Text("Descriptive").tag(0)
                Text("Creative").tag(1)
            }
            .pickerStyle(SegmentedPickerStyle())
            .onChange(of: descriptionTab, {
                imageDescription.lastTab = descriptionTab
                ImageManager.shared.save(item: imageDescription)
            })
            Text(descriptionTab == 0 ? currentDescriptive : currentCreative)
                .redacted(reason: regenerating ?  .placeholder : [])
                .lineSpacing(5)
                .padding(.top, 5)
                .accessibilityAddTraits(.updatesFrequently)
                .onChange(of: regenerating, { _, newValue in
                    if (newValue == false) {
                        UIAccessibility.post(notification: .announcement, argument: "Regeneration Complete. \(descriptionTab == 0 ? currentDescriptive : currentCreative)")
                    }
                })
                .onAppear {
                    var buf = 3.0
                    Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { timer in
                        buf -= 0.5
                        if buf <= 0 {
                            timer.invalidate()
                            UIAccessibility.post(notification: .announcement, argument: descriptionTab == 0 ? currentDescriptive : currentCreative)
                        }
                    }
                }
            Button {
                pasteboard.string = descriptionTab == 0 ? currentDescriptive : currentCreative
                copied = true
                AccessibilityNotification.Announcement("Copied").post()
            } label: {
                Label(copied ? "Copied" : "Copy Description", systemImage: copied ? "checkmark" : "doc.on.doc")
                    .contentTransition(.symbolEffect(.replace))
                    .frame(maxWidth: .infinity)
            }
            // A plain system button, white with black text in both appearances,
            // instead of a small hand-made glass capsule in the link color.
            .buttonStyle(.borderedProminent)
            .buttonBorderShape(.capsule)
            .controlSize(.large)
            .tint(.white)
            .foregroundStyle(.black)
            .disabled(regenerating)
            .padding(.top)
            .sensoryFeedback(.success, trigger: copied) { _, isCopied in isCopied }
            .task(id: copied) {
                guard copied else { return }
                try? await Task.sleep(for: .seconds(2))
                withAnimation { copied = false }
            }
            // VoiceOver says which description it copies, as before; Voice Control
            // also answers to the visible title.
            .accessibilityLabel("Copy \(descriptionTab == 0 ? "Descriptive" : "Creative") Description")
            .accessibilityInputLabels(["Copy Description", "Copy"])
            
        }
        .padding(.horizontal)
        .padding(5)
    }
}


