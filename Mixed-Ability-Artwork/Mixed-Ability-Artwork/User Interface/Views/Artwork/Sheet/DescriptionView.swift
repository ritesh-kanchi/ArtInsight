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
    let instanceID = LogManager.installID
    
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
                LogManager.shared.save(item: LogItem(name: "descriptionTabChanged", parameters: ["description_kind": descriptionTab == 0 ? "Descriptive" : "Creative", "artwork_title" : imageDescription.name  ?? "N/A","user_id": instanceID]))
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
            Button(action: {
                withAnimation {
                    if descriptionTab == 0 {
                        pasteboard.string = currentDescriptive
                    } else {
                        pasteboard.string = currentCreative
                    }
                }
            }) {
                Label("Copy \(descriptionTab == 0 ? "Descriptive" : "Creative") Description", systemImage: "doc.on.doc")
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
                    .font(.caption)
                    .fontWeight(.medium)
                    .glassEffect(.regular.interactive(), in: .capsule)
            }
            .frame(maxWidth: .infinity, alignment: .center)
            .disabled(regenerating)
            .opacity(regenerating ? 0.5 : 1)
            .padding(.top)
            
        }
        .padding(.horizontal)
        .padding(5)
    }
}


