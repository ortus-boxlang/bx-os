---
title: Quick settings
order: 10
summary: A grid of round tiles for the switches you reach for, that you choose, order and extend with your own commands.
---

# Quick settings

The sliders icon on the bar opens a grid of round tiles. A tile is **filled while it is on**, so a color always means "on". Click one to flip it.

<video src="../../assets/clips/quick-settings.webm" poster="../../assets/screenshots/quick-tiles.webp" autoplay loop muted playsinline width="100%"></video>

![The tiles: Dark, Do not disturb, Night light, Window gaps, Dock, Screensaver, Zoom, Reduce motion, Share Wi-Fi](../../assets/screenshots/quick-tiles.webp)

![Dark and Window gaps flipped](../../assets/screenshots/quick-tiles-on.webp)

A short text under the label says more than on or off when it can: "Auto", "2.5 min" for the screensaver, "2x" for zoom. A tile that cannot work here is greyed, with the reason in its tooltip. Tiles that need hardware you do not have (touchpad, touch screen, battery) are left out.

## The default tiles

Dark, Do not disturb, Airplane mode, Night light, Touchpad, Touch screen, Window gaps, Dock, Screensaver, Zoom, Share Wi-Fi and Dictation; Reduce motion, Caffeine and more can be added (it shows the QR code of your network, right in the panel). **Welcome setup** is a button that opens the Welcome setup panel again (the same as running `bxos welcome`), to redo the theme, desktop feel, input extras and AI choices. Under the tiles are a **bar size** slider (Small to Extra large) and the pickers for the **top bar layout** and the **app grid**, and at the bottom Themes, Wallpaper and Control (the BxOS Control Center). Battery percentage is in the BxOS Power panel with the other battery settings.

Quick settings holds the on and off switches. Wi-Fi, Bluetooth, volume and brightness have their own BxOS panels: click their icons on the bar, or press `Super+Ctrl+N` (network), `Super+Ctrl+B` (Bluetooth) and `Super+Ctrl+A` (volume). The Control button opens the BxOS Control Center. Battery percentage, the power profile and the other battery controls are in the Power panel (click the battery), player volume in the Media panel, updates and backups in System, VPN in VPN, and the clock format and calendar in the Clock panel.

## Edit the tiles

The pencil opens edit mode.

![Edit mode: settings, up, down and hide for each tile, the tiles you can add, a tile of your own](../../assets/screenshots/quick-edit.webp)

- The gear opens the page that owns a setting (a Control Center page in a terminal, or a panel).
- Up and down reorder, the eye hides a tile. **You can add** lists the tiles that are not shown, such as Caffeine and Top bar.
- **A tile of your own** adds a tile that runs a program you name. Give it a name, an icon (a [Tabler](https://tabler.io/icons) name), the command that turns it on, one that turns it off, and optionally one that exits 0 while it is on. Or make it a button that runs once. The commands are words separated by spaces: no quotes and no shell, so for more, point it at a script.
- **Back to the defaults** shows the default tiles again. Your own tiles stay, hidden, until you add them.

## From the terminal

```
bxos quick                                   the tiles with their state
bxos quick toggle dnd                        flip one (a keybind can run this)
bxos quick tiles dark,dnd,zoom,wifi-qr --yes choose and order them
bxos quick custom add home-vpn --label="Home VPN" --glyph=shield \
      --on="bxos vpn connect nm:Home" --off="bxos vpn disconnect" --yes
bxos quick custom rm home-vpn --yes
bxos quick reset --yes
```

Everything the panel does is this command, so they never disagree. All take `--json`. Your choices are in `~/.config/bxos/quick.json`. The built-in tiles are data in `src/resources/catalog/quick-tiles.json`. See [the command reference](../reference/commands.md).

## Notes

- Caffeine cannot report its state (Noctalia only switches it), so its tile shows what you last set.
- Noctalia's panel UI has no right click or long press on a tile (checked on v5.6), so the settings of a tile are one tap away in edit mode.
- The clock format used to be here; it is now at the bottom of the Clock panel.

![The clock format in the Clock panel](../../assets/screenshots/clock-format.webp)
