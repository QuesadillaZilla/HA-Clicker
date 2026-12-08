import Carbon.HIToolbox

/// System-wide hotkey through Carbon, which needs no Accessibility permission.
@MainActor
final class HotKey {
    static let shared = HotKey()
    var action: (() -> Void)?

    private var reference: EventHotKeyRef?
    private var handlerInstalled = false

    /// Nil turns it off. Returns false if the shortcut could not be registered.
    @discardableResult
    func register(_ shortcut: Shortcut?) -> Bool {
        if let reference { UnregisterEventHotKey(reference) }
        reference = nil
        guard let shortcut else { return true }
        installHandler()
        let id = EventHotKeyID(signature: OSType(0x5456_524D), id: 1)
        return RegisterEventHotKey(UInt32(shortcut.keyCode), UInt32(shortcut.carbonModifiers), id,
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
