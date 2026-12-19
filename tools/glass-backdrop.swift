import AppKit
import ImageIO
import UniformTypeIdentifiers

// Made-up wallpapers behind the remote, so screenshots show its glass for real without
// showing anything of the Mac they're taken on.
// Build: swiftc -O tools/glass-backdrop.swift -o /tmp/glass-backdrop
//
//   glass-backdrop make <style> <w> <h> <out.png>
//       Draws a wallpaper w×h points (at 2x) in one of the styles: aurora, sunset, lagoon.
//   glass-backdrop show <wallpaper.png> <x> <y> <w> <h>
//       Shows the wallpaper as if it filled the rect x,y,w,h (points, top-left origin,
//       may reach above the screen), in a borderless window just below the menu bar's
//       level: above other apps' windows and the Dock, below the remote. Only the part
//       below the menu bar is shown. Runs until killed; never takes focus.
//   glass-backdrop paste <wallpaper.png> <capture.png> <dx> <dy> <out.png>
//       Puts a screen capture (screencapture -R) back into the whole wallpaper at dx,dy
//       points from its top-left, and rounds the corners: the remote with even margins.

let args = CommandLine.arguments
let space = CGColorSpace(name: CGColorSpace.sRGB)!

func load(_ path: String) -> CGImage {
    guard let src = CGImageSourceCreateWithURL(URL(fileURLWithPath: path) as CFURL, nil),
          let image = CGImageSourceCreateImageAtIndex(src, 0, nil) else { fatalError("can't read \(path)") }
    return image
}

