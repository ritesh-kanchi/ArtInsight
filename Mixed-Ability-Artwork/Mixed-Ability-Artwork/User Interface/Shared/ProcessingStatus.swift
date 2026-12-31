//
//  ProcessingStatus.swift
//  Mixed-Ability-Artwork
//
//  The status shown while a picture is being described.
//

import SwiftUI

/// The glass pill shown while Apple Intelligence describes a picture: on the
/// processing screen after a capture, and while an artwork regenerates.
///
/// A spinner while working and a checkmark once done, with an optional round
/// Cancel beside it. The two sit in one glass container, so they read as a pair.
struct ProcessingStatus: View {
    var title: String
    var isDone: Bool = false
    /// What VoiceOver reads for the pill. Defaults to `title`.
    var accessibilityLabel: String? = nil
    /// Shows Cancel while working. Pass `nil` where Cancel lives elsewhere,
    /// such as iPhone Duo's rail.
    var onCancel: (() -> Void)? = nil

    /// The pill's height, so Cancel is a circle of the same size.
    @ScaledMetric(relativeTo: .headline) private var height: CGFloat = 52

    var body: some View {
        GlassEffectContainer(spacing: 8) {
            HStack(spacing: 8) {
                HStack(spacing: 10) {
                    ZStack {
                        if isDone {
                            Image(systemName: "checkmark.circle.fill")
                                .imageScale(.medium)
                                .transition(.scale.combined(with: .opacity))
                        } else {
                            ProgressView()
                                .controlSize(.regular)
                                .transition(.opacity)
                        }
                    }
                    .frame(width: 20, height: 20)
                    Text(title)
                        .font(.headline)
                        .contentTransition(.opacity)
                }
                .fontWeight(.semibold)
                .padding(.horizontal, 24)
                .frame(minHeight: height)
                .glassEffect(in: .capsule)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(accessibilityLabel ?? title)
                .accessibilityAddTraits(.updatesFrequently)

                if let onCancel, !isDone {
                    Button(action: onCancel) {
                        Image(systemName: "xmark")
                            .font(.headline)
                            .frame(width: height, height: height)
                            .contentShape(.circle)
                    }
                    .buttonStyle(.plain)
                    .glassEffect(.regular.interactive(), in: .circle)
                    .accessibilityLabel("Cancel")
                    .transition(.opacity)
                }
            }
        }
    }
}

#Preview {
    @Previewable @State var isDone = false
    VStack(spacing: 24) {
        ProcessingStatus(title: isDone ? "Described" : "Describing…", isDone: isDone, onCancel: {})
        ProcessingStatus(title: "Regenerating…", onCancel: {})
        Button(isDone ? "Reset" : "Finish") { withAnimation { isDone.toggle() } }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background { Image("preview-artwork").resizable().scaledToFill().ignoresSafeArea() }
    .environment(\.colorScheme, .dark)
}
