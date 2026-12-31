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
    ButtonVals(icon: "mic", iconFill: "mic.fill", text: "Recording", bgColor: .red, index: 1),
]

let root = "Mixed-Ability-Artwork/Descriptions"

let samples = [ImageDescription(id: "Image-1", uiImage: UIImage(named: "children1")!, descriptiveDescription: "Description 1", creativeDescription: "creative 1", lastTab: 0, name: "demo1", dateTaken: Date()),
               ImageDescription(id: "Image-2", uiImage: UIImage(named: "children2")!, descriptiveDescription: "Description 2", creativeDescription: "creative 2", lastTab: 0, name: "demo2", dateTaken: Date()),]
