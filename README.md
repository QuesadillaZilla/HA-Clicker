# TV Remote

macOS menu bar remote for Google TV, through Home Assistant's REST API.
Needs macOS 26+, Command Line Tools, and the Android TV Remote integration.

```bash
./build.sh
open "build/TV Remote.app"
```

On first run, enter your Home Assistant URL, a long-lived access token
(profile > Security) and your two entity IDs. The token is stored in the
Keychain. Click the TV name to switch TVs, add one, or reopen Settings. All TVs
share the same Home Assistant server and token; each needs its own entity IDs.

Hold arrows or volume to repeat (these act as soon as you press); hold OK, Back,
TV/Home or Play/Pause for a long press. The device button switches TVs and opens
Settings or Quit. Settings has Appearance (Automatic, Light, Dark), launch at login
and the shortcut that opens the remote (default ⌃⌥⌘R).

The keyboard button types live into the text box selected on the TV (needs
**Enable IME** in the Android TV Remote integration options).

| Key | Action |
|---|---|
| Arrows | Navigate |
| Return | Select (Enter while typing) |
| Esc / Delete | Back (Esc closes the typing area) |
| Space | Play/Pause |
| H | TV / Home |
| M | Mute |
| ⌘↑ ⌘↓ or = - | Volume up / down |
| ⌘K | Open or close the typing area |

Plain HTTP is accepted only for local, private-network and Tailscale addresses; use
HTTPS otherwise. The app is ad-hoc signed, so macOS may ask for Keychain access
after a rebuild.

For screenshots of a fresh build without a Keychain prompt:
`"build/TV Remote.app/Contents/MacOS/TVRemote" --preview --open [--show typing|settings] [-appearance light|dark]`
(`--preview` uses a placeholder token, so don't press Save in that mode.)
