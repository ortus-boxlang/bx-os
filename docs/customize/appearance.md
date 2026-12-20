---
title: Appearance
order: 2
summary: The bar layouts, dock, app grid, windows, animations, fonts and backgrounds, one setting at a time.
---

# Appearance

Change how the shell and the windows look, one setting at a time. Each change acts at once, is remembered, and can be shown first with `--dry-run`. For colors, see [Themes](themes.md).

## Try it

```bash
bxos appearance bar layout minimal       # minimal, standard (the default), dense, status
bxos appearance bar size large           # small, medium, large (the default), xlarge, status
bxos appearance dock off                 # on, off, toggle
bxos appearance font cascadia            # the coding font
bxos appearance background random        # or: list, set NAME, next
```

![The coding fonts and Inter](../assets/screenshots/font-specimen.webp)

`bxos appearance status` shows what you have chosen, and `bxos appearance apply` pushes it all again. The menu has all of this under Appearance.

## Pick a bar size

`bxos appearance bar size` sets how tall the bar is and how big its icons and text are. Large is the default and has the proportions of Omarchy's bar. Every size applies at once to a running Noctalia. Quick settings has the same four sizes as a slider under the tiles.

| Size | Bar height | Icons and text | Gap between widgets |
|---|---|---|---|
| small | 42 px | x1.15 | 8 px |
| medium | 48 px | x1.30 | 12 px |
| large (default) | 48 px | x1.50 | 14 px |
| xlarge | 52 px | x1.65 | 16 px |

`bxos appearance bar size status` shows the current size and its numbers. Like the other bar settings it writes `config.toml` through the config service (backup, journal) and takes `--dry-run`; if the file has changes of your own it shows a plan and `--yes` replaces it.

## Pick a bar

`bxos appearance bar layout` picks one of three bars. Standard is the default. They all end with quick settings (there is no control center icon), and they use bare icons coloured by the theme: only the logo button and the Launchpad grid carry a plate (a tile with an outline, so it stays visible on dark and Retro bars).

| Layout | Start | Center | End |
|---|---|---|---|
| Minimal | logo, workspaces, active window | island | tray, network, volume, battery*, notifications, quick settings, clock |
| Standard | logo, workspaces, active window | island | Boxy, AI Center, capture, system, developer, VPN, tray, clipboard history, network, Bluetooth, keyboard layout (only with two or more layouts), volume, display, battery*, notifications, quick settings, clock |
| Dense | as Standard | island, Noctalia's weather | as Standard |

\* The battery widget is written only when a battery is found (a laptop). The Power panel controls whether it shows the percentage; the command-line equivalent is `appearance battery-percent on|off`.

The display icon is one monitor with one screen; it opens the Displays window. The middle is the island: one pill for what is going on. It shows a short piece of news (a drive plugged in, a finished download or timer), a screen recording (a red timer), the timer, Pomodoro or stopwatch, downloads in progress, and what plays. Nothing active: it shows the page you had last. A click opens the card, which has the tabs Home (what plays with a visualizer, volume and brightness sliders, the timer with Boxy, the weather with an animated scene, the next calendar event with a Join button, the running AI agents, the next reminder, and downloads or drives you can eject), Weather (your place, the details, the location picker and the units), Agenda (`bxos calendar agenda`), Reminders (`bxos remind`), Record (voice memos, audio only or with video, and screen recording; `bxos record`), Agents (only the running AI sessions and a button to the AI Center) and Settings (which sources the pill shows and their order, the news, what a click and the wheel do). A footer under every tab shows the battery and opens the Power panel. Every control on the card runs a `bxos` command, so each also works from a terminal. With more than one source active the pill shows the first with a count such as `1/2`, and a right click moves to the next. Change what it shows, the order, how long news stays and what a click and the wheel do with `bxos appearance island` or Appearance > Island in the menu. The clock is the last item at the right edge with a thin vertical divider to its left. The pill is always shown (three clear dots when nothing is going on) with a slim grab bar under it, and it moves to the left group on screens narrower than 1500 px. With more than one screen the display icon is a monitor with a plus.

What each layout holds, in short:

```mermaid
flowchart LR
  A["Minimal"] --> B["Logo, workspaces, clock, tray, status icons"]
  C["Standard"] --> D["Minimal plus media, agents, capture, system, developer, VPN, clipboard, Bluetooth"]
  E["Dense"] --> F["Standard plus Noctalia's weather in the middle"]
```

## A see-through bar and legible icons

The bar is fully transparent by default (`bxos appearance bar style clear`): bare icons, no border, no shadow. A dark theme over a light wallpaper (or the reverse) would hide them, so BxOS keeps a rule:

