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
    private lazy var model: RemoteModel = {
        let model = RemoteModel(settings: previewMode ? .load(token: "preview") : .load())
        model.offline = previewMode
        return model
    }()
    /// The system draws this window: Liquid Glass, its edge, arrow, shadow and the
    /// open/close animation. The remote's own views paint no window background.
    private let popover = NSPopover()
    private var statusItem: NSStatusItem!
    /// The popover's next contents, built and laid out ahead of time, so that no frames
    /// of the opening animation are spent building them.
    private var prepared: NSViewController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        // A template image, so it follows the menu bar rather than the remote's appearance.
        statusItem.button?.image = NSImage(systemSymbolName: "appletvremote.gen4",
                                           accessibilityDescription: "TV Remote")
        statusItem.button?.target = self
        statusItem.button?.action = #selector(toggle)

        popover.behavior = .transient
        popover.animates = true
        popover.delegate = self
        installEditMenu()
        applyAppearance(model.appearance)
        model.onAppearanceChange = { [weak self] in self?.applyAppearance($0) }

        HotKey.shared.action = { [weak self] in self?.toggle() }
        model.registerHotKey()
        DispatchQueue.main.async { [weak self] in
            if self?.prepared == nil { self?.prepare() }
        }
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

    /// Automatic (nil) follows the system, which switches live.
    private func applyAppearance(_ choice: AppearanceChoice) {
        let appearance = choice.appearanceName.flatMap { NSAppearance(named: $0) }
        popover.appearance = appearance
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

    private var isOpen: Bool { popover.isShown }

    @objc private func toggle() {
        isOpen ? close() : open()
    }

    private func open() {
        guard let button = statusItem.button else { return }
        model.typing = false
        if prepared == nil { prepare() }
        guard let host = prepared else { return }
        prepared = nil
        if !previewMode { NSApp.activate(ignoringOtherApps: true) }
        popover.contentViewController = host
        host.view.layoutSubtreeIfNeeded()
        // Measured again: Settings may have changed the look since it was prepared.
        let size = (host.preferredContentSize == .zero) ? host.view.fittingSize : host.preferredContentSize
        popover.contentSize = size
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        if !previewMode { popover.contentViewController?.view.window?.makeKey() }
    }

    /// A fresh view for each opening. The popover follows its SwiftUI size as the typing
    /// area or Settings opens.
    private func prepare() {
        model.typing = false
        let host = NSHostingController(rootView: RootView(model: model))
        host.sizingOptions = [.preferredContentSize]
        host.view.frame.size = host.sizeThatFits(in: CGSize(width: 2000, height: 2000))
        host.view.layoutSubtreeIfNeeded()
        prepared = host
    }

    private func close() {
        guard popover.isShown else { return }
        popover.animates = true
        popover.performClose(nil)
    }

    /// Stops holds and the keyboard monitor along with the view.
    private func tearDown() {
        model.previewing = false
        popover.contentViewController = nil
        // Build the next one once the closing animation is out of the way.
        DispatchQueue.main.async { [weak self] in
            guard let self, !self.isOpen, self.prepared == nil else { return }
            self.prepare()
        }
    }

    // The popover animates opening and closing, but not size changes while open:
    // SwiftUI already animates the typing area frame by frame, and the popover's own
    // resize animation on top of that moves the whole remote.
    func popoverDidShow(_ notification: Notification) { popover.animates = false }

    func popoverShouldClose(_ popover: NSPopover) -> Bool {
        popover.animates = true
        return true
    }

    func popoverDidClose(_ notification: Notification) { tearDown() }
}
