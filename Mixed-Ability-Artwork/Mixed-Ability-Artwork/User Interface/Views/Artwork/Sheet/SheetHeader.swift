//
//  SheetHeader.swift
//  Mixed-Ability-Artwork
//
//  Created by Ritesh Kanchi on 7/26/24.
//

import SwiftUI

/// The one animation for switching sheet tabs, used by the tab buttons, the
/// header (for swipes between pages), and anything else that changes tabs.
enum SheetTabAnimation {
    /// No animation with Reduce Motion: the page and the tabs change in place.
    static func animation(reduceMotion: Bool) -> Animation? {
        reduceMotion ? nil : .smooth(duration: 0.35)
    }
}

struct SheetHeader: View {

    @Binding var sheetTab: Int

    @Namespace private var glassNamespace
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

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
        // Swiping between pages changes the tab without a button, so the
        // header animates on the value itself, with the same curve as a tap.
        .animation(SheetTabAnimation.animation(reduceMotion: reduceMotion), value: sheetTab)
        // No group label here: on a plain container it lands on every tab
        // (both read "Artwork Details"), and a `.contain` group picks up the
        // sheet's `.isModal` trait and traps VoiceOver focus in the tabs.
    }
}

#Preview {
    SheetHeader(sheetTab: .constant(0))
}


struct ButtonTabItemView: View {

    var button: ButtonVals
    var active: Bool = false
    @Binding var sheetTab: Int

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button(action: {
            withAnimation(SheetTabAnimation.animation(reduceMotion: reduceMotion)) {
                sheetTab = button.index
            }
        }) {
            HStack(spacing: 8) {
                // One image whose fill changes, so it slides to its new place as
                // a single icon. Swapping symbol names cross-faded two icons in
                // two places, and a Replace effect blanked it for a few frames.
                Image(systemName: button.icon)
                    .symbolVariant(active ? .fill : .none)

                if active {
                    // Fades within the pill while it resizes. It used to be
                    // fixed-size, so it spilled across the neighbouring pill
                    // while that one was still shrinking.
                    Text(button.text)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .transition(.opacity)
                }
            }
            .padding(.horizontal, 12)
            // One width rule per state: a fixed 70-point pill, or the rest of the row.
            .frame(width: active ? nil : 70)
            .frame(maxWidth: active ? .infinity : nil)
            .frame(minHeight: 50)
            .foregroundStyle(active ? button.foreColor : .primary)
            .fontWeight(.semibold)
            // Nothing draws outside the pill mid-animation.
            .clipShape(.capsule)
            // Glass isn't part of the accessibility shape (the old solid
            // background was), so VoiceOver's frame shrank to the icon and
            // text. Declare the pill as the tap and accessibility shape.
            .contentShape([.interaction, .accessibility], .capsule)
            .glassEffect(active ? .regular.tint(button.bgColor).interactive() : .regular.interactive(), in: .capsule)
            // A solid fill under the selected tab's glass. A tint alone lets white
            // text fail contrast checks, which measure it without the glass; the
            // fill keeps white on recording red at about 6:1 either way.
            .background {
                if active {
                    Capsule().fill(button.bgColor)
                }
            }
        }
        .buttonStyle(.plain)
        // One element, so VoiceOver reads the tab name once.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(button.text)
        .accessibilityAddTraits(.isButton)
        .accessibilityAddTraits(active ? .isSelected : [])
        .accessibilityValue("\(button.text) Tab")
    }
}
