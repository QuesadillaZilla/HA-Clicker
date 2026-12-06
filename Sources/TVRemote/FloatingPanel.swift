import AppKit
import Combine

/// The Glass panel style: a borderless, transparent window below the menu bar icon.
/// It draws nothing itself; the remote inside is one panel of real Liquid Glass
/// (`glassPanel`) over whatever is behind the window, so it refracts it.
@MainActor
final class FloatingPanel: NSPanel {
    /// How long the glass takes to materialize and to dissolve (see `GlassPanel`).
    static let materializeIn: Double = 0.35
    static let materializeOut: Double = 0.22
    /// Called as the window starts to close, so the glass can dissolve.
    var willHide: () -> Void = {}
    /// Called once the window has closed, by a click elsewhere or by `hide`.
    var onClose: () -> Void = {}
    private(set) var isOpen = false
    /// When the panel last closed because another window or app took focus. A click on
    /// the menu bar icon does that before it toggles, and must not reopen the remote.
    private(set) var lastAutoClose = Date.distantPast
    private var sizeWatcher: AnyCancellable?
    private weak var anchor: NSStatusBarButton?
    /// Gap between the menu bar and the remote.
    private let drop: CGFloat = 6

    init() {
        super.init(contentRect: NSRect(x: 0, y: 0, width: 10, height: 10),
                   styleMask: [.borderless], backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        // The glass panel casts its own shadow; a window shadow would outline the
        // transparent margin around it.
        hasShadow = false
        level = .popUpMenu
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
        isReleasedWhenClosed = false
        hidesOnDeactivate = false
        animationBehavior = .none
    }

    // Borderless windows can't become key unless they say so; the remote needs keys.
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    /// Shows `view`, sized and placed from its controller's preferred size, which it
    /// then follows (the typing area and Settings change it).
    func attach(_ controller: NSViewController) {
        contentViewController = nil
        contentView = controller.view
        sizeWatcher = controller.publisher(for: \.preferredContentSize)
            .removeDuplicates()
            .sink { [weak self] size in
                MainActor.assumeIsolated { self?.place(size: size) }
            }
        place(size: controller.preferredContentSize)
    }

    func detach() {
        sizeWatcher = nil
        contentView = nil
    }

    /// Shows the window at once; the glass inside materializes (see `GlassPanel`).
    func show(below button: NSStatusBarButton) {
        anchor = button
        place(size: contentView?.fittingSize ?? frame.size)
        isOpen = true
        orderFrontRegardless()
    }

    /// Lets the glass dissolve, then hides the window and calls `onClose`.
    func hide() {
        guard isOpen else { return }
        isOpen = false
        willHide()
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.materializeOut) { [weak self] in
            guard let self, !self.isOpen else { return }
            self.orderOut(nil)
            self.onClose()
        }
    }

    // Like a transient popover: clicking anywhere else closes it. Menus the remote
    // opens (the TV menu, Settings pickers) don't take key, so they don't close it.
    override func resignKey() {
        super.resignKey()
        DispatchQueue.main.async { [weak self] in
            guard let self, self.isOpen, !self.isKeyWindow else { return }
            self.lastAutoClose = Date()
            self.hide()
        }
    }

    /// Top edge under the menu bar icon, centred on it, kept on screen; grows downward.
    private func place(size: CGSize) {
        guard size.width > 0, size.height > 0 else { return }
        let size = CGSize(width: size.width.rounded(), height: size.height.rounded())
        let screen = anchor?.window?.screen ?? NSScreen.main
        let visible = screen?.visibleFrame ?? .zero
        var top = visible.maxY - drop
        var midX = frame.midX
        if let button = anchor, let window = button.window {
            let rect = window.convertToScreen(button.convert(button.bounds, to: nil))
            top = rect.minY - drop
            midX = rect.midX
        }
        var x = midX - size.width / 2
        x = min(max(x, visible.minX + 8), visible.maxX - size.width - 8)
        setFrame(NSRect(x: x.rounded(), y: (top - size.height).rounded(),
                        width: size.width, height: size.height), display: true)
    }
}
