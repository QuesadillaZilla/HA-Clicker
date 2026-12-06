import Combine
import SwiftUI

/// The popover's contents: the remote, or Settings with a live preview of the remote
/// beside it while the look is being adjusted.
struct RootView: View {
    @ObservedObject var model: RemoteModel

    var body: some View {
        let floating = model.style == .floating
        HStack(alignment: .top, spacing: 12) {
                if model.showingSettings && model.previewing {
                    RemoteContent(model: model, preview: true)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
                if model.showingSettings {
                    PanelChrome(model: model, scale: 1) { SettingsView(model: model) }
                        .glassPanel(floating, cornerRadius: 26, panel: model.panel)
                } else {
                    RemoteContent(model: model)
                }
        }
        .fixedSize()
    }
}

/// The remote at its chosen size.
struct RemoteContent: View {
    @ObservedObject var model: RemoteModel
    /// A display-only copy of the remote.
    var preview = false

    var body: some View {
        PanelChrome(model: model, scale: model.scale) {
            RemoteView(model: model, preview: preview)
                .padding(14)
                .frame(width: Theme.width)
                .fixedSize()
        }
        // Concentric with the 48 pt controls inside the 14 pt margin.
        .glassPanel(model.style == .floating, cornerRadius: (38 * model.scale).rounded(),
                    panel: model.panel)
    }
}

extension View {
    /// In the Glass panel style, one piece of real Liquid Glass behind this whole
    /// surface, floating over the desktop, with room around it for its shadow. The
    /// controls on it stay vibrant fills, since glass can't sit on glass.
    @ViewBuilder
    func glassPanel(_ on: Bool, cornerRadius: CGFloat,
                    panel: CurrentValueSubject<Bool, Never>) -> some View {
        if on {
            modifier(GlassPanel(cornerRadius: cornerRadius, panel: panel))
        } else {
            self
        }
    }
}

/// The glass panel, which materializes as the window opens and dissolves as it
/// closes, the way system glass appears, instead of the window fading.
struct GlassPanel: ViewModifier {
    let cornerRadius: CGFloat
    let panel: CurrentValueSubject<Bool, Never>
    @State private var shown: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(cornerRadius: CGFloat, panel: CurrentValueSubject<Bool, Never>) {
        self.cornerRadius = cornerRadius
        self.panel = panel
        // Settings appearing while open starts out shown, without animating.
        _shown = State(initialValue: panel.value)
    }

    func body(content: Content) -> some View {
        content
            .opacity(shown ? 1 : 0)
            .glassEffect(shown ? .regular : .identity, in: .rect(cornerRadius: cornerRadius))
            .padding(12)
            .onReceive(panel) { open in
                guard open != shown else { return }
                withAnimation(reduceMotion ? .easeOut(duration: 0.15)
                              : open ? .smooth(duration: FloatingPanel.materializeIn)
                              : .smooth(duration: FloatingPanel.materializeOut)) {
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
        let theme = Theme(contrast: contrast == .increased,
                          fill: model.controlFill, okLabel: model.showOKLabel)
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

    var body: some View {
        RevealLayout(progress: progress) {
            VStack(spacing: 0) {
                if mounted { content }
            }
        }
        .mask(Rectangle().padding(-14))
        .opacity(progress)
        .onChange(of: open, initial: true) {
            if open {
                mounted = true
                withAnimation(animation) { progress = 1 }
            } else {
                withAnimation(animation) {
                    progress = 0
                } completion: {
                    if !open { mounted = false }
                }
            }
        }
    }
}

/// Takes the scaled size of its content, which `scaleEffect` alone does not.
private struct ScaledLayout: Layout {
    let scale: Double

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let size = subviews.first?.sizeThatFits(.unspecified) ?? .zero
        return CGSize(width: (size.width * scale).rounded(), height: (size.height * scale).rounded())
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: CGPoint(x: bounds.midX, y: bounds.midY), anchor: .center,
                              proposal: .unspecified)
    }
}

struct RemoteView: View {
    @ObservedObject var model: RemoteModel
    var preview = false
    @Environment(\.theme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var sent: String?
    @State private var keyMonitor: Any?
    @State private var litKey: RemoteKey?
    @State private var unlight: Task<Void, Never>?
    @State private var pressedArrow: RemoteKey?
    @State private var unpress: Task<Void, Never>?
    @StateObject private var pointer = GlassPointer()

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
            }
        }
        .environment(\.litKey, litKey)
        // The preview copy beside Settings never has the pointer over it.
        .tracksGlassPointer(model.lightEffects && !preview ? pointer : nil)
        .onDisappear(perform: stopKeyboard)
        // Only while the popover is open: the view stays alive while it is closed, and
        // keys typed then must not reach the TV.
        .onReceive(model.panel) { open in
            if open && !preview { startKeyboard() } else { stopKeyboard() }
        }
        .onChange(of: model.settings.current.id) { closeSheet() }
        .task(id: sent) {
            guard sent != nil else { return }
            try? await Task.sleep(for: .milliseconds(1600))
            if !Task.isCancelled { sent = nil }
        }
        .task(id: model.error) {
            guard model.error != nil, !preview else { return }
            try? await Task.sleep(for: .seconds(4))
            if !Task.isCancelled { model.error = nil }
        }
    }