func save(_ image: CGImage, _ path: String) {
    let dest = CGImageDestinationCreateWithURL(URL(fileURLWithPath: path) as CFURL, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(dest, image, [kCGImagePropertyDPIWidth: 144, kCGImagePropertyDPIHeight: 144] as CFDictionary)
    CGImageDestinationFinalize(dest)
}

func context(_ w: Int, _ h: Int) -> CGContext {
    CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: space,
              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
}

func rgb(_ hex: UInt32, _ a: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat(hex >> 16 & 0xFF) / 255, green: CGFloat(hex >> 8 & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255, alpha: a)
}

/// Soft colour fields, then a few crisp shapes and stripes: the blur and refraction of
/// the glass are easiest to see over sharp edges.
func makeWallpaper(style: String, w: Double, h: Double) -> CGImage {
    let s = 2.0
    let ctx = context(Int(w * s), Int(h * s))
    ctx.scaleBy(x: s, y: s)
    let palettes: [String: (bg: [UInt32], blobs: [UInt32], shapes: [UInt32])] = [
        "aurora": ([0x0B1033, 0x1B0F45], [0x00C2FF, 0x7B2FF7, 0x18E0A1, 0xFF3CAC], [0xFFFFFF, 0xFFD23F, 0x18BCF2]),
        "sunset": ([0x2B0A3D, 0x5A1046], [0xFF7A18, 0xFF2E63, 0xFFC93C, 0x8A2BE2], [0xFFFFFF, 0x1B1B3A, 0x00D4FF]),
        "lagoon": ([0x02303A, 0x06425C], [0x00E5A0, 0x0099FF, 0xB3FF00, 0x00FFF0], [0xFFFFFF, 0xFF4F81, 0x0B1F3A]),
    ]
    let p = palettes[style] ?? palettes["aurora"]!
    let bg = CGGradient(colorsSpace: space, colors: p.bg.map { rgb($0) } as CFArray, locations: [0, 1])!
    ctx.drawLinearGradient(bg, start: .zero, end: CGPoint(x: w, y: h), options: [])
    // Big soft blobs.
    var seed = UInt64(style.unicodeScalars.reduce(7) { $0 &* 31 &+ $1.value })
    func rand() -> Double { seed = seed &* 6364136223846793005 &+ 1442695040888963407; return Double(seed >> 33) / Double(1 << 31) }
    for (i, color) in (p.blobs + p.blobs).enumerated() {
        let r = (0.28 + 0.25 * rand()) * max(w, h)
        let c = CGPoint(x: rand() * w, y: rand() * h)
        let g = CGGradient(colorsSpace: space, colors: [rgb(color, i < 4 ? 0.9 : 0.55), rgb(color, 0)] as CFArray, locations: [0, 1])!
        ctx.drawRadialGradient(g, startCenter: c, startRadius: 0, endCenter: c, endRadius: r, options: [])
    }
    // Crisp shapes: rings, discs and diagonal stripes.
    for i in 0..<9 {
        let color = p.shapes[i % p.shapes.count]
        let d = (0.12 + 0.18 * rand()) * min(w, h)
        let rect = CGRect(x: rand() * w - d / 2, y: rand() * h - d / 2, width: d, height: d)
        if i % 3 == 0 {
            ctx.setStrokeColor(rgb(color, 0.9)); ctx.setLineWidth(d * 0.09); ctx.strokeEllipse(in: rect)
        } else if i % 3 == 1 {
            ctx.setFillColor(rgb(color, 0.85)); ctx.fillEllipse(in: rect)
        } else {
            ctx.saveGState()
            ctx.translateBy(x: rect.midX, y: rect.midY); ctx.rotate(by: .pi / 5)
            ctx.setFillColor(rgb(color, 0.8))
            for k in -2...2 { ctx.fill(CGRect(x: Double(k) * d * 0.32, y: -d, width: d * 0.14, height: d * 2)) }
            ctx.restoreGState()
        }
    }
    return ctx.makeImage()!
}

switch args.count > 1 ? args[1] : "" {
case "make":
    save(makeWallpaper(style: args[2], w: Double(args[3])!, h: Double(args[4])!), args[5])

case "paste":
    let wall = load(args[2]), cap = load(args[3])
    let dx = Double(args[4])! * 2, dy = Double(args[5])! * 2
    let w = wall.width, h = wall.height
    let ctx = context(w, h)
    let radius = 48.0
    ctx.addPath(CGPath(roundedRect: CGRect(x: 0, y: 0, width: w, height: h), cornerWidth: radius, cornerHeight: radius, transform: nil))
    ctx.clip()
    ctx.draw(wall, in: CGRect(x: 0, y: 0, width: w, height: h))
    ctx.draw(cap, in: CGRect(x: dx, y: Double(h) - dy - Double(cap.height), width: Double(cap.width), height: Double(cap.height)))
    save(ctx.makeImage()!, args[6])

case "show":
    let wall = NSImage(contentsOfFile: args[2])!
    let x = Double(args[3])!, y = Double(args[4])!, w = Double(args[5])!, h = Double(args[6])!
    let app = NSApplication.shared
    app.setActivationPolicy(.accessory)
    let screen = NSScreen.main!
    // Below the menu bar, however tall it is (taller on displays with a camera notch).
    let top = screen.visibleFrame.maxY - 1
    // The wanted rect in AppKit coordinates, then the part below the menu bar.
    let full = NSRect(x: x, y: screen.frame.maxY - y - h, width: w, height: h)
    var shown = full
    shown.size.height = min(full.maxY, top) - full.minY
    let window = NSWindow(contentRect: shown, styleMask: .borderless, backing: .buffered, defer: false)
    window.level = NSWindow.Level(rawValue: 23)
    window.isOpaque = true
    window.hasShadow = false
    window.ignoresMouseEvents = true
    window.collectionBehavior = [.canJoinAllSpaces, .stationary]
    let view = NSImageView(frame: NSRect(x: 0, y: full.minY - shown.minY, width: w, height: h))
    view.image = wall
    view.imageScaling = .scaleAxesIndependently
    let host = NSView(frame: NSRect(origin: .zero, size: shown.size))
    host.addSubview(view)
    window.contentView = host
    window.orderFrontRegardless()
    print("shown \(Int(shown.minX)) \(Int(screen.frame.maxY - shown.maxY)) \(Int(shown.width)) \(Int(shown.height))")
    fflush(stdout)
    app.run()

default:
    print("usage: glass-backdrop make|show|paste …")
    exit(1)
}
