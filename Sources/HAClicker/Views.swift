import Combine
import SwiftUI

/// One window's remote. Each style has its own, kept in its own window for good, so
/// switching styles cross-fades the two windows instead of moving one remote between
/// them. Settings is a popover of its own beside it (`SettingsRoot`).
struct RootView: View {
    @ObservedObject var model: RemoteModel
    let style: WindowStyle
    /// Whether this window is open: its keys work only then.
    let open: CurrentValueSubject<Bool, Never>

    var body: some View {
        RemoteContent(model: model, style: style, open: open)
            .fixedSize()
    }
}

/// Settings on its own, in the popover beside the remote.
struct SettingsRoot: View {
    @ObservedObject var model: RemoteModel

    var body: some View {
        PanelChrome(model: model, scale: 1) { SettingsView(model: model) }
            .fixedSize()
    }
}

/// The remote at its chosen size.
struct RemoteContent: View {
    @ObservedObject var model: RemoteModel
    let style: WindowStyle
    let open: CurrentValueSubject<Bool, Never>
    var body: some View {
        PanelChrome(model: model, scale: model.scale) {
            RemoteView(model: model, open: open)
                .padding(14)
                .frame(width: Theme.width)
                .fixedSize()
        }
        // Concentric with the 48 pt controls inside the 14 pt margin.
        .glassPanel(style == .floating, cornerRadius: (38 * model.scale).rounded(),
                    open: open, transparency: model.effectiveTransparency, blur: model.effectiveBlur)
        // Like Control Center: dark clear glass and white glyphs, in light mode too. Outside
        // the glass, so the glass itself is drawn dark.
        .environment(\.colorScheme, .dark)
    }
}

extension View {
    /// In the Glass panel style, one piece of real Liquid Glass behind this whole
    /// surface, floating over the desktop, with room around it for its shadow. The
    /// controls on it stay vibrant fills, since glass can't sit on glass.
    @ViewBuilder
    func glassPanel(_ on: Bool, cornerRadius: CGFloat, open: CurrentValueSubject<Bool, Never>,
                    transparency: Double, blur: Double) -> some View {
        if on {
            modifier(GlassPanel(cornerRadius: cornerRadius, open: open, transparency: transparency, blur: blur))
        } else {
            self
        }
    }
}

/// How the glass panel appears: the system's own glass materialize transition
/// (`glassEffectTransition`), drawn the way its own glass appears.
enum PanelAppear {
    /// How long the glass takes to appear and to go.
    static let inDuration: Double = 0.35
    static let outDuration: Double = 0.25
}

/// The glass panel. The glass is a layer of its own behind the controls, added as the
/// window opens and removed as it closes with the system's materialize transition.
/// (Animating one glass from `.identity` to `.regular` stepped its edge warp from frame
/// to frame.)
struct GlassPanel: ViewModifier {
    let cornerRadius: CGFloat
    let open: CurrentValueSubject<Bool, Never>
    /// 1 is clear glass; lower lays the window background over it, inside its shape.
    let transparency: Double
    /// Extra blur behind the glass, 0 to 1 (`BackdropBlur`).
    let blur: Double
    @State private var shown: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    init(cornerRadius: CGFloat, open: CurrentValueSubject<Bool, Never>, transparency: Double, blur: Double) {
        self.cornerRadius = cornerRadius
        self.open = open
        self.transparency = transparency
        self.blur = blur
        _shown = State(initialValue: open.value)
    }

