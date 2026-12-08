import SwiftUI

/// The press response: the control's fill brightens at once (darkens in light mode),
/// lingers long enough for a quick click to be seen, then fades. No scaling.
struct GlassResponse: ViewModifier {
    let pressed: Bool
    @State private var lit = false

    func body(content: Content) -> some View {
        content
            .environment(\.pressLit, lit)
            .onChange(of: pressed) {
                if pressed {
                    lit = true
                } else {
                    withAnimation(.easeOut(duration: 0.2).delay(0.08)) { lit = false }
                }
            }
    }
}

/// The highlight a control draws over its fill while pressed.
struct PressHighlight<S: Shape>: View {
    @Environment(\.pressLit) private var lit
    let shape: S

    var body: some View {
        shape.fill(Color.primary.opacity(lit ? 0.18 : 0))
            .allowsHitTesting(false)
    }
}

private struct PressLit: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    var pressLit: Bool {
        get { self[PressLit.self] }
        set { self[PressLit.self] = newValue }
    }
}

private struct LitKey: EnvironmentKey {
    static let defaultValue: RemoteKey? = nil
}

extension EnvironmentValues {
    /// The key just pressed on the Mac keyboard, so its button can respond.
    var litKey: RemoteKey? {
        get { self[LitKey.self] }
        set { self[LitKey.self] = newValue }
    }
}

/// For ordinary buttons that act on release.
struct GlassButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.modifier(GlassResponse(pressed: configuration.isPressed))
    }
}

/// A remote control. Keys that fire on press act immediately (and repeat while held,
/// if they can); the rest act on release, or send a long press when held.
struct HoldButton<Content: View>: View {
    let model: RemoteModel
    let key: RemoteKey
    let label: String
    var interval: Duration = .milliseconds(150)
    /// Replaces sending `key` to the TV, for keys that edit local text.
    var action: (() -> Void)?
    var onPressChange: ((Bool) -> Void)?
    @ViewBuilder let content: Content

    @Environment(\.litKey) private var litKey
    @GestureState private var touching = false
    @State private var holding: Task<Void, Never>?
    @State private var held = false
    @State private var size = CGSize.zero

    var body: some View {
        content
            .modifier(GlassResponse(pressed: touching || litKey == key))
            .background(GeometryReader { proxy in
                Color.clear.onAppear { size = proxy.size }
            })
            .gesture(
                DragGesture(minimumDistance: 0)
                    .updating($touching) { _, state, _ in state = true }
                    .onEnded { value in
                        // Releasing away from the button cancels a release-fired tap.
                        if !key.firesOnPress && !held
                            && CGRect(origin: .zero, size: size).contains(value.location) {
                            fire()
                        }
                    }
            )
            // Also runs if the gesture is cancelled, so a repeat cannot get stuck.
            .onChange(of: touching) { _, down in
                onPressChange?(down)
                down ? start() : stop()
            }
            .onDisappear(perform: stop)
            // Closing the popover hides the button without making it disappear.
            .onReceive(model.panel) { if !$0 { stop() } }
            // Reachable with Full Keyboard Access.
            .focusable(interactions: .activate)
            .onKeyPress(keys: [.space, .return]) { _ in
                fire()
                return .handled
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(label)
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { fire() }
            // A long press needs holding, which VoiceOver can't do: it gets its own action.
            .accessibilityActions {
                if key.hold == .longPress && action == nil {
                    Button("Long Press") { model.press(key, long: true) }
                }
            }
            .help(label)
    }

    private func fire() {
        if let action { action() } else { model.press(key) }
    }

    private func start() {
        stop()
        held = false
        if key.firesOnPress { fire() }
        guard key.hold != .none else { return }
        holding = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(400))
            if Task.isCancelled { return }
            held = true
            if key.hold == .longPress {
                model.press(key, long: true)
                return
            }
            while !Task.isCancelled {
                let next = ContinuousClock.now + interval
                if let action {
                    action()
                } else {
                    // Wait for the TV, so a slow connection cannot build a backlog.
                    await model.press(key).value
                    if model.error != nil { return }
                }
                try? await Task.sleep(until: next, clock: .continuous)
            }
        }
    }

    private func stop() {
        holding?.cancel()
        holding = nil
    }
}
