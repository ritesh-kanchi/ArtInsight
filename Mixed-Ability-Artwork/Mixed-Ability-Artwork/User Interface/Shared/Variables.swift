//
//  Variables.swift
//  Mixed-Ability-Artwork
//
//  Created by Ritesh Kanchi on 7/26/24.
//

import SwiftUI

struct ButtonVals {
    var icon: String
    var iconFill: String
    var text: String
    var bgColor: Color
    var foreColor: Color = .white
    var index: Int
}

let detents: Set<PresentationDetent> = Set([.small, .medium, .large])

let buttons: [ButtonVals] = [
    ButtonVals(icon: "text.viewfinder", iconFill: "text.viewfinder", text: "Descriptions", bgColor: .yellow, foreColor: .black, index: 0),
    ButtonVals(icon: "mic", iconFill: "mic.fill", text: "Recording", bgColor: .recordingRed, index: 1),
]

extension Color {
    /// Red for recording, behind white text and symbols: the Recording tab and
    /// the stop button. System red is too light for white text (about 3.6:1, so
    /// the tab only nearly passed the audit); this is about 6:1, and about 8:1
    /// with Increase Contrast. Glass lightens a tint a little, hence the margin.
    static let recordingRed = Color(uiColor: UIColor { traits in
        traits.accessibilityContrast == .high
            ? UIColor(red: 0.64, green: 0.00, blue: 0.06, alpha: 1)
            : UIColor(red: 0.78, green: 0.06, blue: 0.10, alpha: 1)
    })
}

let root = "Mixed-Ability-Artwork/Descriptions"

let samples = [ImageDescription(id: "Image-1", uiImage: UIImage(named: "children1")!, descriptiveDescription: "Description 1", creativeDescription: "creative 1", lastTab: 0, name: "demo1", dateTaken: Date()),
               ImageDescription(id: "Image-2", uiImage: UIImage(named: "children2")!, descriptiveDescription: "Description 2", creativeDescription: "creative 2", lastTab: 0, name: "demo2", dateTaken: Date()),]
