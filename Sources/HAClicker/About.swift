import AppKit

/// The system's About panel: icon, name, version and copyright from Info.plist, with a
/// line on what the app does, its license and where its source lives.
@MainActor
func showAboutPanel() {
    let center = NSMutableParagraphStyle()
    center.alignment = .center
    let base: [NSAttributedString.Key: Any] = [
        .font: NSFont.systemFont(ofSize: NSFont.smallSystemFontSize),
        .foregroundColor: NSColor.secondaryLabelColor,
        .paragraphStyle: center,
    ]
    let credits = NSMutableAttributedString(
        string: "A menu bar remote for Android and Google TV, through Home Assistant.\n\nFree software under the ",
        attributes: base)
    var link = base
    link[.link] = URL(string: "https://www.gnu.org/licenses/gpl-3.0.html")
    credits.append(NSAttributedString(string: "GNU General Public License v3.0", attributes: link))
    credits.append(NSAttributedString(string: ".\n\n", attributes: base))
    var repo = base
    repo[.link] = URL(string: "https://github.com/QuesadillaZilla/HA-Clicker")
    credits.append(NSAttributedString(string: "github.com/QuesadillaZilla/HA-Clicker", attributes: repo))

    // A menu bar app is never frontmost by itself; the panel would open behind other windows.
    NSApp.activate()
    NSApp.orderFrontStandardAboutPanel(options: [.credits: credits])
}