    /// Clear glass, drawn dark as a Control Center module (`GlassTint`); the dark
    /// appearance comes from `RemoteContent`.
    private var glass: Glass { .clear }
    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: cornerRadius) }

    func body(content: Content) -> some View {
        content
            .background {
                // Under Reduce Transparency the glass is already opaque.
                if transparency < 1 && !reduceTransparency {
                    shape.fill(Color(nsColor: .windowBackgroundColor).opacity(1 - transparency))
                }
            }
            .opacity(shown ? 1 : 0)
            .background {
                GlassEffectContainer {
                    if shown {
                        Color.clear
                            .glassEffect(glass, in: shape)
                            .glassEffectTransition(.materialize)
                    }
                }
            }
            // Behind the glass and inside its shape, so nothing around it is blurred.
            .background {
                if blur > 0 && !reduceTransparency {
                    BackdropBlur(amount: blur, cornerRadius: cornerRadius)
                        .clipShape(shape)
                        .opacity(shown ? 1 : 0)
                }
            }
            // Over the glass, under nothing: the rim stays in the margin around the controls.
            .overlay {
                if !reduceTransparency { GlassRim(cornerRadius: cornerRadius).opacity(shown ? 1 : 0) }
            }
            .padding(12)
            .onReceive(open) { open in
                guard open != shown else { return }
                // Ease in and out, not a spring: a spring starts at full speed, so the warp
                // popped on the first frame, and measured frame by frame the glass's steps
                // were 2-4x more even this way (`tools/framerec`).
                let curve = Animation.easeInOut(duration: open ? PanelAppear.inDuration : PanelAppear.outDuration)
                withAnimation(reduceMotion ? .easeOut(duration: 0.15) : curve) {
                    shown = open
                }
            }
    }
}

/// One surface in the popover, at a given size and with the chosen look. macOS draws
/// the glass behind it.
struct PanelChrome<Content: View>: View {
    @ObservedObject var model: RemoteModel
    let scale: Double
    @ViewBuilder let content: Content

    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        let theme = Theme(contrast: contrast == .increased)
        ScaledLayout(scale: scale) {
            content
                .fixedSize()
                .scaleEffect(scale)
        }
        .foregroundStyle(theme.text)
        .environment(\.theme, theme)
        .fixedSize()
    }
}

/// Grows its content downward from nothing. Animating the layout itself means the
/// window sees every intermediate height and grows with it.
private struct RevealLayout: Layout {
    var progress: Double

    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let size = subviews.first?.sizeThatFits(ProposedViewSize(width: proposal.width, height: nil)) ?? .zero
        // Whole points: a fractional height makes the popover round its top edge
        // differently each frame, which shows as a jiggle.
        return CGSize(width: size.width, height: (size.height * max(progress, 0)).rounded())
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: bounds.origin, anchor: .topLeading,
                              proposal: ProposedViewSize(width: bounds.width, height: nil))
    }
}

/// Reveals its content downward. The content stays until it has collapsed, so the
/// window can follow it both ways.
private struct Expander<Content: View>: View {
    let open: Bool
    let animation: Animation
    @ViewBuilder let content: Content

    @State private var mounted = false
    @State private var progress = 0.0
    /// Counts openings and closings, so a close that finishes after a reopen leaves the content in.
    @State private var change = 0

    var body: some View {
        RevealLayout(progress: progress) {
            VStack(spacing: 0) {
                if mounted { content }
            }
        }
        .mask(Rectangle().padding(-14))
        .opacity(progress)
        .onChange(of: open, initial: true) {
            change += 1
            if open {
                mounted = true
                withAnimation(animation) { progress = 1 }
            } else {
                // `open` here is the value this closure was made with, always false;
                // the counter says whether anything happened since.
                let closing = change
                withAnimation(animation) {
                    progress = 0
                } completion: {
                    if change == closing { mounted = false }
                }
            }
        }
    }
}

/// Takes the scaled size of its content, which `scaleEffect` alone does not.
private struct ScaledLayout: Layout {
    var scale: Double
    // Animatable, so a size change grows the frame along with the scale effect.
    var animatableData: Double {
        get { scale }
        set { scale = newValue }
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let size = subviews.first?.sizeThatFits(.unspecified) ?? .zero
        return CGSize(width: (size.width * scale).rounded(), height: (size.height * scale).rounded())
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: CGPoint(x: bounds.midX, y: bounds.midY), anchor: .center,
                              proposal: .unspecified)
    }
}

/// A direction on the click wheel.
enum Direction {
    case up, down, left, right
    /// The stock SF Symbol, so the arrows match the other glyphs exactly.
    var symbol: String {
        switch self {
        case .up: "chevron.up"
        case .down: "chevron.down"
        case .left: "chevron.left"
        case .right: "chevron.right"
        }
    }
    var dx: CGFloat { self == .left ? -1 : self == .right ? 1 : 0 }
    var dy: CGFloat { self == .up ? -1 : self == .down ? 1 : 0 }
    var key: RemoteKey {
        switch self {
        case .up: .up
        case .down: .down
        case .left: .left
        case .right: .right
        }
    }
}

