import SwiftUI

/// A faint, fixed highlight along a control's top edge (see EdgeSheen.metal). It
/// doesn't move or react to the pointer; presses use the plain press highlight. The
/// remote is always drawn dark, so the strength is the dark one.
struct EdgeSheen: View {
    /// The control's corner radius; nil for a circle or capsule.
    var cornerRadius: CGFloat?

    var body: some View {
        GeometryReader { proxy in
            Rectangle()
                .fill(.white)
                .colorEffect(ShaderLibrary.edgeSheen(
                    .float2(Float(proxy.size.width), Float(proxy.size.height)),
                    // Circles and capsules: half the short side.
                    .float(Float(cornerRadius ?? min(proxy.size.width, proxy.size.height) / 2)),
                    .float(1)))
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// The edge of the clear glass panel: a lit lens rim, the glass's thickness catching
/// light along the top and a soft shade along the bottom (see GlassRim.metal). Drawn at
/// the dark strength, like the rest of the remote.
struct GlassRim: View {
    let cornerRadius: CGFloat

    var body: some View {
        GeometryReader { proxy in
            Rectangle()
                .fill(.white)
                .colorEffect(ShaderLibrary.glassRim(
                    .float2(Float(proxy.size.width), Float(proxy.size.height)),
                    .float(Float(cornerRadius)),
                    .float(1)))
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
