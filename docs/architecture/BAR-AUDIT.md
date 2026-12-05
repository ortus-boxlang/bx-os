---
title: Bar audit
order: 94
hidden: true
summary: Every bar widget, where it sits, what a click does and what the sizes set, read from the config code. The base for the bar polish (icons, spacing, click targets).
---

# Bar audit (2026-12-05)

Read from `src/bxrig/NoctaliaConfig.bx` only. Nothing here was measured on a screen: the columns marked "measure" need a look at the real bar.

## What the size presets set

| Preset | thickness (px) | scale | widget_spacing (px) | padding (px) |
|---|---|---|---|---|
| small | 42 | 1.15 | 8 | 12 |
| medium | 48 | 1.30 | 12 | 14 |
| large | 48 | 1.50 | 14 | 16 |
| xlarge | 52 | 1.65 | 16 | 18 |

- `auto` gives 15 inch screens and up `large`, 14 inch and below `medium` (13.82).
- `medium` and `large` have the same thickness: they differ only in icon scale, gap and padding. The bar is 48 px high on both, so the height of a click target is never the problem; the width is.
- Only two widgets set their own `scale` (a multiplier of the bar's): the logo `bxrig-menu` (1.5) and `bxrig-boxy` (1.15).

## Widgets by zone

Standard layout. Minimal keeps only `tray`, `network`, `volume` at the end; Dense adds `weather` in the middle.

| Zone | Widget | Kind | Left click | Notes |
|---|---|---|---|---|
| start | `bxrig-menu` | custom_button (plate image) | BxRig menu panel | scale 1.5 |
| start | `bxrig-clock` | BxRig plugin | popover (zones, calendar) | right click opens the calendar |
| start | `bxrig-minimized` | BxRig plugin | drawer | hidden when empty |
| start | `workspaces` | Noctalia | switch workspace | |
| start | `active_window` | BxRig plugin | none | application name |
| middle | `bxrig-island` | BxRig plugin | card or news action | the weather at rest |
| middle | `weather` | Noctalia | Noctalia default | Dense only |
| end | `bxrig-boxy` | custom_button | Boxy panel | scale 1.15 |
| end | `bxrig-agents` | BxRig plugin | agents panel | |
| end | `screenshot` | Noctalia | Capture panel | |
| end | `bxrig-system` | BxRig plugin | system panel | |
| end | `bxrig-dev` | BxRig plugin | developer panel | |
| end | `bxrig-vpn` | BxRig plugin | VPN panel | |
| end | `tray` | Noctalia | Noctalia default | chevron drawer |
| end | `clipboard` | Noctalia | Noctalia default | |
| end | `network` | Noctalia | Noctalia default | |
| end | `bluetooth` | Noctalia | Noctalia default | |
| end | `keyboard_layout` | Noctalia | Noctalia default | |
| end | `volume` | Noctalia | control center, audio tab | |
| end | `bxrig-display` | BxRig plugin | BxRig Displays | |
| end | `battery` (laptops) | Noctalia | power panel | right click: control center, power tab |
| end | `notifications` | Noctalia | Noctalia default | |
| end | `bxrig-quick` | BxRig plugin | quick settings | |
| end | `bxrig-control` | BxRig plugin | control center | always last |

## Findings from the code

1. **Three kinds of icon.** Noctalia's own glyphs, BxRig plugin glyphs (Luau) and two image plates (`bxrig-menu`, `bxrig-boxy`). Only the plates carry a colour of their own; the rest is one colour with state colours. Mixed weight between Noctalia and plugin glyphs is the likeliest "inconsistent icons" cause. Measure.
2. **Two hand-set scales.** The logo (1.5) and Boxy (1.15) do not follow the preset. At `medium` the logo is 1.3 x 1.5 of the base, at `large` 1.5 x 1.5.
3. **One gap for all widgets.** `widget_spacing` is one value for the whole bar, so the clock and the tray icons sit as far apart as the group of status icons. There is no extra gap between zones' groups.
4. **Click width is unknown.** Height is the bar (48 px). Width is the glyph at scale plus padding; the narrowest icons (the tray chevron, the keyboard layout label) are the ones to measure.
5. **Noctalia default clicks** (`tray`, `clipboard`, `network`, `bluetooth`, `keyboard_layout`, `notifications`, `weather`) are not set by BxRig, so their targets follow Noctalia's own widget code.

## Proposed changes (not built, need the owner's answers)

- One icon weight: compare the plugin glyphs with Noctalia's on screen, then match the plugins to Noctalia's.
- Make the two plate scales follow the preset (`menu = bar scale x 1.0`, `boxy = bar scale x 0.8`) instead of fixed numbers.
- A minimum click width of 36 px at `medium` and 40 px at `large` (padding, not bigger icons), after the narrow widgets are measured.
- A wider gap between the start, middle and end groups than between widgets of one group, if Noctalia allows it per widget (not checked).
