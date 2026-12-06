# Handoff: TV Remote

Read [EXPLANATION.md](EXPLANATION.md) for what the app does.

## State
- Menu bar app. Version 0.2.0, bundle ID `local.tvremote`. Two styles (Settings › Remote ›
  Style): **Popover** (default, the system `NSPopover`) and **Glass panel** (one panel of real
  Liquid Glass in a borderless window, `FloatingPanel.swift`).
- `/Applications/TV Remote.app` was installed from the popover-only build.
- Work after `a341a54` (tag `before-redesign`) is committed on `main`.
- `backups/` (gitignored) holds earlier app builds and the previous handoff.

## Build and install
`./build.sh` makes `build/TV Remote.app` with `swiftc`, and compiles `*.metal` into
`Contents/Resources/default.metallib`. It needs Xcode (license accepted) and its Metal
Toolchain (`xcodebuild -downloadComponent MetalToolchain`).
It hides a stale `module.modulemap` with a VFS overlay; SwiftPM does not work here.

The user installs it themselves:

    pkill -x TVRemote
    ditto "build/TV Remote.app" "/Applications/TV Remote.app"
    open "/Applications/TV Remote.app"

A rebuild can trigger a Keychain prompt, which only the user should answer.

## Code (Sources/TVRemote)
| File | Contents |
|---|---|
| `App.swift` | Status item, popover or glass panel, persistent contents moved between them, preview and bench modes |
| `FloatingPanel.swift` | The Glass panel window: placement under the icon, shows and hides at once while the glass materializes and dissolves (`GlassPanel` in `Views.swift`), closes on click elsewhere, grows downward |
| `FrameProbe.swift` | Frame timing for `--bench` |
| `Views.swift` | `RootView`, `PanelChrome` (scale and theme), `RemoteView`, typing expander, key monitor |
| `Controls.swift` | `HoldButton` (repeat, long press), `GlassResponse` and `PressHighlight` |
| `KeyboardSheet.swift` | Typing area, `TextMirror` live typing, dictation |
| `SettingsView.swift` | Grouped form: Remote (look, live), TVs, Home Assistant (saved), General; Done or Cancel/Save |
| `Theme.swift` | `AppearanceChoice`, `ControlFill`, `Theme`, `ControlSurface` |
| `GlassLight.swift`, `GlassLight.metal` | Light effects: pointer tracking and the shader |
| `RemoteModel.swift` | TVs, settings, serial press queue, key-to-command mapping |
| `HomeAssistant.swift` | REST calls |
| `Keychain.swift`, `HotKey.swift`, `HouseIcon.swift` | Token storage, Carbon hotkey, Home icon |

## Keep these (they fix real bugs)
- Popover jiggle: sizes are rounded to whole points (`RevealLayout`, `ScaledLayout`),
  and `popover.animates` is off while open (`popoverDidShow`), restored before closing.
- The remote is built once (`attachContents()`) and stays in the popover between
  openings, so opening only shows a view that is already drawn (about 7 ms of main-thread
  work instead of 20-25, and no dropped frames). It is rebuilt only after closing with
  Settings open. Because the views stay alive, the keyboard monitor and holds follow
  `model.panel` (open/closed), not onAppear/onDisappear; don't assign `@Published`
  values on open, since even an unchanged value redraws the remote.
- `open()` calls `popover.show` before activating the app, so the animation starts at once.
- `sizingOptions = [.preferredContentSize]` lets the popover follow the SwiftUI size.

## User decisions (don't bring these back unasked)
- No separate Settings window.
- Glass panel style: **one full panel**, never separate floating glass buttons (the user
  said so explicitly). Controls on the panel are vibrant fills, as on the popover.
- No Clear glass, tint or haptic feedback.
- No Clear glass variant. Transparency is a solid fill over the system glass (below).
- Icons rather than words on Delete and Enter.

## Design rules
- One glass surface per remote: the popover, or the panel (`glassPanel` in `Views.swift`,
  `.glassEffect(.regular, in: .rect(cornerRadius: 38 × scale))`). Controls are vibrant fills,
  never `.glassEffect`. Settings in panel style sits on its own glass card.
- The Glass panel opens by materializing its glass (`.identity` → `.regular`, 0.35 s smooth)
  rather than fading the window; it dissolves over 0.22 s, then the window hides. Compared
  frame by frame against a window fade-and-drop: equally smooth (0 missed frames after the
  first opening), and it looks like system glass appearing.
- Transparency applies to the popover only (hidden in panel style): the backdrop layer covers
  the whole hosting view, which in panel style includes the transparent margin.
- **Transparency** (Settings › Remote, default 1 = system glass) is a
  `windowBackgroundColor` layer on the hosting view (`updateBackdrop()` in `App.swift`),
  resolved in the popover's appearance. A SwiftUI fill doesn't work: the popover blends
  SwiftUI content with its glass, so it never gets solid. `hasFullSizeContent` lets the
  layer cover the arrow. It can't make the glass clearer than the system's.
- No painted rims, gradients, hex colours or scale/tilt press animations.
- OK, the device icon and Enter use a vibrant fill one step stronger than the other
  controls (`Theme.okFill`); `.fill` styles are flat greys that ignore the glass.
- **Light effects** (Settings › Remote, on by default): a Metal shader lights each control's
  rim and surface nearest the pointer and blooms from the click point on a press (in place
  of the flat press brighten). The pointer is tracked once on `RemoteView` in the "remote"
  coordinate space (`GlassPointer`); only the light layers observe it. Off under Reduce
  Motion for the bloom.
- Tried and rejected: `.glassEffect` on controls (nested glass draws flat inside the
  popover), and a red/blue chromatic fringe (the user disliked it).

## Testing
    "build/TV Remote.app/Contents/MacOS/TVRemote" --preview --open [--show typing|settings|preview] [-appearance light|dark] [-transparency 0...1] [-windowStyle popover|floating]

    "build/TV Remote.app/Contents/MacOS/TVRemote" --preview --bench

- `--bench` opens and closes the remote six times (activating the app) and prints, for
  each, the main-thread time of the call and the display frames missed. The first open
  after launch costs about 55 ms in macOS itself; a warm-up at launch didn't help.
- `--activate` lets a preview take focus. Synthetic mouse events are blocked in the agent's
  shell (no Accessibility permission), so hover and clicks need a real mouse.
- `--preview` skips the Keychain and network and doesn't take focus. It still reads
  saved preferences, so screenshots of Settings show the server address. Don't Save.
- Stop only the PID you started (`kill $!`), never by name.
- Capture only the app's window (`screencapture -x -o -l<window id>`).

## Not yet verified
- Press highlight, and keyboard expansion without jiggle, on the popover-only build.
- Transparency with Reduce Transparency and Increase Contrast turned on.
- Light effects with a real mouse (rendering was checked with an injected pointer).
- Glass panel: closing on a click elsewhere, the menu bar icon toggling it, and opening with
  the hotkey while another app is active (one bench run saw the panel lose focus and close
  itself 235 ms after opening; the rerun was clean).
- Reduce Transparency, Increase Contrast, multiple displays.

## Loose ends
- `LIQUID_GLASS_BRIEF.md` is outdated: it describes window and floating modes.
- `Prototype/` is an early glass test app; keep or delete.
- `README.md` overlaps with `EXPLANATION.md`.
- Check `git remote -v` before assuming anything is pushed; nothing has been pushed by the agent.
