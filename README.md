# TV Remote

macOS menu bar remote for Google TV, through Home Assistant's REST API.
Needs macOS 14+, Command Line Tools, and the Android TV Remote integration.

```bash
./build.sh
open "build/TV Remote.app"
```

On first run, enter your Home Assistant URL, a long-lived access token
(profile > Security) and your two entity IDs. The token is stored in the
Keychain. Click the TV name to switch TVs, add one, or reopen Settings. All TVs
share the same Home Assistant server and token; each needs its own entity IDs.

Hold arrows or volume to repeat; hold Select, Back, Home or Play/Pause for a long
press. Settings has launch at login and the shortcut that opens the remote from
anywhere (default ⌃⌥⌘R). Move the app to Applications before enabling launch at login.

The keyboard button types into the text box selected on the TV (needs **Enable IME**
in the Android TV Remote integration options). Esc closes the field.

| Key | Action |
|---|---|
| Arrows | Navigate |
| Return | Select |
| Esc / Delete | Back |
| Space | Play/Pause |
| H | Home |
| M | Mute |
| - / = | Volume down / up |

Plain HTTP is accepted only for local, private-network and Tailscale addresses; use
HTTPS otherwise.
The app is ad-hoc signed, so macOS may ask for Keychain access after a rebuild.
