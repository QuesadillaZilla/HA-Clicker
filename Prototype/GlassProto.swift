// Liquid Glass prototype: the board 12 layout drawn only with system materials.
// No painted fills, rims or tints. Run with one of three modes:
//   popover        system NSPopover (the window is glass) + glass controls
//   popover-fill   system NSPopover + plain vibrant fills (one glass layer)
//   panel          no window at all; only the glass controls float
// Add --open to show it at launch, --light or --dark to force an appearance. The window id is printed for screencapture -l.
import SwiftUI

enum Mode: String { case popover, popoverFill = "popover-fill", panel }

@main
struct GlassProto {
    @MainActor static func main() {
        let app = NSApplication.shared
        let delegate = Delegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        app.run()
    }
}

@MainActor
final class Delegate: NSObject, NSApplicationDelegate {
    let args = CommandLine.arguments
    lazy var mode = Mode(rawValue: value(after: "--mode") ?? "") ?? .popover
    var item: NSStatusItem!
    let popover = NSPopover()
    var panel: NSPanel?

    func value(after flag: String) -> String? {
        guard let i = args.firstIndex(of: flag), i + 1 < args.count else { return nil }
        return args[i + 1]
    }

    func applicationDidFinishLaunching(_ n: Notification) {
        if args.contains("--light") { NSApp.appearance = NSAppearance(named: .aqua) }
        if args.contains("--dark") { NSApp.appearance = NSAppearance(named: .darkAqua) }
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName: "appletvremote.gen4", accessibilityDescription: "Remote")
        item.button?.target = self
        item.button?.action = #selector(toggle)

        let root = RemoteProto(glassControls: mode != .popoverFill)
        // Measure once up front, so the popover/panel opens at its final size.
        let size = NSHostingController(rootView: root).sizeThatFits(in: CGSize(width: 324, height: 2000))
        if mode == .panel {
            let host = NSHostingView(rootView: root)
            host.sizingOptions = [.preferredContentSize]
            let p = NSPanel(contentRect: NSRect(origin: .zero, size: size),
                            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
            p.isOpaque = false
            p.backgroundColor = .clear
            p.hasShadow = false // each glass shape casts its own
            p.level = .popUpMenu
            p.contentView = host
            panel = p
        } else {
            popover.behavior = .transient
            popover.contentViewController = NSHostingController(rootView: root)
            popover.contentSize = size
        }
        if args.contains("--open") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { self.toggle() }
        }
    }

    @objc func toggle() {
        guard let button = item.button else { return }
        if let panel {
            if panel.isVisible { panel.orderOut(nil); return }
            let frame = button.window!.convertToScreen(button.frame)
            panel.setFrameTopLeftPoint(NSPoint(x: frame.midX - panel.frame.width / 2, y: frame.minY - 6))
            panel.orderFrontRegardless()
            report(panel)
        } else if popover.isShown {
            popover.performClose(nil)
        } else {
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            if let w = popover.contentViewController?.view.window { report(w) }
        }
    }

    func report(_ w: NSWindow) {
        // Window id, then its bounds in global top-left coordinates, as screencapture -R wants.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
            let info = CGWindowListCopyWindowInfo([.optionIncludingWindow], CGWindowID(w.windowNumber))
                as? [[String: Any]]
            let b = info?.first?[kCGWindowBounds as String] as? [String: CGFloat] ?? [:]
            func i(_ k: String) -> Int { Int(b[k] ?? 0) }
            print("WINDOW \(w.windowNumber) \(i("X")),\(i("Y")),\(i("Width")),\(i("Height"))")
            fflush(stdout)
        }
    }
}

// MARK: - The remote

struct RemoteProto: View {
    /// False: controls get plain fills, so the popover is the only glass.
    var glassControls: Bool
    @State private var muted = false

