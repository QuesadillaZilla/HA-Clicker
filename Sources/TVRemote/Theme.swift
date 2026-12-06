import SwiftUI

enum AppearanceChoice: String, CaseIterable, Identifiable {
    case automatic, light, dark

    var id: String { rawValue }
    var title: String { rawValue.capitalized }

    var appearanceName: NSAppearance.Name? {
        switch self {
        case .automatic: return nil
        case .light: return .aqua
        case .dark: return .darkAqua
        }
    }
}

/// How the remote is shown: in the system popover, or as a panel of real Liquid Glass
/// floating below the menu bar.
enum WindowStyle: String, CaseIterable, Identifiable {
    case popover, floating
    var id: String { rawValue }
    var title: String { self == .popover ? "Popover" : "Glass panel" }
}

/// How strong button fills are, on the popover's glass.
enum ControlFill: String, CaseIterable, Identifiable {
    case subtle, medium, strong
    var id: String { rawValue }
    var title: String { rawValue.capitalized }
}

/// The remote's look, resolved for the current appearance and settings. Colours are
/// semantic or system styles, so macOS adapts them to light and dark mode, Reduce
/// Transparency and Increase Contrast. Glass is always the system's Liquid Glass.
struct Theme {
    static let width: CGFloat = 324

    var contrast = false
    var fill: ControlFill = .subtle
    var okLabel = true

    // Hierarchical styles, not fixed colours: on glass they are drawn vibrant, so
    // they stay legible as the glass adapts to what is behind it.
    var text: HierarchicalShapeStyle { .primary }
    var secondary: HierarchicalShapeStyle { .secondary }
    var accent: Color { .accentColor }
    var destructive: Color { Color(nsColor: .systemRed) }
    var arrow: HierarchicalShapeStyle { .secondary }
    var hairline: Color { Color(nsColor: .separatorColor) }

    /// Buttons, the wheel and the typing field, where they are fills.
    var control: AnyShapeStyle {
        if contrast { return AnyShapeStyle(.quaternary) }
        switch fill {
        case .subtle: return AnyShapeStyle(.quinary)
        case .medium: return AnyShapeStyle(.quaternary)
        case .strong: return AnyShapeStyle(.tertiary)
        }
    }
    /// OK, the device icon and Enter: one step stronger than the other controls, and
    /// vibrant like them, so they look like the same material on the glass. (The
    /// `.fill` styles are flat greys that ignore the glass.)
    var okFill: AnyShapeStyle {
        if contrast { return AnyShapeStyle(.tertiary) }
        switch fill {
        case .subtle: return AnyShapeStyle(.quaternary)
        case .medium: return AnyShapeStyle(.tertiary)
        case .strong: return AnyShapeStyle(.secondary.opacity(0.55))
        }
    }
    var field: AnyShapeStyle { control }
    /// The sent / error banner over row 1 must hide the header, so it is opaque.
    var banner: AnyShapeStyle { AnyShapeStyle(.background) }
}

private struct ThemeKey: EnvironmentKey {
    static let defaultValue = Theme()
}

extension EnvironmentValues {
    var theme: Theme {
        get { self[ThemeKey.self] }
        set { self[ThemeKey.self] = newValue }
    }
}

/// A control's background: a vibrant fill on the popover's glass, outlined under
/// Increase Contrast.
struct ControlSurface<S: InsettableShape>: View {
    @Environment(\.theme) private var theme
    @Environment(\.glassPointer) private var pointer
    let shape: S
    var fill: AnyShapeStyle?

    var body: some View {
        shape.fill(fill ?? theme.control)
            .overlay {
                // With light effects on, a press blooms instead of brightening flat.
                if let pointer { GlassLightLayer(pointer: pointer) } else { PressHighlight(shape: shape) }
            }
            .overlay {
                if theme.contrast { shape.strokeBorder(theme.secondary, lineWidth: 1) }
            }
    }
}

extension View {
    func controlSurface<S: InsettableShape>(_ shape: S, fill: AnyShapeStyle? = nil) -> some View {
        background(ControlSurface(shape: shape, fill: fill))
    }
}
