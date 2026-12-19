import CoreGraphics

// Prints the window ID, width, height, x and y (points, top-left origin) of each
// on-screen window of one process, for
// `screencapture -x -o -l<id>`, which captures that window alone.
// Build: swiftc -O tools/windows.swift -o /tmp/windows
// Usage: windows <pid>
let pid = Int(CommandLine.arguments[1])!
let list = CGWindowListCopyWindowInfo(.optionOnScreenOnly, kCGNullWindowID) as! [[String: Any]]
for w in list where (w[kCGWindowOwnerPID as String] as? Int) == pid {
    let b = w[kCGWindowBounds as String] as! [String: Any]
    print(w[kCGWindowNumber as String]!, b["Width"]!, b["Height"]!, b["X"]!, b["Y"]!)
}
