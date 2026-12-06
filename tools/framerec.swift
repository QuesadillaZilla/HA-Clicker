// Records a screen region at display rate with ScreenCaptureKit and prints, per frame,
// its time and how much it changed from the previous frame (mean abs diff of luma).
// A smooth animation shows steadily shrinking changes at a steady frame interval;
// a stall shows as a 0 change mid-animation followed by a bigger jump.
// usage: rec <x> <y> <w> <h> <seconds>
import AppKit
import CoreMedia
import ScreenCaptureKit

let a = CommandLine.arguments.dropFirst().compactMap { Double($0) }
let rect = CGRect(x: a[0], y: a[1], width: a[2], height: a[3])
let seconds = a[4]

final class Out: NSObject, SCStreamOutput {
    var prev: [UInt8]?
    var t0: Double?
    func stream(_ stream: SCStream, didOutputSampleBuffer sb: CMSampleBuffer, of type: SCStreamOutputType) {
        guard type == .screen, let px = sb.imageBuffer else { return }
        // Skip frames the stream marks as idle (no change).
        if let info = (CMSampleBufferGetSampleAttachmentsArray(sb, createIfNecessary: false) as? [[SCStreamFrameInfo: Any]])?.first,
           let raw = info[.status] as? Int, SCFrameStatus(rawValue: raw) != .complete { return }
        CVPixelBufferLockBaseAddress(px, .readOnly)
        let w = CVPixelBufferGetWidth(px), h = CVPixelBufferGetHeight(px)
        let row = CVPixelBufferGetBytesPerRow(px)
        let base = CVPixelBufferGetBaseAddress(px)!.assumingMemoryBound(to: UInt8.self)
        var luma = [UInt8](repeating: 0, count: w * h)
        for y in 0..<h { for x in 0..<w {
            let p = base + y * row + x * 4
            luma[y * w + x] = UInt8((Int(p[2]) * 3 + Int(p[1]) * 6 + Int(p[0])) / 10)
        } }
        CVPixelBufferUnlockBaseAddress(px, .readOnly)
        let t = CMSampleBufferGetPresentationTimeStamp(sb).seconds
        if t0 == nil { t0 = t }
        var d = 0.0
        if let prev { for i in 0..<luma.count { d += Double(abs(Int(luma[i]) - Int(prev[i]))) }; d /= Double(luma.count) }
        prev = luma
        print(String(format: "%.4f %.2f", t - t0!, d))
    }
}

let out = Out()
Task {
    let content = try await SCShareableContent.current
    let display = content.displays.first { $0.frame.contains(rect.origin) } ?? content.displays[0]
    let filter = SCContentFilter(display: display, excludingWindows: [])
    let config = SCStreamConfiguration()
    config.sourceRect = CGRect(x: rect.minX - display.frame.minX, y: rect.minY - display.frame.minY,
                               width: rect.width, height: rect.height)
    config.width = Int(rect.width); config.height = Int(rect.height)
    config.minimumFrameInterval = CMTime(value: 1, timescale: 240)
    config.queueDepth = 8
    config.showsCursor = false
    let stream = SCStream(filter: filter, configuration: config, delegate: nil)
    try stream.addStreamOutput(out, type: .screen, sampleHandlerQueue: DispatchQueue(label: "rec"))
    try await stream.startCapture()
    try await Task.sleep(for: .seconds(seconds))
    try await stream.stopCapture()
    exit(0)
}
RunLoop.main.run()
