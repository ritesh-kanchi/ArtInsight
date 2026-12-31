//
//  ButtonStyles.swift
//  Mixed-Ability-Artwork
//
//  Created by Ritesh Kanchi on 7/24/24.
//
import SwiftUI

struct IconButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .imageScale(.large)
            .foregroundStyle(Color.primary)
            .frame(width: 44, height: 44)
            .glassEffect(.regular.interactive(), in: .circle)
    }
}

struct FullWidthWhiteButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .fontWeight(.medium)
            .frame(maxWidth: .infinity)
            .padding(16)
            .foregroundStyle(.black)
            .glassEffect(.regular.tint(.white).interactive(), in: .capsule)
    }
}

struct FullWidthGlassButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .fontWeight(.medium)
            .frame(maxWidth: .infinity)
            .padding(16)
            .foregroundStyle(Color.primary)
            .glassEffect(.regular.interactive(), in: .capsule)
    }
}


struct SmallMenuButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .imageScale(.small)
//            .padding(10)
            .frame(width: 32, height: 32, alignment: .center)
            .fontWeight(.medium)
            .foregroundStyle(Color.primary)
            .glassEffect(.regular.interactive(), in: .circle)
    }
}

