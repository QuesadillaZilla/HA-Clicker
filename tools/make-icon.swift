// Draws the app icon: the remote's click wheel, white glyphs on a light wash, on dark
// glass, in the macOS icon grid (an 824 pt squircle in a 1024 pt canvas).
// usage: swift tools/make-icon.swift Resources/AppIcon.icns
import AppKit
import SwiftUI

struct Icon: View {
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 185, style: .continuous)
                .fill(LinearGradient(colors: [Color(white: 0.30), Color(white: 0.11)],
                                     startPoint: .top, endPoint: .bottom))
                .overlay {
                    // The glass's edge catching the light.
                    RoundedRectangle(cornerRadius: 185, style: .continuous)
                        .strokeBorder(LinearGradient(colors: [.white.opacity(0.35), .white.opacity(0.04)],
                                                     startPoint: .top, endPoint: .bottom), lineWidth: 4)
                }
                .frame(width: 824, height: 824)
                .shadow(color: .black.opacity(0.35), radius: 14, y: 8)
            // The pad, as on the remote: a squircle washed with white.
            RoundedRectangle(cornerRadius: 150, style: .continuous)
                .fill(.white.opacity(0.14))
                .overlay {
                    RoundedRectangle(cornerRadius: 150, style: .continuous)
                        .strokeBorder(.white.opacity(0.10), lineWidth: 2)
                }
                .frame(width: 600, height: 572)
            ForEach([("chevron.up", 0.0, -196.0), ("chevron.down", 0, 196),
                     ("chevron.left", -204, 0), ("chevron.right", 204, 0)], id: \.0) { name, x, y in
                Image(systemName: name)
                    .font(.system(size: 92, weight: .semibold))
                    .foregroundStyle(.white)
                    .offset(x: x, y: y)
            }
            Circle()
                .strokeBorder(.white, lineWidth: 16)
                .frame(width: 200, height: 200)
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
try FileManager.default.copyItem(at: work.appendingPathComponent("icon_512x512@2x.png"),
                                 to: out.deletingPathExtension().appendingPathExtension("png"))
print("Wrote \(out.path)")
