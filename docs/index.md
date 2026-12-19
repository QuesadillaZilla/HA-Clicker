---
title: HA-Clicker
description: A menu bar remote for Google TV and Android TV on macOS, through Home Assistant.
---

<p align="center">
  <img src="images/icon.png" width="128" alt="HA-Clicker icon">
</p>

<h1 align="center">HA-Clicker</h1>

<p align="center">
  <b>Your TV's remote, in your Mac's menu bar.</b><br>
  A remote for Google TV and Android TV, drawn in Liquid Glass like Control Center,<br>
  that talks to your TV through Home Assistant.
</p>

<p align="center">
  <a href="https://github.com/QuesadillaZilla/HA-Clicker/releases/latest"><b>Download for macOS</b></a>
  ·
  <a href="https://github.com/QuesadillaZilla/HA-Clicker">Source code</a>
  ·
  Free and open source (GPL-3.0)
</p>

![The remote, the app drawer and the typing area](images/hero.png)

---

## Why HA-Clicker

The TV remote is never where you left it, and your phone's remote app means unlocking your
phone, finding the app and waiting for it to connect. If you're at your Mac, the remote is
now one click away in the menu bar, or one keystroke from any app.

- **Everything a remote does.** D-pad, OK, Back, Home, Play/Pause, volume, mute and power.
- **Long presses and repeats.** Hold an arrow or volume to repeat it; hold OK, Back, Home or
  Play for the long press that opens menus and options.
- **Type on the TV with your keyboard.** No more pecking out passwords and searches one
  letter at a time with the D-pad.
- **Open apps in one click.** An app drawer with Netflix, YouTube, Plex and the rest, with
  their real icons.
- **The whole thing from the keyboard.** Every button has a shortcut, and you can change all
  of them.
- **Several TVs.** Switch between the living room and the bedroom from the remote's title.
- **Feels like part of macOS.** It hangs from the menu bar in Liquid Glass, like a Control
  Center module.
- **Private.** It talks only to your own Home Assistant server.

---

## A remote that feels at home on your Mac

Click the menu bar icon, or press **⌃⌥⌘R** from any app, and the remote drops down from the
menu bar. Click anywhere else, or press **Esc**, and it's gone.

It comes in two styles: a **Glass panel** that hangs from the menu bar like a Control Center
module, and a classic **Popover** with an arrow to its menu bar icon.

![The Popover style](images/popover.png)

Like a Control Center module, it's white on dark glass whatever your Mac's appearance, and
it comes in three sizes, Small, Medium and Large, so it can be a discreet corner of the screen
or a remote you can hit without looking.

![Small, Medium and Large](images/sizes.png)

The glass is yours to tune: **Off** for a solid remote, **Low**, **Medium** or **High** for
more of your desktop showing through, or **Custom** with its own transparency and blur.
With the remote open, **⌘+** and **⌘−** change its size and **⌘[** and **⌘]** its glass.

![The glass at Off, Low, Medium and High](images/glass.png)

*Off, Low, Medium and High over the same wallpaper. The glass is real: the colors and
stripes behind the remote bend and blur through it, the way they would over your desktop.
Every screenshot on this page is the app's own glass over a made-up wallpaper.*

---

## Type on the TV

Searching for a show, signing in, entering a Wi-Fi password: anything that needs typing
is painful with a D-pad. Click the keyboard key (or press **⌘K**) and a text box opens
below the remote. What you type appears live in the text field selected on the TV,
letter by letter, and **Return** sends Enter.

![The typing area](images/typing.png)

> Typing needs **Enable IME** turned on in the Android TV Remote integration's options in
> Home Assistant.

---

## Open apps in one click

The grid key beside the volume keys (or **A**) opens the app drawer. Click an app and it opens
on the TV, whatever was on screen before.

![The app drawer](images/apps.png)

Each device has its own list. It starts with the common streaming apps, YouTube, Netflix,
Prime Video, Disney+, Hulu, Plex, Spotify, Apple TV and more, and you can add, remove,
rename and reorder them in **Settings › Apps**.

Each app opens through a link it registers on the TV, such as `netflix://`. Home Assistant
can no longer open many apps by their Android app ID, so the built-in apps come with the
links they register, several of them read from the apps themselves. The icons come from each app's Google Play listing,
fetched once and kept on your Mac.