/// A utility key in the bottom row: a glyph at full strength like the others, in a
/// wide hit area.
private struct QuietKey: ViewModifier {
    @Environment(\.theme) private var theme

    func body(content: Content) -> some View {
        content
            .foregroundStyle(theme.text)
            .frame(width: 44, height: 44)
            .modifier(GlyphPress(shape: Circle()))
            .frame(maxWidth: .infinity, minHeight: 44, maxHeight: 44)
            .contentShape(Rectangle())
    }
}

/// The icon system, after Control Center: stock SF Symbols only (the chevrons too),
/// filled wherever the symbol has a filled form, all at one weight, in a few sizes.
/// The Select ring is the one drawn shape, stroked to match.
enum Glyph {
    static let weight: Font.Weight = .semibold
    static let small: CGFloat = 18   // top bar, keyboard and volume
    static let medium: CGFloat = 22  // Back and Home
    static let large: CGFloat = 28   // Play
    static let chevron: CGFloat = 22
    /// About the stroke of a semibold symbol at the medium size.
    static let stroke: CGFloat = 2.4
}

/// A bare glyph on clear glass, as in Control Center: it dips when pressed while a soft
/// pool of light swells behind it, then fades. A faint shadow keeps the white glyph
/// legible over bright windows.
struct GlyphPress<S: Shape>: ViewModifier {
    let shape: S
    @Environment(\.pressLit) private var lit
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .scaleEffect(lit && !reduceMotion ? 0.86 : 1)
            .shadow(color: .black.opacity(0.22), radius: 1.5, y: 1)
            .background {
                shape.fill(Color.primary.opacity(0.2))
                    .blur(radius: 5)
                    .scaleEffect(lit || reduceMotion ? 1 : 0.6)
                    .opacity(lit ? 1 : 0)
                    .allowsHitTesting(false)
            }
            .animation(lit ? .spring(response: 0.22, dampingFraction: 0.6) : .easeOut(duration: 0.3), value: lit)
    }
}