    var body: some View {
        GlassEffectContainer(spacing: 10) {
            VStack(spacing: 14) {
                header
                wheel
                HStack(spacing: 10) {
                    pill("arrow.uturn.backward", "Back")
                    pill("house", "Home")
                    pill("playpause", "Play or pause")
                }
                HStack(spacing: 10) {
                    round("keyboard", "Keyboard")
                    Spacer(minLength: 0)
                    volume
                    Spacer(minLength: 0)
                    round(muted ? "speaker.slash.fill" : "speaker.slash", "Mute") { muted.toggle() }
                }
            }
            .padding(14)
        }
        .frame(width: 324)
        .font(.system(size: 13))
    }

    private var header: some View {
        HStack(spacing: 10) {
            Button {} label: {
                HStack(spacing: 10) {
                    Image(systemName: "appletv.fill")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: 32, height: 32)
                        .background(Circle().fill(Color.accentColor))
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Living Room").font(.system(size: 13, weight: .semibold))
                        Text("Apple TV").font(.system(size: 11)).foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.down")
                        .font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary)
                }
                .padding(.leading, 8).padding(.trailing, 14)
                .frame(height: 48)
                .surface(Capsule(), glass: glassControls)
            }
            .buttonStyle(.plain)
            round("power", "Power", tint: .red)
        }
    }

    private var wheel: some View {
        // Arrows and OK are the wheel's content, so they draw on top of its glass.
        // OK is a vibrant fill, not a second glass shape: glass can't sit on glass.
        ZStack {
            VStack { arrow("chevron.up", "Up"); Spacer(); arrow("chevron.down", "Down") }
                .padding(.vertical, 10)
            HStack { arrow("chevron.left", "Left"); Spacer(); arrow("chevron.right", "Right") }
                .padding(.horizontal, 10)
            Button {} label: {
                Text("OK").font(.system(size: 16, weight: .semibold))
                    .frame(width: 88, height: 88)
                    .background(.fill.secondary, in: Circle())
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Select")
        }
        .frame(width: 224, height: 224)
        .surface(Circle(), glass: glassControls)
    }

    private var volume: some View {
        HStack(spacing: 0) {
            Button {} label: { Image(systemName: "speaker.minus").frame(width: 56, height: 44) }
                .accessibilityLabel("Volume down")
            Divider().frame(height: 20)
            Button {} label: { Image(systemName: "speaker.plus").frame(width: 56, height: 44) }
                .accessibilityLabel("Volume up")
        }
        .buttonStyle(.plain)
        .font(.system(size: 15, weight: .medium))
        .contentShape(Capsule())
        .surface(Capsule(), glass: glassControls)
    }

    private func arrow(_ symbol: String, _ label: String) -> some View {
        Button {} label: {
            Image(systemName: symbol).font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.secondary).frame(width: 40, height: 40).contentShape(Rectangle())
        }
        .buttonStyle(.plain).accessibilityLabel(label)
    }

    private func pill(_ symbol: String, _ label: String) -> some View {
        Button {} label: {
            Image(systemName: symbol).font(.system(size: 16, weight: .medium))
                .frame(maxWidth: .infinity).frame(height: 44)
                .surface(Capsule(), glass: glassControls)
        }
        .buttonStyle(.plain).accessibilityLabel(label)
    }

    private func round(_ symbol: String, _ label: String, tint: Color? = nil,
                       action: @escaping () -> Void = {}) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 16, weight: .medium))
                .foregroundStyle(tint ?? .primary)
                .frame(width: 44, height: 44)
                .surface(Circle(), glass: glassControls)
        }
        .buttonStyle(.plain).accessibilityLabel(label)
    }
}

extension View {
    /// Real glass, or (in popover-fill mode) the vibrant fill system controls use on glass.
    @ViewBuilder
    func surface<S: Shape>(_ shape: S, glass: Bool, prominent: Bool = false) -> some View {
        if glass {
            contentShape(shape).glassEffect(.regular.interactive(), in: shape)
        } else {
            contentShape(shape).background(prominent ? AnyShapeStyle(.tertiary) : AnyShapeStyle(.quinary),
                                           in: shape)
        }
    }
}
