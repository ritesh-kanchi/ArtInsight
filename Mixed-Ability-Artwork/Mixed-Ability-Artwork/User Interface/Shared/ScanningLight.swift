//
//  ScanningLight.swift
//  Mixed-Ability-Artwork
//
//  The light that passes over a picture while it is being described.
//

import SwiftUI

extension View {
    /// Sweeps a band of light over this view while `isActive`.
    ///
    /// The light is drawn by `scanningLight` in ScanningLight.metal, on the
    /// view's own pixels, so it covers exactly the picture and nothing around it.
    /// It fades in and out instead of appearing and vanishing. Under Reduce
    /// Motion it stops sweeping and breathes in place.
    ///
    /// - Parameters:
    ///   - isActive: Whether work is in progress.
    ///   - period: Seconds for one sweep down and back.
    func scanningLight(_ isActive: Bool, period: Double = 5) -> some View {
        modifier(ScanningLight(isActive: isActive, period: period))
    }
}

private struct ScanningLight: ViewModifier {
    var isActive: Bool
    var period: Double

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// When the current scan began, so each scan starts from the top.
    @State private var start = Date.now

    func body(content: Content) -> some View {
        content
            // Scoped, so only the light animates and not the picture's layout.
            .animation(.smooth(duration: 0.6)) { view in
                view.modifier(ScanningLightLayer(
                    intensity: isActive ? 1 : 0,
                    motion: reduceMotion ? 0 : 1,
                    start: start,
                    period: period
                ))
            }
            .onChange(of: isActive, initial: true) { _, active in
                if active { start = .now }
            }
    }
}

/// Runs the shader. Animatable, so `intensity` and `motion` ease between
/// states. The timeline runs only while the light is visible.
private struct ScanningLightLayer: ViewModifier, Animatable {
    var intensity: Double
    var motion: Double
    var start: Date
    var period: Double

    var animatableData: AnimatablePair<Double, Double> {
        get { AnimatablePair(intensity, motion) }
        set { intensity = newValue.first; motion = newValue.second }
    }

    func body(content: Content) -> some View {
        let isVisible = intensity > 0.001
        TimelineView(.animation(paused: !isVisible)) { context in
            let time = context.date.timeIntervalSince(start)
            content.visualEffect { [intensity, motion, period] view, proxy in
                view.layerEffect(
                    ShaderLibrary.scanningLight(
                        .float2(proxy.size),
                        .float(time),
                        .float(period),
                        .float(intensity),
                        .float(motion),
                        .float(Self.hdr)
                    ),
                    // Widest reach: the lens bend (about 3 pt) and the contour taps.
                    maxSampleOffset: CGSize(width: 2, height: 6),
                    isEnabled: isVisible
                )
            }
            // An extended-range buffer, so the light can go brighter than white on
            // HDR displays instead of clipping. Only while the light is showing.
            .drawingGroup(opaque: false, colorMode: isVisible ? .extendedLinear : .nonLinear)
            .allowedDynamicRange(isVisible ? .high : nil)
        }
    }

    /// How far past SDR white the scan line reaches, as a linear multiple of white.
    nonisolated static let hdr: Float = 0.35
}

#Preview {
    @Previewable @State var isActive = true
    VStack(spacing: 24) {
        Image("Placeholder")
            .resizable()
            .aspectRatio(contentMode: .fit)
            .scanningLight(isActive)
        Button(isActive ? "Finish" : "Scan") { isActive.toggle() }
    }
    .padding()
    .background(.black)
}

/// Fixed moments in one sweep, for tuning the light without waiting on a clock.
#Preview("Sweep frames") {
    let period = 5.0
    Grid(horizontalSpacing: 8, verticalSpacing: 8) {
        GridRow {
            ForEach([0.15, 0.3, 0.45], id: \.self) { phase in
                frame(time: phase * period, period: period, motion: 1)
            }
        }
        GridRow {
            frame(time: 0.8, period: period, motion: 0)
            frame(time: 2.0, period: period, motion: 0)
            Color.clear
        }
    }
    .padding()
    .background(.black)
}

@ViewBuilder
private func frame(time: Double, period: Double, motion: Double) -> some View {
    Image("Placeholder")
        .resizable()
        .aspectRatio(contentMode: .fit)
        .visualEffect { view, proxy in
            view.layerEffect(
                ShaderLibrary.scanningLight(.float2(proxy.size), .float(time), .float(period), .float(1), .float(motion), .float(ScanningLightLayer.hdr)),
                maxSampleOffset: CGSize(width: 2, height: 6)
            )
        }
        .drawingGroup(opaque: false, colorMode: .extendedLinear)
        .allowedDynamicRange(.high)
}
