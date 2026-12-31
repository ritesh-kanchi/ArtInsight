//
//  SheetHeader.swift
//  Mixed-Ability-Artwork
//
//  Created by Ritesh Kanchi on 7/26/24.
//

import SwiftUI

struct SheetHeader: View {
    
    @Binding var sheetTab: Int
    
    @Namespace private var glassNamespace
    
    var body: some View {
        // Container spacing matches the HStack spacing so the pills stay
        // separate at rest but morph into each other as the selection moves.
        GlassEffectContainer(spacing: 8) {
            HStack(spacing: 8) {
                ForEach(buttons, id:\.index) { button in
                    ButtonTabItemView(button: button, active: sheetTab == button.index, sheetTab: $sheetTab)
                        .glassEffectID(button.index, in: glassNamespace)
                }
            }
        }
        .padding([.bottom, .horizontal])
        .accessibilityLabel("Artwork Details")
    }
}

#Preview {
    SheetHeader(sheetTab: .constant(0))
}


struct ButtonTabItemView: View {
    
    var button: ButtonVals
    var active: Bool = false
    @Binding var sheetTab: Int
    
    var body: some View {
        Button(action: {
            withAnimation {
                sheetTab = button.index
            }
        }) {
            HStack {
                Spacer()
                Image(systemName: active ? button.iconFill : button.icon)
                
                if active {
                    Text(button.text)
                        .fixedSize(horizontal: true, vertical: true)
                }
                Spacer()
            }
            .accessibilityHidden(true)
            .frame(minWidth: active ? 140 : 70)
            .frame(height: 50)
            .frame(maxWidth: active ? .infinity : 70)
            .padding(.horizontal, active ? 10 : 0)
            .foregroundStyle(active ? button.foreColor : .primary)
            .fontWeight(.semibold)
            .glassEffect(active ? .regular.tint(button.bgColor).interactive() : .regular.interactive(), in: .capsule)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(button.text)
        .accessibilityAddTraits(.isButton)
        .accessibilityAddTraits(active ? .isSelected : [])
        .accessibilityValue("\(button.text) Tab")
    }
}