    /// The preview never shows the typing area.
    private var typing: Bool { model.typing && !preview }

    /// No bounce: the window's height follows this frame by frame.
    private var expandAnimation: Animation { .spring(duration: reduceMotion ? 0.01 : 0.34, bounce: 0) }

    private func setTyping(_ open: Bool) {
        withAnimation(expandAnimation) { model.typing = open }
    }

    // MARK: Row 1

    private var topRow: some View {
        HStack(spacing: 8) {
            deviceButton
            HoldButton(model: model, key: .power, label: "Power") {
                symbol("power", 20)
                    .foregroundStyle(theme.destructive)
                    .frame(width: 48, height: 48)
                    .controlSurface(Circle())
                    .contentShape(Circle())
            }
        }
    }

    private var deviceButton: some View {
        let tv = model.settings.current
        let subtitle = model.unreachable ? "Not responding" : tv.displaySubtitle
        return Button(action: showDeviceMenu) {
            HStack(spacing: 10) {
                symbol("tv", 16)
                    .frame(width: 36, height: 36)
                    // Same fill as the OK button.
                    .controlSurface(Circle(), fill: theme.okFill)
                VStack(alignment: .leading, spacing: 1) {
                    // On its own, the name is larger and centred in the button.
                    Text(tv.name).font(.system(size: subtitle.isEmpty ? 16 : 13, weight: .semibold))
                    if !subtitle.isEmpty {
                        Text(subtitle)
                            .font(.system(size: 11))
                            .foregroundStyle(theme.secondary)
                    }
                }
                .lineLimit(1)
                Spacer(minLength: 0)
                symbol("chevron.down", 11).foregroundStyle(theme.secondary)
            }
            .padding(.leading, 6)
            .padding(.trailing, 12)
            .frame(maxWidth: .infinity, minHeight: 48)
            .controlSurface(Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(GlassButtonStyle())
        .accessibilityLabel("Device: \(tv.name), \(subtitle)")
    }

    private func showDeviceMenu() {
        let menu = NSMenu()
        for tv in model.settings.tvs {
            let item = ActionMenuItem(tv.name) { model.select(tv.id) }
            item.state = tv.id == model.settings.current.id ? .on : .off
            menu.addItem(item)
        }
        menu.addItem(.separator())
        menu.addItem(ActionMenuItem("Add TV…") { model.addTV() })
        menu.addItem(ActionMenuItem("Settings…") { model.showingSettings = true })
        menu.addItem(.separator())
        menu.addItem(ActionMenuItem("Quit TV Remote") { NSApp.terminate(nil) })
        menu.popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil)
    }

    /// Covers row 1: the typing confirmation, or an error.
    @ViewBuilder
    private var banner: some View {
        if let message = model.error ?? sent.map({ "Sent “\($0)”" }) {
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

    private var wheel: some View {
        ZStack {
            arrow("chevron.up", "Up", .up).offset(y: -82)
            arrow("chevron.down", "Down", .down).offset(y: 82)
            arrow("chevron.left", "Left", .left).offset(x: -82)
            arrow("chevron.right", "Right", .right).offset(x: 82)
            HoldButton(model: model, key: .select, label: "Select") {
                Text("OK")
                    .font(.system(size: 16, weight: .semibold))
                    .opacity(theme.okLabel ? 1 : 0)
                    .frame(width: 88, height: 88)
                    // Sits on the wheel, so it is never a second glass shape.
                    .controlSurface(Circle(), fill: theme.okFill)
                    .contentShape(Circle())
            }
        }
        .frame(width: 224, height: 224)
        .controlSurface(Circle())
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

    private func light(_ key: RemoteKey) {
        unlight?.cancel()
        litKey = key
        unlight = Task {
            try? await Task.sleep(for: .milliseconds(150))
            if !Task.isCancelled { litKey = nil }
        }
    }

    private func arrow(_ name: String, _ label: String, _ key: RemoteKey) -> some View {
        // A pressed arrow shows its spot on the wheel, the way a segmented control
        // shows the pressed segment; the wheel itself stays still.
        let pressed = pressedArrow == key || litKey == key
        return HoldButton(model: model, key: key, label: label,
                          onPressChange: { press(arrow: key, $0) }) {
            symbol(name, 17)
                .foregroundStyle(pressed ? AnyShapeStyle(theme.text) : AnyShapeStyle(theme.arrow))
                .frame(width: 48, height: 48)
                .background(Circle().fill(.quaternary).opacity(pressed ? 1 : 0))
                .contentShape(Circle())
        }
    }

    private var transport: some View {
        HStack(spacing: 10) {
            capsule("Back", .back) { symbol("arrow.uturn.backward", 18) }
            capsule("Home", .home) { HouseIcon() }
            capsule("Play or pause", .playPause) { symbol("playpause", 18) }
        }
    }

    private func capsule(_ label: String, _ key: RemoteKey,
                         @ViewBuilder icon: () -> some View) -> some View {
        let icon = icon()
        return HoldButton(model: model, key: key, label: label) {
            icon
                .frame(maxWidth: .infinity, minHeight: 52, maxHeight: 52)
                .controlSurface(Capsule())
                .contentShape(Capsule())
        }
    }

    private var bottomRow: some View {
        HStack(spacing: 0) {
            Button { setTyping(!typing) } label: {
                // The keyboard becomes the arrow that collapses it, with the system's
                // own symbol replacement.
                symbol(typing ? "chevron.up" : "keyboard", typing ? 17 : 16)
                    .contentTransition(reduceMotion ? .identity : .symbolEffect(.replace.downUp))
                    .frame(width: 48, height: 48)
                    .controlSurface(Circle())
                    .contentShape(Circle())
            }
            .buttonStyle(GlassButtonStyle())
            .accessibilityLabel(typing ? "Close keyboard" : "Keyboard")
            .help(typing ? "Close keyboard (Esc)" : "Keyboard (⌘K)")
            Spacer()
            HStack(spacing: 0) {
                volume("speaker.minus", "Volume down", .volumeDown)
                theme.hairline.frame(width: 1, height: 24)
                volume("speaker.plus", "Volume up", .volumeUp)
            }
            .controlSurface(Capsule())
            Spacer()
            HoldButton(model: model, key: .mute, label: "Mute") {
                symbol("speaker.slash", 17)
                    .frame(width: 48, height: 48)
                    .controlSurface(Circle())
                    .contentShape(Circle())
            }
        }
    }

    private func volume(_ name: String, _ label: String, _ key: RemoteKey) -> some View {
        HoldButton(model: model, key: key, label: label) {
            symbol(name, 17)
                .frame(width: 64, height: 48)
                // Its half of the shared capsule lights up.
                .background(PressHighlight(shape: UnevenRoundedRectangle(
                    topLeadingRadius: key == .volumeDown ? 24 : 0,
                    bottomLeadingRadius: key == .volumeDown ? 24 : 0,
                    bottomTrailingRadius: key == .volumeUp ? 24 : 0,
                    topTrailingRadius: key == .volumeUp ? 24 : 0)))
                .contentShape(Rectangle())
        }
    }

    private func symbol(_ name: String, _ size: CGFloat) -> some View {
        Image(systemName: name).font(.system(size: size))
    }

    // MARK: Sheet and keyboard

    private func closeSheet() {
        setTyping(false)
    }

    private func confirm(_ text: String) {
        closeSheet()
        if !text.isEmpty { sent = text }
    }

    private func startKeyboard() {
        stopKeyboard()
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            MainActor.assumeIsolated { handle(event) } ? nil : event
        }
    }

    private func stopKeyboard() {
        if let keyMonitor { NSEvent.removeMonitor(keyMonitor) }
        keyMonitor = nil
    }

    /// Returns true if the event was used.
    private func handle(_ event: NSEvent) -> Bool {
        let flags = event.modifierFlags.intersection([.command, .control, .option])
        var key: RemoteKey?
        if flags == .command {
            switch event.keyCode {
            case 40: setTyping(!typing); return true         // ⌘K
            case 126: key = .volumeUp                        // ⌘↑
            case 125: key = .volumeDown                      // ⌘↓
            default: return false
            }
        } else if !flags.isEmpty {
            return false
        } else if typing {
            // While typing, keys belong to the text field; Esc closes the sheet.
            guard event.keyCode == 53 else { return false }
            closeSheet()
            return true
        } else {
            // A control focused through Full Keyboard Access handles Space and Return itself.
            if NSApp.isFullKeyboardAccessEnabled && [36, 49, 76].contains(event.keyCode) { return false }
            switch event.keyCode {
            case 126: key = .up
            case 125: key = .down
            case 123: key = .left
            case 124: key = .right
            case 36, 76: key = .select          // Return, keypad Enter
            case 53, 51: key = .back            // Esc, Delete
            case 49: key = .playPause           // Space
            case 4: key = .home                 // H
            case 46: key = .mute                // M
            case 27: key = .volumeDown          // -
            case 24: key = .volumeUp            // =
            default: return false
            }
        }
        guard let key else { return false }
        light(key)
        // Key repeat only for arrows and volume, and never faster than the TV replies.
        if !event.isARepeat || (key.hold == .repeats && !model.isBusy) { model.press(key) }
        return true
    }
}

private final class ActionMenuItem: NSMenuItem {
    private var run: () -> Void = {}

    convenience init(_ title: String, run: @escaping () -> Void) {
        self.init(title: title, action: #selector(fire), keyEquivalent: "")
        self.run = run
        target = self
    }

    @objc private func fire() { run() }
}
