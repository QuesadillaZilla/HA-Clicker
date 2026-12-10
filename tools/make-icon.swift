// Draws the app icon: the remote's D-pad, flat, in Home Assistant's light blue: a white
// pad with blue arrows and a select ring, in the macOS icon grid (an 824 pt squircle in a
// 1024 pt canvas).
// usage: swift tools/make-icon.swift Resources/AppIcon.icns
import AppKit
import SwiftUI

let blue = Color(red: 0x18 / 255, green: 0xBC / 255, blue: 0xF2 / 255)

/// The four arrows, drawn in the icon's 1024 pt space around its centre.
struct Arrows: Shape {
    func path(in rect: CGRect) -> Path {
        let c = CGPoint(x: rect.midX, y: rect.midY)
        let reach: CGFloat = 206, arm: CGFloat = 37
        var p = Path()
        for (dx, dy) in [(0.0, -1.0), (0, 1), (-1, 0), (1, 0)] {
            let tip = CGPoint(x: c.x + dx * reach, y: c.y + dy * reach)
            // The arms fall back towards the centre, either side of the tip.
            let back = CGPoint(x: tip.x - dx * arm, y: tip.y - dy * arm)
            p.move(to: CGPoint(x: back.x + dy * arm, y: back.y + dx * arm))
            p.addLine(to: tip)
            p.addLine(to: CGPoint(x: back.x - dy * arm, y: back.y - dx * arm))
        }
        return p
    }
}

struct Icon: View {
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 185, style: .continuous)
                .fill(blue)
                .frame(width: 824, height: 824)
            RoundedRectangle(cornerRadius: 140, style: .continuous)
                .fill(.white)
                .frame(width: 560, height: 560)
            Arrows()
                .stroke(blue, style: StrokeStyle(lineWidth: 20, lineCap: .round, lineJoin: .round))
            Circle()
                .stroke(blue, lineWidth: 20)
                .frame(width: 176, height: 176)
        }
        .frame(width: 1024, height: 1024)
    }
}

let out = URL(fileURLWithPath: CommandLine.arguments[1])
let work = FileManager.default.temporaryDirectory.appendingPathComponent("AppIcon.iconset")
try? FileManager.default.removeItem(at: work)
try FileManager.default.createDirectory(at: work, withIntermediateDirectories: true)

MainActor.assumeIsolated {
    for size in [16, 32, 128, 256, 512] {
        for scale in [1, 2] {
            let renderer = ImageRenderer(content: Icon())
            renderer.scale = CGFloat(size * scale) / 1024
            guard let image = renderer.cgImage else { fatalError("render failed") }
            let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])!
            let name = scale == 1 ? "icon_\(size)x\(size).png" : "icon_\(size)x\(size)@2x.png"
            try! png.write(to: work.appendingPathComponent(name))
        }
    }
}

let iconutil = Process()
iconutil.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
iconutil.arguments = ["-c", "icns", work.path, "-o", out.path]
try iconutil.run()
iconutil.waitUntilExit()
// Also a 1024 pt PNG for the README.
let png = out.deletingPathExtension().appendingPathExtension("png")
try? FileManager.default.removeItem(at: png)
try FileManager.default.copyItem(at: work.appendingPathComponent("icon_512x512@2x.png"),
                                 to: png)
print("Wrote \(out.path)")
