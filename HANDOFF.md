# Handoff: HA-Clicker

Read [AGENTS.md](AGENTS.md) first (the short version: rules, state, next steps), and
[EXPLANATION.md](EXPLANATION.md) for what the app does.

## State
- Menu bar app. Version 1.0.0, bundle ID `io.github.quesadillazilla.haclicker`. Renamed from "TV Remote" (`local.tvremote`) before
  1.0 so nobody loses settings to a later change: a new bundle ID means new prefs, a new
  Keychain item and a new login item. Two styles (Settings › Remote ›
  Style): **Glass panel** (the default since 1.0, the user's call: one panel of real Liquid
  Glass in a borderless window, `FloatingPanel.swift`, its glass 12.5 pt below the menu
  bar, level with the top of Control Center's modules) and **Popover** (the system `NSPopover`,
  anchored so its arrow's tip sits 3 pt below the menu bar, matched by eye to the user's other menu bar app).
- The user installs `/Applications/HA-Clicker.app` themselves; the old `TV Remote.app` should be
  deleted after the rename.
- Work after `a341a54` (tag `before-redesign`) is committed on `main`.
- `backups/` (gitignored) holds earlier app builds and the previous handoff.
- 1.0 ships one look, **Glyphs** (the user's call): the Regular and Clear glass options,
  Buttons (fill strength) and Edge highlight are gone. What's left in Settings › Remote:
  Style, Glass (Off, Low, Medium, High, Custom; the sliders show only under Custom),
  Size (Small, Medium, Large), Restore Defaults. Glass levels and three sizes replaced
  free sliders (the user's call, chosen from the canvas https://claude.ai/artifact/NaTtVB9qHoSHrr32vTqVrJ). Appearance moved to
  General as "Settings appearance", since the remote is always dark like Control Center.
- Distribution is open source on GitHub: `./release.sh` (refuses uncommitted changes,
  checks both architectures and the signature) builds a universal app,
  `dist/HA-Clicker-<version>.dmg` and `dist/notes-<version>.md` (that version's CHANGELOG
  section); README explains Gatekeeper's Open Anyway (ad-hoc signed,
  not notarized). Licensed GPL-3.0 (`LICENSE`). There's no git remote yet.

## Build and install
`./build.sh` makes `build/HA-Clicker.app` with `swiftc`, and compiles `*.metal` into
`Contents/Resources/default.metallib`, and copies `Resources/AppIcon.icns` (drawn by
`swift tools/make-icon.swift Resources/AppIcon.icns`, which also writes the README's PNG).
`ARCHS="arm64 x86_64" ./build.sh` builds universal. It needs Xcode (license accepted) and its Metal
Toolchain (`xcodebuild -downloadComponent MetalToolchain`).
It hides a stale `module.modulemap` with a VFS overlay; SwiftPM does not work here.

The user installs it themselves:

    pkill -x HAClicker
    ditto "build/HA-Clicker.app" "/Applications/HA-Clicker.app"
    open "/Applications/HA-Clicker.app"

A rebuild can trigger a Keychain prompt, which only the user should answer.

## Code (Sources/HAClicker)
| File | Contents |
|---|---|
| `App.swift` | Status item, popover or glass panel, a persistent remote in each, Settings popover, screenshot and bench modes |
| `FloatingPanel.swift` | The Glass panel window: placement under the icon, glass materializes (or the window fades, `PanelAppear`), closes on click elsewhere, grows downward |
| `FrameProbe.swift` | Frame timing for `--bench` |
| `Views.swift` | `RootView`, `PanelChrome` (scale and theme), `RemoteView`, typing expander, key monitor |
| `Controls.swift` | `HoldButton` (repeat, long press), `GlassResponse` and `PressHighlight` |
| `KeyboardSheet.swift` | Typing area, `TextMirror` live typing, dictation |
| `AppDrawer.swift` | App drawer: the device's apps (`TV.appList`, `TVApp`), opened with `remote.turn_on` and `activity` (a deep link: the integration wraps a bare package name in `market://launch?id=`, which Google broke for many apps) |
| `AppIcons.swift` | App icons from each package's Google Play listing (its `og:image`), cached in `~/Library/Caches/<bundle id>/AppIcons` |
| `SettingsView.swift` | Grouped form: Remote (look, live), Devices, Apps, Home Assistant (saved), General; Done or Cancel/Save |
| `Theme.swift` | `AppearanceChoice`, `WindowStyle`, `GlassTint`, `Theme`, `ControlSurface` |
| `EdgeSheen.swift`, `EdgeSheen.metal` | The faint fixed sheen on each filled control (always on), and `GlassRim` |
| `GlassRim.metal` | The rim of the clear glass panel |
| `RemoteModel.swift` | TVs, settings, serial press queue, key-to-command mapping |
| `HomeAssistant.swift` | REST calls, and plain-language errors (`explain`, HTTP statuses) |
| `Keychain.swift`, `HotKey.swift` | Token storage, Carbon hotkey |
| `Shortcuts.swift` | `Shortcut`, `RemoteAction` and their defaults, the open shortcut (migrates the old `hotKey` pref), `ShortcutRecorder` |
| `About.swift` | The system About panel with credits and the GPL link |

## Keep these (they fix real bugs)

- Settings is a popover of its own (`settingsPopover`, `SettingsRoot`) attached to the
  left of the remote's glass, in both styles, driven by `showingSettings`. The remote
  never moves or changes when Settings opens or closes, and keeps working beside it (no
  preview copy any more). Its key monitor skips only keys typed in Settings' window
  (`model.settingsWindow`). While both are open the popover is `.applicationDefined` and
  the panel stays open when Settings takes key (`NSApp.keyWindow == nil` check in
  `FloatingPanel.resignKey`); the app resigning active closes both.
- Each style has its own remote (`popoverHost`, `floatingHost`, each `RootView(style:open:)`
  with its own open subject), kept in its window for good. Switching styles cross-fades:
  the old window's glass goes as the new one's appears, and Settings is re-attached
  without animating. `FloatingPanel.drop` = -2 puts the panel's glass exactly on the
  popover's (checked by blending screenshots of both); the popover's content view reaches
  14 pt past its glass at the sides, hence the inset on Settings' anchor.
- Graphite accent (`graphiteAccent()` in App.swift), set in the argument domain so it is
  never saved.
- Closing the remote (click away, hotkey, losing focus) also closes Settings, like Cancel,
  so opening always starts on the remote (`didClose()`; the user asked for this).
- `popoverDidShow` re-applies the glass style and the background layer on every opening.
- Settings order once connected: Remote, Devices, Keyboard Shortcuts, Home Assistant, Test
  Connection, General. The whole "Remote Controls" row opens its list, not just the chevron.
- Resizing the open popover (Size, the typing area) resets its glass to the regular style
  at every step: `NSPopoverFrame _setAnchorPoint:reshape:` sets the glass's private
  `_variant` (20, popover glass), which KVO doesn't see and which comes after the window's
  resize notice. Setting the style back before each Core Animation commit still drew
  regular glass during the whole resize (recorded at display rate: the remote went
  frosted, then snapped clear), and doing it without animation made it flip every frame.
  `ClearGlassLock` (`App.swift`) replaces `set_variant:` on `NSGlassEffectView` and, for
  the popover's glass only, passes the clear style's variant through instead: recorded,
  the glass stays clear on every frame. Private API, so it checks the selectors exist;
  the run-loop observer in `attachContents` is the fallback. Changing the glass's class
  at run time made the popover drop its glass: don't.
- `didClose()` ignores a close while the remote is open: switching styles closes the
  old window as the new one opens, and its did-close notice arrives after.
- `ScaledLayout` animates Size between its three steps.
- `FloatingPanel` re-places itself on every resize: the hosting view grows the window
  rightward on its own, which pushed Settings off screen at large sizes.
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
- No tint or haptic feedback.
- No pointer-following light or press glow: tried, the user found it too flashy and not
  Apple-like. Only the faint, fixed edge highlight stays.
- Icons rather than words on Delete and Enter.
- Play is the same colour as Back and Home: its larger size sets it apart (the user's call).
- Layout is **Play first** (picked from the layout concepts canvas): Mute, TV and Power in the
  top bar as on the iOS Apple TV Remote; a 260x248 squircle pad (44 pt continuous corners)
  with stock chevron symbols and an outlined Select circle; Back and Home as
  64 pt circles around an 80 pt Play; Keyboard and volume as quiet icons (`QuietKey`) that
  light only while pressed. A press brightens an arrow, grows it 15% and springs it 5 pt
  outward; Select dips to 90%. Reduce Motion keeps only the colour change.
- Glyphs looks the same in light and dark mode, like Control Center (dark clear glass, white
  glyphs). Offered light glass with dark icons for light mode; the user chose to keep it like
  Control Center.
- No OK label: the centre button is plain (the option was removed; VoiceOver says Select).

## Design rules
- One glass surface per remote: the popover, or the panel (`glassPanel` in `Views.swift`,
  `.glassEffect(.clear, in: .rect(cornerRadius: 38 × scale))`). Controls are fills or bare
  glyphs, never `.glassEffect`. Settings is its own popover.
- The Glass panel's glass appears with the system's materialize transition
  (`PanelAppear.materialize`, the default): the glass is a layer of its own behind the
  controls, in a `GlassEffectContainer`, inserted and removed with
  `.glassEffectTransition(.materialize)` (0.35 s in, 0.25 s out); the window itself shows
  and hides at once. The controls look the same as with the glass applied to them
  (compared side by side, Regular and Glyphs). Don't animate one glass from `.identity` to
  `.regular`: the user saw its edge warp step from frame to frame (clearest left of the
  keyboard key over a busy background), though the main thread missed no frames.
  The curve is `.easeInOut`, not a spring: measured at display rate, a spring's first frame
  popped the warp and its steps were 2-4x less even. Duration matters: 0.3 s and 0.5 s
  were both rougher than 0.35 s. Flattening the controls (`compositingGroup`), holding
  the rim back, or starting the glass a frame after the window made no difference.
  `tools/framerec.swift` (ScreenCaptureKit, every frame of a screen region; compile with
  `swiftc -O tools/framerec.swift -o /tmp/framerec`, run `framerec x y w h seconds` during
  `--bench`) and `tools/framerec-analyse.py` score missed frames and roughness per opening;
  `screencapture -v` drops too many frames to judge smoothness.
- **Glass** (Settings › Remote; `GlassLevel` in `Theme.swift`, stored as `glassLevel`, since
  an older build left a stale `glass` pref). Off, Low, Medium and High are set looks
  (`preset`: transparency 0 / 0.12 / 0.28 / 0.6, blur 0 / 0.5 / 0.23 / 0); Medium, the
  default, is the user's own setting. Custom uses `transparency` (0.1-0.9) and `blur` (0-1),
  and they are kept while another level is picked, so Custom comes back as last set (the
  user's call; until first set they are Medium's). Prefs from before
  levels are mapped once on read (`savedGlass`): Solid is Off, matching slider values a
  level, others Custom. `effectiveTransparency`/`effectiveBlur` give what is drawn; the app
  watches all three with `CombineLatest3`. ⌘[ and ⌘] step through Off to High
  (`stepGlass`), and from Custom go to the next level past its transparency.
- **Size** (`RemoteSize`: Small 60%, Medium 75%, Large 90%, stored as `size`; an old free
  `scale` maps to the nearest). ⌘+ and ⌘− step it. Both pairs of keys are handled in
  `handleLook` only when no remote shortcut uses them, and beep at either end.
- **Right-click on the menu bar icon** (or Control-click) shows Settings… and Quit
  (`showStatusMenu`), set on the status item only while it shows, so a left click
  still opens the remote.
- Transparency works in both styles. Popover: a `windowBackgroundColor`
  layer on the hosting view (`updateBackdrop()` in `App.swift`), resolved in darkAqua. A
  SwiftUI fill doesn't work: the popover blends SwiftUI content with its glass, so it never
  gets solid. `hasFullSizeContent` lets the layer cover the arrow. Glass panel: a rounded
  fill inside the glass shape (`GlassPanel`), since a layer on the whole view would fill the
  transparent margin. Off under Reduce Transparency, where the system glass is opaque.
- **Blur** (in 1.0, the user's call; Settings › Remote under Custom, or a level's preset; stored as `blur`, 0-1;
  `-blur 0.6` for testing). Liquid Glass has no public blur amount, so `BackdropBlurView`
  (`Blur.swift`) is a private `CABackdropLayer` (window-server aware, as in
  `NSVisualEffectView`) with a `gaussianBlur` `CAFilter`, up to 30 pt on a squared curve (`radius(for:)`: linear
  spent all the visible change in the first 30%), behind the glass.
  Popover: added to the window's frame view below its `NSGlassEffectView`
  (`updatePopoverGlass()`), clipped to the popover's shape like the backdrop layer. Glass
  panel: `BackdropBlur` in `GlassPanel`, clipped to the glass shape. The window server's own
  blur (`SLSSetWindowBackgroundBlurRadius`) was tried first and blurred the whole window
  rectangle, margin included.
- The glass is clear glass. Popover: the popover's own `NSGlassEffectView` (the window's
  frame view's subview) gets `.style = .clear` and darkAqua (`updatePopoverGlass()`, run
  after each `popover.show` and in `popoverDidShow`. The popover keeps one glass view for
  every opening; the first time it has drawn as regular glass before the style is set, so
  `popoverDidShow` takes it out and puts it back once, which redraws it clear). Glass panel:
  `.glassEffect(.clear)`, plus `GlassRim.metal` drawn over the glass: a thin lens rim lit
  from above-left, the glass's thickness glowing inside the top edge, and a soft shade
  inside the bottom one.
- **Glyphs** (picked from the canvas's Control Center row, "Glyphs on clear glass"; the only
  look since 1.0): only the pad has a fill; every other button has no plate (`GlyphPress`). One icon system (`Glyph` in `Views.swift`),
  matched to Control Center: stock SF Symbols only, the chevrons included, filled wherever the
  symbol has a fill (`playpause.fill`, `house.fill`, `speaker.slash.fill`, `keyboard.fill`,
  `speaker.minus/plus.fill`, `tv.fill`; power and back have none), all semibold, sizes 18 / 22
  / 28 and 22 for chevrons; the Select ring is the one drawn shape (2.4 stroke). Every glyph
  uses the same primary ink (Power white, arrows not dimmed). History: a first mix of
  regular-weight filled and semibold outline symbols with hand-drawn chevrons looked uneven;
  all-outline looked unlike macOS; this version follows the stock icons. A press shrinks the glyph to 86% and swells a soft
  blurred disc of light behind it. A faint shadow keeps white glyphs readable over bright
  windows.
- Glyphs is drawn as a **Control Center module**, in light mode too: clear glass in the dark
  appearance (popover: the `NSGlassView`'s `appearance` set to darkAqua in
  `updatePopoverGlass()`, not while Settings shows; panel: `.environment(\.colorScheme, .dark)`
  outside `glassPanel` in `RemoteContent`), white content, and the pad as a 14% white wash
  (`GlassTint.tileWhite`) instead of glass of its own. Tinting light glass grey
  (`tintColor` / `Glass.tint`) was tried first: it barely darkens at any strength.
  The popover's background layer is resolved in darkAqua (`updateBackdrop`), or it is a
  near-white fill under white glyphs (a real bug the user hit in light mode).
  Benchmarked: no missed frames in either style.
- No painted rims (except the clear panel's `GlassRim`), gradients, hex colours or scale/tilt press animations.
- In the typing area only the text field has a plate (`Theme.field`, a vibrant
  `.tertiary`; `.fill` styles are flat greys that ignore the glass). Delete and Enter are
  bare glyphs like every other key.
- The edge sheen (always on since 1.0; was the Edge highlight setting): a static Metal sheen (`EdgeSheen.metal`) along each control's top edge, fainter at the bottom, from
  the shape's SDF normal; 1.8x in light mode. Presses use the plain `PressHighlight`.
- Errors say what happened and what to do (`HomeAssistant.explain` for network errors, the
  HTTP statuses in `send`). A failed press can be resent from the banner's Retry
  (`model.retryKey`, cleared by any change to `error`); the banner then stays 8 s, not 4.
- Network: plain HTTP only where `Settings.isPrivate` allows it. ATS is off
  (`NSAllowsArbitraryLoads`): `NSAllowsLocalNetworking` blocked Tailscale's 100.x
  addresses with error -1022 ("Can't reach Home Assistant"), and ATS can't name an IP range.
  `HomeAssistant` uses its own session that never follows redirects, so the token goes
  only to the address in Settings, which `Settings.server` cuts to scheme, host and port.
  Settings warns that http:// sends the token unencrypted.
- Accessibility: errors are announced to VoiceOver as they appear (`RemoteModel.error`);
  keys with a long press (Home, Select) have a Long Press VoiceOver action; the device
  menu opens below its button when opened from the keyboard, at the pointer for a click.
- Shortcuts compare by key code and modifiers only, and show names from the current
  keyboard layout. A remote key can't take the open-remote shortcut (the recorder beeps);
  recording the open-remote shortcut takes it from any remote key. If another app holds
  it, Settings says so under Open remote (`openShortcutTaken`).
  An unreachable server shows "Can’t connect" under the TV's name.
- Tried and rejected: `.glassEffect` on controls (nested glass draws flat inside the
  popover), and a red/blue chromatic fringe (the user disliked it).

## Testing
The testing launch arguments exist only in debug builds: `DEBUG=1 ./build.sh`. The plain
build (what gets installed) and `release.sh` leave them out. Swift 6 language mode.

    "build/HA-Clicker.app/Contents/MacOS/HAClicker" --preview --open [--activate] [--show typing|apps|settings] [--scroll remote|devices|apps|shortcuts|connection] [-appearance light|dark] [-glassLevel off|low|medium|high|custom] [-size small|medium|large] [-transparency 0.1...0.9] [-blur 0...1] [-windowStyle popover|floating]

    "build/HA-Clicker.app/Contents/MacOS/HAClicker" --preview --bench

- `--bench` opens and closes the remote six times (activating the app) and prints, for
  each, the main-thread time of the call and the display frames missed. The first open
  after launch costs about 55 ms in macOS itself; a warm-up at launch didn't help.
- `--activate` lets a preview take focus. Synthetic mouse events are blocked in the agent's
  shell (no Accessibility permission), so hover and clicks need a real mouse.
- `--preview` skips the Keychain and network and doesn't take focus. It still reads
  saved preferences, so screenshots of Settings show the server address. Don't Save.
  `tools/docs-shots.sh` passes made-up settings as launch arguments instead, for the
  images in `docs/`.
- Stop only the PID you started (`kill $!`), never by name.
- Capture only the app's window (`screencapture -x -o -l<window id>`).

## Not yet verified
- App drawer links: [AGENTS.md](AGENTS.md) has the table of which links open which app on
  the user's TV, and how to read an app's manifest for its link. Untested: Disney+, Plex,
  Apple TV. The typing area and drawer share the space below the bottom row: opening one
  closes the other (`RemoteModel.typing` and `showingApps`). No logos ship with the app; a
  link or a package without a listing keeps its monogram.
- The 1.0 additions, never seen on screen (screen capture was refused in that session):
  the welcome, Test Connection against a real server, the Keyboard Shortcuts section and
  recorder, About. Shortcut prefs live in `keys` (changed actions only) and `openShortcut`.

- With a real mouse: clicking between the remote and Settings in both styles, clicking
  another app (both close), the hotkey, and the cross-fade when switching Style from
  Settings (screenshot mode can't switch styles live).
- Glyphs: the glass panel style (only the popover was captured), its press glow, and frame
  timing (the display slept during the bench).
- Press highlight, and keyboard expansion without jiggle, on the popover-only build.
- Transparency with Reduce Transparency and Increase Contrast turned on.
- The Retry button and the new error copy against a real unreachable server.
- The universal build on an Intel Mac, and the DMG on a Mac that has never run the app
  (Gatekeeper's Open Anyway, the local-network prompt).
- Glass panel: closing on a click elsewhere, the menu bar icon toggling it, and opening with
  the hotkey while another app is active (one bench run saw the panel lose focus and close
  itself 235 ms after opening; the rerun was clean).
- Reduce Transparency, Increase Contrast, multiple displays.

## Loose ends
- `README.md` (for users) overlaps with `EXPLANATION.md`.
- Check `git remote -v` before assuming anything is pushed; nothing has been pushed by the agent.
