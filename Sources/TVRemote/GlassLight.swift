import SwiftUI

/// Where the pointer is over the remote, in the "remote" coordinate space, or nil when
/// it is elsewhere. Only the light layers observe it, so moving the pointer redraws
/// them and nothing else.
@MainActor
final class GlassPointer: ObservableObject {
    @Published var location: CGPoint?
}

private struct GlassPointerKey: EnvironmentKey {
    static let defaultValue: GlassPointer? = nil
}

extension EnvironmentValues {
    /// Set while light effects are on; nil turns them off.
    var glassPointer: GlassPointer? {
        get { self[GlassPointerKey.self] }
        set { self[GlassPointerKey.self] = newValue }
    }
}

extension View {
    /// Tracks the pointer over this view for the light on its controls.
    func tracksGlassPointer(_ pointer: GlassPointer?) -> some View {
        coordinateSpace(.named(GlassLightLayer.space))
            .onContinuousHover(coordinateSpace: .named(GlassLightLayer.space)) { phase in
                guard let pointer else { return }
                switch phase {
                case .active(let point): pointer.location = point
                case .ended: pointer.location = nil
                }
            }
            .environment(\.glassPointer, pointer)
    }
}

/// The light a control's glass catches: its rim and surface brighten nearest the
/// pointer, and a press blooms out from where it happened (see GlassLight.metal).
struct GlassLightLayer: View {
    static let space = "remote"

    @ObservedObject var pointer: GlassPointer
    @Environment(\.pressLit) private var lit
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var hover = 0.0
    @State private var press = 0.0
    @State private var light = CGPoint.zero
    @State private var origin = CGPoint.zero

    var body: some View {
        GeometryReader { proxy in
            let frame = proxy.frame(in: .named(Self.space))
            let local = pointer.location.map { CGPoint(x: $0.x - frame.minX, y: $0.y - frame.minY) }
            // The light reaches a little past the edge, so a rim lights up as the
            // pointer approaches it.
            let near = local.map { proxy.frame(in: .local).insetBy(dx: -16, dy: -16).contains($0) } ?? false
            GlassLightShader(size: proxy.size, light: light, origin: origin,
                             hover: hover, press: press,
                             strength: scheme == .dark ? 1 : 1.6)
                .onChange(of: local) { if let local, near { light = local } }
                .onChange(of: near, initial: true) {
                    if let local, near { light = local }
                    withAnimation(reduceMotion ? nil : .easeOut(duration: near ? 0.12 : 0.3)) {
                        hover = near ? 1 : 0
                    }
                }
                .onChange(of: lit) {
                    guard lit, !reduceMotion else { return }
                    // From the pointer if it is on the control; from the middle for a
                    // key pressed on the keyboard.
                    origin = near && local != nil ? light
                        : CGPoint(x: proxy.size.width / 2, y: proxy.size.height / 2)
                    bloom()
                }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func bloom() {
        var restart = Transaction()
        restart.disablesAnimations = true
        withTransaction(restart) { press = 0.001 }
        withAnimation(.easeOut(duration: 0.6)) {
            press = 1
        } completion: {
            press = 0
        }
    }
}

/// Animatable, so hover and press reach the shader on every frame of their animation.
private struct GlassLightShader: View, Animatable {
    let size: CGSize
    let light: CGPoint
    let origin: CGPoint
    var hover: Double
    var press: Double
    let strength: Double

    var animatableData: AnimatablePair<Double, Double> {
        get { AnimatablePair(hover, press) }
        set { hover = newValue.first; press = newValue.second }
    }

    var body: some View {
        if hover > 0.001 || press > 0 {
            Rectangle()
                .fill(.white)
                .colorEffect(ShaderLibrary.glassLight(
                    .float2(Float(size.width), Float(size.height)),
                    // Controls are circles and capsules.
                    .float(Float(min(size.width, size.height) / 2)),
                    .float2(Float(light.x), Float(light.y)),
                    .float2(Float(origin.x), Float(origin.y)),
                    .float(Float(hover)),
                    .float(Float(press)),
                    .float(Float(strength))))
        }
    }
}
