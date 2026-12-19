import AppKit
import Carbon.HIToolbox
import SwiftUI

/// A key with its modifiers, as the user pressed it.
struct Shortcut: Codable, Hashable {
    var keyCode: UInt16
    /// NSEvent.ModifierFlags, only the four that count.
    var modifiers: UInt
    /// The key's name when it was recorded, from the keyboard layout in use then.
    var key: String

    static let counted: NSEvent.ModifierFlags = [.control, .option, .shift, .command]

    init(_ keyCode: Int, _ key: String, _ flags: NSEvent.ModifierFlags = []) {
        self.keyCode = UInt16(keyCode)
        self.modifiers = flags.intersection(Self.counted).rawValue
        self.key = key
    }

    init?(event: NSEvent) {
        guard let key = Self.name(of: event) else { return nil }
        self.init(Int(event.keyCode), key, event.modifierFlags)
    }

    var flags: NSEvent.ModifierFlags { NSEvent.ModifierFlags(rawValue: modifiers) }

    // The same physical key and modifiers, whatever it was called when recorded: on some
    // keyboard layouts the key named M in the defaults types something else.
    static func == (a: Shortcut, b: Shortcut) -> Bool { a.keyCode == b.keyCode && a.modifiers == b.modifiers }
    func hash(into hasher: inout Hasher) {
        hasher.combine(keyCode)
        hasher.combine(modifiers)
    }

    /// True if it has ⌃, ⌥ or ⌘: needed to work everywhere, or while typing.
    var isCombination: Bool { !flags.isDisjoint(with: [.control, .option, .command]) }

    var title: String {
        var s = ""
        if flags.contains(.control) { s += "⌃" }
        if flags.contains(.option) { s += "⌥" }
        if flags.contains(.shift) { s += "⇧" }
        if flags.contains(.command) { s += "⌘" }
        return s + (Self.named[Int(keyCode)] ?? Self.layoutName(keyCode) ?? key)
    }

    /// The held modifiers alone, shown while recording.
    static func symbols(_ flags: NSEvent.ModifierFlags) -> String {
        var s = ""
        if flags.contains(.control) { s += "⌃" }
        if flags.contains(.option) { s += "⌥" }
        if flags.contains(.shift) { s += "⇧" }
        if flags.contains(.command) { s += "⌘" }
        return s
    }

    /// What the key types in the keyboard layout in use now, without modifiers.
    private static func layoutName(_ keyCode: UInt16) -> String? {
        guard let source = TISCopyCurrentKeyboardLayoutInputSource()?.takeRetainedValue(),
              let pointer = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData) else { return nil }
        let data = Unmanaged<CFData>.fromOpaque(pointer).takeUnretainedValue() as Data
        var dead: UInt32 = 0
        var chars = [UniChar](repeating: 0, count: 4)
        var length = 0
        let status = data.withUnsafeBytes { bytes -> OSStatus in
            guard let layout = bytes.baseAddress?.assumingMemoryBound(to: UCKeyboardLayout.self) else { return -1 }
            return UCKeyTranslate(layout, keyCode, UInt16(kUCKeyActionDisplay), 0, UInt32(LMGetKbdType()),
                                  OptionBits(kUCKeyTranslateNoDeadKeysBit), &dead, chars.count, &length, &chars)
        }
        guard status == noErr, length > 0 else { return nil }
        let name = String(utf16CodeUnits: chars, count: length).trimmingCharacters(in: .whitespacesAndNewlines)
        return name.isEmpty ? nil : name.uppercased()
    }

    func matches(_ event: NSEvent) -> Bool {
        event.keyCode == keyCode && event.modifierFlags.intersection(Self.counted) == flags
    }

    var carbonModifiers: Int {
        var m = 0
        if flags.contains(.control) { m |= controlKey }
        if flags.contains(.option) { m |= optionKey }
        if flags.contains(.shift) { m |= shiftKey }
        if flags.contains(.command) { m |= cmdKey }
        return m
    }

    static let named: [Int: String] = [
        kVK_Return: "↩", kVK_ANSI_KeypadEnter: "⌤", kVK_Escape: "Esc", kVK_Delete: "⌫",
        kVK_ForwardDelete: "⌦", kVK_Space: "Space", kVK_Tab: "⇥",
        kVK_LeftArrow: "←", kVK_RightArrow: "→", kVK_DownArrow: "↓", kVK_UpArrow: "↑",
        kVK_Home: "↖", kVK_End: "↘", kVK_PageUp: "⇞", kVK_PageDown: "⇟",
        kVK_F1: "F1", kVK_F2: "F2", kVK_F3: "F3", kVK_F4: "F4", kVK_F5: "F5", kVK_F6: "F6",
        kVK_F7: "F7", kVK_F8: "F8", kVK_F9: "F9", kVK_F10: "F10", kVK_F11: "F11", kVK_F12: "F12",
    ]

    private static func name(of event: NSEvent) -> String? {
        if let name = named[Int(event.keyCode)] { return name }
        guard let chars = event.characters(byApplyingModifiers: []),
              let first = chars.first, !first.isWhitespace, !first.isNewline else { return nil }
        return String(first).uppercased()
    }
}

/// What a shortcut can do while the remote is open.
enum RemoteAction: String, CaseIterable, Identifiable, Codable {
    case up, down, left, right, select, back, home, playPause, mute, volumeUp, volumeDown, power, typing, apps

    var id: String { rawValue }

    var title: String {
        switch self {
        case .up: return "Up"
        case .down: return "Down"
        case .left: return "Left"
        case .right: return "Right"
        case .select: return "Select"
        case .back: return "Back"
        case .home: return "Home"
        case .playPause: return "Play/Pause"
        case .mute: return "Mute"
        case .volumeUp: return "Volume up"
        case .volumeDown: return "Volume down"
        case .power: return "Power"
        case .typing: return "Typing area"
        case .apps: return "App drawer"
        }
    }

