import Combine
import SwiftUI

@main
struct TVRemoteApp {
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
    /// --preview is a passive screenshot mode: a placeholder token (no Keychain), no
    /// network, and it never takes focus, so keys typed in other apps can't reach it.
    private let previewMode = CommandLine.arguments.contains("--preview")
    /// --bench measures the real opening, which activates the app; --activate lets a
    /// preview take focus, to test hover and keys.
    private var activates: Bool {
        !previewMode || CommandLine.arguments.contains("--bench") || CommandLine.arguments.contains("--activate")
    }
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
    private var transparencyWatcher: AnyCancellable?
    private var backgroundWatcher: AnyCancellable?
    private var settingsWatcher: AnyCancellable?
    /// Settings: a popover of its own, attached to the left of the remote, which stays
    /// open, in place and working beside it.
    private let settingsPopover = NSPopover()
    private var settingsHost: NSHostingController<SettingsRoot>?

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        // A template image, so it follows the menu bar rather than the remote's appearance.
        statusItem.button?.image = NSImage(systemSymbolName: "appletvremote.gen4",
                                           accessibilityDescription: "TV Remote")
        statusItem.button?.target = self
        statusItem.button?.action = #selector(toggle)

        popover.behavior = .transient
        settingsPopover.behavior = .applicationDefined
        settingsPopover.animates = true
        // Clicking another app closes the remote, and Settings with it. (Both popovers stay
        // open while the app is active, since a click in one would otherwise close the other.)
        NotificationCenter.default.addObserver(forName: NSApplication.didResignActiveNotification,
                                               object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, self.settingsPopover.isShown else { return }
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
        // Published values arrive before they are stored, so the new value is passed on.
        transparencyWatcher = model.$transparency.sink { [weak self] value in
            guard let self else { return }
            self.updateBackdrop(self.model.background == .solid ? 0 : value)
        }
        backgroundWatcher = model.$background.sink { [weak self] value in
            guard let self else { return }
            self.updateBackdrop(value == .solid ? 0 : self.model.transparency)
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
            MainActor.assumeIsolated { self?.updateBackdrop() }
        }

        HotKey.shared.action = { [weak self] in self?.toggle() }
        model.registerHotKey()
        DispatchQueue.main.async { [weak self] in
            guard let self, self.popoverHost == nil else { return }
            self.attachContents()
        }
        if CommandLine.arguments.contains("--bench") { bench(round: 0) }
        // For testing and screenshots (with --preview): open the remote at launch.
        if CommandLine.arguments.contains("--open") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
                self?.open()
                // --show typing|settings|preview opens that state too, to check the popover resizes.
                let args = CommandLine.arguments
                guard let i = args.firstIndex(of: "--show"), i + 1 < args.count else { return }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                    guard let self else { return }
                    if args[i + 1] == "typing" { withAnimation { self.model.typing = true } }
                    if args[i + 1] == "settings" || args[i + 1] == "preview" {
                        self.model.showingSettings = true
                    }
                }
            }
        }
    }

    /// Testing only (`--bench`): opens and closes the remote a few times, printing the
    /// frames each animation missed.
    private let probe = FrameProbe()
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

    private var isOpen: Bool { popover.isShown || floating.isOpen }

    @objc private func toggle() {
        // Clicking the menu bar icon while the floating remote is open takes its focus
        // first, which closes it; that click must not open it again.
        if !isOpen && Date().timeIntervalSince(floating.lastAutoClose) < 0.3 { return }
        isOpen ? close() : open()
    }

    private func open() {
        guard let button = statusItem.button else { return }
        if popoverHost == nil { attachContents() }
        // Show first, so the animation starts on this frame; activating the app and
        // making the window key don't hold it up.
        show(model.style, below: button)
        model.panel.send(true)
        activateRemote()
    }

    private func show(_ style: WindowStyle, below button: NSStatusBarButton) {
        switch style {
        case .popover:
            popover.behavior = model.showingSettings ? .applicationDefined : .transient
            popover.animates = true
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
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
    /// appears (the panel's glass sits flush with the menu bar, the popover's below its
    /// arrow), and Settings, where the choice was made, stays where it is.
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
    private func updatePopoverGlass() {
        guard let frame = popover.contentViewController?.view.window?.contentView?.superview else { return }
        for case let glass as NSGlassEffectView in frame.subviews {
            glass.style = .clear
            glass.appearance = NSAppearance(named: .darkAqua)
        }
    }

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
    }

    /// `keep` holds on to Settings as it is, to show it again beside the other style.
    private func closeSettingsPopover(animated: Bool = true, keep: Bool = false) {
        if !keep { popover.behavior = .transient }
        guard settingsPopover.isShown else { return }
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
        updatePopoverGlass()
        updateBackdrop()
        popover.animates = false
    }

    func popoverShouldClose(_ popover: NSPopover) -> Bool {
        popover.animates = true
        return true
    }

    func popoverDidClose(_ notification: Notification) {
        probe.mark("didClose")
        popoverOpen.send(false)
        didClose()
    }
}
