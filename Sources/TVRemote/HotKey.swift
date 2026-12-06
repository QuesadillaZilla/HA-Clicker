import Carbon.HIToolbox

enum HotKeyChoice: String, CaseIterable, Identifiable {
    case controlOptionCommandR, controlOptionR, controlOptionSpace, off

    var id: String { rawValue }

    var title: String {
        switch self {
        case .controlOptionCommandR: return "⌃⌥⌘R"
        case .controlOptionR: return "⌃⌥R"
        case .controlOptionSpace: return "⌃⌥Space"
        case .off: return "Off"
        }
    }

    var combination: (key: Int, modifiers: Int)? {
        switch self {
        case .controlOptionCommandR: return (kVK_ANSI_R, controlKey | optionKey | cmdKey)
        case .controlOptionR: return (kVK_ANSI_R, controlKey | optionKey)
        case .controlOptionSpace: return (kVK_Space, controlKey | optionKey)
        case .off: return nil
        }
    }
}

/// System-wide hotkey through Carbon, which needs no Accessibility permission.
@MainActor
final class HotKey {
    static let shared = HotKey()
    var action: (() -> Void)?

    private var reference: EventHotKeyRef?
    private var handlerInstalled = false

    /// Returns false if the shortcut could not be registered.
    func register(_ choice: HotKeyChoice) -> Bool {
        if let reference { UnregisterEventHotKey(reference) }
        reference = nil
        guard let combination = choice.combination else { return true }
        installHandler()
        let id = EventHotKeyID(signature: OSType(0x5456_524D), id: 1)
        return RegisterEventHotKey(UInt32(combination.key), UInt32(combination.modifiers), id,
                                   GetApplicationEventTarget(), 0, &reference) == noErr
    }

    private func installHandler() {
        guard !handlerInstalled else { return }
        handlerInstalled = true
        var type = EventTypeSpec(eventClass: OSType(kEventClassKeyboard),
                                 eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, _, _ in
            MainActor.assumeIsolated { HotKey.shared.action?() }
            return noErr
        }, 1, &type, nil, nil)
    }
}
