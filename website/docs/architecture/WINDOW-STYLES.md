---
title: Window styles plan
order: 94
hidden: true
summary: The plan for floating windows with Mac or Windows title bars, snapping and a uniform frame, and how we reuse packages before we fork anything.
---

# Window styles plan

Status (2027-01-01): **built, with open items.** The native layer (`bxos window snap`, `bxos appearance windows style`), the `bxos-hyprbars` package and its load step, the GTK button layout and the wizard diagram cards are in the code. What is still open is listed under Open: hiding the bar over apps that draw their own (`csd`), the left-side button order and the floating-only rule on real Hyprland, and drag-to-edge snapping. The rest of this page keeps the design discussion and the spikes that led here.

## Goal

People coming from macOS or Windows expect floating windows with a title bar, window buttons, rounded corners, snapping to edges and corners, and the same look on every app. Before this work, `bxos appearance layout` offered dwindle, master, columns, scrolling, monocle and floating, but a floating window had no title bar and no snapping.

## Rule: reuse first, fork last

1. Use the existing package as it is, with configuration only.
2. If it cannot do something, carry a small patch series on top of a pinned upstream commit. Only the patches live in our repository.
3. A plugin repository of our own is the last resort, only when the patches grow large or another project needs the plugin.

## What the spikes showed

| Spike | Result |
| --- | --- |
| Real Hyprland in the capture desktop | Not possible: the VM has no `/dev/dri` and no GPU, so Hyprland stops with `CBackend::create() failed`. `Hyprland --verify-config` does work and can check generated config. |
| Mockups (Mac dots left, Windows buttons right, snapping, quarters, uniform frame, wizard cards) | Rendered in HTML. They are pictures of the intended look, not captures of Hyprland. |
| Noctalia overlay (real, in the capture desktop under Sway) | Works: a pool of `[[layer]]` surfaces follows window rectangles read from `swaymsg`. Limit: every bar sits on one layer above all windows, so a lower window's bar draws over a higher window. Noctalia has no window list or geometry API, so rectangles come from the compositor's own tool. Not a good fit for overlapping floating windows. |

Decision: title bars come from `hyprbars`, drawn inside the compositor. The Noctalia overlay is not used.

## How Omarchy does it

From a read of `basecamp/omarchy`, `omacom/omarchy-pkgs` and `omacom/omarchy-hyprland-titlebars`:

- Title bars only on floating windows. Tiling a window removes its bar.
- Their own build of `hyprbars`, packaged as `omarchy-hyprland-titlebars`, loaded from `/usr/lib/omarchy-hyprland-titlebars/titlebars.so`, with a silent fallback when the file is missing. The fork adds Hyprland 0.56 Lua API support and keeps the `hyprbars` names.
- A plugin only loads into the exact Hyprland it was built against. Omarchy therefore ships its own patched Hyprland and rebuilds the plugin automatically when Hyprland changes.
- Buttons are four shapes on the right (close, tile, maximize, minimize), coloured by the theme. No Mac dots.
- GTK client-side bars: `gsettings button-layout ":"` removes the buttons, the header bar stays. Chromium: "system title bar". Per-window `hyprbars:no_bar` for self-framed apps.
- One frame for every window (gaps, border, shadow), rounding as a user toggle, a default float size of 875x600 and centered.
- No snapping, no master toggle.

## Design

### Native layer (no plugin)

- One corner radius, border, shadow and gap for every window, written to the generated `look.lua`.
- A default float size, centered.
- Snapping as a command, `bxos window snap left|right|top|bottom|tl|tr|bl|br|max`, bound to `Super+Arrow`. It reads monitor geometry and calls `hyprctl`. Drag-to-edge snapping is a later spike.
- New settings in `appearance.json`: `windows.style` (tiling, master, mac, windows), `windows.chrome` (mac, windows, none), `windows.snap`, `windows.size`.

### Chrome layer (title bars)

Order of preference:

