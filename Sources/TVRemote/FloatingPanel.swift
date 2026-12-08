import AppKit
import Combine

/// The Glass panel style: a borderless, transparent window below the menu bar icon.
/// It draws nothing itself; the remote inside is one panel of real Liquid Glass
/// (`glassPanel`) over whatever is behind the window, so it refracts it.
@MainActor
final class FloatingPanel: NSPanel {
    /// How long the window takes to fade in and out. The window server composites the
    /// fade, so the glass and its edge warp stay smooth throughout.
    static let fadeIn: Double = 0.25
    static let fadeOut: Double = 0.2
    /// Called as the window starts to close.
    var willHide: () -> Void = {}
    /// Called once the window has closed, by a click elsewhere or by `hide`.
    var onClose: () -> Void = {}
    private(set) var isOpen = false
    /// When the panel last closed because another window or app took focus. A click on
    /// the menu bar icon does that before it toggles, and must not reopen the remote.
    private(set) var lastAutoClose = Date.distantPast
    private var sizeWatcher: AnyCancellable?
    private weak var anchor: NSStatusBarButton?
    private var placing = false
    /// The glass sits this far inside the window (`GlassPanel`'s padding, room for its
    /// shadow).
    private let glassInset: CGFloat = 12
    /// How far the glass hangs below the menu bar: level with the top of Control Center's
    /// modules (measured at 12.5 pt on macOS 26), the user's call.
    private let menuBarGap: CGFloat = 12.5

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
        // The hosting view also resizes the window itself, keeping its left edge, when
        // its content grows; re-centre under the icon and keep it on screen.
        NotificationCenter.default.addObserver(forName: NSWindow.didResizeNotification,
                                               object: self, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, !self.placing else { return }
                self.place(size: self.frame.size)
            }
        }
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

    /// Shows the window: at once while its glass materializes, or fading in
    /// (`PanelAppear`).
    func show(below button: NSStatusBarButton) {
        anchor = button
        place(size: contentView?.fittingSize ?? frame.size)
        isOpen = true
        transition += 1
        ignoresMouseEvents = false
        guard PanelAppear.current == .fade else {
            alphaValue = 1
            orderFrontRegardless()
            return
        }
        // From where it is if it was still fading out.
        if !isVisible { alphaValue = 0 }
        orderFrontRegardless()
        fade(to: 1, duration: Self.fadeIn)
    }

    private func fade(to alpha: CGFloat, duration: Double, then done: (() -> Void)? = nil) {
        NSAnimationContext.runAnimationGroup { context in
            context.duration = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? 0.1 : duration
            context.timingFunction = CAMediaTimingFunction(name: alpha > 0 ? .easeOut : .easeIn)
            animator().alphaValue = alpha
        } completionHandler: { done?() }
    }

    /// Lets the glass go (`willHide` starts it), then hides the window and calls `onClose`.
    func hide() {
        guard isOpen else { return }
        isOpen = false
        transition += 1
        let closing = transition
        // Clicks during the glass's way out would still press keys.
        ignoresMouseEvents = true
        willHide()
        let finish = { [weak self] in
            // Only this closing: not if it was opened, or opened and closed, meanwhile.
            guard let self, self.transition == closing else { return }
            self.orderOut(nil)
            self.onClose()
        }
        guard PanelAppear.current == .fade else {
            DispatchQueue.main.asyncAfter(deadline: .now() + PanelAppear.outDuration) { finish() }
            return
        }
        fade(to: 0, duration: Self.fadeOut) { finish() }
    }

    /// Counts showings and hidings, so a closing finishes only if nothing came after it.
    private var transition = 0

    // Like a transient popover: clicking anywhere else closes it. Menus the remote
    // opens (the TV menu, Settings pickers) don't take key, so they don't close it, and
    // neither does Settings' popover beside it, another of the app's windows.
    override func resignKey() {
        super.resignKey()
        DispatchQueue.main.async { [weak self] in
            guard let self, self.isOpen, !self.isKeyWindow, NSApp.keyWindow == nil else { return }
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
        // The visible frame starts at the menu bar's bottom edge, which on a Mac with a
        // notch is lower than the status button's own bounds.
        let top = visible.maxY - menuBarGap + glassInset
        var midX = frame.midX
        if let button = anchor, let window = button.window {
            midX = window.convertToScreen(button.convert(button.bounds, to: nil)).midX
        }
        var x = midX - size.width / 2
        x = min(max(x, visible.minX + 8), visible.maxX - size.width - 8)
        let target = NSRect(x: x.rounded(), y: (top - size.height).rounded(),
                            width: size.width, height: size.height)
        guard target != frame else { return }
        placing = true
        setFrame(target, display: true)
        placing = false
    }
}
