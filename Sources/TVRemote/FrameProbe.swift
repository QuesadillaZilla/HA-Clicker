import AppKit
import QuartzCore

#if DEBUG

/// Testing only (`--bench`, debug builds): records how long the main thread takes between display
/// frames while the remote opens and closes. A long gap is a frame the animation
/// missed, which is what looks uneven.
@MainActor
final class FrameProbe: NSObject {
    private var link: CADisplayLink?
    private var last: CFTimeInterval = 0
    private var gaps: [Double] = []
    private var label = ""
    private var begin: CFTimeInterval = 0
    private var marks: [String] = []

    /// Notes when something happened, in ms from the start.
    func mark(_ name: String) {
        guard link != nil else { return }
        marks.append(String(format: "%@@%.0f", name, (CACurrentMediaTime() - begin) * 1000))
    }

    func start(_ label: String, on view: NSView) {
        self.label = label
        gaps = []
        marks = []
        last = 0
        begin = CACurrentMediaTime()
        link = view.displayLink(target: self, selector: #selector(tick(_:)))
        link?.add(to: .main, forMode: .common)
    }

    @objc private func tick(_ link: CADisplayLink) {
        if last > 0 {
            let gap = (link.timestamp - last) * 1000
            gaps.append(gap)
            if gap > 20 { mark(String(format: "gap%.0f", gap)) }
        }
        last = link.timestamp
    }

    /// Prints the frame gaps and how many were missed.
    func stop(work: Double) {
        link?.invalidate()
        link = nil
        let frame = gaps.min() ?? 16.7
        let missed = gaps.reduce(0) { $0 + max(0, Int(($1 / frame).rounded()) - 1) }
        let worst = gaps.max() ?? 0
        let line = String(format: "%@: call %.1f ms, frames %d, missed %d, worst gap %.1f ms  ",
                          label, work, gaps.count, missed, worst) + marks.joined(separator: " ")
        FileHandle.standardError.write((line + "\n").data(using: .utf8)!)
    }
}
#else
/// Release builds measure nothing.
@MainActor
final class FrameProbe {
    func mark(_ name: String) {}
}
#endif
