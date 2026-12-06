#include <metal_stdlib>
#include <SwiftUI/SwiftUI_Metal.h>
using namespace metal;

/// Signed distance to a rounded rectangle centred on the origin: negative inside.
static float rimBox(float2 p, float2 half_size, float radius) {
    float2 q = abs(p) - half_size + radius;
    return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - radius;
}

/// The edge of a slab of clear glass, lit from above: a thin bright lens rim where the
/// edge faces the light, a soft glow just inside the top edge (the glass's thickness
/// catching light), and a gentle shade inside the bottom edge. Light is white, shade is
/// black, both premultiplied, so it composes over any background.
///
/// - size, radius: the panel's shape.
/// - strength: overall amount, set per appearance.
[[ stitchable ]] half4 glassRim(float2 position, half4 color, float2 size, float radius, float strength) {
    float2 centre = size * 0.5;
    float2 p = position - centre;
    float d = rimBox(p, centre, radius);
    float inside = 1.0 - smoothstep(-0.5, 0.5, d);
    if (inside <= 0.0) { return half4(0.0); }
    float depth = -d;  // distance in from the edge
    if (depth > 18.0) { return half4(0.0); }

    // The edge's outward direction, from the distance field.
    float e = 0.5;
    float2 normal = normalize(float2(
        rimBox(p + float2(e, 0.0), centre, radius) - rimBox(p - float2(e, 0.0), centre, radius),
        rimBox(p + float2(0.0, e), centre, radius) - rimBox(p - float2(0.0, e), centre, radius)) + 1e-5);
    // Light from above and a little to the left.
    float2 toLight = normalize(float2(-0.35, -1.0));
    float facing = dot(normal, toLight);

    // A thin lens rim: bright where the edge faces the light, a faint line all round.
    float line = 1.0 - smoothstep(0.0, 1.6, depth);
    float rim = line * (0.07 + 0.5 * pow(max(facing, 0.0), 1.5) + 0.12 * pow(max(-facing, 0.0), 3.0));
    // The thickness of the glass catching light inside the lit edge.
    float glow = exp(-depth / 6.0) * pow(max(facing, 0.0), 2.0) * 0.12;
    // A gentle shade inside the edge facing away from the light.
    float shade = exp(-depth / 5.0) * pow(max(-facing, 0.0), 2.0) * 0.14;

    float light = clamp((rim + glow) * strength, 0.0, 1.0) * inside;
    float dark = clamp(shade * strength, 0.0, 1.0) * inside;
    return half4(half3(light), half(min(1.0, light + dark)));
}
