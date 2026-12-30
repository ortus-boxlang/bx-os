---
title: Your first hour
order: 4
summary: A short tour of what you got, six things to try right after the wizard, and a tour of every panel.
---

# Your first hour

The wizard is done. This page shows what you have and what to try first. Each step takes a minute.

![BxOS: the default theme with its wallpaper, the bar and a themed terminal](../../assets/screenshots/themes/bxos.webp)

## What you got

```mermaid
flowchart TD
    R["BxOS"] --> D["Desktop: the BxOS shell"]
    R --> T["Toolchains: Java, BoxLang, MatchBox, Rust"]
    R --> A["Your apps from the catalog"]
    R --> AI["AI agents and local models"]
    R --> S["Safety: plans, backups, journal"]
    R --> C["One CLI: bxos"]
```

Everything is also a command. `bxos help` lists them all and every command takes `--json`.

## Try these

### 1. Open the control center

Press `Super+Space`. One search box finds apps, every setting and action, themes and the clipboard. `Super+Alt+Space` opens the same actions as a menu you browse by section.

![The launcher, in your theme's colours](../../assets/screenshots/launcher-theme.webp)

Read more: [Control center and menu](../desktop/menu.md).

### 2. Find any shortcut

Press `Super+K` for the cheat sheet, or search by words:

```bash
bxos keys search screenshot
```

Read more: [Shortcuts](../desktop/shortcuts.md).

### 3. Change the look

```bash
bxos theme set tokyo-night
```

It changes at once: the bar, terminals, window borders and Neovim follow.

<video src="../../assets/clips/theme-switcher.webm" poster="../../assets/screenshots/panel-theme-switcher.webp" autoplay loop muted playsinline width="100%"></video>

Read more: [Themes](../customize/themes.md), then [Appearance](../customize/appearance.md).

### 4. Look at your machine

```bash
bxos status
bxos tui
```

The terminal control center shows what needs attention and what is running.

![The Control Center dashboard](../../assets/screenshots/control-center-dashboard.webp)

Read more: [Control Center](../desktop/control-center.md).

### 5. Install an app

```bash
bxos tui apps
```

A catalog of about 290 apps by category. Read more: [Apps](../data/apps.md).

### 6. Start a BoxLang project

```bash
bxos boxlang welcome
```

Read more: [BoxLang](../build/boxlang.md).

## A tour of the panels

Every panel opens from the bar or a key, and has a window version (the Detach button in its header). Click a title for the full page.

### On the bar

| | |
| --- | --- |
| ![The clock panel with the weather of every zone](../../assets/screenshots/clock-weather-clocks.webp)<br>**[Clock and weather](../desktop/clock.md)**: every zone you chose with its weather, the format, this computer's time zone and a day and night map. <kbd>Super</kbd>+<kbd>Alt</kbd>+<kbd>W</kbd> | ![The quick settings tiles](../../assets/screenshots/quick-tiles.webp)<br>**[Quick settings](../desktop/quick-settings.md)**: round tiles for the switches you reach for. You choose, order and extend them. |
| ![The agents panel](../../assets/screenshots/panel-agents.webp)<br>**[Coding agents](../ai/index.md)**: the agents you have, with add and remove. | ![The ports list](../../assets/screenshots/dev-ports.webp)<br>**[Ports and processes](../desktop/ports-forcequit.md)**: what listens on a port (the Security center's Exposure page), with a stop button. |
| ![Tailscale in the VPN panel](../../assets/screenshots/vpn-tailscale.webp)<br>**[VPN](../desktop/vpn.md)**: Tailscale (exit node, Taildrop), NordVPN, NordLayer, Mullvad and your saved profiles. | ![The system panel as a window](../../assets/screenshots/panel-window-system.webp)<br>**[System](../desktop/system.md)** and **power**: network, storage, battery and profiles. |

### Windows and screens

| | |
| --- | --- |
| ![Displays: arrange, scale and rotate your screens](../../assets/screenshots/displays-screens.webp)<br>**[Displays](../desktop/displays.md)**: layouts, scale, resolution, rotation and brightness. | ![Cast: send your screen or a file to a TV](../../assets/screenshots/displays-cast.webp)<br>**[Cast](../desktop/displays.md)**: present to a TV, play a file on a Chromecast, AirPlay to an Apple TV. |
| ![The capture panel](../../assets/screenshots/capture-panel.webp)<br>**[Capture](../desktop/capture.md)**: screenshots with an editor, OCR, QR codes, a color picker and screen recording. <kbd>Super</kbd>+<kbd>Shift</kbd>+<kbd>5</kbd> | ![The big media player](../../assets/screenshots/media-big.webp)<br>**[Media player](../desktop/media.md)**: a mini and a big player for Spotify, browsers and mpv. <kbd>Super</kbd>+<kbd>Ctrl</kbd>+<kbd>M</kbd> |

**[Force Quit](../desktop/ports-forcequit.md)** lists your open apps and closes the one you pick, like the Mac's <kbd>Option</kbd>+<kbd>Cmd</kbd>+<kbd>Esc</kbd> (<kbd>Super</kbd>+<kbd>Alt</kbd>+<kbd>Escape</kbd>).

### Find and change things

| | |
| --- | --- |
| ![The launcher](../../assets/screenshots/launcher-search.webp)<br>**[Launcher](../desktop/launcher.md)**: apps, actions, a calculator, themes and the clipboard. <kbd>Super</kbd>+<kbd>Space</kbd> | ![The menu](../../assets/screenshots/menu-panel-root.webp)<br>**[Menu](../desktop/menu.md)**: everything BxOS does, with search. <kbd>Super</kbd>+<kbd>Alt</kbd>+<kbd>Space</kbd> |
| ![The app grid](../../assets/screenshots/apps-grid-group.webp)<br>**App grid**: your apps by group, like a Launchpad. | ![The emoji picker](../../assets/screenshots/emoji-picker.webp)<br>**Emoji picker**: search, categories and recents. |
| ![The shortcut viewer](../../assets/screenshots/keys-viewer-all.webp)<br>**[Shortcuts](../desktop/shortcuts.md)**: every key, filtered and rebindable. | ![The theme switcher](../../assets/screenshots/panel-theme-switcher.webp)<br>**[Themes](../customize/themes.md)** and **wallpapers**: twenty-four themes, each with its own wallpaper. <kbd>Super</kbd>+<kbd>Ctrl</kbd>+<kbd>W</kbd> for wallpapers |

Not yet tried on real hardware: dragging screens in Displays on several monitors, casting to a real Chromecast, Apple TV or iPhone, and Force Quit on a real session.

## If something is off

`bxos status` shows what is missing, and each doctor prints a fix. See [Troubleshooting](troubleshooting.md).

## Where next

::: card title="Make it yours" href="../customize/index.md"
Themes, bar, fonts, shortcuts and your own config files.
:::

::: card title="Keep it safe" href="../data/backups.md"
BxTimeMachine: setup snapshots, system snapshots and file backups.
:::

::: card title="Add AI" href="../ai/index.md"
Coding agents, local models and the tools they can use.
:::