1. Upstream `hyprbars` (`hyprwm/hyprland-plugins`; AUR `hyprland-plugin-hyprbars`; or `hyprpm`), configuration only. We believe its buttons are round and can sit left or right, which gives Mac dots with no code. Not yet verified.
2. Omarchy's `omarchy-hyprland-titlebars`. It has Lua API support but pins their Hyprland build.
3. Our own patches on a pinned upstream commit, then our own plugin repository.

Setup is a `bxos setup windows` step: install, load from a known path, silent fallback when missing. GTK windows get the matching `button-layout`; self-framed apps get `no_bar`.

### Wizard

Enhance the existing layout section with diagram cards (Tiling, Master, Floating Mac, Floating Windows) and the Mac or Windows choice. No new page.

## Where it lives

No new repository now.

- Plugin patches, pins and the setup step live in `bx-os`.
- Pinning follows the Try BxOS design: the monthly Arch snapshot and its lock file ([image factory](../try/factory.md)). Hyprland and Noctalia plugins, MatchBox and `bxos` are the core pieces that get pinned. Apps and utilities are not pinned.
- An ISO is another edition of the image factory, not a repository ([full OS mode](../try/full-os-mode.md)).
- `bxos-alarm` (already planned for aarch64) carries any plugin Arch Linux ARM lacks.
- Split a repository later only if the package count grows a lot, builds need separate secrets or machines, another project reuses a plugin, or a change needs its own release schedule.

### Automated bumps

A bot watches upstream releases (Hyprland, Noctalia, MatchBox, plugins) and opens a PR that changes the pin. Gates: a clean-container build, the existing test suites, `Hyprland --verify-config` and a container smoke install. A merge publishes to `edge`, and promotion to `stable` is manual. CI cannot run a real Hyprland session without a GPU, so a rare virtual machine smoke test covers that.

## Open

- Done: probe of upstream `hyprbars`. It has a Lua API, round buttons with a per-button size and colour, left or right alignment, and a `hyprbars:no_bar` window rule. It has no floating-only option and no `csd` mode (Omarchy's fork adds both). Arch has no package for it.
- Decision: BxOS builds its own `bxos-hyprbars` package (`packaging/bxos-hyprbars/PKGBUILD`), pinned to the exact Hyprland, installed at `/usr/lib/bxos/hyprbars.so`. `appearance windows style mac|windows` writes the plugin load and the buttons into `look.lua`, and does nothing when the file is missing.
- Package repository: `https://downloads.ortussolutions.com/ortussolutions/bxos/packages/` (pacman repo name `bxos`, one folder per architecture).
- Signing: the key is committed (`src/resources/keys/bxos-pkg.asc`, `src/resources/keys/bxos-pkg.fpr`) and the secret `BXOS_PKG_SIGNING_KEY` is set, so job 7 signs the packages and the database and the plan trusts that key. `scripts/build-pkg-repo.sh` still builds an unsigned repository with a warning when the secret is missing, and a stable publish refuses that.
- Done: CI job 7 builds `bxos-hyprbars` in an Arch container against the current Hyprland and job 8 publishes the signed or unsigned repository to S3 (non-PR pushes to `development` or a `v*` tag). Neither has run on CI yet.
- Done: GTK apps that draw their own title bar follow the style (`gtk-decoration-layout` in GTK 3 and 4 `settings.ini`, plus gsettings `button-layout`): `src/bxos/models/layout/GtkButtons.bx`.
- Done: tiled windows get no bar through the window rule `hyprbars:no_bar` with `match = { float = false }` in `look.lua`, so floating-only needs no patch. Unverified on real Hyprland.
- Done: wizard diagram cards in the Desktop feel page (Tiling, Master, Floating Mac, Floating Windows). Mac and Windows run `bxos appearance windows style`.
- To do: `csd` hiding (no bar over apps that draw their own) needs a plugin patch in `packaging/bxos-hyprbars/patches/` and the Hyprland headers to write it against; the left-side button order check on real Hyprland.
- Real-hardware partitioning for the ISO edition: `archinstall` as the engine, or our own.
- ARM: which base for Macs beyond the Try BxOS virtual machine.
- Drag-to-edge snapping.
