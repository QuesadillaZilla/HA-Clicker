import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

// Lays window captures side by side, bottom-aligned, on a soft Home Assistant-blue
// gradient with a shadow under each: the framed screenshots in docs/images.
// Build: swiftc -O tools/frame-shot.swift -o /tmp/frame-shot
// Usage: frame-shot <out.png> <light|dark> <capture.png>…
let args = CommandLine.arguments
guard args.count >= 4 else {
    print("usage: frame-shot <out.png> <light|dark> <capture.png>…")
    exit(1)
}
let out = URL(fileURLWithPath: args[1])
let dark = args[2] == "dark"
let images: [CGImage] = args.dropFirst(3).map { path in
    guard let src = CGImageSourceCreateWithURL(URL(fileURLWithPath: path) as CFURL, nil),
          let image = CGImageSourceCreateImageAtIndex(src, 0, nil) else {
        print("can't read \(path)")
        exit(1)
    }
    return image
}
let pad = 140.0, gap = 90.0
let width = images.reduce(0) { $0 + Double($1.width) } + gap * Double(images.count - 1) + pad * 2
let height = Double(images.map(\.height).max()!) + pad * 2
let space = CGColorSpace(name: CGColorSpace.sRGB)!
let ctx = CGContext(data: nil, width: Int(width), height: Int(height), bitsPerComponent: 8, bytesPerRow: 0,
                    space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!

let colors: [CGColor] = dark
    ? [CGColor(srgbRed: 0.05, green: 0.22, blue: 0.36, alpha: 1), CGColor(srgbRed: 0.02, green: 0.07, blue: 0.14, alpha: 1)]
    : [CGColor(srgbRed: 0.80, green: 0.93, blue: 0.99, alpha: 1), CGColor(srgbRed: 0.55, green: 0.80, blue: 0.95, alpha: 1)]
let gradient = CGGradient(colorsSpace: space, colors: colors as CFArray, locations: [0, 1])!
ctx.drawLinearGradient(gradient, start: CGPoint(x: 0, y: height), end: CGPoint(x: width, y: 0), options: [])

var x = pad
for image in images {
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -24), blur: 70, color: CGColor(gray: 0, alpha: dark ? 0.55 : 0.30))
    ctx.draw(image, in: CGRect(x: x, y: pad, width: Double(image.width), height: Double(image.height)))
    ctx.restoreGState()
    x += Double(image.width) + gap
}

let dest = CGImageDestinationCreateWithURL(out as CFURL, UTType.png.identifier as CFString, 1, nil)!
CGImageDestinationAddImage(dest, ctx.makeImage()!, [kCGImagePropertyDPIWidth: 144, kCGImagePropertyDPIHeight: 144] as CFDictionary)
CGImageDestinationFinalize(dest)
