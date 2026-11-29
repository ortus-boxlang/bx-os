---
title: Displays and Cast
order: 10
summary: One Displays window for layouts, scale, resolution, rotation and brightness, and a Cast tab to present your screen to a TV, play a file on a Chromecast or Apple TV, and receive AirPlay.
---

# Displays and Cast

`Super+Ctrl+D` (or the Display tile in Quick settings, or `noctalia msg panel-toggle bxrig/display:panel`) opens the Displays window. It replaces the Monitor tab of Noctalia's Control Center, which BxRig hides (brightness lives here now).

## Screens

<video src="../assets/clips/displays.webm" poster="../assets/screenshots/displays-screens.webp" autoplay loop muted playsinline width="100%"></video>

![The Displays window](../assets/screenshots/displays-screens.webp)

- **Layouts in one click:** Laptop only, Extend, Mirror, External only.
- **Your screens, drawn side by side.** Drag a screen onto the strip beside another one to move it. Pick a screen with the chips under the drawing to change it. The same move works by clicks: pick a screen, then **Left**, **Right**, **Above** or **Below** (with a **Next to** choice when you have three or more screens).
- **Looks like:** a bar from Larger text to More space. It only offers scales that leave at least 800 logical pixels of width.
- **Resolution, refresh rate, rotation** (0, 90, 180, 270), **brightness**, and a switch for the laptop panel.
- **Keep these settings?** After a change the window counts down 15 seconds. Keep makes it stay. Revert, waiting, or closing the window goes back to the previous layout (`bxrig display revert`).

If a moved screen lands on top of another, the other one is pushed aside in the direction of the move, so screens never overlap.

Commands behind it: `bxrig display modes|arrange|layout|revert|brightness|scale|rotate`. They work on Hyprland (`hyprctl`, written to `~/.config/bxrig/theme/monitors.lua`) and on Plasma (`kscreen-doctor`).

## Cast

![The Cast tab](../assets/screenshots/displays-cast.webp)

| What | How | Needs |
|---|---|---|
| Show your screen on a Chromecast or Miracast TV | **Present** (opens GNOME Network Displays) | `gnome-network-displays` |
| Play a file or page on a Chromecast | **Play a file**, `bxrig cast play FILE --to=NAME` | `catt` |
| Play a file or page on an Apple TV | same command | `pyatv` (`atvremote`) |
| Receive AirPlay from an iPhone, iPad or Mac | the AirPlay switch, `bxrig cast receive on` | UxPlay (`bxrig airplay`) |

Devices are found with `avahi-browse` (Chromecast and AirPlay). `bxrig cast` lists them; a missing tool is listed with the package to install.

What cannot be done, plainly:

- **No Apple TV screen mirroring from Linux.** Files and web pages only.
- **No receiving from Android or Chrome (Google Cast).** Linux has no Google Cast receiver. Use AirPlay from Apple devices, or Present from the laptop.

## Not tested on real hardware

Everything is tested with fake `hyprctl`, `kscreen-doctor`, `avahi-browse`, `catt` and `atvremote`. A real multi-monitor Hyprland session, dragging a screen in the window, a real Chromecast or Apple TV, and AirPlay from a real iPhone are not yet verified.
