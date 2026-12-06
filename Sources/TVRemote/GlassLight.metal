#include <metal_stdlib>
#include <SwiftUI/SwiftUI_Metal.h>
using namespace metal;

/// Signed distance to a rounded rectangle centred on the origin: negative inside.
static float roundedBox(float2 p, float2 half_size, float radius) {
    float2 q = abs(p) - half_size + radius;
    return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - radius;
}

/// Light on a control's glass, drawn as premultiplied white over the control.
///
/// - size, radius: the control's shape (a capsule or circle has radius = half its short side).
/// - light: where the pointer is, in the control's own points.
/// - origin: where the last press started.
/// - hover: 0...1, how present the pointer light is (fades in and out).
/// - press: 0 when idle; runs 0...1 once per press, as a bloom spreads from the light.
/// - strength: overall brightness, set per appearance.
[[ stitchable ]] half4 glassLight(float2 position, half4 color, float2 size, float radius,
                                  float2 light, float2 origin, float hover, float press,
                                  float strength) {
    float2 centre = size * 0.5;
    float d = roundedBox(position - centre, centre, radius);
    float inside = 1.0 - smoothstep(-0.5, 0.5, d);
    if (inside <= 0.0) { return half4(0.0); }

    float reach = max(size.x, size.y);
    float dist = length(position - light);

    // A soft sheen under the pointer.
    float sheen = exp(-pow(dist / min(reach * 0.4, 60.0), 2.0)) * 0.08;
    // The rim catches the light on the side nearest the pointer, as a glass edge does.
    float rimBand = 1.0 - smoothstep(0.0, 1.75, -d);
    float rim = rimBand * exp(-pow(dist / min(reach * 0.45, 70.0), 2.0)) * 0.55;
    float hovered = (sheen + rim) * hover;

    // A press blooms from the pointer and spreads as a fading ring.
    float pressed = 0.0;
    if (press > 0.0) {
        float fade = 1.0 - press;
        float from = length(position - origin);
        float ringRadius = press * reach * 0.85;
        float ring = exp(-pow((from - ringRadius) / (reach * 0.1), 2.0)) * 0.3;
        float bloom = exp(-pow(from / (reach * 0.42), 2.0)) * 0.22;
        pressed = (ring + bloom) * pow(fade, 1.5);
    }

    float a = clamp((hovered + pressed) * strength * inside, 0.0, 1.0);
    return half4(half3(a), half(a));
}
