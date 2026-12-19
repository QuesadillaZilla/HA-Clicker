import Combine
import SwiftUI

@main
struct HAClickerApp {
    @MainActor static func main() {
        graphiteAccent()
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        app.run()
    }
}

/// Graphite controls (segmented pickers, switches, the default button, text selection)
/// whatever accent colour the Mac uses, so Settings is as neutral as the remote. Set in
/// the argument domain, so it is never saved.
private func graphiteAccent() {
    let defaults = UserDefaults.standard
    var args = defaults.volatileDomain(forName: UserDefaults.argumentDomain)
    args["AppleAccentColor"] = -1
    args["AppleHighlightColor"] = "0.847059 0.847059 0.862745 Graphite"
    defaults.setVolatileDomain(args, forName: UserDefaults.argumentDomain)
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSPopoverDelegate {
    #if DEBUG
    /// --preview is a passive screenshot mode: a placeholder token (no Keychain), no
    /// network, and it never takes focus, so keys typed in other apps can't reach it.
    /// Testing launch arguments exist only in debug builds (`DEBUG=1 ./build.sh`).
    private let previewMode = CommandLine.arguments.contains("--preview")
    /// --bench measures the real opening, which activates the app; --activate lets a
    /// preview take focus, to test hover and keys.
    private var activates: Bool {
        !previewMode || CommandLine.arguments.contains("--bench") || CommandLine.arguments.contains("--activate")
    }
    #else
    private let previewMode = false
    private let activates = true
    #endif
    private lazy var model: RemoteModel = {
        let model = RemoteModel(settings: previewMode ? .load(token: "preview") : .load())
        model.offline = previewMode
        return model
    }()
    /// The system draws this window: Liquid Glass, its edge, arrow, shadow and the
    /// open/close animation. The remote's own views paint no window background.
    private let popover = NSPopover()
    /// The Glass panel style's window.
    private let floating = FloatingPanel()
    /// Each style's remote, kept in its window between openings. Two of them, so
    /// switching styles cross-fades the windows with the remote staying in place.
    private var popoverHost: NSHostingController<RootView>?
    private var floatingHost: NSHostingController<RootView>?
    private let popoverOpen = CurrentValueSubject<Bool, Never>(false)
    private let floatingOpen = CurrentValueSubject<Bool, Never>(false)
    private var styleWatcher: AnyCancellable?
    private var statusItem: NSStatusItem!
    private var backdropWatchers: [Any] = []
    private var lookWatcher: AnyCancellable?
    private var settingsWatcher: AnyCancellable?
    /// Settings: a popover of its own, attached to the left of the remote, which stays
    /// open, in place and working beside it.
    private let settingsPopover = NSPopover()
    private var settingsHost: NSHostingController<SettingsRoot>?

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        // A template image, so it follows the menu bar rather than the remote's appearance.
        statusItem.button?.image = NSImage(systemSymbolName: "appletvremote.gen4",
                                           accessibilityDescription: "HA-Clicker")
        statusItem.button?.target = self
        statusItem.button?.action = #selector(toggle)
        // A right-click (or Control-click) shows the menu instead of the remote.
        if let button = statusItem.button {
            let mask = button.sendAction(on: .leftMouseUp)
            button.sendAction(on: NSEvent.EventTypeMask(rawValue: UInt64(mask)).union(.rightMouseUp))
        }

        popover.behavior = .transient
        settingsPopover.behavior = .applicationDefined
        settingsPopover.animates = true
        // Clicking another app closes the remote, and Settings with it. (Both popovers stay
        // open while the app is active, since a click in one would otherwise close the other.)
        // Also when another of the app's windows, such as About, was key: then the remote's
        // own window never resigns key, and it would stay open over every app.
        NotificationCenter.default.addObserver(forName: NSApplication.didResignActiveNotification,
                                               object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, self.isOpen else { return }
                self.close()
            }
        }
        // The remote's backing fill (see Transparency) also reaches under the arrow.
        popover.hasFullSizeContent = true
        popover.animates = true
        popover.delegate = self
        installEditMenu()
        applyAppearance(model.appearance)
        model.onAppearanceChange = { [weak self] in self?.applyAppearance($0) }
        model.closeRemote = { [weak self] in self?.close() }
        model.isRemoteWindow = { [weak self] window in
            guard let self else { return false }
            return window === self.floating || window === self.popover.contentViewController?.view.window
        }
        // Published values arrive before they are stored, so the new value is passed on.
        lookWatcher = Publishers.CombineLatest3(model.$glass, model.$transparency, model.$blur)
            .sink { [weak self] glass, transparency, blur in
                let look = RemoteModel.look(glass, transparency: transparency, blur: blur)
                self?.updateBackdrop(look.transparency)
                self?.updateBlur(look.blur)
            }
        // After the change is stored.
        settingsWatcher = model.$showingSettings.removeDuplicates().sink { [weak self] _ in
            DispatchQueue.main.async {
                self?.updateSettingsPopover()
            }
        }
        // Sent as closing starts rather than when it ends: keys stop at once.
        floating.willHide = { [weak self] in self?.floatingOpen.send(false) }
        floating.onClose = { [weak self] in
            self?.probe.mark("didClose")
            self?.didClose()
        }
        // After the change is stored, so the new style is in place.
        styleWatcher = model.$style.dropFirst().removeDuplicates().sink { [weak self] _ in
            DispatchQueue.main.async { self?.switchStyle() }
        }
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification,
            object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.updateBackdrop(); self?.updateBlur() }
        }

        HotKey.shared.action = { [weak self] in self?.toggle() }
        model.registerHotKey()
        DispatchQueue.main.async { [weak self] in
            guard let self, self.popoverHost == nil else { return }
            self.attachContents()
        }
        #if DEBUG
        if CommandLine.arguments.contains("--bench") { bench(round: 0) }
        // For testing and screenshots (with --preview): open the remote at launch.
        if CommandLine.arguments.contains("--open") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
                self?.open()
                // --show typing|apps|settings opens that state too, to check the popover resizes.
                let args = CommandLine.arguments
                guard let i = args.firstIndex(of: "--show"), i + 1 < args.count else { return }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                    guard let self else { return }
                    if args[i + 1] == "typing" { withAnimation { self.model.typing = true } }
                    if args[i + 1] == "apps" { withAnimation { self.model.showingApps = true } }
                    if args[i + 1] == "settings" { self.model.showingSettings = true }
                }
            }
        }
        #endif
    }

    private let probe = FrameProbe()

    #if DEBUG
    /// Testing only (`--bench`): opens and closes the remote a few times, printing the
    /// frames each animation missed.
    private func bench(round: Int) {
        guard round < 6, let button = statusItem.button else {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { NSApp.terminate(nil) }
            return
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [self] in
            probe.start("open \(round)", on: button)
            let t0 = CACurrentMediaTime()
            open()
            let work = (CACurrentMediaTime() - t0) * 1000
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [self] in
                probe.stop(work: work)
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [self] in
                    probe.start("close \(round)", on: button)
                    let t1 = CACurrentMediaTime()
                    close()
                    let work = (CACurrentMediaTime() - t1) * 1000
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [self] in
                        probe.stop(work: work)
                        bench(round: round + 1)
                    }
                }
            }
        }
    }
    #endif

    /// Automatic (nil) follows the system, which switches live.
    private func applyAppearance(_ choice: AppearanceChoice) {
        let appearance = choice.appearanceName.flatMap { NSAppearance(named: $0) }
        popover.appearance = appearance
        settingsPopover.appearance = appearance
        floating.appearance = appearance
    }

    /// Never visible, but Cmd-X/C/V/A only work in text fields if these items exist.
    private func installEditMenu() {
        let edit = NSMenu(title: "Edit")
        edit.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        let item = NSMenuItem()
        item.submenu = edit
        let menu = NSMenu()
        menu.addItem(item)
        NSApp.mainMenu = menu
    }

    /// The popover points at an invisible sliver of window just below the menu bar, not
    /// at the status button: AppKit keeps the arrow inside the menu bar's own window, so
    /// pointing at the button puts the tip in or on the menu bar. The tip sits `arrowGap`
    /// below it, like other menu bar apps' popovers (the user's call).
    private let arrowGap: CGFloat = 3
    private lazy var arrowAnchor: NSWindow = {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1, height: 1),
                              styleMask: .borderless, backing: .buffered, defer: false)
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.ignoresMouseEvents = true
        window.level = .statusBar
        window.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        window.isReleasedWhenClosed = false
        return window
    }()

    /// Places the anchor under the button and returns the view to point the popover at.
    private func anchorView(below button: NSStatusBarButton) -> NSView {
        guard let window = button.window, let screen = window.screen,
              let view = arrowAnchor.contentView else { return button }
        let frame = window.convertToScreen(button.convert(button.bounds, to: nil))
        // The popover's window starts at the anchor's bottom, and its arrow's tip is drawn
        // 3 pt inside the window (measured on macOS 26).
        let bottom = min(frame.minY, screen.visibleFrame.maxY) - arrowGap + 3
        arrowAnchor.setFrame(NSRect(x: frame.minX, y: bottom, width: frame.width, height: 1), display: false)
        arrowAnchor.orderFront(nil)
        return view
    }

    /// When the popover last closed itself (a click elsewhere, the menu bar icon included).
    private var popoverAutoClose = Date.distantPast

    private var isOpen: Bool { popover.isShown || floating.isOpen }

    @objc private func toggle() {
        if let event = NSApp.currentEvent,
           event.type == .rightMouseUp || event.modifierFlags.contains(.control) {
            showStatusMenu()
            return
        }
        // Clicking the menu bar icon while the floating remote is open takes its focus
        // first, which closes it; that click must not open it again.
        let autoClose = max(floating.lastAutoClose, popoverAutoClose)
        if !isOpen && Date().timeIntervalSince(autoClose) < 0.3 { return }
        isOpen ? close() : open()
    }

    /// The menu bar icon's right-click menu.
    private func showStatusMenu() {
        guard let button = statusItem.button else { return }
        let menu = NSMenu()
        menu.addItem(ActionMenuItem("Settings…") { [weak self] in
            guard let self else { return }
            if !self.isOpen { self.open() }
            self.model.showingSettings = true
        })
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit HA-Clicker", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "")
        // Shown the system's way for a menu bar item, then taken off so a left click
        // still opens the remote.
        statusItem.menu = menu
        button.performClick(nil)
        statusItem.menu = nil
    }

    private func open() {
        guard let button = statusItem.button else { return }
        if popoverHost == nil { attachContents() }
        // Show first, so the animation starts on this frame; activating the app and
        // making the window key don't hold it up.
        show(model.style, below: button)
        model.panel.send(true)
        activateRemote()
        // Until the app can reach Home Assistant, Settings opens beside the remote: the
        // welcome on first run. Shown here, as the remote opens, since `showingSettings`
        // may already be true, and then its watcher doesn't fire.
        if model.settings.client == nil { model.showingSettings = true }
        updateSettingsPopover()
    }

    private func show(_ style: WindowStyle, below button: NSStatusBarButton) {
        switch style {
        case .popover:
            popover.behavior = model.showingSettings ? .applicationDefined : .transient
            popover.animates = true
            let anchor = anchorView(below: button)
            popover.show(relativeTo: anchor.bounds, of: anchor, preferredEdge: .minY)
            // The popover makes a new window and glass each time it opens.
            updatePopoverGlass()
            popoverOpen.send(true)
        case .floating:
            floating.show(below: button)
            floatingOpen.send(true)
            probe.mark("didShow")
        }
    }

    private func activateRemote() {
        guard activates else { return }
        NSApp.activate(ignoringOtherApps: true)
        if model.style == .floating { floating.makeKey() }
        else { popover.contentViewController?.view.window?.makeKey() }
    }

    /// Cross-fades to the chosen style: the old window's glass dissolves as the new one's
    /// appears (the panel's glass hangs where Control Center's modules start, the
    /// popover's below its arrow), and Settings, where the choice was made, stays where it is.
    private func switchStyle() {
        updateBackdrop()
        guard isOpen, let button = statusItem.button else { return }
        let settings = settingsPopover.isShown
        // Re-attached to the new window below, without animating, so it doesn't move.
        if settings { closeSettingsPopover(animated: false, keep: true) }
        switch model.style {
        case .floating:
            popoverOpen.send(false)
            popover.animates = true
            popover.close()
        case .popover:
            floating.hide()
        }
        show(model.style, below: button)
        model.panel.send(true)
        activateRemote()
        if settings { showSettingsPopover(animated: false) }
    }

    /// Builds both remotes and puts each in its window ahead of time. They then stay
    /// there between openings, so opening only shows a view that is already laid out
    /// and drawn, instead of building and rendering a new one during the first frames
    /// of the animation. Each window follows its SwiftUI size as the typing area opens.
    private func attachContents() {
        let popoverHost = makeHost(.popover, open: popoverOpen)
        self.popoverHost = popoverHost
        popover.contentViewController = popoverHost
        popover.contentSize = popoverHost.view.frame.size
        // Resizing the open popover (Size, the typing area) puts its glass back to the
        // regular style, not see-through; `ClearGlassLock` stops that. Should it ever not
        // (the private setter gone), this sets the style back just before Core Animation
        // commits (order 2000000). That alone still flickers during a resize.
        let observer = CFRunLoopObserverCreateWithHandler(nil, CFRunLoopActivity.beforeWaiting.rawValue,
                                                          true, 1_999_999) { [weak self] _, _ in
            MainActor.assumeIsolated {
                // Only a look at one view's style while nothing changed.
                guard let self, self.popover.isShown,
                      let frame = self.popover.contentViewController?.view.window?.contentView?.superview,
                      frame.subviews.contains(where: { ($0 as? NSGlassEffectView)?.style == .regular })
                else { return }
                self.updatePopoverGlass()
            }
        }
        CFRunLoopAddObserver(CFRunLoopGetMain(), observer, .commonModes)
        let floatingHost = makeHost(.floating, open: floatingOpen)
        self.floatingHost = floatingHost
        floating.attach(floatingHost)
        // Follows the popover's appearance, which changes live under Automatic.
        backdropWatchers = [popoverHost.view.observe(\.effectiveAppearance) { [weak self] _, _ in
            MainActor.assumeIsolated { self?.updateBackdrop() }
        }]
        updateBackdrop()
    }

    private func makeHost(_ style: WindowStyle, open: CurrentValueSubject<Bool, Never>) -> NSHostingController<RootView> {
        let host = NSHostingController(rootView: RootView(model: model, style: style, open: open))
        host.sizingOptions = [.preferredContentSize]
        host.view.frame.size = host.sizeThatFits(in: CGSize(width: 2000, height: 2000))
        host.view.layoutSubtreeIfNeeded()
        return host
    }

    /// The popover draws its own Liquid Glass (an `NSGlassEffectView` behind the content
    /// view, made with the window). The remote makes it clear glass in the dark
    /// appearance, in light mode too, as Control Center's modules are: that is what turns
    /// them mid-grey behind white content. Settings has a popover of its own, so this
    /// glass is always the remote's. The panel style sets its glass in SwiftUI (`GlassPanel`).
    private func updatePopoverGlass(reseat: Bool = false) {
        guard let frame = popover.contentViewController?.view.window?.contentView?.superview else { return }
        for case let glass as NSGlassEffectView in frame.subviews {
            glass.style = .clear
            glass.appearance = NSAppearance(named: .darkAqua)
            ClearGlassLock.lock(glass)
            // The popover keeps this glass for every later opening. The first time, it has
            // already drawn as regular glass, and it only takes the new style once it is put
            // in the window again: without this the first opening isn't see-through.
            if reseat, glass !== reseatedGlass, let index = frame.subviews.firstIndex(of: glass),
               index + 1 < frame.subviews.count {
                reseatedGlass = glass
                let above = frame.subviews[index + 1]
                glass.removeFromSuperview()
                frame.addSubview(glass, positioned: .below, relativeTo: above)
            }
            // Blur goes behind the glass. The popover clips the window's views to its
            // shape, arrow included, so nothing around the remote is blurred.
            if let popoverBlur, popoverBlur.superview !== frame
                || frame.subviews.firstIndex(of: popoverBlur)! > frame.subviews.firstIndex(of: glass)! {
                popoverBlur.frame = frame.bounds
                popoverBlur.autoresizingMask = [.width, .height]
                frame.addSubview(popoverBlur, positioned: .below, relativeTo: glass)
            }
        }
    }
    /// Made the first time Blur is above 0: it uses private classes, so a remote with
    /// no blur never touches them.
    private var popoverBlur: BackdropBlurView?
    private weak var reseatedGlass: NSGlassEffectView?

    /// Glass below full transparency, or Solid, lays the window background over the popover's glass. It is
    /// a layer on the hosting view rather than a SwiftUI fill, because the popover
    /// blends SwiftUI content with its glass, so a fill could never become solid. With
    /// `hasFullSizeContent` the view, and so the layer, reaches under the arrow too.
    /// Under Reduce Transparency the system glass is already opaque.
    private func updateBackdrop(_ transparency: Double? = nil) {
        // Only the popover's remote: the glass panel's rounded shape sits inside a
        // transparent margin, which a layer on the whole view would fill.
        guard let view = popoverHost?.view else { return }
        let transparency = transparency ?? model.effectiveTransparency
        let reduce = NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency
        view.wantsLayer = true
        // Resolved in the dark appearance, like the remote's glass and glyphs, or white
        // glyphs would sit on a white fill in light mode.
        let appearance = NSAppearance(named: .darkAqua) ?? view.effectiveAppearance
        appearance.performAsCurrentDrawingAppearance {
            view.layer?.backgroundColor = transparency < 1 && !reduce
                ? NSColor.windowBackgroundColor.withAlphaComponent(1 - transparency).cgColor
                : nil
        }
    }

    /// The popover's blur; the panel's is in SwiftUI (`GlassPanel`).
    private func updateBlur(_ amount: Double? = nil) {
        let reduce = NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency
        let amount = reduce ? 0 : amount ?? model.effectiveBlur
        if popoverBlur == nil && amount > 0 {
            popoverBlur = BackdropBlurView(frame: .zero)
            updatePopoverGlass()
        }
        popoverBlur?.amount = amount
    }

    /// Shows or closes Settings' popover to match `showingSettings` while the remote is open.
    private func updateSettingsPopover() {
        let want = model.showingSettings && isOpen
        if want && !settingsPopover.isShown {
            showSettingsPopover(animated: true)
        } else if !want && settingsPopover.isShown {
            closeSettingsPopover()
        }
    }

    /// Settings goes beside the remote's glass, which in the panel style sits inside a
    /// margin for its shadow.
    private var remoteAnchor: (view: NSView, rect: NSRect)? {
        switch model.style {
        case .popover:
            // The popover's content view reaches 14 pt past its glass at the sides.
            guard popover.isShown, let view = popoverHost?.view else { return nil }
            return (view, view.bounds.insetBy(dx: 14, dy: 0))
        case .floating:
            guard floating.isOpen, let view = floatingHost?.view else { return nil }
            return (view, view.bounds.insetBy(dx: 12, dy: 12))
        }
    }

    private func showSettingsPopover(animated: Bool) {
        guard let anchor = remoteAnchor else { return }
        if settingsHost == nil {
            // Built fresh for each opening, so Settings reads its draft anew.
            let settings = NSHostingController(rootView: SettingsRoot(model: model))
            settings.sizingOptions = [.preferredContentSize]
            settingsHost = settings
            settingsPopover.contentViewController = settings
            settingsPopover.contentSize = settings.view.fittingSize
        }
        // While both are open, a click in one must not close the other.
        popover.behavior = .applicationDefined
        settingsPopover.animates = animated
        settingsPopover.show(relativeTo: anchor.rect, of: anchor.view, preferredEdge: .minX)
        let window = settingsHost?.view.window
        model.settingsWindow = window
        if activates {
            NSApp.activate(ignoringOtherApps: true)
            window?.makeKey()
        }
        // AppKit focuses the first text field, the device's name, with all of it selected:
        // a stray Delete would erase it. Settings opens with nothing focused instead, now
        // and after SwiftUI's own first pass, which can focus it again.
        window?.makeFirstResponder(nil)
        DispatchQueue.main.async { [weak window] in
            if let window, let editor = window.firstResponder as? NSTextView, editor.isFieldEditor {
                window.makeFirstResponder(nil)
            }
        }
    }

    /// `keep` holds on to Settings as it is, to show it again beside the other style.
    private func closeSettingsPopover(animated: Bool = true, keep: Bool = false) {
        if !keep { popover.behavior = .transient }
        guard settingsPopover.isShown else { return }
        // Focus out of Settings' text fields while they are still in their window, as
        // for the typing area: left to SwiftUI, it can move after they're gone and crash.
        settingsHost?.view.window?.makeFirstResponder(nil)
        settingsPopover.animates = animated
        settingsPopover.close()
        guard !keep else { return }
        settingsHost = nil
        model.settingsWindow = nil
        // Keys go back to the remote.
        if isOpen { activateRemote() }
    }

    private func close() {
        // Settings goes as the remote starts to close, not after.
        if model.showingSettings {
            model.error = nil
            model.showingSettings = false
        }
        if floating.isOpen { floating.hide() }
        guard popover.isShown else { return }
        popover.animates = true
        popover.performClose(nil)
    }

    /// Runs once the closing animation has finished. The remote stops holds and its
    /// keyboard monitor, and comes back as it was first shown.
    private func didClose() {
        // Skipped when the other style's remote is open: switching styles closes one
        // window as the other opens.
        guard !isOpen else { return }
        model.panel.send(false)
        // Checked first: assigning a published value redraws the remote even if it
        // doesn't change.
        if model.typing { model.typing = false }
        if model.showingApps { model.showingApps = false }
        // Closing (clicking away, the hotkey, the app losing focus) also closes Settings,
        // like Cancel: opening always starts on the remote.
        if model.showingSettings {
            model.error = nil
            model.showingSettings = false
        }
        closeSettingsPopover(animated: false)
    }

    // The popover animates opening and closing, but not size changes while open:
    // SwiftUI already animates the typing area frame by frame, and the popover's own
    // resize animation on top of that moves the whole remote.
    func popoverDidShow(_ notification: Notification) {
        probe.mark("didShow")
        // Again once the window is fully set up, in its final appearance: the glass style
        // and the transparency layer must match the settings on every opening.
        updatePopoverGlass(reseat: true)
        updateBackdrop()
        updateBlur()
        popover.animates = false
    }

    /// Keys stop as closing starts, not once the animation ends, as in the panel style.
    func popoverWillClose(_ notification: Notification) {
        popoverOpen.send(false)
    }

    func popoverShouldClose(_ popover: NSPopover) -> Bool {
        popover.animates = true
        popoverAutoClose = Date()
        return true
    }

    func popoverDidClose(_ notification: Notification) {
        probe.mark("didClose")
        popoverOpen.send(false)
        arrowAnchor.orderOut(nil)
        didClose()
    }
}