struct RemoteView: View {
    @ObservedObject var model: RemoteModel
    /// Whether this remote's window is open.
    let open: CurrentValueSubject<Bool, Never>
    @Environment(\.theme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var sent: String?
    @State private var keyMonitor: Any?
    @State private var litKey: RemoteKey?
    /// A shortcut held down for a key that long-presses (Select, Back, Home, Play/Pause):
    /// its key code, and the timer that sends the long press.
    @State private var heldShortcut: (code: UInt16, key: RemoteKey)?
    @State private var holdTimer: Task<Void, Never>?
    @State private var longPressSent = false
    @State private var unlight: Task<Void, Never>?
    @State private var pressedArrow: RemoteKey?
    @State private var unpress: Task<Void, Never>?
    /// Where the device button is in its window, to open its menu below it.
    @State private var deviceButtonFrame = CGRect.zero

    var body: some View {
        VStack(spacing: 14) {
            topRow.overlay { banner }
            wheel
            transport
            VStack(spacing: 0) {
                bottomRow
                Expander(open: typing, animation: expandAnimation) {
                    KeyboardSheet(model: model, confirm: confirm)
                        .padding(.top, 14)
                }
                Expander(open: model.showingApps, animation: expandAnimation) {
                    AppDrawer(model: model, opened: opened)
                        .padding(.top, 14)
                }
            }
        }
        .environment(\.litKey, litKey)
        .onDisappear(perform: stopKeyboard)
        // Only while the popover is open: the view stays alive while it is closed, and
        // keys typed then must not reach the TV.
        .onReceive(open) { open in
            if open { startKeyboard() } else { stopKeyboard() }
        }
        .onChange(of: model.settings.current.id) {
            closeSheet()
            setApps(false)
        }
        .task(id: sent) {
            guard sent != nil else { return }
            try? await Task.sleep(for: .milliseconds(1600))
            if !Task.isCancelled { sent = nil }
        }
        .task(id: model.error) {
            guard model.error != nil else { return }
            // Longer when there's a Retry button to reach.
            try? await Task.sleep(for: .seconds(model.retryKey == nil ? 4 : 8))
            if !Task.isCancelled { model.error = nil }
        }
    }

    private var typing: Bool { model.typing }

    /// No bounce: the window's height follows this frame by frame.
    private var expandAnimation: Animation { .spring(duration: reduceMotion ? 0.01 : 0.34, bounce: 0) }

    private func setTyping(_ open: Bool) {
        withAnimation(expandAnimation) { model.typing = open }
    }

    private func setApps(_ open: Bool) {
        guard model.showingApps != open else { return }
        withAnimation(expandAnimation) { model.showingApps = open }
    }

    // MARK: Row 1

    private var topRow: some View {
        HStack(spacing: 10) {
            // Mute lives up here, beside the TV, as on the iOS Apple TV Remote.
            HoldButton(model: model, key: .mute, label: "Mute") {
                symbol("speaker.slash.fill", Glyph.small)
                    .frame(width: 48, height: 48)
                    .modifier(GlyphPress(shape: Circle()))
                    .contentShape(Circle())
            }
            deviceButton
            HoldButton(model: model, key: .power, label: "Power") {
                // White like every other glyph, as on the Apple TV Remote.
                symbol("power", Glyph.small)
                    .frame(width: 48, height: 48)
                    .modifier(GlyphPress(shape: Circle()))
                    .contentShape(Circle())
            }
        }
    }

    private var deviceButton: some View {
        let tv = model.settings.current
        let subtitle = model.unreachable ? "Can’t connect" : tv.displaySubtitle
        return Button(action: showDeviceMenu) {
            // Centred between Mute and Power.
            HStack(spacing: 6) {
                symbol("tv.fill", 15)
                VStack(spacing: 1) {
                    Text(tv.name).font(.system(size: subtitle.isEmpty ? 14 : 13, weight: .semibold))
                    if !subtitle.isEmpty {
                        Text(subtitle)
                            .font(.system(size: 10))
                            .foregroundStyle(theme.secondary)
                    }
                }
                .lineLimit(1)
                symbol("chevron.down", 10).foregroundStyle(theme.secondary)
            }
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity, minHeight: 48)
            .modifier(GlyphPress(shape: Capsule()))
            .contentShape(Capsule())
        }
        .buttonStyle(GlassButtonStyle())
        .background(GeometryReader { proxy in
            Color.clear
                .onAppear { deviceButtonFrame = proxy.frame(in: .global) }
                .onChange(of: proxy.frame(in: .global)) { _, frame in deviceButtonFrame = frame }
        })
        .accessibilityLabel(subtitle.isEmpty ? "Device: \(tv.name)" : "Device: \(tv.name), \(subtitle)")
    }

