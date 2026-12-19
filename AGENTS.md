# AGENTS.md: picking up HA-Clicker

Start here if you're an agent (or a person) continuing this project. This file is the
short version: what the project is, how to build and test it, the rules for working with
its owner, where things stand, and what's next. The details live in:

- [EXPLANATION.md](EXPLANATION.md): what the app does and how a press reaches the TV.
- [HANDOFF.md](HANDOFF.md): the full engineering notes. Code map, bugs that must stay
  fixed, the owner's design decisions, design rules, testing and what's unverified.
  **Read "Keep these" and "User decisions" before changing any UI.**
- [README.md](README.md): the user-facing readme. [docs/index.md](docs/index.md): the
  GitHub Pages tour with screenshots. [CHANGELOG.md](CHANGELOG.md): release notes.

## What it is

HA-Clicker is a macOS menu bar remote for Google TV and Android TV. It sends commands
through Home Assistant's REST API to the Android TV Remote integration. It's a SwiftUI +
AppKit app with no dependencies, targeting macOS 26 (Liquid Glass), Swift 6 language mode.

- Bundle ID `io.github.quesadillazilla.haclicker`, version 1.0.0 (released).
- Open source, GPL-3.0. The repository is `github.com/QuesadillaZilla/HA-Clicker`
  (`origin`, public). Commits are authored as QuesadillaZilla with GitHub's
  noreply address (set in this repo's git config); the owner's real name must not
  appear anywhere in the project, its history or its images.
- Everything in `Sources/HAClicker/` is one module; HANDOFF.md has a file-by-file table.

How it talks to Home Assistant (`RemoteModel.swift`, `HomeAssistant.swift`):

| What | Service call |
|---|---|
| Buttons (arrows, OK, Back, Home, Play…) | `remote.send_command` with `command`; a long press adds `hold_secs: 0.8` |
| Volume and mute | `media_player.volume_up` / `volume_down` / `volume_mute` |
| Typing | `remote.send_command` with `command: "text:<string>"`; Delete sends `DEL`, several at once with `num_repeats` (needs **Enable IME** in the integration) |
| Opening an app (drawer) | `remote.turn_on` with `activity: <link>` |

## Build, run, release

Needs Xcode 26 (license accepted) and its Metal Toolchain
(`xcodebuild -downloadComponent MetalToolchain`). SwiftPM doesn't work here; use the script.

```bash
./build.sh                 # release build: build/HA-Clicker.app
DEBUG=1 ./build.sh         # adds the testing launch arguments below
ARCHS="arm64 x86_64" ./build.sh   # universal
./release.sh               # clean tree only: universal app + dist/HA-Clicker-<version>.dmg + notes
```

**The owner installs builds themselves.** Build, then give them this command; don't
run it yourself:

```bash
pkill -x HAClicker; sleep 1; ditto "build/HA-Clicker.app" "/Applications/HA-Clicker.app" && open "/Applications/HA-Clicker.app"
```

Always finish with a plain `./build.sh` (not DEBUG) before handing a build over.

## Testing without touching the owner's setup

Debug builds accept launch arguments (`App.swift`, `SettingsView.swift`):

```bash
build/HA-Clicker.app/Contents/MacOS/HAClicker --preview --open --activate \
  [--show typing|apps|settings] [--scroll remote|devices|apps|shortcuts|connection] \
  [-glassLevel off|low|medium|high|custom] [-size small|medium|large] \
  [-windowStyle popover|floating] [-appearance light|dark]
```

- `--preview` uses a placeholder token, never sends presses (`offline`), and skips the
  Keychain. **It still reads the owner's saved preferences and shares their prefs
  domain**: never press Save in it, and don't add anything that saves on its own without
  skipping it when `model.offline` is true (that flag means preview). Pass `-key value` arguments to override a preference for that run
  only; `tools/docs-shots.sh` shows how to pass a whole made-up device list.
- The preview window closes itself a couple of seconds after it loses focus: capture fast.
- Capture only the app's own windows: `screencapture -x -o -l<window id>`, with window IDs
  from `tools/windows.swift`. To show the glass, `tools/glass-backdrop.swift` puts a
  made-up wallpaper in a window right behind the remote, covering everything else but the
  menu bar, so capturing that area (`screencapture -R`) shows the glass and nothing of the
  Mac. Never capture the whole screen, and keep the owner's server
  address, token, entity names, email and custom shortcuts out of anything you save or
  publish. Window captures fail while the screen is locked (check before retrying).
- Synthetic key, mouse and scroll events don't reach the app from the agent's shell, so
  anything interactive (typing, clicking, holding keys) needs the owner to test it.
- Stop only the process you started (`kill $!`), never `pkill` by name.
- Before a test that could change preferences, back them up and compare afterwards:
  `defaults export io.github.quesadillazilla.haclicker <file>`.
- `tools/docs-shots.sh` regenerates every image in `docs/images` with demo settings
  (needs `DEBUG=1 ./build.sh` first and an unlocked screen). Look at each image before
  committing (a notification arriving mid-shot would be captured too); the remote is
  always dark, so there are no light-mode remote shots.

## Working with the owner

These are standing rules from the owner. Follow them unless they say otherwise.

- **Commit only when asked.** Don't push. Commit messages end with
  `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>` (or your own model's line).
- **Never answer Keychain prompts**: rebuilt (ad-hoc signed) apps can trigger one; the
  owner clicks Always Allow.
- **Don't edit the owner's saved preferences while their app is running.** If their saved
  data needs fixing, tell them what to change in Settings instead.
- They test on a real TV and report back briefly ("It opens", "doesn't work"). Ask
  precise yes/no questions about what they saw.
- They make the design calls. HANDOFF.md's "User decisions" lists what not to bring back.
- Plain, short explanations; they don't need code walkthroughs.

## Where things stand (December 2026)

Everything below is committed and pushed to `origin/main`, and installed by the owner:

- **App drawer** (`AppDrawer.swift`, `AppIcons.swift`, `TVApp` in `RemoteModel.swift`): a
  fourth button after Volume + (or **A**) opens a grid of the device's apps. Each app
  has a name, a link and an optional Android app ID (for its Google Play icon, cached in
  `~/Library/Caches/<bundle id>/AppIcons`; no logos ship with the app).
- **Settings › Apps**: labeled Name, Link and App ID fields per app, up/down arrows to
  reorder, **Add App** menu of built-in apps not yet listed, Restore Defaults. Renaming
  is in Settings only: the owner rejected a right-click rename in the drawer, and the
  drawer's Edit tile was removed at their request.
- **Long presses from the keyboard**: holding the shortcut for OK, Back, Home or
  Play/Pause for 0.4 s sends a long press; a tap sends on release (`beginHold` /
  `release` in `Views.swift`). Not for shortcuts with ⌘, whose key-up AppKit doesn't
  deliver. The owner confirmed it works for Return.
- **The GitHub page** (`docs/index.md`, `docs/images/`) and a README hero image.
- Test-only `--scroll <section>` for Settings screenshots, and the tools in `tools/`.

### Opening apps: what was learned the hard way

Home Assistant's Android TV Remote integration opens an app with `remote.turn_on` and
`activity`. A bare package name gets wrapped as `market://launch?id=…`, which Google broke
for many apps, and Home Assistant answers 200 even when nothing happens. So each built-in
app uses a **deep link the app itself registers**. To find one, read the app's manifest:

1. Get the APK or XAPK (APKMirror and APKPure block scripts; the owner downloads it).
2. Unzip it into an empty folder and parse the binary `AndroidManifest.xml` and
   `resources.arsc` (a small Python AXML reader is enough; run it with `python3 -I`, and
   never install or run anything from the APK).
3. Look for `<intent-filter>`s with `android.intent.action.VIEW` and a `<data
   android:scheme>` on an exported activity. BROWSABLE isn't required in practice.

Results on the owner's TV (Chromecast-class Google TV):

| App | Link | Result |
|---|---|---|
| YouTube | `https://www.youtube.com` | opens |
| Netflix | `netflix://` | opens |
| Spotify | `spotify://` | opens |
| Prime Video | `https://app.primevideo.com` | opens |
| Dropout | `vhxdropout://` (from its manifest) | opens; `https://www.dropout.tv` opened a browser |
| Wholphin | `wholphin://` (from its manifest) | opens; an `intent:` link did nothing |
| Hulu | `hulu://video/` (from its TV app's manifest) | opens, then shows "error playing this video" (one OK dismisses it). Every Hulu link goes to its player; no clean link exists |
| Jellyfin | `org.jellyfin.androidtv` (app ID) | doesn't open: it registers no link at all |
| Disney+, Plex, Apple TV | from Home Assistant's docs | untested |

## What's next (owner's open questions)

1. **ADB route** for apps no link can open cleanly (Jellyfin, Hulu). Proposed, not yet
   approved: an optional per-device "ADB player" field (the media player entity from
   Home Assistant's Android Debug Bridge integration); when set, the drawer opens apps with
   `media_player.select_source` and the app's App ID, falling back to the link otherwise.
   The owner needs to turn on debugging on the TV and add the integration first; trade-offs
   (network ADB security, some TVs dropping debugging after updates) were explained.
2. **Faster arrow repeat**, proposed and put off ("Not now"): speed up the repeat while an
   arrow is held by batching presses with `remote.send_command`'s `num_repeats` and a
   short `delay_secs`, as `.deleteMany` already does. Long presses can't do this: Home Assistant only holds for a fixed
   time, which overshoots.
3. **Published** (December 2026): the page is live at
   https://quesadillazilla.github.io/HA-Clicker/ (Pages from `main` `/docs`), and release
   `v1.0.0` carries `HA-Clicker-1.0.0.dmg`. For the next release: bump the version in
   `Resources/Info.plist`, add its CHANGELOG section, commit, run `./release.sh`, then
   `gh release create` as it prints. The app isn't notarized (no paid Apple account).
4. HANDOFF.md's "Not yet verified" list: several 1.0 features were never seen on a real
   screen (first-run welcome, Test Connection against a real server, About).
