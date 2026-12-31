//
//  ScanningLight.metal
//  Mixed-Ability-Artwork
//
//  The light that passes over a picture while it is being described.
//

#include <metal_stdlib>
#include <SwiftUI/SwiftUI_Metal.h>
using namespace metal;

namespace scan {

float hash21(float2 p) {
    p = fract(p * float2(123.34, 456.21));
    p += dot(p, p + 45.32);
    return fract(p.x * p.y);
}

/// The layer arrives in linear light (the view draws in an extended-linear
/// buffer so the light can pass white). Blending and contour finding are
/// tuned by eye, so they work in an approximate display gamma instead.
float3 toGamma(float3 linear) { return pow(max(linear, 0.0), 1.0 / 2.2); }
float3 toLinear(float3 gamma) { return pow(max(gamma, 0.0), 2.2); }

float luma(half4 c) {
    return dot(toGamma(float3(c.rgb)), float3(0.2126, 0.7152, 0.0722));
}

}

/// A soft band of light that sweeps down the picture and back.
///
/// The band is light, not paint. It screens over the picture, bends the
/// pixels under it like a lens, and catches the picture's own contours so
/// the artwork seems to be read as the light passes.
///
/// - Parameters:
///   - size: The layer's size, in points.
///   - time: Seconds since the scan began.
///   - period: Seconds for one full sweep, down and back.
///   - intensity: 0…1. Animated, so the light fades in and out rather than popping.
///   - motion: 1 sweeps. 0 (Reduce Motion) holds the light still and lets it breathe.
///   - hdr: How much the filament multiplies the picture's brightness, so white
///     paper can glow past SDR white on HDR displays. Screening alone can't
///     brighten white. Where there's no headroom it clips back to the picture's
///     own white. 0 is SDR only.
[[ stitchable ]] half4 scanningLight(float2 pos, SwiftUI::Layer layer,
                                     float2 size, float time, float period,
                                     float intensity, float motion, float hdr) {
    float h = max(size.y, 1.0);

    // Ping-pong with eased turns, the shape of the old easeInOut repeat.
    float phase = fract(time / max(period, 0.001));
    float tri = 1.0 - abs(2.0 * phase - 1.0);
    float eased = tri * tri * (3.0 - 2.0 * tri);
    float centerY = mix(-0.04, 1.04, eased) * h;

    // Distance from the band's middle, in half-widths. Straight across, like a scanner.
    float halfWidth = max(0.10 * h, 24.0);
    float d = (pos.y - centerY) / halfWidth;

    float glow = mix(0.35, exp(-d * d * 1.6), motion);  // the broad body
    float core = exp(-d * d * 40.0) * motion;            // a bright filament at its heart
    float pulse = mix(0.75 + 0.25 * sin(time * 1.6), 1.0, motion);

    // Lens: pixels under the band are pushed slightly away from its middle.
    float2 bend = float2(0.0, d * exp(-d * d) * 3.0 * motion * intensity);
    half4 base = layer.sample(pos - bend);
    if (base.a < 0.001h) return base;

    // Contours: the light catches where the picture's brightness changes.
    // Taps stay inside the layer, or its own border would read as a contour.
    float e = 1.5;
    float2 lo = float2(0.5), hi = size - 0.5;
    float gx = scan::luma(layer.sample(clamp(pos + float2(e, 0), lo, hi)))
             - scan::luma(layer.sample(clamp(pos - float2(e, 0), lo, hi)));
    float gy = scan::luma(layer.sample(clamp(pos + float2(0, e), lo, hi)))
             - scan::luma(layer.sample(clamp(pos - float2(0, e), lo, hi)));
    float edge = smoothstep(0.08, 0.35, length(float2(gx, gy)));

    float light = intensity * pulse * (glow * 0.14 + core * 0.25 + edge * glow * 0.22);
    // Faint moving grain. It's light, so it may shimmer, and it keeps the falloff from banding.
    light += (scan::hash21(floor(pos) + fract(time) * 91.0) - 0.5) * 0.04 * glow * intensity;
    light = saturate(light);

    // Screen a slightly warm white over the unpremultiplied colour, in gamma.
    float3 tint = float3(1.0, 0.98, 0.95);
    float3 c = scan::toGamma(float3(base.rgb) / max(float(base.a), 1e-4));
    c = 1.0 - (1.0 - c) * (1.0 - tint * light);
    c = scan::toLinear(c);
    // Above white: the filament brightens the picture's own colours rather than
    // painting white over them, so on SDR it never becomes a solid white stripe.
    c *= 1.0 + tint * hdr * intensity * pulse * core;
    return half4(half3(c) * base.a, base.a);
}