    private func showDeviceMenu() {
        let menu = NSMenu()
        for tv in model.settings.tvs {
            let item = ActionMenuItem(tv.name) { model.select(tv.id) }
            item.state = tv.id == model.settings.current.id ? .on : .off
            menu.addItem(item)
        }
        menu.addItem(.separator())
        menu.addItem(ActionMenuItem("Add Device…") { model.addTV() })
        menu.addItem(ActionMenuItem("Settings…") { model.showingSettings = true })
        menu.addItem(.separator())
        menu.addItem(ActionMenuItem("About HA-Clicker") { showAboutPanel() })
        menu.addItem(ActionMenuItem("Quit HA-Clicker") { NSApp.terminate(nil) })
        // At the pointer for a click; below the button when opened from the keyboard or
        // VoiceOver, where the pointer may be anywhere.
        let clicked = [.leftMouseUp, .leftMouseDown].contains(NSApp.currentEvent?.type)
        if !clicked, let view = NSApp.keyWindow?.contentView, view.isFlipped {
            menu.popUp(positioning: nil, at: NSPoint(x: deviceButtonFrame.minX, y: deviceButtonFrame.maxY + 4), in: view)
        } else {
            menu.popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil)
        }
    }

    /// Covers row 1: the typing confirmation, or an error.
    @ViewBuilder
    private var banner: some View {
        if let message = model.error ?? sent {
            let failed = model.error != nil
            HStack(spacing: 10) {
                symbol(failed ? "exclamationmark" : "checkmark", 11)
                    .foregroundStyle(.white)
                    .frame(width: 22, height: 22)
                    .background(failed ? theme.destructive : theme.accent, in: Circle())
                Text(message)
                    .font(.system(size: failed ? 11 : 13, weight: .medium))
                    .lineLimit(2)
                    .truncationMode(.tail)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if failed && model.retryKey != nil {
                    Button("Retry", action: model.retry)
                        .buttonStyle(.borderless)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(theme.accent)
                }
            }
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity, minHeight: 48)
            .controlSurface(Capsule(), fill: theme.banner)
            .help(message)
            .onTapGesture {
                model.error = nil
                sent = nil
            }
            .transition(.opacity)
        }
    }

    // MARK: Wheel and buttons

    /// A squircle rather than a circle: less round, with continuous corners like the
    /// system's own controls.
    static let wheelShape = RoundedRectangle(cornerRadius: 44, style: .continuous)
    /// Presses spring, like the Apple TV Remote's touch surface.
    private var pressSpring: Animation {
        reduceMotion ? .easeOut(duration: 0.1) : .spring(response: 0.28, dampingFraction: 0.55)
    }

    /// Select is an outlined circle, not a filled button: it dips and lights when pressed.
    private var centre: some View {
        let pressed = pressedArrow == .select || litKey == .select
        return HoldButton(model: model, key: .select, label: "Select",
                          onPressChange: { press(arrow: .select, $0) }) {
            Circle()
                .strokeBorder(theme.text, lineWidth: Glyph.stroke)
                .background(Circle().fill(.quaternary).opacity(pressed ? 1 : 0))
                .frame(width: 56, height: 56)
                .scaleEffect(pressed && !reduceMotion ? 0.9 : 1)
                .animation(pressSpring, value: pressed)
                .frame(width: 88, height: 88)
                .contentShape(Circle())
        }
    }

    private var wheel: some View {
        ZStack {
            arrow(.up, "Up").offset(y: -84)
            arrow(.down, "Down").offset(y: 84)
            arrow(.left, "Left").offset(x: -87)
            arrow(.right, "Right").offset(x: 87)
            centre
        }
        .frame(width: 260, height: 248)
        .controlSurface(Self.wheelShape)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Click wheel")
    }

    private func press(arrow key: RemoteKey, _ down: Bool) {
        unpress?.cancel()
        if down {
            pressedArrow = key
        } else {
            // Linger briefly, so a quick click is still visible.
            unpress = Task {
                try? await Task.sleep(for: .milliseconds(110))
                if !Task.isCancelled { pressedArrow = nil }
            }
        }
    }

    private func beginHold(_ key: RemoteKey, code: UInt16) {
        // A second long-press key before the first is released: the first was a tap.
        if let held = heldShortcut, !longPressSent { model.press(held.key) }
        endHold()
        heldShortcut = (code, key)
        unlight?.cancel()
        unlight = nil
        litKey = key
        holdTimer = Task {
            try? await Task.sleep(for: .milliseconds(400))
            if Task.isCancelled { return }
            longPressSent = true
            model.press(key, long: true)
        }
    }

    /// A key's release: ends a held shortcut, sending its tap if it wasn't held long.
    private func release(_ event: NSEvent) -> Bool {
        guard let held = heldShortcut, held.code == event.keyCode else { return false }
        if !longPressSent { model.press(held.key) }
        endHold()
        light(held.key)
        return true
    }

    private func endHold() {
        holdTimer?.cancel()
        holdTimer = nil
        if let held = heldShortcut, litKey == held.key { litKey = nil }
        heldShortcut = nil
        longPressSent = false
    }

    private func light(_ key: RemoteKey) {
        unlight?.cancel()
        litKey = key
        unlight = Task {
            try? await Task.sleep(for: .milliseconds(150))
            if !Task.isCancelled { litKey = nil }
        }
    }

    private func arrow(_ direction: Direction, _ label: String) -> some View {
        let key = direction.key
        // A pressed arrow brightens, grows and springs a few points toward where it
        // points, as on the Apple TV Remote; the wheel itself stays still.
        let pressed = pressedArrow == key || litKey == key
        let push: CGFloat = pressed && !reduceMotion ? 5 : 0
        return HoldButton(model: model, key: key, label: label,
                          onPressChange: { press(arrow: key, $0) }) {
            Image(systemName: direction.symbol)
                .font(.system(size: Glyph.chevron, weight: Glyph.weight))
                .foregroundStyle(theme.text)
                .shadow(color: .black.opacity(0.22), radius: 1.5, y: 1)
                .scaleEffect(pressed && !reduceMotion ? 1.15 : 1)
                .offset(x: direction.dx * push, y: direction.dy * push)
                .animation(pressSpring, value: pressed)
                .frame(width: 56, height: 56)
                .contentShape(Rectangle())
        }
    }

    /// Play is the largest key, between Back and Home, as on the iOS Apple TV Remote.
    private var transport: some View {
        HStack(spacing: 0) {
            round("Back", .back, 64) { symbol("arrow.uturn.backward", Glyph.medium) }
            Spacer()
            round("Play or pause", .playPause, 80) {
                symbol("playpause.fill", Glyph.large)
            }
            Spacer()
            round("Home", .home, 64) {
                symbol("house.fill", Glyph.medium)
            }
        }
        .padding(.horizontal, 12)
    }

    private func round(_ label: String, _ key: RemoteKey, _ size: CGFloat,
                       @ViewBuilder icon: () -> some View) -> some View {
        let icon = icon()
        return HoldButton(model: model, key: key, label: label) {
            icon
                .frame(width: size, height: size)
                .modifier(GlyphPress(shape: Circle()))
                .contentShape(Circle())
        }
    }

    /// Keyboard, volume and the app drawer, used less, as plain icons that light only
    /// while pressed.
    private var bottomRow: some View {
        HStack(spacing: 0) {
            Button { setTyping(!typing) } label: {
                // The keyboard becomes the system's hide-keyboard symbol, with its own
                // symbol replacement.
                symbol(typing ? "keyboard.chevron.compact.down.fill" : "keyboard.fill", Glyph.small)
                    .contentTransition(reduceMotion ? .identity : .symbolEffect(.replace.downUp))
                    .modifier(QuietKey())
            }
            .buttonStyle(GlassButtonStyle())
            .accessibilityLabel(typing ? "Close keyboard" : "Keyboard")
            .help(typing ? "Close keyboard (Esc)" : "Keyboard (⌘K)")
            HoldButton(model: model, key: .volumeDown, label: "Volume down") {
                symbol("speaker.minus.fill", Glyph.small).modifier(QuietKey())
            }
            HoldButton(model: model, key: .volumeUp, label: "Volume up") {
                symbol("speaker.plus.fill", Glyph.small).modifier(QuietKey())
            }
            Button { setApps(!model.showingApps) } label: {
                symbol(model.showingApps ? "xmark.circle.fill" : "square.grid.2x2.fill", Glyph.small)
                    .contentTransition(reduceMotion ? .identity : .symbolEffect(.replace.downUp))
                    .modifier(QuietKey())
            }
            .buttonStyle(GlassButtonStyle())
            .accessibilityLabel(model.showingApps ? "Close apps" : "Apps")
            .help(model.showingApps ? "Close apps (Esc)" : "Apps (A)")
        }
    }

    /// Every symbol has one weight, so the strokes match each other and the Select ring
    /// (`Glyph.stroke`).
    private func symbol(_ name: String, _ size: CGFloat) -> some View {
        Image(systemName: name).font(.system(size: size, weight: Glyph.weight))
    }

    // MARK: Sheet and keyboard

    private func closeSheet() {
        setTyping(false)
    }

    private func confirm(_ text: String) {
        closeSheet()
        if !text.isEmpty { sent = "Sent “\(text)”" }
    }

    private func opened(_ app: TVApp) {
        setApps(false)
        sent = "Opened \(app.title)"
    }

    private func startKeyboard() {
        stopKeyboard()
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .keyUp]) { event in
            MainActor.assumeIsolated { event.type == .keyUp ? release(event) : handle(event) } ? nil : event
        }
    }

    private func stopKeyboard() {
        if let keyMonitor { NSEvent.removeMonitor(keyMonitor) }
        keyMonitor = nil
        // Closing the remote mid-hold sends nothing: the key's release won't arrive.
        endHold()
    }

    /// Returns true if the event was used.
    private func handle(_ event: NSEvent) -> Bool {
        // Settings sits beside the remote: keys typed there are its own and never reach
        // the TV. The remote still works while it is open. A Settings field can be edited
        // while the remote's window stays key, so its keys arrive there: the field being
        // edited decides, not only the window.
        let editing = ((event.window?.firstResponder as? NSTextView)?.delegate as? NSView)?.window
        let inSettings = model.settingsWindow.map { event.window === $0 || editing === $0 } ?? false
        guard let window = event.window, inSettings || model.isRemoteWindow?(window) == true else { return false }
        let plain = event.modifierFlags.isDisjoint(with: [.command, .control, .option, .shift])
        // Esc closes the nearest thing: the typing area, then Settings (like Cancel),
        // then the remote. Never while a shortcut is being recorded: Esc is a key to record.
        // Esc also cancels a Japanese or Chinese candidate being composed; that one is the field's.
        let composing = (window.firstResponder as? NSTextView)?.hasMarkedText() == true
        if plain && event.keyCode == 53 && model.recordingShortcut == nil && !composing {
            if typing && !inSettings {
                closeSheet()
            } else if model.showingApps && !inSettings {
                setApps(false)
            } else if model.showingSettings {
                model.error = nil
                model.showingSettings = false
            } else {
                model.closeRemote?()
            }
            return true
        }
        if inSettings { return false }
        guard let (action, shortcut) = model.action(for: event) else { return handleLook(event) }
        // Only shortcuts with ⌃, ⌥ or ⌘ reach past the text field.
        if typing && !shortcut.isCombination { return false }
        // A control focused through Full Keyboard Access handles Space and Return itself.
        if NSApp.isFullKeyboardAccessEnabled && !shortcut.isCombination
            && [36, 49, 76].contains(event.keyCode) { return false }
        if action == .typing {
            if !event.isARepeat { setTyping(!typing) }
            return true
        }
        if action == .apps {
            if !event.isARepeat { setApps(!model.showingApps) }
            return true
        }
        guard let key = action.key else { return false }
        // Like the on-screen buttons: a tap sends on release, a hold sends a long press.
        // Not with ⌘: AppKit doesn't deliver the key's release while ⌘ is down.
        if key.hold == .longPress && !event.modifierFlags.contains(.command) {
            if !event.isARepeat { beginHold(key, code: event.keyCode) }
            return true
        }
        light(key)
        // Key repeat only for arrows and volume, and never faster than the TV replies.
        if !event.isARepeat || (key.hold == .repeats && !model.isBusy) { model.press(key) }
        return true
    }

    /// ⌘+ and ⌘− for size, ⌘[ and ⌘] for glass, unless a remote shortcut uses them.
    /// Matched by character, so they follow the keyboard layout like the menu
    /// shortcuts of other apps.
    private func handleLook(_ event: NSEvent) -> Bool {
        guard event.modifierFlags.intersection([.command, .control, .option]) == .command,
              let character = event.charactersIgnoringModifiers else { return false }
        let changed: Bool
        switch character {
        case "=", "+": changed = withAnimation(.smooth(duration: 0.2)) { model.stepSize(1) }
        case "-": changed = withAnimation(.smooth(duration: 0.2)) { model.stepSize(-1) }
        case "]": changed = withAnimation { model.stepGlass(1) }
        case "[": changed = withAnimation { model.stepGlass(-1) }
        default: return false
        }
        if !changed && !event.isARepeat { NSSound.beep() }
        return true
    }
}

final class ActionMenuItem: NSMenuItem {
    private var run: () -> Void = {}

    convenience init(_ title: String, run: @escaping () -> Void) {
        self.init(title: title, action: #selector(fire), keyEquivalent: "")
        self.run = run
        target = self
    }

    @objc private func fire() { run() }
}
