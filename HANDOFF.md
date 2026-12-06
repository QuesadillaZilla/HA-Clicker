# Handoff: TV Remote

Read [EXPLANATION.md](EXPLANATION.md) for what the app does.

## State
- Menu bar app, **System popover only**. Version 0.2.0, bundle ID `local.tvremote`.
- `/Applications/TV Remote.app` was installed from the popover-only build.
- Work after `a341a54` (tag `before-redesign`) is committed on `main`.
- `backups/` (gitignored) holds earlier app builds and the previous handoff.

## Build and install
`./build.sh` makes `build/TV Remote.app` with `swiftc` (Command Line Tools, no Xcode).
It hides a stale `module.modulemap` with a VFS overlay; SwiftPM does not work here.

The user installs it themselves:

    pkill -x TVRemote
    ditto "build/TV Remote.app" "/Applications/TV Remote.app"
    open "/Applications/TV Remote.app"

A rebuild can trigger a Keychain prompt, which only the user should answer.

## Code (Sources/TVRemote)
| File | Contents |
|---|---|
| `App.swift` | Status item, popover, persistent popover contents, preview and bench modes |
| `FrameProbe.swift` | Frame timing for `--bench` |
| `Views.swift` | `RootView`, `PanelChrome` (scale and theme), `RemoteView`, typing expander, key monitor |
| `Controls.swift` | `HoldButton` (repeat, long press), `GlassResponse` and `PressHighlight` |
| `KeyboardSheet.swift` | Typing area, `TextMirror` live typing, dictation |
| `SettingsView.swift` | Grouped form with a collapsed **Look** section |
| `Theme.swift` | `AppearanceChoice`, `ControlFill`, `Theme`, `ControlSurface` |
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
- No floating glass, no separate Settings window, no custom glass window.
- No Clear glass, tint or haptic feedback.
- A transparency slider was tried and reverted.
- Icons rather than words on Delete and Enter.

## Design rules
- The popover is the only glass; controls are vibrant fills, never `.glassEffect`.
- No painted rims, gradients, hex colours or scale/tilt press animations.

## Testing
    "build/TV Remote.app/Contents/MacOS/TVRemote" --preview --open [--show typing|settings|preview] [-appearance light|dark]

    "build/TV Remote.app/Contents/MacOS/TVRemote" --preview --bench

- `--bench` opens and closes the remote six times (activating the app) and prints, for
  each, the main-thread time of the call and the display frames missed. The first open
  after launch costs about 55 ms in macOS itself; a warm-up at launch didn't help.
- `--preview` skips the Keychain and network and doesn't take focus. It still reads
  saved preferences, so screenshots of Settings show the server address. Don't Save.
- Stop only the PID you started (`kill $!`), never by name.
- Capture only the app's window (`screencapture -x -o -l<window id>`).

## Not yet verified
- Press highlight, and keyboard expansion without jiggle, on the popover-only build.
- The **Look** section after the glass options were removed.
- Reduce Transparency, Increase Contrast, multiple displays.

## Loose ends
- `LIQUID_GLASS_BRIEF.md` is outdated: it describes window and floating modes.
- `Prototype/` is an early glass test app; keep or delete.
- `README.md` overlaps with `EXPLANATION.md`.
- Check `git remote -v` before assuming anything is pushed; nothing has been pushed by the agent.