```bash
bxos appearance bar legibility auto      # default: soft pills behind the icons only when the wallpaper clashes with the theme
bxos appearance bar legibility always    # pills on
bxos appearance bar legibility off       # a pure see-through bar
```

`auto` measures the top strip of the wallpaper (ImageMagick, else ffmpeg) and the theme mode, then turns Noctalia's widget capsules on or off. It re-checks after a theme or wallpaper change, on `appearance apply`, and about once a minute while the bar runs. While the pills are on, the widget spacing is tightened so the icons fit, and your value comes back when they go off. A solid or glass bar needs none of this.

Right click on empty bar space opens the Appearance panel (Bar, Island, Dock, Themes). Panels are glass by default: light and see-through (blurred on Hyprland) while one is open, and the bar and dock stay clear at rest. `bxos appearance panels solid` gives panels an opaque surface, `bxos appearance panels glass` brings the glass back.

## A frosted bar while a panel is open

A clear bar frosts (80% with blur) while a BxOS panel or the island is open, and goes back to its own look when the last one closes. A solid bar is left alone. The panels do this themselves with `bxos appearance bar frost on PANEL` and `off PANEL`; `bxos appearance bar frost status` shows what is open. Noctalia's own panels (launcher, control center, wallpaper, session) do not frost the bar.

## Change the dock, windows and layout

```bash
bxos appearance dock mode autohide       # always, autohide (default), off = autohide; no Apps button in the bar
bxos appearance windows gaps off         # no gaps and no borders
bxos appearance windows corners sharp    # theme, rounded, sharp
bxos appearance windows opacity glassy   # opaque, glassy
bxos appearance animations off
bxos appearance layout columns           # dwindle, master, columns, scrolling, monocle, floating
bxos appearance workspaces 6          # workspaces the bar always shows, 1 to 10
bxos appearance windows snap off         # floating windows stop snapping to edges (on by default)
```

Choose **floating** for a floating-first desktop: existing windows on the current workspace float immediately, and new windows float on every workspace and after later logins. Move and resize them like a traditional desktop; snapping stays available. **Super+T** (**Super+Alt+T** with Mac-style keys) toggles one window between floating and tiling. Choosing any tiled layout turns off the floating default for new windows; existing floating windows stay as they are until you tile them.

## Change the fonts

<video src="../assets/clips/fonts-look.webm" poster="../assets/screenshots/look-fonts.webp" autoplay loop muted playsinline width="100%"></video>

```bash
bxos appearance font list
bxos appearance font install cascadia --yes
bxos appearance font cascadia            # the coding font: terminals (and the shell, until you pick an interface font)
bxos appearance ui-font inter            # the interface font: bar, panels and GTK apps
bxos appearance font-rendering smooth    # default, smooth, crisp, sharp
```

Fonts are in three parts, also on the Look page of the Control Center (Fonts):

