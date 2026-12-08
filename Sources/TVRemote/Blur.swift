import AppKit
import SwiftUI

/// Blurs what is behind the window, inside this view's own bounds and corners only.
/// Liquid Glass has no public blur amount, so this sits behind the glass: a backdrop
/// layer that samples the screen behind the window (as `NSVisualEffectView` does) with a
/// Gaussian blur whose radius follows Blur. Built through the runtime: `CABackdropLayer`
/// and `CAFilter` are private, and without them the view draws nothing.
final class BackdropBlurView: NSView {
    /// The radius at full Blur, in points.
    static let maxRadius = 30.0

    /// On a curve, not a line. Measured, the blur keeps growing up to the full radius,
    /// but text and small UI are already unreadable by about 9 pt; a straight line used
    /// up all the visible change in the first 30% of the slider. Squared, 30% is 2.7 pt,
    /// half is 7.5 pt, and the rest goes on softening larger shapes.
    static func radius(for amount: Double) -> Double { maxRadius * amount * amount }

    private let backdrop: CALayer?

    /// 0 (none) to 1.
    var amount = 0.0 { didSet { update() } }
    var cornerRadius: CGFloat = 0 { didSet { layer?.cornerRadius = cornerRadius } }

    override init(frame: NSRect) {
        backdrop = (NSClassFromString("CABackdropLayer") as? CALayer.Type)?.init()
        super.init(frame: frame)
        // Layer-hosting: this view's layer and its sublayer are its own.
        let root = CALayer()
        root.masksToBounds = true
        root.cornerCurve = .continuous
        layer = root
        wantsLayer = true
        // Each private property only if it's there, so a change in macOS leaves the view
        // blank rather than throwing.
        if let backdrop, backdrop.responds(to: NSSelectorFromString("setWindowServerAware:")),
           let filter = Self.blurFilter() {
            backdrop.setValue(true, forKey: "windowServerAware")
            backdrop.filters = [filter]
            backdrop.frame = bounds
            backdrop.autoresizingMask = [.layerWidthSizable, .layerHeightSizable]
            root.addSublayer(backdrop)
        }
        update()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private static func blurFilter() -> NSObject? {
        guard let type = NSClassFromString("CAFilter") as? NSObject.Type,
              let filter = type.perform(NSSelectorFromString("filterWithType:"), with: "gaussianBlur")?
                .takeUnretainedValue() as? NSObject,
              let keys = filter.value(forKey: "inputKeys") as? [String], keys.contains("inputRadius")
        else { return nil }
        if keys.contains("inputNormalizeEdges") { filter.setValue(true, forKey: "inputNormalizeEdges") }
        return filter
    }

    private func update() {
        isHidden = amount <= 0
        backdrop?.setValue(Self.radius(for: amount), forKeyPath: "filters.gaussianBlur.inputRadius")
    }

    // Only a backdrop: clicks go to what is above it.
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}

/// `BackdropBlurView` for the Glass panel, behind its glass and inside its shape.
struct BackdropBlur: NSViewRepresentable {
    let amount: Double
    let cornerRadius: CGFloat

    func makeNSView(context: Context) -> BackdropBlurView { BackdropBlurView(frame: .zero) }

    func updateNSView(_ view: BackdropBlurView, context: Context) {
        view.amount = amount
        view.cornerRadius = cornerRadius
    }
}
