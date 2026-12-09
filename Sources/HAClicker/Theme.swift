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

/// How the remote is shown: as a panel of real Liquid Glass hanging from the menu bar
/// (the default, like Control Center), or in the system popover.
enum WindowStyle: String, CaseIterable, Identifiable {
    case floating, popover
    var id: String { rawValue }
    var title: String { self == .popover ? "Popover" : "Glass panel" }
}

/// The remote is drawn as a Control Center module: dark clear glass (in light mode too),
/// white glyphs, and the pad as a light wash of white. The panel style also gets a drawn
/// rim for its edge (see GlassRim.metal).
/// How much glass shows behind the remote's controls. Off is the window background
/// alone; Low to High are set looks; Custom uses the Transparency and Blur sliders.
enum GlassLevel: String, CaseIterable, Identifiable {
    case off, low, medium, high, custom
    var id: String { rawValue }
    var title: String { rawValue.capitalized }

    /// The set looks, in order, for stepping with ⌘[ and ⌘].
    static let steps: [GlassLevel] = [.off, .low, .medium, .high]

    /// Transparency and blur of a set look; nil for Custom.
    var preset: (transparency: Double, blur: Double)? {
        switch self {
        case .off: return (0, 0)
        case .low: return (0.12, 0.5)
        case .medium: return (0.28, 0.23)
        case .high: return (0.6, 0)
        case .custom: return nil
        }
    }
}

/// The remote's size.
enum RemoteSize: String, CaseIterable, Identifiable {
    case small, medium, large
    var id: String { rawValue }
    var title: String { rawValue.capitalized }
    var scale: Double {
        switch self {
        case .small: return 0.6
        case .medium: return 0.75
        case .large: return 0.9
        }
    }

    /// The size nearest a scale saved by an earlier version's slider.
    static func nearest(_ scale: Double) -> RemoteSize {
        allCases.min { abs($0.scale - scale) < abs($1.scale - scale) } ?? .medium
    }
}

enum GlassTint {
    /// The white wash of a tile inside a module.
    static let tileWhite: Double = 0.14
}

/// The remote's look, resolved for the current appearance and settings. Colours are
/// semantic or system styles, so macOS adapts them to light and dark mode, Reduce
/// Transparency and Increase Contrast. Glass is always the system's Liquid Glass.
struct Theme {
    static let width: CGFloat = 324

    var contrast = false

    // Hierarchical styles, not fixed colours: on glass they are drawn vibrant, so
    // they stay legible as the glass adapts to what is behind it.
    var text: HierarchicalShapeStyle { .primary }
    var secondary: HierarchicalShapeStyle { .secondary }
    var accent: Color { .accentColor }
    var destructive: Color { Color(nsColor: .systemRed) }
    var hairline: Color { Color(nsColor: .separatorColor) }

    /// The pad: a light wash of white, as Control Center draws the tiles in its modules.
    var tile: AnyShapeStyle {
        AnyShapeStyle(Color.white.opacity(contrast ? GlassTint.tileWhite * 1.5 : GlassTint.tileWhite))
    }
    /// The typing field.
    var field: AnyShapeStyle { AnyShapeStyle(.tertiary) }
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

/// A control's background: a fill with a faint sheen along its top edge, outlined under
/// Increase Contrast.
struct ControlSurface<S: InsettableShape>: View {
    @Environment(\.theme) private var theme
    let shape: S
    var fill: AnyShapeStyle?

    var body: some View {
        shape.fill(fill ?? theme.tile)
            .overlay { PressHighlight(shape: shape) }
            .overlay { EdgeSheen(cornerRadius: (shape as? RoundedRectangle)?.cornerSize.width) }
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
