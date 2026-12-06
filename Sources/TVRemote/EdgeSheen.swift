import SwiftUI

/// A faint, fixed highlight along a control's top edge (see EdgeSheen.metal). It
/// doesn't move or react to the pointer; presses use the plain press highlight.
struct EdgeSheen: View {
    /// The control's corner radius; nil for a circle or capsule.
    var cornerRadius: CGFloat?
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        GeometryReader { proxy in
            Rectangle()
                .fill(.white)
                .colorEffect(ShaderLibrary.edgeSheen(
                    .float2(Float(proxy.size.width), Float(proxy.size.height)),
                    // Circles and capsules: half the short side.
                    .float(Float(cornerRadius ?? min(proxy.size.width, proxy.size.height) / 2)),
                    // White reads less on light fills.
                    .float(scheme == .dark ? 1 : 1.8)))
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// The edge of the clear glass panel: a lit lens rim, the glass's thickness catching
/// light along the top and a soft shade along the bottom (see GlassRim.metal).
struct GlassRim: View {
    let cornerRadius: CGFloat
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        GeometryReader { proxy in
            Rectangle()
                .fill(.white)
                .colorEffect(ShaderLibrary.glassRim(
                    .float2(Float(proxy.size.width), Float(proxy.size.height)),
                    .float(Float(cornerRadius)),
                    // White reads less over a light background.
                    .float(scheme == .dark ? 1 : 1.4)))
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