/// Keeps the popover's glass clear while the open popover resizes (Size, the typing
/// area). At every step `NSPopoverFrame` reshapes its arrow and sets the glass's
/// private variant, which makes it regular, not see-through; setting the style back
/// afterwards still drew regular glass for that frame, so the remote flickered. Here
/// that setter passes the clear variant through instead, for the locked glass only.
/// Private API: without the setter nothing is changed and the run-loop observer in
/// `attachContents` still sets the style back.
@MainActor
enum ClearGlassLock {
    private static let views = NSHashTable<NSGlassEffectView>.weakObjects()
    /// The variant the clear style sets, read once it is set.
    nonisolated(unsafe) private static var clearVariant: Int?
    private static var installed = false

    static func lock(_ glass: NSGlassEffectView) {
        guard glass.style == .clear else { return }
        install()
        if clearVariant == nil, let variant = variant(of: glass) { clearVariant = variant }
        views.add(glass)
    }

    private static func variant(of glass: NSGlassEffectView) -> Int? {
        let selector = NSSelectorFromString("_variant")
        guard let method = class_getInstanceMethod(NSGlassEffectView.self, selector) else { return nil }
        typealias Getter = @convention(c) (AnyObject, Selector) -> Int
        return unsafeBitCast(method_getImplementation(method), to: Getter.self)(glass, selector)
    }

    private static func install() {
        guard !installed else { return }
        installed = true
        let selector = NSSelectorFromString("set_variant:")
        guard let method = class_getInstanceMethod(NSGlassEffectView.self, selector) else { return }
        typealias Setter = @convention(c) (AnyObject, Selector, Int) -> Void
        let original = unsafeBitCast(method_getImplementation(method), to: Setter.self)
        let block: @convention(block) (AnyObject, Int) -> Void = { view, variant in
            var variant = variant
            if let clear = clearVariant, let glass = view as? NSGlassEffectView,
               Thread.isMainThread, MainActor.assumeIsolated({ views.contains(glass) }) {
                variant = clear
            }
            original(view, selector, variant)
        }
        method_setImplementation(method, imp_implementationWithBlock(block))
    }
}