- **Coding font**, one of fifteen Nerd Fonts (`appearance font list`). JetBrains Mono is the default. Geist Mono, Monaspace Neon, IBM Plex Mono, Commit Mono and Atkinson Hyperlegible Mono (made for low vision) are new. Changing it updates the terminal configs BxOS wrote, but never one you edited (it tells you which).
- **Interface font** (`appearance ui-font list`): Inter, Noto Sans or IBM Plex Sans, for the bar, the panels and GTK apps. Inter is made for screens and is the closest to the Mac's system font. Until you pick one the shell uses the coding font.
- **Rendering**: `smooth` (no hinting, the Mac look, best on HiDPI), `crisp` (slight hinting, sharper on 1x screens), `sharp` (full hinting and subpixel, for low-resolution LCDs) or `default` (your distribution's). BxOS writes `~/.config/fontconfig/conf.d/60-bxos-rendering.conf` and GTK's hinting settings; `default` removes the file unless you edited it. Open apps pick it up when they restart.

## Change the background

Backgrounds are read recursively from `~/.local/share/bxos/wallpapers`, `~/Pictures/BxOS`, `~/Pictures` and the current theme's folder. Bundled collections are not duplicated into `~/Pictures`.

The menu has all of this under Appearance.


## Icons

Six collections, one chooser: `bxos appearance icons list`, or **Icons** in the Appearance menu and the quick settings (a panel like the theme switcher).

| Set | What it is |
|---|---|
| `bxos` | Our own icons: 182 bare marks with a transparent background, drawn in your theme's colours. The default. |
| `bxos-tiles` | The same 182 icons on a frosted glass tile. |
| `papercraft`, `arcade` | Omarchy's sets, as they are (MIT, credit in `NOTICE`). |
| `papirus` | Papirus-Dark, installed from `papirus-icon-theme` when you pick it. |
| `fluent` | Fluent (vinceliuice), a system package you install yourself (AUR `fluent-icon-theme` on Arch). |

The first four travel in the release bundle like the wallpapers (`~/.local/share/bxos/icon-sets`). BxOS draws them in the colours of the active theme into `~/.local/share/icons/BxOS-Icons`, and draws them again whenever the theme changes. That theme inherits the BxOS launcher icons, Papirus-Dark and hicolor, so an app a set does not cover still shows an icon.

```bash
bxos appearance icons list
bxos appearance icons papercraft --yes        # choose a set (a plan without --yes)
bxos appearance icons next --yes              # or random: pick among the sets you can use now
bxos appearance icons redraw                  # draw again by hand (--theme=NAME for another theme)
bxos appearance icons preview bxos-tiles --theme=nord --out=/tmp/tiles.html
bxos appearance icons install https://github.com/you/icons.git --name=mine --yes
bxos appearance icons remove mine --yes       # only sets you installed
```

An icon set of your own is a folder (or git repository) with `.svg.tpl` files, written with colour placeholders such as `{{ icon_main }}` or `{{ icon_body }}` (see `assets/icons/sets/README.md`), or plain `.svg` files. Setup applies `bxos`. Choosing a set writes the theme, sets GTK (gsettings, the settings.ini line when the file has one, xfconf on XFCE), Qt (`qt6ct.conf`) and the runner (Rofi, Fuzzel and Wofi through `bxos runner icon-theme`), and rewrites the application-menu launchers (`bxos launchers on`). It writes files, so without `--yes` it prints the plan (exit 2). With `papirus` or `fluent` the launchers use the stock names (`applications-development`, `system-run`).

## Strata follows the theme

Every `bxos theme set` rewrites `~/.config/strata/themes/bxos.toml` (background, surface, text, accent, danger, muted, highlight, border) from the theme's colours. Strata re-reads the file as it changes, so the colours move at once. The first time, pick the **BxOS** theme in Strata's Settings > Appearance; after that it stays in step with `bxos theme set`.

## Where the changes go

Where each kind of setting ends up:

```mermaid
flowchart LR
  A["bxos appearance"] --> B["Noctalia: config-set or config.toml"]
  A --> C["Hyprland: look.lua"]
  A --> D["Fonts: fontconfig and GTK"]
```

- **Noctalia** (bar position and style, dock mode and position, battery, font, corner radius) is changed with `noctalia msg config-set`, so your `config.toml` is not edited. Without Noctalia the choice is saved and `appearance apply` pushes it later.
- **Hyprland** window looks (gaps, corners, opacity, animations, layout) are one generated file, `~/.config/bxos/theme/look.lua`, loaded by `bxos.lua`. BxOS reloads Hyprland after a change. Your own `hyprland.lua` is never touched.

These five settings (`bar layout`, `dock on|off|toggle`, `appgrid`, `battery-percent`, `time format`) rewrite `~/.config/noctalia/config.toml` through the config service: the theme and wallpaper you have are kept, a backup is made, and a running Noctalia reloads the file. The battery percentage setting is presented in the Power panel, but its command-line equivalent remains `battery-percent`. If the file has changes of your own, the command shows a plan and `--yes` replaces it (the backup keeps yours). Noctalia's own settings window stores its changes separately and wins over the file; if the bar does not follow a change, look at `~/.local/state/noctalia/settings.toml`. The plate images are written to `~/.local/share/bxos/plates/`. Noctalia's own first-run wizard is turned off in this config.

## Advanced

### Every setting

```bash
bxos appearance status
bxos appearance bar position bottom      # top, bottom, left, right
bxos appearance bar style glassy         # opaque, glassy, clear
bxos appearance panels solid             # glass (default) or solid panels
bxos appearance bar clock iso            # ten clock formats (time-24h, sunday-12h, date-24h, iso ...)
bxos appearance bar battery on           # the percentage next to the battery
bxos appearance bar layout minimal       # minimal, standard (the default), dense, status
bxos appearance dock off                 # on, off, toggle, status: off autohides the dock (the Apps button stays in it)
bxos appearance appgrid launchpad        # launchpad, terminal, status
bxos appearance battery-percent on       # laptops only
bxos time format "%a %-I:%M %p"          # the bar clock's text; default "%b %-d - %H:%M" reads Nov 5 - 04:00
bxos appearance dock mode autohide       # always, autohide (default), off = autohide; no Apps button in the bar
bxos appearance windows gaps off         # no gaps and no borders
bxos appearance windows corners sharp    # theme, rounded, sharp
bxos appearance windows opacity glassy   # opaque, glassy
bxos appearance animations off
bxos appearance layout columns           # dwindle, master, columns, scrolling, monocle, floating
bxos appearance windows snap off         # floating windows stop snapping to edges (on by default)
bxos appearance font list
bxos appearance font install cascadia --yes
bxos appearance font cascadia            # the coding font: terminals (and the shell, until you pick an interface font)
bxos appearance ui-font inter            # the interface font: bar, panels and GTK apps
bxos appearance font-rendering smooth    # default, smooth, crisp, sharp
bxos appearance background random        # or: list, set NAME, next
bxos appearance apply                    # push everything you chose again
bxos appearance icons papirus --yes      # the icon set: bxos (default), papirus, status
```

### The bar's widgets in detail

- **Logo** opens the BxOS menu (`bxos menu`). **Clock** is one widget: the time as text, a popover with your local time, the other zones you follow (`bxos time world`) and a Calendar button; right click opens the Noctalia calendar.
- **Developer** (a code glyph, Standard and Dense) shows how many databases, containers and VMs are running. Its popover has three tabs: Databases (`bxos db`), Containers (`bxos containers`, over Podman or the engine `db engine` chose) and VMs (`bxos vm`). Each row has a state dot, the host ports, start and stop (stop asks for a second click), a copy button for the connection string or address, and a logs button that opens `bxos containers logs NAME` in a terminal; the footer opens the Machines page of `bxos tui`. It refreshes every 15 seconds while open and every 2 minutes for the number.
- **Dock** is on by default and autohides: hover the edge to reveal it after 50 ms, it reserves no space, and dots show which apps are running. Its first button is the Apps grid with the teal `bxos-grid` icon. It starts with six apps: the Apps grid, Files (Strata), your browser, Ghostty, your editor (VS Code until you pick another) and the Control Center (`bxos tui`). The icon under the pointer grows (`bxos appearance dock set magnification false` turns that off). After you change your default browser, file manager, terminal or editor, run `bxos appearance dock seed` to pin the new ones. The top bar never carries an Apps button, whether the dock is on or off.
- **Quick settings** (`bxos/quick`, the sliders icon) is a grid of round tiles you choose, order and extend with your own commands (`bxos quick`): Dark, Do not disturb, Night light, Touchpad, Touch screen, Window gaps, Dock, Screensaver, Zoom, Reduce motion and Share Wi-Fi by default, plus a bar size slider, the top bar layout and app grid pickers, and Themes, Wallpaper and Control (the BxOS Control Center) at the bottom. Battery percentage is in the Power panel. A tile is filled while it is on. See [Quick settings](../desktop/quick-settings.md). The bar clock format is at the bottom of the Clock panel.
- **Battery and power are one panel.** The battery is Noctalia's built-in widget (laptops only). A left click opens the BxOS **Power** panel (`bxos/power`, a panel without a bar widget of its own); a right click opens the same panel. The panel shows the charge, state, time remaining, watts, health and cycles, the power profile (Saver, Balanced, Performance), what closing the lid does on battery and on AC, Suspend and Hibernate (each asks first; Hibernate is greyed out with the reason until swap and resume are ready), and a charge limit slider when the battery supports it. It refreshes every 15 seconds while open. The lid and charge limit changes need sudo, so the panel runs them in a terminal window where the password is asked. The separate power profile widget is not on the bar.
- **System** (`bxos/system`, a monitor glyph) shows the number of waiting updates beside it, hidden when there are none. Its popover has two tabs. **Updates** lists the repository and AUR packages (`bxos system updates`), warns when a restart is needed (a kernel, systemd or glibc update, or a kernel that was already replaced), and **Update all** opens a terminal that runs `bxos system update --yes`, so you see the snapshot that comes first and the progress. **Backups** shows a row for config snapshots, system snapshots and your files with the last run, the next run, the size and a health mark (`bxos backup status`); **Back up now** and **Open Time Machine** run in a terminal too. The count is read every 10 minutes in the background and every minute while the popover is open.
- **Security center** (`bxos/security`, a shield, Standard and Dense) opens the [Security center](../desktop/security.md): the score and checks, firewall, profiles, scans, sign-in, privacy, team policy, and the VPN page. The shield shows a lock while a VPN is connected and a half shield when the score is under 80. The VPN page is one list of every VPN you can use: the saved NetworkManager VPN and WireGuard profiles and the VPN apps (NordVPN, NordLayer, Tailscale, Mullvad). Switching one on disconnects the one that is connected, unless you turn on "Allow more than one at the same time" (`bxos vpn set allow_several=true --yes`). A pin button picks a country or exit node. The same list is `bxos vpn list`.
- **App grid**: `launchpad` is the launcher's grid view. `terminal` (a Terminal-style grid) is only remembered for now: nothing draws it yet, so the launcher keeps the Launchpad grid.
- **Clock format** uses Noctalia's date format tokens (https://docs.noctalia.dev/noctalia/configuration/date-format-tokens/). A pattern without a `%`, like `MMM d - HH:mm`, is read as letters (yyyy MM dd HH mm ss a ...) and converted.

### Text in large letters

`bxos ascii` draws text in large letters with FIGlet fonts, the way `figlet` does, and paints it with a colour or a gradient. The BxOS logo is drawn the same way, in DOS Rebel.

```bash
bxos ascii BxOS                                  # DOS Rebel, the brand gradient
bxos ascii Hello --font=ansi-shadow --gradient=sunset
bxos ascii OK --font=calvin-s --color=#00ff78     # small letters, one colour
bxos ascii Deploy --gradient=#ff5f6d,#ffc371,#00dbff --direction=diagonal
bxos ascii Theme --gradient=theme                 # your theme's accent colours
echo "build ok" | bxos ascii                      # the text from stdin
bxos ascii fonts                                  # every font, in its own name
```

- **Fonts:** `dos-rebel` (the default, 8 rows), `ansi-shadow` (6 rows) and `calvin-s` (3 rows, for narrow terminals). They ship inside BxOS, so nothing is installed.
- **`--color`:** `#rrggbb`, `#rgb`, `theme` (your theme's accent) or a name: black, white, gray, red, orange, yellow, green, cyan, blue, purple, magenta, pink, boxlang, bxos.
- **`--gradient`:** a preset (`brand`, `theme`, `sunset`, `ocean`, `fire`, `forest`, `candy`, `rainbow`) or your own two or more colours separated by commas. `--direction` runs it `horizontal` (the default), `vertical` or `diagonal`.
- **When it colours:** without `--color` or `--gradient` you get the brand gradient in a terminal and plain text in a pipe or file. `--color` and `--gradient` colour even in a pipe. `--plain` and the `NO_COLOR` variable always give plain text.
- `--json` returns the lines, the font and the size.

#### Pictures as text

`bxos ascii image` draws a PNG, JPEG, GIF, WebP or SVG in the terminal. BxOS reads it with the [bx-image](https://github.com/ortus-boxlang/bx-image) module, which is built into the binary, so there is nothing to install.

```bash
bxos ascii image ~/Pictures/logo.png              # 48 columns, half blocks in full colour
bxos ascii image logo.svg --width=80              # SVGs are drawn at the size you ask for, so they stay sharp
bxos ascii image photo.jpg --style=ascii          # characters from a brightness ramp, in the picture's colours
```

- **`--style`:** `blocks` (the default) uses half blocks, two pixels per row in 24-bit colour. `ascii` uses one character per cell (` .:-=+*#%@`), coloured like the picture.
- **`--width`:** 4 to 300 columns; the height follows the picture's shape. Transparent pixels stay blank.
- Colour follows the same rules as text: on in a terminal, off in a pipe, with `--plain` or with `NO_COLOR`. `--json` returns the lines without colour.

### About this machine

`bxos about` shows the BxOS laptop, with BX in DOS Rebel on its screen, beside three panels drawn by [fastfetch](https://github.com/fastfetch-cli/fastfetch):

- **sys:** host, CPU, GPU, memory, disk and display
- **stack:** BoxLang and MatchBox, Java, Node and pnpm, Git and gh, your editor
- **look:** OS, desktop, theme, shell and terminal

Under the laptop: *BXOS powered by BoxLang* and www.boxlang.io. Open it from the BxOS menu (**About**), from the **BxOS About** launcher, or in any terminal:

```bash
bxos about            # in your terminal
bxos about --plain    # no colour
bxos about --json     # version, theme and links as data
```

- **It follows your theme.** `bxos theme set` redraws the laptop in the theme's colours (`~/.config/bxos/theme/fastfetch-logo.ans`), and the panel labels use your terminal colours.
- **Plain `fastfetch` works too.** `bxos setup shell` installs fastfetch and writes `~/.config/fastfetch/config.jsonc` once. After that it is yours to change; `bxos about` keeps using its own copy in `~/.config/bxos/fastfetch.jsonc`.
- Without fastfetch, `bxos about` shows the laptop, the version and a hint to install it.

Next: [Accessibility](accessibility.md), [Boxy's look and voice](boxy-look.md), [Shortcuts](../desktop/shortcuts.md).
