import Combine
import SwiftUI

@main
struct TVRemoteApp {
    @MainActor static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        app.run()
    }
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
    /// The remote, kept between openings and moved between the two styles.
    private var host: NSHostingController<RootView>?
    /// True while moving the remote between styles, so closing isn't treated as the
    /// user closing it.
    private var switching = false
    private var styleWatcher: AnyCancellable?
    private var statusItem: NSStatusItem!
    private var backdropWatchers: [Any] = []
    private var transparencyWatcher: AnyCancellable?

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        // A template image, so it follows the menu bar rather than the remote's appearance.
        statusItem.button?.image = NSImage(systemSymbolName: "appletvremote.gen4",
                                           accessibilityDescription: "TV Remote")
        statusItem.button?.target = self
        statusItem.button?.action = #selector(toggle)

        popover.behavior = .transient
        // The remote's backing fill (see Transparency) also reaches under the arrow.
        popover.hasFullSizeContent = true
        popover.animates = true
        popover.delegate = self
        installEditMenu()
        applyAppearance(model.appearance)
        model.onAppearanceChange = { [weak self] in self?.applyAppearance($0) }
        // Published values arrive before they are stored, so the new value is passed on.
        transparencyWatcher = model.$transparency.sink { [weak self] in self?.updateBackdrop(transparency: $0) }
        // Sent as closing starts rather than when it ends, so the glass dissolves.
        floating.willHide = { [weak self] in self?.model.panel.send(false) }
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
            guard let self, self.host == nil else { return }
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
                    if args[i + 1] == "settings" { self.model.showingSettings = true }
                    if args[i + 1] == "preview" {
                        self.model.showingSettings = true
                        self.model.previewing = true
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
        if host == nil { attachContents() }
        // Show first, so the animation starts on this frame; activating the app and
        // making the window key don't hold it up.
        switch model.style {
        case .popover:
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        case .floating:
            floating.show(below: button)
            probe.mark("didShow")
        }
        model.panel.send(true)
        if activates {
            NSApp.activate(ignoringOtherApps: true)
            if model.style == .floating { floating.makeKey() }
            else { popover.contentViewController?.view.window?.makeKey() }
        }
    }

    /// Moves the remote to the chosen style; if it was open, it reopens there as it was.
    private func switchStyle() {
        let wasOpen = isOpen
        switching = true
        if popover.isShown {
            popover.animates = false
            popover.close()
        }
        if floating.isOpen { floating.orderOut(nil) }
        switching = false
        detachContents()
        if let host { attach(host) }
        updateBackdrop()
        if wasOpen { open() }
    }

    /// Builds the remote and puts it in the popover ahead of time. It then stays there
    /// between openings, so opening only shows a view that is already laid out and
    /// drawn, instead of building and rendering a new one during the first frames of
    /// the animation. The popover follows its SwiftUI size as the typing area or
    /// Settings opens.
    private func attachContents() {
        let host = NSHostingController(rootView: RootView(model: model))
        host.sizingOptions = [.preferredContentSize]
        host.view.frame.size = host.sizeThatFits(in: CGSize(width: 2000, height: 2000))
        host.view.layoutSubtreeIfNeeded()
        self.host = host
        attach(host)
        // Follows the popover's appearance, which changes live under Automatic.
        backdropWatchers = [host.view.observe(\.effectiveAppearance) { [weak self] _, _ in
            MainActor.assumeIsolated { self?.updateBackdrop() }
        }]
        updateBackdrop()
    }

    private func attach(_ host: NSHostingController<RootView>) {
        switch model.style {
        case .popover:
            popover.contentViewController = host
            popover.contentSize = host.view.frame.size
        case .floating:
            floating.attach(host)
        }
    }

    private func detachContents() {
        popover.contentViewController = nil
        floating.detach()
    }

    /// Transparency below 1 lays the window background over the popover's glass. It is
    /// a layer on the hosting view rather than a SwiftUI fill, because the popover
    /// blends SwiftUI content with its glass, so a fill could never become solid. With
    /// `hasFullSizeContent` the view, and so the layer, reaches under the arrow too.
    /// Under Reduce Transparency the system glass is already opaque.
    private func updateBackdrop(transparency: Double? = nil) {
        guard let view = host?.view else { return }
        // Only the popover: the glass panel's rounded shape sits inside a transparent
        // margin, which a layer on the whole view would fill.
        let transparency = model.style == .popover ? (transparency ?? model.transparency) : 1
        let reduce = NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency
        view.wantsLayer = true
        // Resolved in the popover's appearance, not the app's.
        view.effectiveAppearance.performAsCurrentDrawingAppearance {
            view.layer?.backgroundColor = transparency < 1 && !reduce
                ? NSColor.windowBackgroundColor.withAlphaComponent(1 - transparency).cgColor
                : nil
        }
    }

    private func close() {
        if floating.isOpen { floating.hide() }
        guard popover.isShown else { return }
        popover.animates = true
        popover.performClose(nil)
    }

    /// Runs once the closing animation has finished. The remote stops holds and its
    /// keyboard monitor, and comes back as it was first shown.
    private func didClose() {
        guard !switching else { return }
        model.panel.send(false)
        if model.previewing { model.previewing = false }
        // Checked first: assigning a published value redraws the remote even if it
        // doesn't change.
        if model.typing { model.typing = false }
        // Settings reads its draft when it appears, so it is rebuilt to start fresh.
        if model.showingSettings {
            detachContents()
            host = nil
            DispatchQueue.main.async { [weak self] in
                guard let self, !self.isOpen, self.host == nil else { return }
                self.attachContents()
            }
        }
    }

    // The popover animates opening and closing, but not size changes while open:
    // SwiftUI already animates the typing area frame by frame, and the popover's own
    // resize animation on top of that moves the whole remote.
    func popoverDidShow(_ notification: Notification) {
        probe.mark("didShow")
        popover.animates = false
    }

    func popoverShouldClose(_ popover: NSPopover) -> Bool {
        popover.animates = true
        return true
    }

    func popoverDidClose(_ notification: Notification) {
        probe.mark("didClose")
        didClose()
    }
}
