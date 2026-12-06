#include <metal_stdlib>
#include <SwiftUI/SwiftUI_Metal.h>
using namespace metal;

/// Signed distance to a rounded rectangle centred on the origin: negative inside.
static float roundedBox(float2 p, float2 half_size, float radius) {
    float2 q = abs(p) - half_size + radius;
    return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - radius;
}

/// A faint, fixed sheen on a control's edge, as light from above catches a glass
/// bead: brightest along the top, a fainter reflection along the bottom, none on the
/// sides. Drawn as premultiplied white over the control.
///
/// - size, radius: the control's shape (a capsule or circle has radius = half its short side).
/// - strength: overall brightness, set per appearance.
[[ stitchable ]] half4 edgeSheen(float2 position, half4 color, float2 size, float radius,
                                 float strength) {
    float2 centre = size * 0.5;
    float2 p = position - centre;
    float d = roundedBox(p, centre, radius);
    float inside = 1.0 - smoothstep(-0.5, 0.5, d);
    // Only a thin band inside the edge.
    float band = 1.0 - smoothstep(0.0, 3.0, -d);
    if (inside * band <= 0.0) { return half4(0.0); }

    // The edge's outward direction, from the shape's distance field.
    float e = 0.5;
    float2 normal = normalize(float2(
        roundedBox(p + float2(e, 0.0), centre, radius) - roundedBox(p - float2(e, 0.0), centre, radius),
        roundedBox(p + float2(0.0, e), centre, radius) - roundedBox(p - float2(0.0, e), centre, radius)) + 1e-5);
    float facing = -normal.y;  // 1 on the top edge, -1 on the bottom
    float top = pow(max(facing, 0.0), 2.0) * 0.2;
    float bottom = pow(max(-facing, 0.0), 3.0) * 0.07;

    float a = clamp((top + bottom) * band * band * inside * strength, 0.0, 1.0);
    return half4(half3(a), half(a));
}
