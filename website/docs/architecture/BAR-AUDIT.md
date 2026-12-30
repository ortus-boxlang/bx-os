---
title: Bar audit
order: 94
hidden: true
summary: Every bar widget, where it sits, what a click does and what the sizes set, read from the config code. The base for the bar polish (icons, spacing, click targets).
---

# Bar audit (2026-12-05)

Read from `src/bxos/models/noctalia/NoctaliaConfig.bx`, then checked in a real Noctalia 5.6.0 under headless Sway in an Arch webtop (1280x720, no EDID, so `large`). The screenshots in the owner's thread are from that session; they show the order and spacing, not a real GPU or a real monitor.

## What the size presets set

| Preset | thickness (px) | scale | widget_spacing (px) | padding (px) |
|---|---|---|---|---|
| small | 42 | 1.15 | 8 | 12 |
| medium | 48 | 1.30 | 12 | 14 |
| large | 48 | 1.50 | 14 | 16 |
| xlarge | 52 | 1.65 | 16 | 18 |

- `auto` gives 15 inch screens and up `large`, 14 inch and below `medium` (13.82).
- `medium` and `large` have the same thickness: they differ only in icon scale, gap and padding. The bar is 48 px high on both, so the height of a click target is never the problem; the width is.
- Only two widgets set their own `scale`: the logo `bxos-menu` (1.5) and `bxos-boxy` (1.15). A widget's `scale` multiplies the bar's `scale`, so both already follow the preset.

## Widgets by zone

Standard layout. Minimal keeps only `tray`, `network`, `volume` at the end; Dense adds `weather` in the middle. The tray chevron is the first item of the right-hand group (decided with the owner 2026-12-05); it only shows while a tray icon exists.

| Zone | Widget | Kind | Left click | Notes |
|---|---|---|---|---|
| start | `bxos-menu` | custom_button (plate image) | BxOS menu panel | scale 1.5 |
| end (last) | `bxos-clock` | BxOS plugin | popover (zones, calendar) | right click opens the calendar |
| start | `bxos-minimized` | BxOS plugin | drawer | hidden when empty |
| start | `workspaces` | Noctalia | switch workspace | |
| start | `active_window` | BxOS plugin | none | application name |
| middle | `bxos-island` | BxOS plugin | card or news action | the weather at rest |
| middle | `weather` | Noctalia | Noctalia default | Dense only |
| end | `tray` | Noctalia | Noctalia default | chevron drawer, first of the right-hand group |
| end | `bxos-boxy` | custom_button | Boxy panel | scale 1.15 |
| end | `bxos-agents` | BxOS plugin | agents panel | |
| end | `screenshot` | Noctalia | Capture panel | |
| end | `bxos-system` | BxOS plugin | system panel | |
| end | `bxos-dev` | BxOS plugin | developer panel | |
| end | `bxos-security` | BxOS plugin | Security center (the VPN panel is its VPN page) | |
| end | `clipboard` | Noctalia | Noctalia default | |
| end | `network` | Noctalia | Noctalia default | |
| end | `bluetooth` | Noctalia | Noctalia default | |
| end | `keyboard_layout` | Noctalia | Noctalia default | |
| end | `volume` | Noctalia | control center, audio tab | |
| end | `bxos-display` | BxOS plugin | BxOS Displays | |
| end | `battery` (laptops) | Noctalia | power panel | right click: control center, power tab |
| end | `notifications` | Noctalia | Noctalia default | |
| end | `bxos-quick` | BxOS plugin | quick settings | |
| end | `bxos-control` | BxOS plugin | control center | always last |

## Findings from the code

1. **Three kinds of icon.** Noctalia's own glyphs, BxOS plugin glyphs (Luau) and two image plates (`bxos-menu`, `bxos-boxy`). Only the plates carry a colour of their own; the rest is one colour with state colours. Mixed weight between Noctalia and plugin glyphs is the likeliest "inconsistent icons" cause. Measure.
2. **Two hand-set multipliers.** The logo (1.5) and Boxy (1.15) multiply the preset's scale, so they follow it (at `medium` the logo is 1.3 x 1.5, at `large` 1.5 x 1.5).
3. **One gap for all widgets.** `widget_spacing` is one value for the whole bar, so the clock and the tray icons sit as far apart as the group of status icons. There is no extra gap between zones' groups.
4. **Click width is unknown.** Height is the bar (48 px). Width is the glyph at scale plus padding; the narrowest icons (the tray chevron, the keyboard layout label) are the ones to measure.
5. **Noctalia default clicks** (`tray`, `clipboard`, `network`, `bluetooth`, `keyboard_layout`, `notifications`, `weather`) are not set by BxOS, so their targets follow Noctalia's own widget code.

## Checked in the webtop (Noctalia 5.6.0, 2026-12-05)

- The bar draws as configured and a `noctalia msg config-reload` applies a config change at once.
- With a tray icon registered the chevron shows, directly before the Boxy icon, so it leads the right-hand group.
- **Per-widget capsule keys do nothing.** `capsule = true`, `capsule_opacity`, `capsule_border` and `capsule_padding` written into `[widget.tray]`, `[widget.keyboard_layout]`, `[widget.notifications]` and `[widget.clipboard]` changed nothing on screen, even with a fully visible capsule. So extra click padding for single narrow widgets cannot be done this way.
- The bar-level `capsule = true` draws a capsule around every widget but, in this session, four icons of the right-hand group (chevron, Boxy, agents, capture) disappeared. It is not a route to bigger targets without more work.
- The icons of the Noctalia widgets and the BxOS plugins look alike in weight and colour in this session; no mismatch was visible at this size.

## What is left

- Bigger click targets can only come from the bar-level `widget_spacing`, `padding` and `scale` (the presets); there is no per-widget width key.
- A group gap between start, middle and end: not available as a key; the layout uses the free space between the lanes.
- Re-check on a real desktop and monitor: icon weight, the hover highlight (`hover_highlight`, on by default) and the real width of each target.
