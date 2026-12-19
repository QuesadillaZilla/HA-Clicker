<img src="Resources/AppIcon.png" width="128" alt="HA-Clicker icon">

# HA-Clicker

A menu bar remote for Google TV and Android TV on macOS, drawn in Liquid Glass like
Control Center. It talks to your TV through Home Assistant.

![The remote, the app drawer and the typing area](docs/images/hero.png)

See the [full tour with screenshots](docs/index.md).

## What you need

- A Mac with macOS 26 (Tahoe) or later.
- [Home Assistant](https://www.home-assistant.io) on your network, with the
  [Android TV Remote](https://www.home-assistant.io/integrations/androidtv_remote/)
  integration set up for each TV.
- To type on the TV: turn on **Enable IME** in that integration's options.

## Install

1. Download `HA-Clicker-<version>.dmg` from the
   [latest release](../../releases/latest).
2. Open the DMG and drag **HA-Clicker** into **Applications**.
3. Open HA-Clicker. Because the app isn't notarized by Apple, macOS blocks it the first
   time. Click **Done**, then go to **System Settings › Privacy & Security**. Scroll
   down and click **Open Anyway** next to HA-Clicker, then confirm.

   Or, in Terminal:

   ```bash
   xattr -dr com.apple.quarantine "/Applications/HA-Clicker.app"
   ```

The remote lives in the menu bar. Click its icon, or press ⌃⌥⌘R, to open it.

## Set up

On first launch Settings opens beside the remote with a short welcome. Enter:

- **Server**: your Home Assistant address, such as `https://homeassistant.local:8123`.
  Plain `http://` works only for local, private-network and Tailscale addresses.
- **Access token**: in Home Assistant, open your profile, go to **Security**, and
  create a long-lived access token (**Make a Token…** opens that page). HA-Clicker keeps it
  in your Keychain.
- **Remote** and **Media player**: the device's two entity IDs from the Android TV Remote
  integration, such as `remote.living_room_tv` and `media_player.living_room_tv`.

Click **Test Connection** to check the server, the token and both entities before you
save. If an entity isn't found, it lists the ones Home Assistant has so you can pick.

To add more devices, click the device's name on the remote and choose **Add Device…**. All devices
share one Home Assistant server.

## Using it

Hold an arrow or a volume key to repeat it. Hold OK, Back, Home or Play to send a long
press; their keyboard shortcuts do the same, unless the shortcut uses ⌘. The keyboard key opens a text box that types live into the field selected on
the TV. The grid key beside the volume keys opens the app drawer: click an app to open it
on the TV. Each device has its own apps, which you can change in Settings › Apps. Give
each app a link it opens, such as `netflix://` or `https://www.youtube.com`: Home
Assistant can no longer open many apps by their Android app ID. Add the app ID (such as
`com.netflix.ninja`) to show its icon, which comes from its Google Play listing, fetched
once and kept on your Mac.

| Key | Action |
|---|---|
| Arrows | Navigate |
| Return | Select (Enter while typing) |
| Delete | Back |
| Esc | Close the typing area or app drawer, then Settings, then the remote |
| Space | Play/Pause |
| H | Home |
| M | Mute |
| ⌘↑ ⌘↓ or = - | Volume up / down |
| ⌘K | Open or close the typing area |
| A | Open or close the app drawer |

These are the defaults. To change any of them, or the shortcut that opens the remote, go
to Settings › Keyboard Shortcuts, click a shortcut and press the new keys. Power has no
key until you give it one.

The remote hangs from the menu bar as a panel of glass, like Control Center. Settings
can show it in a popover instead, and sets how much glass shows (Off, Low, Medium, High, or
Custom with its own Transparency and Blur sliders), the remote's size (Small, Medium or Large),
keyboard shortcuts, and launch at login. With the remote open, ⌘+ and ⌘− change its size,
and ⌘[ and ⌘] its glass. Right-click the menu bar icon for Settings and Quit.
**About HA-Clicker** is in the menu under the device's name.

## Build from source

You need Xcode 26 with its Metal Toolchain
(`xcodebuild -downloadComponent MetalToolchain`).

```bash
./build.sh
```

```bash
open "build/HA-Clicker.app"
```

`./release.sh` builds a universal app (Apple silicon and Intel) from a clean tree and
packages it as a DMG in `dist/`, with that version's CHANGELOG section as release notes.

Builds are signed ad hoc, so after installing a new build macOS may ask once whether
HA-Clicker can use its Keychain item. Click Always Allow. If you click Deny, Settings
says so, and you can paste the token again.

For screenshots without touching your saved settings, build with `DEBUG=1 ./build.sh`
(only debug builds have these launch arguments), then run
`"build/HA-Clicker.app/Contents/MacOS/HAClicker" --preview --open [--show typing|apps|settings] [--scroll apps|devices|remote|shortcuts|connection]`
(`--preview` uses a placeholder token, so don't press Save in that mode).

## Privacy

HA-Clicker talks to the Home Assistant server you enter, and fetches each drawer app's icon
from its public Google Play page. It has no analytics and sends nothing anywhere else.

## License

HA-Clicker is free software, released under the [GNU General Public License v3.0](LICENSE).
You can use, study, share and change it. If you distribute a modified version, you must
release its source under the same license.

Copyright © 2026 QuesadillaZilla