---

## Every button on the keyboard

With the remote open, the keyboard drives the TV. Hold a key the way you'd hold a button:
arrows and volume repeat, and OK, Back, Home and Play send a long press.

| Key | Action |
|---|---|
| Arrows | Navigate |
| Return | OK (Enter while typing) |
| Delete | Back |
| Space | Play/Pause |
| H | Home |
| M | Mute |
| ⌘↑ ⌘↓, or = and - | Volume up and down |
| ⌘K | Open or close the typing area |
| A | Open or close the app drawer |
| Esc | Close the typing area or app drawer, then Settings, then the remote |
| ⌃⌥⌘R | Open the remote from any app |

These are the defaults. In **Settings › Keyboard Shortcuts**, click any shortcut and press
the new keys. Power has no key until you give it one, so it's never pressed by accident.

![Keyboard Shortcuts in Settings](images/settings-shortcuts.png)

---

## Settings

Settings opens beside the remote, so you can see each change as you make it. The look of the
remote applies as you change it; devices, apps and the connection wait for **Save**. Settings
follows your Mac's light or dark appearance, or one you choose.

![The remote's look in Settings](images/settings-remote.png)

**Devices.** Add as many TVs and streaming boxes as you have, each with its own name, an
optional subtitle and its two Home Assistant entities. Switch between them from the
remote's title.

![Devices in Settings](images/settings-devices.png)

**Apps.** Each app has a name for the drawer, the link that opens it, and its Android app ID
for the icon. Arrows set the drawer's order, and **Add App** offers the built-in apps you
haven't added yet.

![Apps in Settings](images/settings-apps.png)

**Home Assistant.** Your server's address and an access token, kept in your Mac's Keychain.
**Test Connection** checks the server, the token and both entities before you save, and if
an entity isn't found, it lists the ones Home Assistant has so you can pick the right one.

![The Home Assistant connection in Settings](images/settings-connection.png)

---

## What you need

- A Mac with **macOS 26 (Tahoe)** or later, Apple silicon or Intel.
- **[Home Assistant](https://www.home-assistant.io)** on your network.
- The **[Android TV Remote](https://www.home-assistant.io/integrations/androidtv_remote/)**
  integration set up for each TV. It works with Google TV and Android TV devices, such as
  Chromecast with Google TV, Google TV Streamer, NVIDIA Shield, and TVs from Sony, TCL,
  Hisense and Philips that run Google TV.

## Install

1. Download `HA-Clicker-<version>.dmg` from the
   [latest release](https://github.com/QuesadillaZilla/HA-Clicker/releases/latest).
2. Open the DMG and drag **HA-Clicker** into **Applications**.
3. Open HA-Clicker. The app isn't notarized by Apple, so macOS blocks it the first time.
   Click **Done**, then open **System Settings › Privacy & Security**, scroll down and click
   **Open Anyway** next to HA-Clicker.

## Set up in two minutes

On first launch, Settings opens beside the remote with a short welcome.

1. **Server:** your Home Assistant address, such as `http://homeassistant.local:8123`.
2. **Access token:** in Home Assistant, open your profile, then **Security**, and create a
   long-lived access token. **Make a Token…** in Settings opens that page for you.
3. **Remote** and **Media player:** your TV's two entities from the Android TV Remote
   integration, such as `remote.living_room_tv` and `media_player.living_room_tv`.
4. Click **Test Connection**, then **Save**.

That's it: click the menu bar icon and press a button.

---

## Privacy

HA-Clicker talks to the Home Assistant server you enter, and fetches each drawer app's icon
from its public Google Play page. It has no accounts, no analytics and no tracking, and
your access token stays in your Mac's Keychain.

## Free software

HA-Clicker is free and open source under the
[GNU General Public License v3.0](https://github.com/QuesadillaZilla/HA-Clicker/blob/main/LICENSE).
Use it, study it, share it and change it. Bug reports and ideas are welcome in
[Issues](https://github.com/QuesadillaZilla/HA-Clicker/issues).

<sub>HA-Clicker isn't affiliated with Home Assistant, Google or any streaming service. App
names and icons belong to their owners.</sub>