    /// Nil for the typing area and the app drawer, which are the remote's own.
    var key: RemoteKey? {
        switch self {
        case .up: return .up
        case .down: return .down
        case .left: return .left
        case .right: return .right
        case .select: return .select
        case .back: return .back
        case .home: return .home
        case .playPause: return .playPause
        case .mute: return .mute
        case .volumeUp: return .volumeUp
        case .volumeDown: return .volumeDown
        case .power: return .power
        case .typing, .apps: return nil
        }
    }

    var defaults: [Shortcut] {
        switch self {
        case .up: return [Shortcut(kVK_UpArrow, "↑")]
        case .down: return [Shortcut(kVK_DownArrow, "↓")]
        case .left: return [Shortcut(kVK_LeftArrow, "←")]
        case .right: return [Shortcut(kVK_RightArrow, "→")]
        case .select: return [Shortcut(kVK_Return, "↩"), Shortcut(kVK_ANSI_KeypadEnter, "⌤")]
        case .back: return [Shortcut(kVK_Delete, "⌫")]
        case .home: return [Shortcut(kVK_ANSI_H, "H")]
        case .playPause: return [Shortcut(kVK_Space, "Space")]
        case .mute: return [Shortcut(kVK_ANSI_M, "M")]
        case .volumeUp: return [Shortcut(kVK_UpArrow, "↑", .command), Shortcut(kVK_ANSI_Equal, "=")]
        case .volumeDown: return [Shortcut(kVK_DownArrow, "↓", .command), Shortcut(kVK_ANSI_Minus, "-")]
        case .power: return []
        case .typing: return [Shortcut(kVK_ANSI_K, "K", .command)]
        case .apps: return [Shortcut(kVK_ANSI_A, "A")]
        }
    }
}

/// The shortcut that opens the remote from any app.
enum OpenShortcut {
    static let standard = Shortcut(kVK_ANSI_R, "R", [.control, .option, .command])

    /// Nil means off. Carries over the choice saved by versions before 1.0.
    static func load() -> Shortcut? {
        let d = UserDefaults.standard
        if let data = d.data(forKey: "openShortcut"),
           let saved = try? JSONDecoder().decode(Shortcut?.self, from: data) {
            return saved
        }
        switch d.string(forKey: "hotKey") {
        case "controlOptionR": return Shortcut(kVK_ANSI_R, "R", [.control, .option])
        case "controlOptionSpace": return Shortcut(kVK_Space, "Space", [.control, .option])
        case "off": return nil
        default: return standard
        }
    }

    static func save(_ shortcut: Shortcut?) {
        UserDefaults.standard.set(try? JSONEncoder().encode(shortcut), forKey: "openShortcut")
    }
}

/// Click, then press keys: the next key pressed becomes the shortcut.
struct ShortcutRecorder: View {
    let shortcuts: [Shortcut]
    /// Shortcuts that work in every app need ⌃, ⌥ or ⌘, so they don't take over typing.
    var needsCombination = false
    /// False refuses the shortcut, which keeps the recorder listening.
    let record: (Shortcut?) -> Bool
    @ObservedObject var model: RemoteModel

    @State private var monitor: Any?
    /// Modifiers held while recording, shown as they are pressed.
    @State private var held: NSEvent.ModifierFlags = []

    private var recording: Bool { monitor != nil }

    var body: some View {
        HStack(spacing: 4) {
            Button(action: { recording ? stop() : start() }) {
                Text(recording ? (held.isEmpty ? "Press keys…" : Shortcut.symbols(held) + "…") : shortcuts.isEmpty ? "None" : shortcuts.map(\.title).joined(separator: " or "))
                    .monospacedDigit()
                    .foregroundStyle(recording || shortcuts.isEmpty ? .secondary : .primary)
                    .frame(minWidth: 96)
            }
            .accessibilityHint(recording ? "Press the new shortcut, or click to cancel" : "Click to record a new shortcut")
            if !shortcuts.isEmpty && !recording {
                Button(action: { _ = record(nil) }) {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                }
                .buttonStyle(.borderless)
                .help("Remove shortcut")
                .accessibilityLabel("Remove shortcut")
            }
        }
        .onDisappear(perform: stop)
    }

    private func start() {
        // Only one recorder at a time.
        model.recordingShortcut?()
        model.recordingShortcut = stop
        // Otherwise pressing the shortcut that opens the remote would close it.
        HotKey.shared.register(nil)
        held = []
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .flagsChanged]) { event in
            if event.type == .flagsChanged {
                let flags = event.modifierFlags.intersection(Shortcut.counted)
                MainActor.assumeIsolated { held = flags }
                return event
            }
            let shortcut = Shortcut(event: event)
            MainActor.assumeIsolated { take(shortcut) }
            return nil
        }
    }

    private func take(_ shortcut: Shortcut?) {
        // Esc stops recording, as in the system's own shortcut fields; it always closes
        // the remote or Settings, so it can't be a remote key.
        if let shortcut, shortcut.keyCode == UInt16(kVK_Escape), !shortcut.isCombination {
            stop()
            return
        }
        guard let shortcut, !needsCombination || shortcut.isCombination else {
            NSSound.beep()
            return
        }
        guard record(shortcut) else {
            NSSound.beep()
            return
        }
        stop()
    }

    private func stop() {
        guard let monitor else { return }
        NSEvent.removeMonitor(monitor)
        self.monitor = nil
        held = []
        model.recordingShortcut = nil
        model.registerHotKey()
    }
}
