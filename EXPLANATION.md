# HA-Clicker: what it is and how it works

HA-Clicker is a small Mac menu bar app that controls a Google TV, in the spirit of the
Remote in iOS Control Center. Click the remote icon in the menu bar (or press the
shortcut) and a popover drops down with the controls.

## How a button press reaches the TV

```
Mac app ──HTTP(S)──► Home Assistant ──Android TV Remote integration──► Google TV
```

The app doesn't talk to the TV directly. It asks Home Assistant to do it:

- Navigation, power and typing use `remote.send_command`.
- Volume and mute use the `media_player` volume actions.

Presses are sent one at a time, in the order you made them. The app does not use
HomeKit. The iPhone Remote setup through HomeKit Bridge is a separate thing.

## What you need

- macOS 26 or later
- Home Assistant with the Android TV Remote integration paired to the TV
- A long-lived access token (Home Assistant profile > Security)
- The TV's `remote.` and `media_player.` entity IDs
- For typing: **Enable IME** in the integration's options

## What it does

- **Remote:** wheel with arrows and OK, Back, Home, Play/Pause, volume, mute, power.
- **Hold:** arrows and volume repeat; OK, Back, Home and Play/Pause send a long press.
- **Typing:** the keyboard button expands the popover downward. Text appears on the
  TV as you type; Delete, Enter and dictation are there too.
- **Several devices:** switch or add them from the device name at the top. They share one
  Home Assistant server and token.
- **Settings:** in a popover beside the working remote: style (popover or Glass panel),
  glass level (Off, Low, Medium, High, or Custom with transparency and blur), size (Small, Medium, Large), devices, server, Test Connection, keyboard shortcuts, launch at login.
- **Errors:** say what went wrong and what to do, with Retry for a press that failed.
- **Feedback:** a clicked button lights up briefly.

## Keyboard

| Key | Action |
|---|---|
| Arrows | Navigate |
| Return | Select (Enter while typing) |
| Delete | Back |
| Esc | Close the typing area, then Settings, then the remote |
| Space | Play/Pause |
| H | Home |
| M | Mute |
| ⌘↑ ⌘↓ or = - | Volume |
| ⌘K | Open or close typing |

The default shortcut to open the remote is ⌃⌥⌘R. It and every key on the remote can be
changed in Settings › Keyboard Shortcuts.

## Privacy and security

- The token is stored in the macOS Keychain. The server address and devices are stored in
  the app's preferences.
- Plain HTTP is allowed only to local, private-network and Tailscale addresses.
  Anything else needs HTTPS.
- The app is ad-hoc signed, so macOS may ask for Keychain access after a rebuild.
