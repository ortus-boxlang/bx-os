---
title: Command reference
order: 1
summary: Every bxrig command with its usage, examples and exit codes.
---

# Command reference

Every command is `bxrig NAME ...`. This page is generated from `docs/reference/cli.json`; the same data answers `bxrig help` and `bxrig help NAME` in the terminal. The [command contract](../architecture/COMMAND-CONTRACT.md) has the details behind each one.

## How commands behave

| Flag | What it does |
|---|---|
| `--json` | Print one JSON object instead of text (see below). Every command takes it. |
| `--yes` | Apply a change that installs packages or edits system files. Without it you get the plan and exit code 2. |
| `--dry-run` | Print the plan or the exact commands and exit 0. Nothing is changed. |
| `--force` | Where it exists: replace a file BxRig would otherwise keep because you edited it. |

Settings that only touch your own config (a theme, the bar, the font) act at once and need no `--yes`.

### Exit codes

| Code | Meaning |
|---|---|
| 0 | Done, or nothing to do (also `--dry-run`). |
| 1 | A check came out negative (for example `package-status` says it is missing). |
| 2 | Usage error, or a plan was printed because `--yes` was not given. |
| 3 | Timeout, or the item is not available. |
| 4 | A precondition failed: not Arch or CachyOS, a tool or a monitor that is not there, an unknown name. |
| 5 | The official (pacman) phase failed. |
| 6 | The AUR phase, or the command you asked for, failed. |
| 7 | Partial success: some items were done, some failed. |
| 8 | Config conflict: a file you edited, or another run is in progress. |
| 9 | Internal error. |
| 10 | `update check`: an update is available. |

### JSON

```json
{ "schema": 1, "command": "dns", "version": "0.11.0", "ok": true, "exit": 0, "dry_run": false, "data": { }, "warnings": [] }
```

`data` is different for every command; `ok` is true when `exit` is 0. Scripts should read `exit` and `data`, never the text.

## All commands

**Start here**: [`init`](#bxrig-init), [`refresh`](#bxrig-refresh), [`reinstall`](#bxrig-reinstall), [`wizard`](#bxrig-wizard), [`welcome`](#bxrig-welcome), [`status`](#bxrig-status), [`doctor`](#bxrig-doctor), [`update`](#bxrig-update), [`scheduler`](#bxrig-scheduler), [`ascii`](#bxrig-ascii), [`about`](#bxrig-about), [`banner`](#bxrig-banner), [`version`](#bxrig-version), [`menu`](#bxrig-menu), [`apps`](#bxrig-apps), [`help`](#bxrig-help)

**Install and remove**: [`install`](#bxrig-install), [`remove`](#bxrig-remove), [`pkg`](#bxrig-pkg), [`catalog`](#bxrig-catalog), [`plan`](#bxrig-plan), [`install-plan`](#bxrig-install-plan), [`optional-plan`](#bxrig-optional-plan), [`profile-plan`](#bxrig-profile-plan), [`profile-install-plan`](#bxrig-profile-install-plan), [`profile-install`](#bxrig-profile-install), [`optional-install`](#bxrig-optional-install), [`profile-list`](#bxrig-profile-list), [`optional-list`](#bxrig-optional-list), [`desktop-list`](#bxrig-desktop-list), [`tui-list`](#bxrig-tui-list), [`web-list`](#bxrig-web-list), [`package-status`](#bxrig-package-status), [`package-source`](#bxrig-package-source), [`dev-plan`](#bxrig-dev-plan), [`prerequisites`](#bxrig-prerequisites), [`apps-doctor`](#bxrig-apps-doctor), [`web`](#bxrig-web), [`toolchain`](#bxrig-toolchain)

**Desktop setup**: [`setup`](#bxrig-setup), [`session`](#bxrig-session), [`login`](#bxrig-login), [`keys`](#bxrig-keys), [`runner`](#bxrig-runner), [`launcher`](#bxrig-launcher), [`default`](#bxrig-default), [`layout`](#bxrig-layout), [`assets`](#bxrig-assets), [`launchers`](#bxrig-launchers), [`config`](#bxrig-config)

**Look and feel**: [`theme`](#bxrig-theme), [`appearance`](#bxrig-appearance), [`screensaver`](#bxrig-screensaver), [`hotcorners`](#bxrig-hotcorners), [`display`](#bxrig-display), [`cast`](#bxrig-cast), [`power`](#bxrig-power), [`time`](#bxrig-time), [`weather`](#bxrig-weather), [`ports`](#bxrig-ports), [`calendar`](#bxrig-calendar), [`remind`](#bxrig-remind), [`accessibility`](#bxrig-accessibility), [`toggle`](#bxrig-toggle), [`nightshift`](#bxrig-nightshift), [`notify`](#bxrig-notify)

**System and security**: [`system`](#bxrig-system), [`security`](#bxrig-security), [`dns`](#bxrig-dns), [`kernel`](#bxrig-kernel), [`ssh`](#bxrig-ssh), [`git`](#bxrig-git), [`secrets`](#bxrig-secrets), [`vpn`](#bxrig-vpn), [`quick`](#bxrig-quick), [`cloud`](#bxrig-cloud), [`settings`](#bxrig-settings), [`dotfiles`](#bxrig-dotfiles), [`nas`](#bxrig-nas), [`backup`](#bxrig-backup), [`timemachine`](#bxrig-timemachine), [`java`](#bxrig-java), [`sdk`](#bxrig-sdk), [`mail`](#bxrig-mail), [`tui`](#bxrig-tui), [`bxtimemachine`](#bxrig-bxtimemachine), [`privacy`](#bxrig-privacy)

**Develop**: [`boxlang`](#bxrig-boxlang), [`editor`](#bxrig-editor), [`db`](#bxrig-db), [`containers`](#bxrig-containers), [`vm`](#bxrig-vm), [`android`](#bxrig-android), [`boxy`](#bxrig-boxy), [`ai`](#bxrig-ai), [`mcp`](#bxrig-mcp), [`skills`](#bxrig-skills)

**Everyday tools**: [`screenshot`](#bxrig-screenshot), [`qr`](#bxrig-qr), [`share`](#bxrig-share), [`record`](#bxrig-record), [`media`](#bxrig-media), [`browser`](#bxrig-browser), [`files`](#bxrig-files), [`webcam`](#bxrig-webcam), [`clipboard`](#bxrig-clipboard), [`emoji`](#bxrig-emoji), [`forcequit`](#bxrig-forcequit), [`window`](#bxrig-window), [`overview`](#bxrig-overview), [`quicklook`](#bxrig-quicklook), [`dictation`](#bxrig-dictation), [`announce`](#bxrig-announce), [`events`](#bxrig-events), [`timer`](#bxrig-timer), [`admin`](#bxrig-admin), [`network`](#bxrig-network), [`airplane`](#bxrig-airplane), [`usb`](#bxrig-usb), [`downloads`](#bxrig-downloads), [`cache`](#bxrig-cache), [`strata`](#bxrig-strata), [`gpu`](#bxrig-gpu), [`input`](#bxrig-input), [`audio`](#bxrig-audio), [`bluetooth`](#bxrig-bluetooth), [`wifi`](#bxrig-wifi), [`airplay`](#bxrig-airplay)

## Start here

Set up the machine, see where it stands, keep it current.

### `bxrig init` {#bxrig-init}

The setup wizard: asks the questions, shows a review, then installs on a progress screen (press v for the live log) and keeps a log file.

```text
bxrig init [--from=FILE] [--fresh | --rerun] [--plain] | init --answers=FILE [--yes [--screen]] [--dry-run] [--json] | init --print-answers [--from-system] [--json] | init --export=FILE [--force]
```

Changes the system: needs `--yes`. Without it you get the plan (exit 2); `--dry-run` shows it and exits 0.

```bash
bxrig init
bxrig init --answers=answers.json --yes
bxrig init --print-answers --from-system --json
```

### `bxrig refresh` {#bxrig-refresh}

Put a managed config back to what BxRig ships, with a backup first and without installing anything.

```text
bxrig refresh hyprland|noctalia|terminals|shell|nvim|theme|all [--starter] [--force] [--yes] [--dry-run] [--json]
bxrig refresh list [--json]
```

Changes the system: needs `--yes`. Without it you get the plan (exit 2); `--dry-run` shows it and exits 0.

```bash
bxrig refresh list
bxrig refresh terminals --dry-run
bxrig refresh hyprland --yes
bxrig refresh shell --yes --force
```

> A file you edited is kept and reported; --force overwrites it after a backup (see config history and config restore). --starter also rewrites the starter hyprland.lua or Noctalia config.toml, which are yours.

### `bxrig reinstall` {#bxrig-reinstall}

Run the setup wizard again from your saved answers (the same as init --rerun).

```text
bxrig reinstall [--yes] [--dry-run] [--json]
```

```bash
bxrig reinstall
```

> This is the way to install packages again. refresh only puts config files back.

### `bxrig wizard` {#bxrig-wizard}

The setup wizard for scripts and the setup panel: its pages and live answers (spec), a run of its steps (apply), the demo screens.

```text
bxrig wizard --demo [--out=FILE] | --pages=FILE [--out=FILE] [--answers=FILE]
bxrig wizard spec [--stage=welcome|install] [--json]
bxrig wizard state [--stage=welcome|install] [--answers=FILE] [--json]
bxrig wizard apply --answers=FILE [--stage=welcome|install] [--page=ID | --live-done] [--yes] [--dry-run] [--json]
```

Changes the system: needs `--yes`. Without it you get the plan (exit 2); `--dry-run` shows it and exits 0.

```bash
bxrig wizard --demo
bxrig wizard spec --json
bxrig wizard state --answers=answers.json --json
bxrig wizard apply --answers=answers.json --page=theme_page --yes --json
```

### `bxrig welcome` {#bxrig-welcome}

The Welcome setup for your first login, the Noctalia panel bxrig/setup: theme, windows, keyboard and AI, applied on your real desktop.

```text
bxrig welcome [--first-login] | welcome --answers=FILE [--yes] [--dry-run] [--json] | welcome status [--json] | welcome skip [--json]
```

Changes the system: needs `--yes`. Without it you get the plan (exit 2); `--dry-run` shows it and exits 0.

```bash
bxrig welcome
bxrig welcome --answers=answers.json --yes
bxrig welcome status
```

### `bxrig status` {#bxrig-status}

What is installed and configured on this machine, compared with what BxRig would do.

```text
bxrig status [--json]
```

```bash
bxrig status
bxrig status --json
```

### `bxrig doctor` {#bxrig-doctor}

Checks every tool BxRig needs (git, curl, unzip, jq, Java 21, mvm, bvm, BoxLang, MatchBox, Rust, Cargo), one status line each. Exit 4 when one is missing. --dev adds advice on your developer setup.

```text
bxrig doctor [--dev] [--json]
```

```bash
bxrig doctor
bxrig doctor --dev
bxrig doctor --json
```

> --dev checks git name and email, an SSH key, the SSH agent, commit signing, a container engine and EDITOR. They print warn with the command that fixes them and never change the exit code.

### `bxrig update` {#bxrig-update}

Check for a BxRig update, apply it, pick a channel, turn the daily notification on or off.

```text
bxrig update check [--notify] | apply [--yes] | channel [stable|beta] | notifications on|off|status [--json]
```

Changes the system: needs `--yes`. Without it you get the plan (exit 2); `--dry-run` shows it and exits 0.

```bash
bxrig update check
bxrig update apply --yes
bxrig update channel beta
bxrig update notifications on
```

> Exit 10 from `update check` means an update is available.

### `bxrig scheduler` {#bxrig-scheduler}

One scheduler on the BoxLang JVM: the update check, backups, BoxLang checks and your own tasks, with run history.

```text
bxrig scheduler [status|list] [--group=G] [--json]
bxrig scheduler show NAME [--limit=N] | history NAME [--limit=N] [--json]
bxrig scheduler add NAME --when=WHEN [--group=G] [--notify=failure|attention|always|never] [--timeout=SECONDS] -- COMMAND...
bxrig scheduler remove NAME | enable NAME | disable NAME | pause GROUP | resume GROUP | run NAME [--json]
bxrig scheduler install [--yes] [--dry-run] | uninstall [--yes] [--dry-run] | reload [--json]
```

Changes the system: needs `--yes`. Without it you get the plan (exit 2); `--dry-run` shows it and exits 0.

```bash
bxrig scheduler
bxrig scheduler install --yes
bxrig scheduler show backup-data
bxrig scheduler add photos-to-nas --when="daily 23:00" --group=sync -- rsync -a ~/Pictures nas:/photos
bxrig scheduler add tidy-downloads --when="weekly sun 10:00" -- bxrig files tidy
bxrig scheduler pause backups
```

> WHEN is every N minutes, every N hours, hourly, daily HH:MM, weekdays HH:MM, weekly DAY HH:MM or cron M H DOM MON DOW. install writes the runner (a BoxLang scheduler class) and bxrig-scheduler.service (`boxlang schedule` on it), adds the update check, the file backup and the BoxLang check as tasks, and turns off bxrig-update-check.timer and bxrig-backup.timer; it is a plan until --yes. Every run is recorded in ~/.local/state/bxrig/scheduler/history; a failure sends a notice. Exit 10 from a task counts as "needs attention" where the task lists it as ok.

### `bxrig ascii` {#bxrig-ascii}

Text in large letters (FIGlet fonts) or a picture as text art, painted with a colour or a gradient.

```text
bxrig ascii TEXT... [--font=dos-rebel|ansi-shadow|calvin-s] [--color=COLOR | --gradient=SPEC] [--direction=horizontal|vertical|diagonal] [--plain] [--json]
bxrig ascii fonts [--json]
bxrig ascii image PATH [--width=N] [--style=blocks|ascii] [--plain] [--json]
```

```bash
bxrig ascii BxRig
bxrig ascii "Hello" --font=ansi-shadow --gradient=sunset
bxrig ascii OK --color=#00ff78
bxrig ascii Rainbow --gradient=rainbow --direction=diagonal
bxrig ascii Theme --gradient=theme
bxrig ascii deploy --gradient=#ff5f6d,#ffc371,#00dbff
bxrig ascii fonts
bxrig ascii image ~/Pictures/logo.png
bxrig ascii image logo.svg --width=60
bxrig ascii image photo.jpg --style=ascii --width=80
```

> COLOR is #rrggbb, #rgb, theme (the accent of the theme that is on) or a name (black, white, gray, red, orange, yellow, green, cyan, blue, purple, magenta, pink, boxlang, bxrig). SPEC is a preset (brand, theme, sunset, ocean, fire, forest, candy, rainbow) or two or more colours separated by commas. Without --color or --gradient the brand gradient is used in a terminal and no colour into a pipe; --plain and NO_COLOR leave colour out. With no TEXT the first line of stdin is drawn. `ascii image` draws a PNG, JPEG, GIF, WebP or SVG (read by the embedded bx-image module) WIDTH columns wide (default 48): blocks are half blocks in 24-bit colour, ascii is a brightness ramp in the picture's colours; transparent pixels stay blank.

### `bxrig about` {#bxrig-about}

About this rig: the BxRig laptop logo beside the hardware, your dev stack and the look (fastfetch).

```text
bxrig about [--wait] [--plain] [--json]
```

```bash
bxrig about
bxrig about --plain
bxrig about --json
```

> Runs fastfetch with ~/.config/bxrig/fastfetch.jsonc; the logo (~/.config/bxrig/theme/fastfetch-logo.ans) follows the theme and is rewritten by `bxrig theme set`. A missing logo or config is written first. Without fastfetch the logo, version and tagline are shown. --wait asks for Enter before returning (the launcher's About window uses it).

### `bxrig banner` {#bxrig-banner}

The BXRIG wordmark in block letters, painted in the colors of the current theme (the retro greeting).

```text
bxrig banner [--plain] [--json]
```

```bash
bxrig banner
bxrig banner --plain
bxrig banner --json
```

> Five rows, painted top to bottom with the theme's accent, magenta and cyan. A pipe, --plain and NO_COLOR give plain text; --json gives the lines and the three colors.

### `bxrig version` {#bxrig-version}

The BxRig version and build.

```text
bxrig version [--json]
```

```bash
bxrig version
```

### `bxrig menu` {#bxrig-menu}

The control center: every command as a menu on your launcher (Rofi, Walker, Wofi, Fuzzel or Vicinae).

```text
bxrig menu | menu items [--json] | menu search TEXT [--json] | menu open [ROUTE] [--json]
bxrig menu ids [--json] | menu file [--yes] [--dry-run] [--json]
bxrig menu level [PATH] [--json]
```

```bash
bxrig menu
bxrig menu search 'time zone'
bxrig menu open capture
bxrig menu ids
bxrig menu file --yes
bxrig menu level "Trigger > Capture" --json
```

> Bind it to a key; the first entry, Search, lists every entry as one flat list. `menu open ROUTE` opens one submenu (system, capture, toggle, hardware, agent, shortcuts, trigger > capture); `menu open` lists the routes. A tick marks the current value (bar position, dock, window look, theme mode, power profile). Entries that do not apply here are hidden (laptop, touchpad, touchscreen, webcam, hybrid GPU, Hyprland, installed apps); Install hides apps you have. Your own ~/.config/bxrig/menu.json adds entries (a program or a bxrig command under a submenu id), hides and renames entries by id: `menu ids` lists the ids, `menu file --yes` writes an example, `menu file` checks yours. level lists the entries at one level (the top level, or the submenu at PATH) with a glyph and colour role for each: the data the Noctalia menu panel draws.

### `bxrig apps` {#bxrig-apps}

Your installed catalog apps, as a list or a launcher grid.

```text
bxrig apps | apps list [--json]
```

```bash
bxrig apps list
```

### `bxrig help` {#bxrig-help}

This list, or the usage of one command. `bxrig --help` and `bxrig -h` print the same list.

```text
bxrig help [COMMAND]
```

```bash
bxrig help
bxrig help appearance
```

## Install and remove

Apps from the catalog, any package from the repositories or the AUR, and the reverse.

### `bxrig install` {#bxrig-install}

Install catalog apps by id (or a whole group or profile).

```text
bxrig install [NAME] [--optional] [--json] [--yes] [--dry-run]
```

Changes the system: needs `--yes`. Without it you get the plan (exit 2); `--dry-run` shows it and exits 0.

```bash
bxrig install --dry-run
bxrig install --yes
```

> With no name it installs the default set; without --yes it prints the plan and changes nothing.

### `bxrig remove` {#bxrig-remove}

Uninstall catalog apps (their packages or web launchers).

```text
bxrig remove ID_OR_PACKAGE... [--yes] [--dry-run] [--json]
```

Changes the system: needs `--yes`. Without it you get the plan (exit 2); `--dry-run` shows it and exits 0.

```bash
bxrig remove lazygit --yes
```

> Protected packages (the base system, the kernel, bxrig itself) are refused.

### `bxrig pkg` {#bxrig-pkg}

Search, inspect, install and remove any package from the repositories and the AUR.

```text
bxrig pkg search TEXT [--source=all|repo|aur] [--limit=N] | info NAME | installed [--explicit] | install NAME... [--aur] [--yes] [--dry-run] | remove NAME... [--yes] [--dry-run] [--json]
```

Changes the system: needs `--yes`. Without it you get the plan (exit 2); `--dry-run` shows it and exits 0.

```bash
bxrig pkg search ripgrep
bxrig pkg install ripgrep --yes
bxrig pkg remove htop --yes
```

### `bxrig catalog` {#bxrig-catalog}

Browse the app catalog.

```text
bxrig catalog list [--group=G] [--category=C] [--tier=default|optional] [--kind=K] [--source=S] [--distro=D] [--json] | show ID [--distro=D] | groups | check | coverage [--distro=D] | version
bxrig catalog map suse|debian|ubuntu [--write] [--json]
```

```bash
bxrig catalog coverage
bxrig catalog list --distro=suse --tier=default
bxrig catalog groups
bxrig catalog list --group=ai --tier=default
bxrig catalog show lazygit
```

### `bxrig plan` {#bxrig-plan}

Show what installing would do, without doing it.

```text
bxrig plan [NAME] [--optional] [--json]
```

```bash
bxrig plan
bxrig plan --json
```

### `bxrig install-plan` {#bxrig-install-plan}

The install plan for the selection (same as plan).

```text
bxrig install-plan [NAME] [--optional] [--json]
```

### `bxrig optional-plan` {#bxrig-optional-plan}

The plan for the optional apps.

```text
bxrig optional-plan [--json]
```

### `bxrig profile-plan` {#bxrig-profile-plan}

The plan for one profile.

```text
bxrig profile-plan NAME [--optional] [--json]
```

```bash
bxrig profile-plan jvm
```

### `bxrig profile-install-plan` {#bxrig-profile-install-plan}

The install steps for one profile.

```text
bxrig profile-install-plan NAME [--optional] [--json]
```

### `bxrig profile-install` {#bxrig-profile-install}

Install a profile (jvm, containers, terminal, editors, ...).

```text
bxrig profile-install NAME [--optional] [--json] [--yes] [--dry-run]
```

Changes the system: needs `--yes`. Without it you get the plan (exit 2); `--dry-run` shows it and exits 0.

```bash
bxrig profile-install terminal --yes
```

### `bxrig optional-install` {#bxrig-optional-install}

Install the optional apps of the catalog.

```text
bxrig optional-install [--json] [--yes] [--dry-run]
```

Changes the system: needs `--yes`. Without it you get the plan (exit 2); `--dry-run` shows it and exits 0.

### `bxrig profile-list` {#bxrig-profile-list}

List the profiles.

```text
bxrig profile-list [--json]
```

### `bxrig optional-list` {#bxrig-optional-list}

List the optional apps.

```text
bxrig optional-list [--json]
```

### `bxrig desktop-list` {#bxrig-desktop-list}

List the desktop apps in the catalog.

```text
bxrig desktop-list [--json]
```

### `bxrig tui-list` {#bxrig-tui-list}

List the terminal apps in the catalog.

```text
bxrig tui-list [--json]
```

### `bxrig web-list` {#bxrig-web-list}

List the web apps in the catalog.

```text
bxrig web-list [--json]
```

### `bxrig package-status` {#bxrig-package-status}

Whether a catalog app is installed.

```text
bxrig package-status ID
```

```bash
bxrig package-status lazygit
```

### `bxrig package-source` {#bxrig-package-source}

Where a catalog app comes from (pacman, AUR, PKGBUILD, web).

```text
bxrig package-source ID
```

```bash
bxrig package-source lazygit
```

### `bxrig dev-plan` {#bxrig-dev-plan}

What the developer toolchain install would use: Java 21, Maven, Gradle, BVM, MVM.

```text
bxrig dev-plan
```

### `bxrig prerequisites` {#bxrig-prerequisites}

The same check as doctor: one status line per tool BxRig needs.

```text
bxrig prerequisites [--json]
```

### `bxrig apps-doctor` {#bxrig-apps-doctor}

Checks the catalog apps for missing or broken installs.

```text
bxrig apps-doctor [--json]
```

### `bxrig web` {#bxrig-web}

Web apps: create one from a URL, install a set (Google, Microsoft, Apple, BoxLang).

```text
bxrig web add [NAME URL] [--browser=brave|chromium|google-chrome|edge|firefox] [--yes] | list | rm NAME [--yes] | install google|microsoft|apple|boxlang|all [--yes] [--dry-run] [--json]
```

Changes the system: needs `--yes`. Without it you get the plan (exit 2); `--dry-run` shows it and exits 0.

```bash
bxrig web add Notes https://notes.example.com --yes
bxrig web install google --yes
bxrig web rm Notes --yes
```

### `bxrig toolchain` {#bxrig-toolchain}

Language toolchains outside the always-installed BoxLang one (Node via nvm, Rust, Python, Go, PHP).

```text
bxrig toolchain node [--yes] [--dry-run] [--json]   (Bun and Deno: bxrig install bun deno)
```

Changes the system: needs `--yes`. Without it you get the plan (exit 2); `--dry-run` shows it and exits 0.

```bash
bxrig toolchain node --yes
```

## Desktop setup

The BxRig shell: the session, the keys, the defaults.

### `bxrig setup` {#bxrig-setup}

Set up the BxRig shell (Hyprland with Noctalia), terminals, keyboards, status.

```text
bxrig setup hyprland [--terminal=ghostty|kitty|alacritty|foot|konsole] [--layout=dwindle|master|columns|scrolling|monocle|floating] [--workspaces=N] [--natural-scroll] [--layouts=us-intl,es] [--theme=dark|light|auto] [--wallpaper=box|grid|aurora|minimal] | terminal [--default=ghostty] [--also=a,b] | shell [--shell=zsh|fish|bash] | path | xremap | undo hyprland|xremap | status [--yes] [--dry-run] [--json]
bxrig setup boot [status] | setup undo boot [--yes] [--dry-run] [--json]
```

Changes the system: needs `--yes`. Without it you get the plan (exit 2); `--dry-run` shows it and exits 0.

```bash
bxrig setup hyprland --yes
bxrig setup terminal --default=ghostty --also=kitty --yes
bxrig setup boot --yes
bxrig setup path --yes
```

### `bxrig session` {#bxrig-session}

Which session SDDM starts: BxRig.

```text
bxrig session show | set bxrig [--yes] [--dry-run] [--json]
```

Changes the system: needs `--yes`. Without it you get the plan (exit 2); `--dry-run` shows it and exits 0.

```bash
bxrig session show
```

### `bxrig login` {#bxrig-login}

The BxRig login screen: an SDDM theme that follows your theme. Shows the lockout rule from the system.

```text
bxrig login status | enable | disable | sync | autologin on|off [--yes] [--dry-run] [--json]
```

Changes the system: needs `--yes`. Without it you get the plan (exit 2); `--dry-run` shows it and exits 0.

```bash
bxrig login status
bxrig login enable --dry-run
bxrig login autologin on --dry-run
```

### `bxrig keys` {#bxrig-keys}

The shortcut table: show, search, run, rebind, check conflicts, apply to the BxRig shell, Traditional or Mac style.

```text
bxrig keys show | search TEXT | run ID | style [traditional|mac] [--keyboard=pc|apple] [--swap=on|off] [--yes] | mac [on|off|status] [--yes] | set ID KEYS [--yes] [--force] | reset ID [--yes] | conflicts | sheet | render xremap|hyprland | check | apply [--yes] [--dry-run] [--force] [--json]
```

Changes the system: needs `--yes`. Without it you get the plan (exit 2); `--dry-run` shows it and exits 0.

```bash
bxrig keys show
bxrig keys search screenshot
bxrig keys run color-picker
bxrig keys style mac --keyboard=pc --yes
bxrig keys set emoji Super+Ctrl+E --yes
bxrig keys mac on --yes
bxrig keys conflicts
```

> Two styles share one table: Traditional (classic Super-key tiling keys) and Mac (Cmd-style keys through xremap). The Mac style on a PC keyboard swaps Alt and Win; an Apple keyboard never swaps. `keys conflicts` checks the table, the remaps of the style that is on and your own hl.bind lines. keys sheet (Super+K) opens the shortcuts browser: groups as tabs, keycaps, a live filter; the same page is bxrig tui shortcuts.

### `bxrig runner` {#bxrig-runner}

Which launcher and which menu program BxRig uses (Rofi, Walker, Wofi, Fuzzel, Vicinae).

```text
bxrig runner list | show | doctor | launch | select JSON_ENTRIES [--prompt=TEXT] | set PROVIDER | menu-set PROVIDER | icon-theme NAME|auto | launcher-command PROVIDER JSON_ARGV | menu-command PROVIDER JSON_ARGV [--json]
```

```bash
bxrig runner list
bxrig runner set rofi
bxrig runner icon-theme Papirus
bxrig runner doctor
```

### `bxrig launcher` {#bxrig-launcher}

Vicinae as BxRig's launcher: the BxRig theme, BxRig's actions as script commands, and file search.

```text
bxrig launcher [status] [--json]
bxrig launcher setup [--yes] [--dry-run] [--json]
bxrig launcher scripts [--yes] [--dry-run] | scripts remove [--yes] [--json]
bxrig launcher files [QUERY]
bxrig launcher search [QUERY] [--limit=N] [--json]
bxrig launcher run ID [QUERY] [--dry-run] [--json]
```

Changes the system: needs `--yes`. Without it you get the plan (exit 2); `--dry-run` shows it and exits 0.

```bash
bxrig launcher
bxrig launcher setup --yes
bxrig launcher scripts --yes
bxrig launcher files invoice
bxrig launcher search capture --json
bxrig launcher run theme:nord
```

> setup is a plan until --yes: it makes Vicinae the launcher and the menu, writes ~/.local/share/vicinae/themes/bxrig.toml (rewritten by every `bxrig theme set`) and selects it with `vicinae theme set bxrig`, writes the script commands to ~/.local/share/vicinae/scripts/bxrig and starts `vicinae server` when it is not running. Vicinae's settings.json is never edited. files opens vicinae://launch/files/search with QUERY typed in. search gives one ranked list for what you type: a calculator answer first, then menu actions (with their path), applications and themes, then web searches. Rows you run often rise (frecency, kept in ~/.local/state/bxrig/launcher.json). run does what a row says; ids come from search --json. Answer and web rows are made from the query, so pass the words after the id (launcher run web:ddg bash docs).

### `bxrig default` {#bxrig-default}

Default apps: browser, terminal, file manager.

```text
bxrig default show | browser ID | terminal ID | filemanager ID | editor neovim|vscode|zed|kate [--yes] [--dry-run] [--json]
```

Changes the system: needs `--yes`. Without it you get the plan (exit 2); `--dry-run` shows it and exits 0.

```bash
bxrig default show
bxrig default browser brave --yes
bxrig default editor neovim --yes
```

> editor sets the app for text files (xdg-mime) and EDITOR and VISUAL in ~/.config/environment.d/50-bxrig-editor.conf (from the next login).

### `bxrig layout` {#bxrig-layout}

Window layout at runtime: tile or float (toggle).

```text
bxrig layout [toggle|float|tile|status] [--dry-run] [--json]
```

```bash
bxrig layout toggle
```

### `bxrig assets` {#bxrig-assets}

Brand assets (logo, icon, wallpapers): list, or install them; wallpaper packs you can download.

```text
bxrig assets list | install [--yes] [--dry-run] [--json]
bxrig assets wallpapers [list] | install PACK [--yes] [--dry-run] | remove PACK [--yes] [--json]
```

Changes the system: needs `--yes`. Without it you get the plan (exit 2); `--dry-run` shows it and exits 0.

```bash
bxrig assets list
bxrig assets wallpapers
bxrig assets wallpapers install omarchy --yes
```

> A wallpaper pack is downloaded only when you ask (about 74 MB for omarchy: 101 backgrounds of the Omarchy themes, MIT licensed). It is fetched with git at a pinned release and checked against a known commit, then unpacked into ~/.local/share/bxrig/wallpapers/omarchy/THEME/ with a CREDITS.md. bxrig theme wallpaper next cycles the current theme's images.

### `bxrig launchers` {#bxrig-launchers}

A BxRig submenu in your application menu (opt-in): the setup wizard, the runner menu, the Control Center and its pages.

```text
bxrig launchers on|off|status [--yes] [--dry-run] [--json]
```

Changes the system: needs `--yes`. Without it you get the plan (exit 2); `--dry-run` shows it and exits 0.

```bash
bxrig launchers status
bxrig launchers on --dry-run
bxrig launchers on --yes
bxrig launchers off --yes
```

> `on` writes one entry per page to ~/.local/share/applications (BxRig Databases, ...), each opening `bxrig tui PAGE` in your terminal, and the BxRig icon (16 to 256 px PNGs and the scalable SVG) to ~/.local/share/icons/hicolor/SIZExSIZE/apps/bxrig.png. An entry you edited is kept, never overwritten or removed. `off` (or `bxrig remove launchers`) takes them out again. Nothing is added unless you ask.

### `bxrig config` {#bxrig-config}

The managed config files: list, diff, apply, restore a backup, history. A file you edited is never overwritten.

```text
bxrig config list|diff NAME|apply NAME|restore NAME ID|history [NAME] [--yes] [--dry-run] [--force] [--json]
bxrig config restore NAME ID --yes
```

```bash
bxrig config list
bxrig config diff hypr/bxrig.lua
bxrig config history
```

> BxRig never overwrites a file you edited; `config status` shows which ones are yours.

## Look and feel

Themes, fonts, bar, dock, windows, monitors and power.

### `bxrig theme` {#bxrig-theme}

Themes: 15 bundled (10 community themes, 5 BxRig), set one, light or dark, install from git.

```text
bxrig theme list | show NAME | set NAME [--mode=theme|dark|light|auto] [--keep-wallpaper] [--keep-look] | look NAME | random | next | wallpaper next|random | wallpapers | mode theme|dark|light|auto | install GIT_URL [--name=N] [--force] | import PATH [--name=N] [--force] | remove NAME | vscode [--yes] [--dry-run] | status [--dry-run] [--json]
```

```bash
bxrig theme list
bxrig theme set tokyo-night --mode=dark
bxrig theme install https://github.com/user/theme --name=mine
bxrig theme look nord
bxrig theme set nord --keep-look
bxrig theme mode auto
bxrig theme vscode --yes
```

> A theme colours the bar, terminals, btop, Neovim, GTK and Qt apps, tmux, fzf, launchers and more. VS Code is opt-in.

### `bxrig appearance` {#bxrig-appearance}

Bar layout, dock, app grid, battery percentage, windows, animations, layout, fonts and backgrounds, one setting at a time.

```text
bxrig appearance status|apply [--json]
bxrig appearance bar show|hide|toggle
bxrig appearance bar position top|bottom|left|right
bxrig appearance bar style opaque|glassy|clear
bxrig appearance bar mode always|autohide|smart
bxrig appearance bar legibility auto|always|off|status|refresh
bxrig appearance bar clock ID
bxrig appearance bar battery on|off
bxrig appearance bar layout minimal|standard|dense|status [--yes]
bxrig appearance island [status] | set KEY VALUE | reset [--dry-run] [--json]
bxrig appearance bar size auto|small|medium|large|xlarge|status [SCREEN] [--yes]
bxrig appearance bar refresh [--yes]
bxrig appearance dock show|hide
bxrig appearance dock on|off|toggle|status [--yes]
bxrig appearance dock mode always|autohide|smart
bxrig appearance dock position bottom|left|right
bxrig appearance bar get [KEY] | set KEY VALUE [--dry-run] [--json]
bxrig appearance dock get [KEY] | set KEY VALUE [--dry-run] [--json]
bxrig appearance dock background clear|glass|solid [--dry-run]
bxrig appearance appgrid launchpad|terminal|status [--yes]
bxrig appearance battery-percent on|off|status [--yes]
bxrig appearance tray [status|list] | pin NAME... | unpin NAME... | drawer on|off | reset [--yes]
bxrig appearance windows gaps on|off
bxrig appearance windows corners theme|rounded|sharp
bxrig appearance windows opacity opaque|glassy
bxrig appearance windows one-window-ratio on|off
bxrig appearance windows snap on|off
bxrig appearance animations on|off
bxrig appearance layout dwindle|master|columns|scrolling|monocle|floating
bxrig appearance workspaces [N|status]
bxrig appearance font list
bxrig appearance font ID
bxrig appearance font install ID [--yes]
bxrig appearance ui-font list
bxrig appearance ui-font ID
bxrig appearance ui-font install ID [--yes]
bxrig appearance font-rendering default|smooth|crisp|sharp|status
bxrig appearance background list
bxrig appearance background set NAME_OR_PATH
bxrig appearance background next
bxrig appearance background random
bxrig appearance icons bxrig|papirus|status [--yes]
```

```bash
bxrig appearance bar position bottom
bxrig appearance bar layout minimal --yes
bxrig appearance bar size auto
bxrig appearance bar size medium DP-1
bxrig appearance bar size large --yes
bxrig appearance dock off --yes
bxrig appearance windows gaps off
bxrig appearance layout columns
bxrig appearance font install cascadia --yes
bxrig appearance ui-font inter
bxrig appearance font-rendering smooth
bxrig appearance background random
bxrig appearance icons papirus --yes
```

> Settings act at once (no --yes); --dry-run shows the commands. `bar get` and `dock get` list every setting with its value, limits and tab (basic or more); `set KEY VALUE` changes one inside its limits (exit 2 outside them, 4 for an unknown key); `dock background clear|glass|solid` sets the dock opacity, blur and shadow together. What you choose is remembered, and `appearance apply` pushes it again. `bar layout`, `dock on|off|toggle`, `appgrid` and `battery-percent` rewrite ~/.config/noctalia/config.toml (backup kept; a file with changes of your own needs --yes). The `terminal` app grid style is only stored for now: nothing draws it yet. `icons` is the exception to "act at once": it installs papirus-icon-theme and writes the BxRig icon theme and settings files, so it prints a plan (exit 2) until --yes; `bxrig` (the default after setup) is the BxRig icons over Papirus-Dark, `papirus` is Papirus-Dark alone. `font` is the coding font (terminals, and the shell until an interface font is set); `ui-font` is the font of the bar, panels and GTK apps; `font-rendering` writes ~/.config/fontconfig/conf.d/60-bxrig-rendering.conf (`default` removes it unless you edited it).

### `bxrig screensaver` {#bxrig-screensaver}

The screensaver: terminal art in the theme's colours on every monitor after a while idle, then the lock.

```text
bxrig screensaver [status] [--json]
bxrig screensaver on|off [--yes]
bxrig screensaver set screensaver=SECONDS lock=SECONDS effects=NAME,NAME [--yes]
bxrig screensaver logo text TEXT|image PATH|reset [--yes]
bxrig screensaver effects [--json]
bxrig screensaver start [--effect=NAME] [--idle]
bxrig screensaver stop
bxrig screensaver preview [EFFECT]
bxrig screensaver run [--effect=NAME]
```

Changes the system: needs `--yes`. Without it you get the plan (exit 2); `--dry-run` shows it and exits 0.

```bash
bxrig screensaver preview clock
bxrig screensaver set screensaver=300 lock=600 --yes
bxrig screensaver logo text ACME --yes
bxrig screensaver off --yes
```

> Effects: sweep, laptop, rain, clock, stars, logo; they take turns, a minute each. Defaults: the screensaver after 150 s idle, the lock after 300 s (0 for never), both counted from the start of idle. On Hyprland, Noctalia runs them as idle behaviors (bxrig screensaver start, with stop as the resume command). start opens a full-screen terminal per monitor; preview runs it in this terminal. Any key, click, scroll or mouse move closes it. Settings: ~/.config/bxrig/screensaver.json.

### `bxrig hotcorners` {#bxrig-hotcorners}

Hot corners: an action for each screen corner (overview, notifications, show desktop, lock, launcher, agents, themes).

```text
bxrig hotcorners [status] [--json]
bxrig hotcorners set CORNER=ACTION... [--yes]
bxrig hotcorners off [--yes]
```

Changes the system: needs `--yes`. Without it you get the plan (exit 2); `--dry-run` shows it and exits 0.

```bash
bxrig hotcorners set top-left=overview bottom-right=lock --yes
bxrig hotcorners off --yes
```

> CORNER is top-left, top-right, bottom-left or bottom-right. Hyprland uses Noctalia's hot corners.

### `bxrig display` {#bxrig-display}

Monitors: scale, rotation, mode, position, mirroring the laptop panel, turning it off, brightness.

```text
bxrig display list|status [--json]
bxrig display scale NAME auto|0.5..4
bxrig display rotate NAME 0|90|180|270
bxrig display identify [SECONDS]
bxrig display mode NAME preferred|WxH[@R]
bxrig display position NAME auto|XxY
bxrig display vrr NAME on|off
bxrig display hdr NAME auto|on|off
bxrig display mirror on|off
bxrig display laptop on|off
bxrig display brightness [up|down|set N]
bxrig display modes NAME [--json]
bxrig display arrange NAME right-of|left-of|above|below OTHER
bxrig display layout laptop|extend|mirror|external
bxrig display apply | reset
bxrig display revert
```

```bash
bxrig display list
bxrig display scale DP-2 1.5
bxrig display mirror on
bxrig display brightness set 40
bxrig display layout extend
bxrig display arrange DP-2 right-of eDP-1
bxrig display revert
```

> On Hyprland it writes theme/monitors.lua and reloads. `vrr` writes the per-monitor VRR policy; `hdr` writes the per-monitor HDR capability policy (auto, on or off). `arrange` works out the position from the sizes (pixels divided by the scale, turned for 90 and 270 degrees); `layout` is laptop only, laptop plus monitors, the laptop mirrored, or monitors only; `revert` goes back to what was saved before the last change (again: forward). `brightness` without an argument reads the laptop panel level. The panel is `bxrig/display` (Quick settings tile Display, `Super+Ctrl+D`).

### `bxrig cast` {#bxrig-cast}

Show your screen on a TV, play a file or page on a Chromecast or Apple TV, and let an iPhone, iPad or Mac show on this computer.

```text
bxrig cast [list] [--json]
bxrig cast present [--dry-run]
bxrig cast play [FILE|URL] --to=NAME [--dry-run] [--json]
bxrig cast stop --to=NAME [--dry-run] [--json]
bxrig cast receive on|off|status [--json]
```

```bash
bxrig cast
bxrig cast present
bxrig cast play talk.mp4 --to="Living room TV"
bxrig cast stop --to="Living room TV"
bxrig cast receive on
```

> TVs are found with avahi (`avahi-browse`). `present` opens GNOME Network Displays, which finds the TV and sends the whole screen to a Chromecast or Miracast TV. `play` (without a FILE it opens the file chooser) and `stop` use catt for a Chromecast and pyatv (atvremote) for an Apple TV, which plays files and music but cannot be sent the screen from Linux. `receive` is `bxrig airplay` (UxPlay): your iPhone, iPad or Mac can show on this computer. Google Cast from a phone to this computer is not possible yet: no Linux program receives it. The programs and their arguments are data (`catalog/cast-backends.json`). None of this was tried on a real Chromecast or Apple TV yet.

### `bxrig power` {#bxrig-power}

Laptop power: battery details, profile, lid action on battery and on AC, hibernate, charge limit, setup of the power tools, doctor.

```text
bxrig power status [--json]
bxrig power profile [performance|balanced|saver]
bxrig power lid [battery|ac] suspend|hibernate|lock|ignore [--yes]
bxrig power hibernate [--yes]
bxrig power charge-limit [PERCENT|off|status] [--yes]
bxrig power charge-start [PERCENT|status] [--yes] [--dry-run] [--json]
bxrig power charge-once [on|off|status] [--yes] [--dry-run] [--json]
bxrig power history [status|sample|clear|export json|csv] [--yes] [--json]
bxrig power automation [status|on|off|run|set KEY VALUE] [--yes] [--json]
bxrig power setup [--yes] [--force]
bxrig power doctor [--json]
```

Changes the system: needs `--yes`. Without it you get the plan (exit 2); `--dry-run` shows it and exits 0.

```bash
bxrig power status --json
bxrig power profile saver
bxrig power lid battery hibernate --yes
bxrig power lid ac lock --yes
bxrig power hibernate --dry-run
bxrig power charge-limit 80 --yes
bxrig power doctor
```

> `power status --json` has one entry per battery (percent, state, watts, time_remaining_minutes, health_percent, cycles, charge_limit; -1 when unknown) and the lid action on battery and on AC. `power lid ACTION` without battery or ac sets both. `power hibernate` exits 4 unless disk swap (zram does not count), the kernel resume= parameter and the kernel are ready; it is a plan (exit 2) without --yes. `power charge-limit` writes the kernel attribute charge_control_end_threshold and keeps it with a small systemd unit; it exits 4 on a battery without that attribute (not verified on real hardware). `power setup` does nothing on a machine without a battery unless you add --force.

### `bxrig time` {#bxrig-time}

The time zone and the clock: show, set (by zone or by a place in your own words), follow your location, network time, the bar clock format, the world clock, and the time in any place.

```text
bxrig time status [--json]
bxrig time in PLACE [--json]
bxrig time near @LAT,LON [--json]
bxrig time zone [--list | ZONE | PLACE] [--yes]
bxrig time sync [--yes]
bxrig time auto on|off|status [--yes]
bxrig time ntp on|off [--yes]
bxrig time format [FORMAT | default]
bxrig time world [status | set NAME,NAME... | add NAME | remove NAME | on | off] [--yes] [--json]
```

Changes the system: needs `--yes`. Without it you get the plan (exit 2); `--dry-run` shows it and exits 0.

```bash
bxrig time zone Europe/Madrid --yes
bxrig time sync --yes
bxrig time auto on --yes
bxrig time world set Europe/Madrid,America/New_York --yes
bxrig time format "%a %-I:%M %p"
bxrig time in Sydney
bxrig time zone Madrid --yes
bxrig time world add "Ciudad de México" --yes
```

> `time auto on` sends your Wi-Fi networks or IP address to a location web service; the plan says so first. `time format` sets the bar clock's text in Noctalia date format tokens (or MMM d - HH:mm patterns); it acts at once and rewrites the Noctalia config. A place is typed in your own language (`Tokio`, `Ciudad de México`): the place search (Open-Meteo) finds it, shows the first match and keeps its coordinates for the weather. `time world` keeps those places in `~/.config/bxrig/worldclock.json`.

### `bxrig weather` {#bxrig-weather}

The weather where you are or anywhere you name, typed in your own language; your place and units.

```text
bxrig weather [in] PLACE [--json]
bxrig weather place [PLACE | auto] [--yes]
bxrig weather place list [--json]
bxrig weather place add PLACE | use NAME | remove NAME [--yes] [--json]
bxrig weather units [auto|c|f] [--yes]
bxrig weather units wind auto|kmh|mph|ms|kn [--yes]
bxrig weather units pressure hpa|inhg|mmhg [--yes]
bxrig weather search PLACE [--json]
bxrig weather world [--json]
```

Changes the system: needs `--yes`. Without it you get the plan (exit 2); `--dry-run` shows it and exits 0.

```bash
bxrig weather in Mexico City
bxrig weather en Tokio
bxrig weather place Madrid --yes
bxrig weather place auto --yes
bxrig weather units f --yes
```

> The weather comes from Open-Meteo (no key; only coordinates are sent). The place search takes the name in any language and answers in the language of your locale. A reading is kept 15 minutes in `~/.cache/bxrig/weather`; offline, the last one shows marked as stale. `place auto` guesses your place from your IP address with ipwho.is (it sees the address); it asks first (a plan without `--yes`). Units auto: Fahrenheit for US, LR, MM, BS, BZ, KY and PW locales, Celsius elsewhere. The words of a weather code are English for now. Your place, the places you saved (up to 10: `place add`, `place use`, `place remove`) and your units are in `~/.config/bxrig/weather.json`. Wind follows the temperature unit (mph for Fahrenheit) until you pick one with `units wind`; pressure shows in hPa unless you pick inHg or mmHg.

### `bxrig ports` {#bxrig-ports}

What listens on which port, and stopping it.

```text
bxrig ports [list] [--json]
bxrig ports stop TARGET [--yes] [--dry-run]
bxrig ports kill TARGET [--yes] [--dry-run]
bxrig ports free PORT [--yes] [--force] [--dry-run]
```

Changes the system: needs `--yes`. Without it you get the plan (exit 2); `--dry-run` shows it and exits 0.

```bash
bxrig ports
bxrig ports stop 3000 --yes
bxrig ports free 8080 --yes
bxrig ports kill pid:4102 --yes
```

> TARGET is a port (`3000` or `:3000`) or a process (`pid:4102`). `stop` sends SIGTERM (the process can still save its work), `kill` sends SIGKILL, `free` stops everything of yours that holds the port, waits 3 seconds and says whether the port is free (`--force` then kills what is left). A process that is not yours, a system service, is never stopped from here: the answer carries the line to run yourself (`sudo kill PID`). Without `--yes` it shows the plan. The Control Center Ports page and the Developer panel Ports tab show the same rows.

### `bxrig calendar` {#bxrig-calendar}

Your calendars on this machine (iCal addresses and Google Calendar), kept in sync by vdirsyncer, and the agenda read from them.

```text
bxrig calendar [list] [--json]
bxrig calendar add ical NAME URL [--json]
bxrig calendar add google NAME --client-id=ID --client-secret-file=FILE [--json]
bxrig calendar remove NAME [--yes] [--dry-run]
bxrig calendar sync [NAME] [--json]
bxrig calendar agenda [--days=N] [--json]
```

Changes the system: needs `--yes`. Without it you get the plan (exit 2); `--dry-run` shows it and exits 0.

```bash
bxrig calendar add ical holidays webcal://example.org/holidays.ics
bxrig calendar add google work --client-id=123.apps.googleusercontent.com --client-secret-file=~/Downloads/secret.txt
bxrig calendar sync
bxrig calendar agenda --days=3
```

> BxRig writes its own vdirsyncer config (~/.config/bxrig/vdirsyncer/config, mode 600, passed as VDIRSYNCER_CONFIG), so a vdirsyncer setup of your own is never touched. An iCal address is read only; webcal:// is fetched as https://. Google needs the CalDAV API on and an OAuth client of type Desktop app; the first sync, in a terminal, opens Google's sign-in. With the scheduler installed, adding a calendar adds the task calendar-sync (every 15 minutes). remove deletes only the local copy.

### `bxrig remind` {#bxrig-remind}

A reminder that pops up at a time you choose.

```text
bxrig remind TEXT --at=HH:MM | --at="YYYY-MM-DD HH:MM" | --at="tomorrow HH:MM" | --in=30m|2h|1d [--json]
bxrig remind [list] [--json]
bxrig remind done ID | remove ID [--json]
bxrig remind clear [--done] [--yes] [--json]
bxrig remind due [--json]
```

Changes the system: needs `--yes`. Without it you get the plan (exit 2); `--dry-run` shows it and exits 0.

```bash
bxrig remind "Call Ana" --in=30m
bxrig remind "Stand up" --at=09:25
bxrig remind "Renew the domain" --at="2026-12-01 10:00"
bxrig remind list
bxrig remind done 3
bxrig remind "Send the invoice" --at="tomorrow 09:00"
bxrig remind clear --done --yes
```

> Reminders are kept in ~/.config/bxrig/reminders.json. An HH:MM that has passed today means tomorrow; "tomorrow HH:MM" always means tomorrow. `clear` forgets every reminder, or only the finished ones with --done; without --yes it shows what it would do. `due` shows the reminders whose time has come as notices; the scheduler task reminders runs it every minute (added with the first reminder when the scheduler is installed).

### `bxrig accessibility` {#bxrig-accessibility}

Zoom like a Mac, reduce motion, and three high-contrast themes. All off until you turn them on.

```text
bxrig accessibility [status] [--json]
bxrig accessibility zoom on|off|status|in|out|toggle [--dry-run] [--json]
bxrig accessibility reduce-motion on|off|status [--dry-run] [--json]
bxrig accessibility contrast dark|light|colorblind|off|status [--dry-run] [--json]
```

Changes the system: needs `--yes`. Without it you get the plan (exit 2); `--dry-run` shows it and exits 0.

```bash
bxrig accessibility
bxrig accessibility zoom on
bxrig accessibility reduce-motion on
bxrig accessibility contrast dark
```

> zoom on makes the zoom keys work: Option+Cmd+8 toggles, Option+Cmd+= zooms in, Option+Cmd+- zooms out (Option is Alt, Cmd is Super). While zoom is off the keys only say how to turn it on. Hyprland zooms around the pointer (cursor:zoom_factor). reduce-motion turns off window, bar and app animations. contrast picks bxrig-contrast-dark, bxrig-contrast-light or bxrig-colorblind (every text colour at least 7:1, WCAG AAA); off goes back to your theme. Settings act at once; --dry-run shows the commands.

### `bxrig toggle` {#bxrig-toggle}

Quick switches. Today: stay awake (Noctalia caffeine).

```text
bxrig toggle stay-awake [on|off]
```

```bash
bxrig toggle stay-awake
```

### `bxrig nightshift` {#bxrig-nightshift}

Night light: on, off, toggle, status (sunset to sunrise from your time zone).

```text
bxrig nightshift [on|off|toggle|status] [--location=LAT,LON] [--json]
bxrig nightshift schedule sun|always|HH:MM-HH:MM | temp KELVIN
```

```bash
bxrig nightshift toggle
bxrig nightshift on --location=40.4,-3.7
```

### `bxrig notify` {#bxrig-notify}

Notifications through Noctalia: do not disturb, snooze, clear, and notices for the time, battery and weather.

```text
bxrig notify dnd on|off|toggle|status | snooze [30m|2h|90s|off] | clear [--history] | time | battery | weather [--json]
bxrig notify settings [KEY [VALUE]] [--json]
bxrig notify list [--json] | dismiss ID | dismiss --app=APP | dismiss --all [--json]
bxrig notify pin ID | unpin ID | mute APP | unmute APP | open ID [--json]
bxrig notify watch [--start | --stop | --once [--seconds=N]] [--json]
```

```bash
bxrig notify dnd toggle
bxrig notify snooze 2h
bxrig notify clear --history
bxrig notify battery
bxrig notify settings position bottom_right
bxrig notify list --json
bxrig notify dismiss --app=Slack
bxrig notify pin 12
bxrig notify mute Slack
bxrig notify open 12
bxrig notify watch --start
```

> time, battery and weather show one notice through notify-send. weather asks wttr.in over the network. list shows the recent notifications grouped by app; they come from a log the watcher keeps (the last 50), so it holds only what arrived while the watcher ran.

## System and security

Updates, snapshots, DNS, kernels, keys and secrets.

### `bxrig system` {#bxrig-system}

See what is waiting to be updated, update the system (a snapshot first), lock, suspend, log out, reboot, shut down.

```text
bxrig system updates [--json]
bxrig system update [--repo | --aur | --all] [--yes] [--dry-run] [--json]
bxrig system lock | suspend | logout|reboot|shutdown [--yes] [--dry-run] [--json]
bxrig system restart shell|audio|wifi|bluetooth [--yes] [--dry-run] [--json]
bxrig system password
bxrig system firmware [check] [--json] | system firmware update [--yes] [--dry-run] [--json]
bxrig system speedtest network|disk|dns|last [--json]
```

Changes the system: needs `--yes`. Without it you get the plan (exit 2); `--dry-run` shows it and exits 0.

```bash
bxrig system updates --json
bxrig system update --yes
bxrig system update --repo --dry-run
bxrig system update --aur --yes
bxrig system reboot --yes
bxrig system restart audio --yes
bxrig system firmware
bxrig system speedtest disk
```

> updates only reads: repository and AUR counts and the package list, and whether a restart is needed (exit 4 without checkupdates from pacman-contrib). update takes a snapshot first, then updates the repository (--repo), the AUR (--aur, exit 4 without yay or paru) or both (--all, the default). lock and suspend act at once; logout, reboot and shutdown need --yes (the menu asks first). restart shell stops and starts Noctalia; audio restarts PipeWire and WirePlumber; wifi and bluetooth unblock the radio and turn it on. password runs passwd on your terminal. firmware asks fwupd (LVFS: BIOS/UEFI, SSDs, docks) for updates; update installs them on your terminal. speedtest network runs speedtest-cli; disk writes and reads 1 GiB in ~/.cache with direct I/O; dns is dns bench; last shows the last result of each test (only the latest is kept, in ~/.local/state/bxrig/speedtest-last.json).

### `bxrig security` {#bxrig-security}

Fingerprint (sudo, graphical prompts, lock screen) and security key for sudo, SSH server, passwordless sudo, with guards.

```text
bxrig security status [--json]
bxrig security fingerprint status | list | verify [--json]
bxrig security fingerprint enroll [--finger=NAME] [--yes]
bxrig security fingerprint delete --finger=NAME|--all [--yes]
bxrig security fingerprint on|off [sudo|polkit|lock|all] [--yes] [--dry-run]
bxrig security fido2 on|off|register [--yes]
bxrig security ssh-server on|off [--yes]
bxrig security passwordless-sudo on|off [--yes]
```

Changes the system: needs `--yes`. Without it you get the plan (exit 2); `--dry-run` shows it and exits 0.

```bash
bxrig security status
bxrig security fingerprint status
bxrig security fingerprint on --dry-run
bxrig security fingerprint enroll --finger=right-index-finger --yes
bxrig security passwordless-sudo on --yes
```

> PAM changes are one `sufficient` line (sudo and polkit only, never login), with a backup; sudoers is checked with visudo first. `--dry-run` prints the exact line.

### `bxrig dns` {#bxrig-dns}

DNS servers of the active connections: Cloudflare, Google, Quad9, your own, or back to DHCP. bench times each one to pick the fastest.

```text
bxrig dns [cloudflare|google|quad9|dhcp|custom IP[,IP...]] [--yes] [--dry-run]
bxrig dns bench [--json]
```

Changes the system: needs `--yes`. Without it you get the plan (exit 2); `--dry-run` shows it and exits 0.

```bash
bxrig dns
bxrig dns bench
bxrig dns cloudflare --yes
bxrig dns custom 9.9.9.10 --yes
```

### `bxrig kernel` {#bxrig-kernel}

List, install and remove kernels. Never edits the bootloader.

```text
bxrig kernel list | install NAME | remove NAME [--yes] [--dry-run] [--json]
```

Changes the system: needs `--yes`. Without it you get the plan (exit 2); `--dry-run` shows it and exits 0.

```bash
bxrig kernel list
bxrig kernel install linux-cachyos-lts --yes
```

### `bxrig ssh` {#bxrig-ssh}

Create an SSH key (ed25519; an existing one is kept).

```text
bxrig ssh key [--email=ADDRESS] [--yes] [--dry-run] [--json]
```

```bash
bxrig ssh key --email=me@example.com --yes
```

### `bxrig git` {#bxrig-git}

Sign commits and tags with your SSH key.

```text
bxrig git signing [status] [--json]
bxrig git signing on [--key=PATH] [--yes] [--dry-run] [--json]
bxrig git signing off [--yes] [--dry-run] [--json]
```

Changes the system: needs `--yes`. Without it you get the plan (exit 2); `--dry-run` shows it and exits 0.

```bash
bxrig git signing
bxrig git signing on --yes
bxrig git signing on --key=~/.ssh/work_ed25519 --yes
```

> on sets gpg.format ssh, user.signingkey, commit.gpgsign and tag.gpgsign, and adds your email and key to ~/.config/git/allowed_signers so git can verify. It needs the key (bxrig ssh key --yes) and git user.email. off stops signing and keeps the key. Add the key to GitHub as a Signing key for the Verified badge.

### `bxrig secrets` {#bxrig-secrets}

API keys and tokens in the system keyring, loaded per command, exported encrypted.

```text
bxrig secrets status | setup [--keyring=kwallet|gnome-keyring|none] [--yes] | list [--type=ai|other] | set NAME [--from-file=F] [--type=ai|other] [--provider=ID] | get NAME [--show] | unset NAME --yes | apply [--yes] | global on NAME --yes|off NAME|show | unlock | lock | export FILE [--plain] [--force] --yes | import FILE [--overwrite] --yes | env [NAMES...] | run [NAMES...] [--strict] -- COMMAND [ARGS...] [--json]
```

Changes the system: needs `--yes`. Without it you get the plan (exit 2); `--dry-run` shows it and exits 0.

```bash
bxrig secrets set ANTHROPIC_API_KEY
bxrig secrets run ANTHROPIC_API_KEY -- claude
bxrig secrets list
```

### `bxrig vpn` {#bxrig-vpn}

VPNs in one list: saved NetworkManager profiles and the VPN apps (NordVPN, NordLayer, Tailscale, Mullvad); connect, disconnect, pick a place.

```text
bxrig vpn list | status [NAME] | locations NAME [--json]
bxrig vpn connect NAME [--location=PLACE] | disconnect [NAME] [--dry-run] [--json]
bxrig vpn settings NAME [--json] | setting NAME KEY on|off [--dry-run]
bxrig vpn tailscale machines | exit-node [NAME|none] | send [FILE...] --to=MACHINE [--dry-run] [--json]
bxrig vpn set allow_several=true|false [--yes] [--dry-run] [--json]
bxrig vpn nordvpn setup [--yes] [--json]
```

```bash
bxrig vpn list
bxrig vpn connect tailscale
bxrig vpn connect nordvpn --location=Germany
bxrig vpn disconnect
bxrig vpn settings nordvpn
bxrig vpn setting nordvpn killswitch on
bxrig vpn tailscale machines
bxrig vpn tailscale send report.pdf --to=laptop
bxrig vpn set allow_several=true --yes
bxrig vpn nordvpn setup --yes
```

> NAME is a provider from `vpn list` (nordvpn, nordlayer, tailscale, mullvad) or a saved profile as listed there (`nm:Home`). Choosing one disconnects the one that is connected first, unless `allow_several=true` (Tailscale next to another VPN; routes and DNS can clash). connect and disconnect act at once and take `--dry-run`; `set` and `nordvpn setup` need `--yes`. The providers are data (`catalog/vpn-providers.json`, extend with `~/.config/bxrig/vpn-providers.json`). `list` is empty when no VPN is installed; the other verbs exit 4 then. `--location` takes a value from `vpn locations NAME` (`default` connects as it is, `none` clears a Tailscale exit node). `settings` lists the switches an app reports (kill switch, auto-connect; a switch the installed version does not report is not listed) and `setting` changes one at once. `tailscale machines` lists the tailnet, `tailscale exit-node NAME|none` picks the exit node, `tailscale send` runs Taildrop (without FILE it opens the file chooser). The top bar VPN icon (plugin `bxrig/vpn`) is the same list.

### `bxrig quick` {#bxrig-quick}

The tiles of the Quick settings panel: list them with their state, flip one, choose and order them, add your own.

```text
bxrig quick [list [ID]] [--json]
bxrig quick toggle ID [--dry-run] [--json]
bxrig quick tiles ID,ID,... [--yes] [--dry-run] [--json]
bxrig quick custom add ID --label=TEXT --glyph=NAME --on="CMD" [--off="CMD"] [--state="CMD"] [--action] [--yes] [--dry-run] [--json]
bxrig quick custom rm ID [--yes] [--dry-run] [--json]
bxrig quick reset [--yes] [--dry-run] [--json]
```

```bash
bxrig quick
bxrig quick toggle dnd
bxrig quick tiles dark,dnd,zoom,wifi-qr --yes
bxrig quick custom add home-vpn --label="Home VPN" --glyph=shield --on="bxrig vpn connect nm:Home" --off="bxrig vpn disconnect" --yes
bxrig quick reset --yes
```

> The tiles are data (`catalog/quick-tiles.json`) plus your own in `~/.config/bxrig/quick.json`. `toggle` acts at once (an action tile runs its command); `tiles`, `custom` and `reset` change the file and need `--yes` (without it a plan). A built-in tile runs BxRig commands; a tile of yours runs the program you name: the commands are words separated by spaces, with no quoting and no shell. `--state` exits 0 while the tile is on. Tiles that do not apply (no touchpad) are left out. The panel is the Quick settings popover of the bar (plugin `bxrig/quick`).

### `bxrig cloud` {#bxrig-cloud}

Cloud storage with rclone: remotes, mounts as systemd user units.

```text
bxrig cloud remotes | configure | mount NAME [--path=DIR] [--yes] | unmount NAME [--yes] | status [--json]
```

Changes the system: needs `--yes`. Without it you get the plan (exit 2); `--dry-run` shows it and exits 0.

```bash
bxrig cloud remotes
bxrig cloud mount gdrive --path=~/Drive --yes
```

### `bxrig settings` {#bxrig-settings}

Export and import your BxRig settings as one archive.

```text
bxrig settings export FILE.tar.gz [--force] | import FILE.tar.gz [--yes] [--json]
```

Changes the system: needs `--yes`. Without it you get the plan (exit 2); `--dry-run` shows it and exits 0.

```bash
bxrig settings export my-settings.tar.gz
bxrig settings import my-settings.tar.gz --yes
```

### `bxrig dotfiles` {#bxrig-dotfiles}

Apply your dotfiles repo with chezmoi, yadm, stow or plain links, never overwriting unasked, with undo.

```text
bxrig dotfiles plan REPO [--method=chezmoi|yadm|stow|links] | apply REPO [--method=M] [--overwrite] [--yes] [--dry-run] | status | undo [--yes] [--dry-run] [--json]
```

Changes the system: needs `--yes`. Without it you get the plan (exit 2); `--dry-run` shows it and exits 0.

```bash
bxrig dotfiles plan https://github.com/me/dotfiles
bxrig dotfiles apply https://github.com/me/dotfiles --yes
```

### `bxrig nas` {#bxrig-nas}

Your NAS boxes: find them, save their details, list shares, mount them (also automatically), test them, mirror folders to them, use one as a backup target.

```text
bxrig nas setup [--yes]
bxrig nas discover [--json]
bxrig nas add NAME --host=H [--protocol=smb|nfs] [--user=U] [--vers=3.1.1] [--ask-password | --password-file=F]
bxrig nas list | show NAME | remove NAME [--yes]
bxrig nas shares NAME
bxrig nas mount|unmount NAME SHARE [--yes]
bxrig nas auto on|off NAME SHARE [--yes]
bxrig nas test NAME [SHARE]
bxrig nas sync NAME SRC --to=SHARE[/PATH] [--delete] [--yes]
bxrig nas use NAME SHARE [--path=bxrig-backup]
```

Changes the system: needs `--yes`. Without it you get the plan (exit 2); `--dry-run` shows it and exits 0.

```bash
bxrig nas discover
bxrig nas add synology --host=ds920.local --user=me --ask-password
bxrig nas shares synology
bxrig nas mount synology backups --yes
bxrig nas auto on synology backups --yes
bxrig nas use synology backups
```

> SMB mounts are made by root, so the password is also kept in /etc/bxrig/nas/NAME.cred (mode 600); the plan says so. The SMB version is negotiated unless you give --vers. Nothing on the NAS is deleted unless you add --delete to a sync.

### `bxrig backup` {#bxrig-backup}

Backups of your BxRig setup, of the system and of your files, and a way to move them around.

```text
bxrig backup config now [--reason=TEXT] [--with-secrets]
bxrig backup config list
bxrig backup config show ID
bxrig backup config diff ID
bxrig backup config restore ID [--only=PATH] [--packages] [--yes] [--dry-run]
bxrig backup config auto on|off|status
bxrig backup config prune [--keep=N] [--yes]
bxrig backup config paths
bxrig backup config add PATH
bxrig backup config remove PATH
bxrig backup snapshots status
bxrig backup snapshots list [--json]
bxrig backup snapshots setup [--home] [--yes]
bxrig backup snapshots create [--description=TEXT] [--yes]
bxrig backup snapshots delete ID
bxrig backup snapshots changes ID
bxrig backup snapshots restore ID PATH [--yes]
bxrig backup data status
bxrig backup data targets [--json]
bxrig backup data target add NAME --type=local|sftp|rest|s3|b2|azure|gs|rclone [--path=P --host=H --user=U --url=U --bucket=B --endpoint=URL --region=R --container=C --project=ID --credentials=FILE --remote=R] [--ask-keys | --keys-file=F]
bxrig backup data target remove NAME [--yes]
bxrig backup data init NAME [--yes]
bxrig backup data run [--target=NAME] [--yes]
bxrig backup data list [--target=NAME]
bxrig backup data files ID [PATH]
bxrig backup data restore ID --to=DIR [--include=PATH] [--yes]
bxrig backup data verify [--deep]
bxrig backup data forget [--yes]
bxrig backup data retention [--daily=N --weekly=N --monthly=N]
bxrig backup data schedule hourly|daily|off|status [--yes]
bxrig backup data include|exclude add|remove PATH_OR_PATTERN
bxrig backup send ID|all --to=TARGET [--from=TARGET] [--yes]
bxrig backup export data ID --to=FILE.tar|FILE.zip [--path=/PATH] [--target=NAME] [--yes]
bxrig backup export config ID --to=FILE.tar.gz [--yes]
bxrig backup status [--json]
bxrig backup timeline [--local] [--json]
```

Changes the system: needs `--yes`. Without it you get the plan (exit 2); `--dry-run` shows it and exits 0.

```bash
bxrig backup status --json
bxrig backup config now
bxrig backup config list
bxrig backup config diff 20261113T153000
bxrig backup config restore 20261113T153000 --dry-run
bxrig backup config restore 20261113T153000 --only=.config/hypr --yes
bxrig backup snapshots setup --yes
bxrig backup snapshots list
bxrig backup snapshots restore 12 /home/me/projects/app --dry-run
bxrig backup data target add do --type=s3 --endpoint=https://nyc3.digitaloceanspaces.com --bucket=mybackups --ask-keys
bxrig backup data init do --yes
bxrig backup data run --yes
bxrig backup data schedule daily --yes
bxrig backup data restore latest --to=~/restored --yes
bxrig backup send latest --from=usb --to=do --yes
bxrig backup export data latest --to=~/projects.zip --path=/home/me/Projects --yes
bxrig backup export config 20261113T153000 --to=~/my-setup.tar.gz --yes
bxrig backup timeline --local
```

> A config snapshot is taken by itself before update, system update, init, reinstall and refresh (turn it off with backup config auto off). Secrets and SSH keys are never in it unless you add --with-secrets, which stores your secrets export, encrypted with a passphrase you type.

### `bxrig timemachine` {#bxrig-timemachine}

BxTimeMachine: every backup of your system, setup and files on one timeline, with browse, restore, export and send.

```text
bxrig timemachine [--demo] [--local]
```

```bash
bxrig timemachine
bxrig timemachine --local
bxrig timemachine --demo
```

> It needs a terminal (also available as bxtimemachine). Restore, export, send and back up now show the plan first and change nothing until you press y. --local skips the network targets so it opens at once; --demo shows made-up data and runs nothing.

### `bxrig java` {#bxrig-java}

Your Java versions: jenv switches them, SDKMAN or Temurin supplies them. 21 is always there.

```text
bxrig java setup [--versions=25,17] [--yes] | status | list | available | install MAJOR|IDENTIFIER [--yes] [--dry-run] | global ID|MAJOR [--yes] | local ID|MAJOR [--yes] | remove ID [--yes] [--json]
```

Changes the system: needs `--yes`. Without it you get the plan (exit 2); `--dry-run` shows it and exits 0.

```bash
bxrig java setup --yes
bxrig java setup --versions=25,17 --yes
bxrig java install 25 --yes
bxrig java global 21 --yes
bxrig java local 25 --yes
```

> jenv (in ~/.jenv) only switches versions; the JDKs come from SDKMAN (when installed: bxrig sdk setup) or are downloaded as Temurin from Adoptium into ~/.local/share/bxrig/java. setup installs jenv, enables its export, maven and gradle plugins, installs JDK 21 plus any --versions, and makes 21 the global version. New shells load jenv through ~/.config/bxrig/jenv.sh and jenv.fish (run bxrig refresh shell once on an existing setup). global is `jenv global`, local is `jenv local`. The system's own JDKs are never deleted. default still works as the old name of global.

### `bxrig sdk` {#bxrig-sdk}

Java, Maven and Gradle through SDKMAN: install, switch, remove.

```text
bxrig sdk status | setup [--yes] | list java|maven|gradle | available java|maven|gradle | install CANDIDATE VERSION [--yes] | default CANDIDATE VERSION [--yes] | remove CANDIDATE VERSION [--yes] [--dry-run] [--json]
```

Changes the system: needs `--yes`. Without it you get the plan (exit 2); `--dry-run` shows it and exits 0.

```bash
bxrig sdk setup --yes
bxrig sdk available maven
bxrig sdk install maven 3.9.9 --yes
bxrig sdk default gradle 8.10.2 --yes
```

> setup installs SDKMAN into ~/.sdkman without touching your shell files. Maven and Gradle reach your shells through ~/.config/bxrig/sdk.sh and sdk.fish, which the shell starters source (bxrig refresh shell on an existing setup). Version lists come from api.sdkman.io.

### `bxrig mail` {#bxrig-mail}

A mail catcher for development: a local inbox for the mail your apps send, in a container.

```text
bxrig mail start [--keep] [--smtp-port=N] [--ui-port=N] [--yes] | stop | status | remove [--keep-data] [--yes] | list [--limit=N] | show ID | delete ID [--yes] | clear [--yes] | open [ID] | test [--to=ADDR] [--subject=TEXT] | env [--dry-run] [--json]
```

Changes the system: needs `--yes`. Without it you get the plan (exit 2); `--dry-run` shows it and exits 0.

```bash
bxrig mail start --yes
bxrig mail env
bxrig mail test
bxrig mail list
bxrig mail start --keep --yes
```

> Runs Mailpit in a container (the engine bxrig db engine chose). SMTP is 127.0.0.1:1025 and the web inbox is http://127.0.0.1:8025, both local only. Mail is thrown away when the catcher stops unless you start it with --keep. The Control Center has a Mail page that refreshes by itself.

### `bxrig tui` {#bxrig-tui}

Control Center: every BxRig screen in one terminal, or one page on its own.

```text
bxrig tui [PAGE] [--sidebar|--no-sidebar] [--demo] [--icons=on|off] [--json]
bxrig tui list [--json]
```

```bash
bxrig tui
bxrig tui databases
bxrig tui apps
bxrig tui list
bxrig tui dashboard --json
bxrig tui --demo
```

> It needs a terminal. `bxrig tui` opens the Control Center with the sidebar; `bxrig tui PAGE` opens that page alone with the sidebar collapsed, like an app of its own (an unknown page exits 2). The backslash key or Ctrl+b (or a click on the left strip or the breadcrumb) opens and closes the sidebar, Tab and Shift+Tab still change page, and Left opens a collapsed sidebar. --sidebar and --no-sidebar force it either way; below 90 columns it starts collapsed. Nothing is remembered. `tui list` prints the page ids and titles. Enter on a warning shows the plan of the fix before anything changes. --json prints a page's data without a terminal; --demo shows made-up data and runs nothing. Icons are Nerd Font glyphs: on when a Nerd Font is installed, or force them with --icons=on|off or BXRIG_ICONS. `tui apps` is the Apps manager: Installed, Discover and Updates tabs, a search box that is always there, install and remove with a plan first (see the Apps guide).

### `bxrig bxtimemachine` {#bxrig-bxtimemachine}

The same as timemachine: BxTimeMachine, your backups through time.

```text
bxrig bxtimemachine [--demo] [--local]
```

```bash
bxrig bxtimemachine
```

### `bxrig privacy` {#bxrig-privacy}

What leaves this machine: which AI runs where, your keys, agent data, MCP servers, telemetry; and switches for local only and telemetry.

```text
bxrig privacy [--json] | local-only [--off] [--yes] | telemetry off|on [AGENT...] [--yes] [--json]
```

Changes the system: needs `--yes`. Without it you get the plan (exit 2); `--dry-run` shows it and exits 0.

```bash
bxrig privacy
bxrig privacy local-only --yes
bxrig privacy telemetry off --yes
```

## Develop

BoxLang, editors, databases, containers, virtual machines and AI agents.

### `bxrig boxlang` {#bxrig-boxlang}

BoxLang status, MatchBox home, logs and .env, modules (ForgeBox), the VS Code extension, links.

```text
bxrig boxlang status | check | update [--yes] [--dry-run] | home [--open] | run FILE [ARGS...] | repl | use VERSION [--json]
bxrig boxlang modules list|search TEXT|installed|outdated [--json] | install SLUG... | update [SLUG...] | remove SLUG... [--yes] [--dry-run]
bxrig boxlang servers [list] | status NAME | add PATH [--name=NAME] | scan DIR [--depth=N] [--yes] | remove NAME | start|stop|restart NAME [--dry-run] | log NAME [--follow] | open NAME | folder NAME [--json]
bxrig boxlang matchbox use VERSION | matchbox status | matchbox log-level LEVEL [--yes] | matchbox env list|set KEY VALUE|unset KEY [--yes] | vscode | links | welcome [--json]
```

```bash
bxrig boxlang servers scan ~/code --yes
bxrig boxlang servers start shop-api
bxrig boxlang servers open shop-api
bxrig boxlang check
bxrig boxlang update --yes
bxrig boxlang home --open
bxrig boxlang run hello.bxs
bxrig boxlang modules outdated --json
bxrig boxlang modules remove bx-ftp --yes
bxrig boxlang status
bxrig boxlang modules list
bxrig boxlang use 1.8.0
bxrig boxlang matchbox status
bxrig boxlang matchbox log-level debug --yes
bxrig boxlang matchbox env set OPENAI_API_KEY sk-... --yes
```

> check compares the BoxLang you run (the jar next to `boxlang`) with downloads.ortussolutions.com version-latest.properties and runs `bx-module outdated`; it exits 10 when anything is behind, like `update check`. update uses bvm (`bvm install latest`, `bvm use latest`) when it is there, else the quick installer (`install-boxlang latest --non-interactive`). home is BOXLANG_HOME or ~/.boxlang. run and repl hand the terminal to the real `boxlang`. Module commands wrap bx-module; installed and outdated --json give rows. servers registers BoxLang MiniServer apps (miniserver.json) and CommandBox apps (server.json) in ~/.config/bxrig/servers.json; a MiniServer runs detached with its log in ~/.local/state/bxrig/servers, a CommandBox app through `box server start|stop|log directory=PATH`; running means its port is listening.

### `bxrig editor` {#bxrig-editor}

Neovim with LazyVim, the BoxLang plugin and themes that follow the BxRig theme.

```text
bxrig editor lazyvim [--yes] | boxlang [--yes] | status | refresh [--force] [--yes] [--json]
```

Changes the system: needs `--yes`. Without it you get the plan (exit 2); `--dry-run` shows it and exits 0.

```bash
bxrig editor lazyvim --yes
bxrig editor status
```

### `bxrig db` {#bxrig-db}

Databases as containers (Podman or Docker): PostgreSQL, MySQL, Redis, MongoDB, Couchbase, vector stores.

```text
bxrig db engines | list | start ENGINE [--name N] [--port P] [--password-file FILE | --ask-password] [--yes] [--dry-run] | stop|status|logs ENGINE [--name N] | remove ENGINE [--name N] [--keep-data] --yes | info ENGINE [--name N] [--show-password] | engine [podman|docker] | menu [--json]
```

Changes the system: needs `--yes`. Without it you get the plan (exit 2); `--dry-run` shows it and exits 0.

```bash
bxrig db engines
bxrig db start postgres --yes
bxrig db info postgres
```

### `bxrig containers` {#bxrig-containers}

Containers on the configured engine (Podman or Docker): list, start, stop, restart, logs; Podman helpers: doctor, rootless socket, docker compatibility.

```text
bxrig containers doctor | socket enable [--yes] | docker-compat [--yes] [--json]
bxrig containers list [--json]
bxrig containers start|stop|restart NAME [--json]
bxrig containers logs NAME [--lines=N] [--json]
```

Changes the system: needs `--yes`. Without it you get the plan (exit 2); `--dry-run` shows it and exits 0.

```bash
bxrig containers doctor
bxrig containers list --json
bxrig containers logs web --lines=100
```

### `bxrig vm` {#bxrig-vm}

Virtual machines in containers: Windows (dockur) and Linux desktops (webtop), with sizes and status.

```text
bxrig vm list | status [NAME] | size [NAME] | info NAME [--show-password] | doctor | versions linux|windows | create windows [NAME] [--version=V] [--ram=8G] [--cpus=N] [--disk=64G] [--share=PATH|none] | create linux NAME [--tag=ubuntu-xfce] [--cpus=N] [--memory=4G] [--share=PATH|none] [--gpu=none|auto|intel|amd|nvidia] | start|stop|logs NAME | open NAME [--web] [--fullscreen] | remove NAME [--keep-data] [--yes] [--dry-run] [--json]
```

Changes the system: needs `--yes`. Without it you get the plan (exit 2); `--dry-run` shows it and exits 0.

```bash
bxrig vm doctor
bxrig vm create linux dev --tag=ubuntu-xfce --yes
bxrig vm open dev
```

### `bxrig android` {#bxrig-android}

Android apps on your desktop with Waydroid. Off until you set it up; Google Play by default.

```text
bxrig android [--json] | setup [--vanilla] [--yes] | start | stop | apps | open [APP] | install FILE.apk [--yes] | register [--open] | remove [--data] [--yes] [--json]
```

Changes the system: needs `--yes`. Without it you get the plan (exit 2); `--dry-run` shows it and exits 0.

```bash
bxrig android
bxrig android setup --yes
bxrig android apps
bxrig android open Firefox
bxrig android install ~/Downloads/app.apk --yes
```

### `bxrig boxy` {#bxrig-boxy}

Boxy's character and voice: name, colour, seasonal outfits, hold-to-talk with Voxtype, speech on this machine (English and Spanish) or from a server. All opt in.

```text
bxrig boxy [--json] | look [--name=N] [--color=theme|#RRGGBB] [--outfit=auto|none|ID] [--holidays=LIST|none] [--birthday=MM-DD]
bxrig boxy export [--dir=DIR] | state | listen start|stop|toggle | say TEXT | config
bxrig boxy icon show|hide|toggle|status [--dry-run] [--yes] [--json]
bxrig boxy voice [on|off|set] [--url=URL] [--model=M] [--voice=V] [--key=SECRET_NAME] [--format=wav|mp3|opus|flac] [--json]
bxrig boxy voice local [--lang=auto|en|es] [--voice=NAME] [--accent=latam|castilian] [--speed=N] [--hear=auto|en|es] [--yes] | list [--lang=en|es] | test [--lang=en|es]
bxrig boxy model [status] | local | cloud PROVIDER [--model=ID] [--url=URL] [--yes] [--dry-run] [--json]
```

Changes the system: needs `--yes`. Without it you get the plan (exit 2); `--dry-run` shows it and exits 0.

```bash
bxrig boxy
bxrig boxy look --name=Pixel --color=#ff8800 --outfit=auto --holidays=christmas,halloween
bxrig boxy voice set --url=https://api.openai.com/v1/audio/speech --model=tts-1 --voice=alloy --key=OPENAI_API_KEY
bxrig boxy voice local --lang=auto --accent=latam --hear=auto --yes
bxrig boxy voice test --lang=es
bxrig boxy listen toggle
bxrig boxy model cloud openrouter --yes
```

### `bxrig ai` {#bxrig-ai}

AI: local models on llama.cpp (hardware, engine, models, the server with OpenAI and Anthropic APIs), BoxLang agents (bx-agents), coding agents, tmux sessions, the pull-down AI shell.

```text
bxrig ai session start [ID] [--name=N] [--dir=PATH] [--dry-run]
bxrig ai session list
bxrig ai session attach NAME
bxrig ai session stop NAME --yes [--json]
bxrig ai status [--json]
bxrig ai hardware [--json]
bxrig ai setup [--models=ID,ID|--picks=all] [--tune] [--yes] [--dry-run]
bxrig ai engine [status|install|update] [--source=official|aur] [--yes] [--dry-run]
bxrig ai models [list] [--json]
bxrig ai models recommend [--all] [--json]
bxrig ai models pull ID|hf:OWNER/REPO[/FILE]... [--no-test] [--background] [--yes]
bxrig ai models use ID
bxrig ai models test [ID]
bxrig ai models tune [ID] [--yes]
bxrig ai models remove ID [--yes] [--dry-run]
bxrig ai serve [status|start|stop|restart] [--listen=127.0.0.1|0.0.0.0] [--port=N] [--yes] [--json]
bxrig ai discover [QUERY] [--fits] [--tools] [--vision] [--embeddings] [--limit=N] [--json]
bxrig ai downloads [clear | cancel ID] [--json]
bxrig ai bench [ID] [--json]
bxrig ai link [opencode|crush [--off] [--default] [--yes] [--dry-run]] [--json]
bxrig ai text summarize|rewrite|fix|explain|translate|reply|menu|source [--lang=L] [--from=selection|clipboard] [--text=T] [--to=clipboard|notify|stdout] [--json]
bxrig ai ask TEXT [--model=ID] [--json]
bxrig ai agents [list] [--json]
bxrig ai agents install|update [--snapshot|--stable] [--yes] [--dry-run]
bxrig ai agents new NAME [bxAgents new flags]
bxrig ai agents NAME VERB [bxAgents flags]
bxrig ai agents start|stop|status NAME [--json]
bxrig ai agents restart [NAME] [--json]
bxrig ai agents open [NAME]
bxrig ai agents chat [NAME] [--window]
bxrig ai agents ask TEXT [--agent=NAME] [--thread=ID] [--json]
bxrig ai agents approve|reject THREAD [--agent=NAME] [--session] [--json]
bxrig ai agents setup [--no-start] [--yes] [--dry-run]
bxrig ai agents skills [NAME] [show|approve|remove SKILL] [--all] [--yes] [--json]
bxrig ai agents default [NAME]
bxrig ai agents dir [PATH]
bxrig ai agents add PATH
bxrig ai agents forget NAME [--yes]
bxrig ai agents profile [--off]
bxrig ai list
bxrig ai default [ID] [--yes]
bxrig ai launch [ID] [--dry-run]
bxrig ai running [--json]
bxrig ai panel [--json]
bxrig ai panel list [--json]
bxrig ai panel add ID... [--yes]
bxrig ai panel remove ID... [--yes]
bxrig ai panel reset [--yes]
bxrig ai shell [toggle|status] [--backend=hyprland|yakuake] [--dry-run] [--json]
```

Changes the system: needs `--yes`. Without it you get the plan (exit 2); `--dry-run` shows it and exits 0.

```bash
bxrig ai setup --yes
bxrig ai models recommend
bxrig ai models pull gemma-4-e4b --yes
bxrig ai discover qwen --fits
bxrig ai agents install --yes
bxrig ai agents Boxy chat
bxrig ai agents setup --yes
bxrig ai serve status
bxrig ai list
bxrig ai session start --name=work
```

### `bxrig mcp` {#bxrig-mcp}

BxRig's own tools for any coding agent or editor, as an MCP server (Boxy's tools, read-only unless --write).

```text
bxrig mcp [--json] | tools | serve [--write] | link [AGENT...] [--write] [--yes] | unlink [AGENT...] [--yes] [--json]
```

Changes the system: needs `--yes`. Without it you get the plan (exit 2); `--dry-run` shows it and exits 0.

```bash
bxrig mcp
bxrig mcp link --yes
bxrig mcp link pi-agent claude-code --write --yes
bxrig mcp tools
```

### `bxrig skills` {#bxrig-skills}

Agent skills for BoxLang and BxRig: install, update, remove.

```text
bxrig skills list [--tag=T] | search TEXT | show OWNER/REPO/SLUG | install [bxrig|boxlang|matchbox|OWNER/REPO/SLUG]... [--yes] | installed | update [--yes] | remove NAME [--yes] | status | link [--json]
```

Changes the system: needs `--yes`. Without it you get the plan (exit 2); `--dry-run` shows it and exits 0.

```bash
bxrig skills install --yes
bxrig skills list
bxrig skills status
```

## Everyday tools

Screenshots, clipboard, windows, dictation and hardware helpers.

### `bxrig screenshot` {#bxrig-screenshot}

Screenshots: screen, region, window, OCR text, QR codes, a color picker, or a menu.

```text
bxrig screenshot screen|region|window [--edit] | ocr | qr | color | menu [--dry-run] [--json]
bxrig screenshot settings [--copy=on|off] [--save=on|off] [--edit[=on|off]] [--card=on|off] [--dir=PATH] [--json]
```

```bash
bxrig screenshot region
bxrig screenshot screen --edit
bxrig screenshot ocr
bxrig screenshot color
bxrig screenshot settings
bxrig screenshot settings --copy=on --save=off
```

### `bxrig qr` {#bxrig-qr}

Make a QR code from text (printed in the terminal, or saved with --out).

```text
bxrig qr TEXT [--out=FILE.png] [--json]
```

```bash
bxrig qr https://boxlang.io
bxrig qr 'wifi text' --out=wifi.png
```

### `bxrig share` {#bxrig-share}

Send files, a folder or the clipboard to a phone or computer nearby with LocalSend, or open it to receive.

```text
bxrig share file [PATH...] | folder [PATH] | clipboard [--to=DEVICE] [--dry-run] [--json]
bxrig share receive [--dry-run] [--json]
```

```bash
bxrig share file report.pdf
bxrig share folder ~/Photos/trip --to="Pixel 9"
bxrig share clipboard
bxrig share receive
```

> Sending uses LocalSend's command line, localsend-cli (LocalSend 1.18 and later): without --to it lists the devices it finds and you pick one, on your terminal (the menu opens one). Without a path a file chooser asks (kdialog when installed, else zenity). clipboard sends what you copied as a text file. receive opens the LocalSend app. Exit 4 when localsend-cli or LocalSend is missing.

### `bxrig record` {#bxrig-record}

Recording: screen, voice memos and camera videos (start, stop, list, play, rename, delete).

```text
bxrig record [toggle|start|stop|status] [--region] [--audio=desktop|mic] [--webcam[=bottom-right|bottom-left|top-right|top-left]] [--webcam-size=small|medium|large] [--dry-run] [--json]
bxrig record start audio|screen|camera [--audio=mic] [--dry-run] [--json]
bxrig record list [--json]
bxrig record play ID | rename ID NAME [--json]
bxrig record delete ID [--yes] [--json]
```

```bash
bxrig record toggle
bxrig record start --region
bxrig record toggle --audio=desktop
bxrig record toggle --webcam
bxrig record start --webcam=top-left --webcam-size=small --audio=mic
```

> --audio=desktop adds what the speakers play, --audio=mic the default microphone (both through pactl). Desktop and microphone together are not offered: wf-recorder takes one audio source. Exit 2 for another audio value. --webcam puts your webcam in a corner while it records (bottom-right unless you name another), so it is in the video; it ends with the recording. Hyprland pins it (the BxRig module's rules). start audio records a voice memo (pw-record, a .wav); start camera records the webcam with ffmpeg (an .mp4, add --audio=mic for sound); both need nothing else running. list gives every bxrig recording as { id, name, kind (audio, screen, camera), seconds, size, at, file }, newest first; rename only sets a display name, the file keeps its name; delete needs --yes.

### `bxrig media` {#bxrig-media}

What is playing and its controls: play, pause, next, seek, volume, mute.

```text
bxrig media [status|play-pause|play|pause|next|previous|players] [--player=NAME] [--json]
bxrig media seek SECONDS|+N|back N|forward N [--player=NAME]
bxrig media volume [0-100|+N|up [N]|down [N]] [--player=NAME] [--json]
bxrig media mute [on|off|toggle] [--player=NAME] [--json]
```

```bash
bxrig media
bxrig media play-pause
bxrig media seek +10
bxrig media seek back 10
bxrig media volume 40
bxrig media volume down 10
bxrig media mute
bxrig media status --json
```

> Works with any MPRIS player (Spotify, Firefox, mpv, ...) through playerctl. status is the default: state (playing, paused, stopped or none), title, artist, album, cover art file (from the player, a download, a cover next to the track or the picture inside it), the app icon file, position and length in seconds, volume, muted. No player running is not an error for status (state none). volume and mute use the player's own volume; a player without one is controlled through the default output (wpctl), and volumeTarget in the JSON says which. A muted player is set to 0 and its old level is restored on unmute. The command line reads -N as an option, so decreases are words: seek back N, volume down N. The media panel and the bar widget (Super+Ctrl+M) use this command. Exit 4 when playerctl is missing or a control action finds no player, 2 for a bad value, 6 when the player refuses.

### `bxrig browser` {#bxrig-browser}

Your default browser in a private window.

```text
bxrig browser private [URL] [--dry-run] [--json]
```

```bash
bxrig browser private
bxrig browser private https://example.com --dry-run
```

> Reads the default web browser (set by `default browser` or the wizard) and starts it with its private flag: Firefox --private-window, Chromium, Brave and Chrome --incognito, Edge --inprivate. Another browser exits 4.

### `bxrig files` {#bxrig-files}

Your default file manager in the folder of the focused window.

```text
bxrig files here [DIR] [--dry-run] [--json]
```

```bash
bxrig files here
bxrig files here ~/Documents
```

> Without DIR it uses the working directory of the focused window's newest child process (Hyprland), else your home folder, and opens it with xdg-open, so `default filemanager` decides which file manager.

### `bxrig webcam` {#bxrig-webcam}

A small live webcam preview, on or off with one key.

```text
bxrig webcam toggle|status [--dry-run] [--json]
```

```bash
bxrig webcam toggle
bxrig webcam status
```

> mpv on /dev/video0 in a window of class bxrig-webcam, which the Hyprland module floats and sizes. Exit 4 without mpv or a webcam.

### `bxrig clipboard` {#bxrig-clipboard}

Clipboard history (cliphist): pick, list, show, copy, pin, delete, save, clear, status.

```text
bxrig clipboard pick | status [--json]
bxrig clipboard list [QUERY] [--limit=N] [--json]
bxrig clipboard show ID | copy ID [--json]
bxrig clipboard pin ID [on or off] [--json]
bxrig clipboard delete ID [--yes] [--json]
bxrig clipboard save ID [FILE] [--json]
bxrig clipboard clear [--yes]
```

```bash
bxrig clipboard pick
bxrig clipboard list token --json
bxrig clipboard copy 42
```

> list gives the history, pinned first then newest, as rows { id, kind (text, link, code, image), preview, chars, size, pinned, thumb } (an image has a cached file in thumb). show prints one entry in full (text up to 4000 characters). copy puts an entry back on the clipboard. pin keeps an entry at the top, delete removes one entry (needs --yes), save writes one to a file (the Downloads folder when you give none). The launcher and clipboard panels use these.

### `bxrig emoji` {#bxrig-emoji}

The emoji picker: rofimoji on its own, or the panel data (list, recent, copy).

```text
bxrig emoji
bxrig emoji list [QUERY] [--category=C] [--limit=N] [--json]
bxrig emoji recent [--limit=N] [--json]
bxrig emoji copy EMOJI [--json]
```

```bash
bxrig emoji
bxrig emoji list happy --limit=20
bxrig emoji list --category=food
bxrig emoji copy 🎉
```

> With no word it opens the rofimoji picker. list searches names and keywords of about 1,870 emoji (gemoji data, MIT) and gives rows { emoji, name, category, keywords } plus the category names. copy puts the emoji on the clipboard with wl-copy and remembers it for recent. The emoji panel (Super+Ctrl+E) uses these three.

### `bxrig forcequit` {#bxrig-forcequit}

The Force Quit window (open apps, quit one), the app list, and the click to kill.

```text
bxrig forcequit
bxrig forcequit list [--json]
bxrig forcequit quit APP|pid:N [--yes] [--dry-run]
bxrig forcequit --pick
```

Changes the system: needs `--yes`. Without it you get the plan (exit 2); `--dry-run` shows it and exits 0.

```bash
bxrig forcequit
bxrig forcequit list
bxrig forcequit quit slack --yes
bxrig forcequit --pick
```

> `forcequit` opens the Force Quit window (Super+Alt+Escape, the Noctalia panel `bxrig/forcequit`): the open apps, one per window class, with their memory, and Force Quit for the selected one. It asks the app to close (SIGTERM) and kills it (SIGKILL) if it is still there after 3 seconds. An app with a process in uninterruptible sleep, stopped or defunct shows as stuck: Hyprland does not tell the window ping, so a window that does not answer is not detected from the compositor. The list needs the BxRig shell; for a window that is not in the list, `--pick` turns the pointer into a crosshair and you click the window (Hyprland `hyprctl kill`). `quit` without `--yes` shows the plan.

### `bxrig window` {#bxrig-window}

Minimize, restore and snap windows, and the quake console.

```text
bxrig window status|minimize|restore [ADDRESS]|quake [--json]
bxrig window quake send [--json]
bxrig window snap left|right|top|bottom [--json]
bxrig window close-all | tiled-fullscreen [--json]
```

```bash
bxrig window status
bxrig window minimize
bxrig window restore
bxrig window quake
bxrig window quake send
bxrig window snap left
bxrig window tiled-fullscreen
```

> status lists the windows in special:minimized for the minimized drawer and bar badge. quake shows or hides the special workspace qconsole (the default terminal starts there the first time); quake send moves the focused window onto it. snap left|right|top|bottom floats the focused window onto that half of its monitor. Hyprland only. close-all asks every window to close (apps with unsaved work still ask), then goes to workspace 1; tiled-fullscreen makes the app full screen inside its tile (again to undo).

### `bxrig overview` {#bxrig-overview}

The workspace and window overview.

```text
bxrig overview [setup]
```

```bash
bxrig overview
```

### `bxrig quicklook` {#bxrig-quicklook}

Quick Look for files (Kiview): preview with a key.

```text
bxrig quicklook [PATH] [--dry-run] [--json]
```

```bash
bxrig quicklook photo.jpg
```

### `bxrig dictation` {#bxrig-dictation}

Dictation with Superwhisper or Voxtype: setup and toggle.

```text
bxrig dictation setup [superwhisper|voxtype] [--yes] | status | key [ENGINE] | toggle [--dry-run] [--json]
```

```bash
bxrig dictation setup voxtype --yes
bxrig dictation status
bxrig dictation toggle
```

### `bxrig announce` {#bxrig-announce}

Tell the island pill that something happened (a screenshot, a recording, a script finishing).

```text
bxrig announce send TEXT [--kind=KIND] [--glyph=NAME] [--page=PAGE] [--seconds=N] [--open=PATH] [--run=COMMAND] [--dry-run] [--json]
bxrig announce pull [--since=ID] [--json]
bxrig announce kinds | clear [--json]
```

Changes the system: needs `--yes`. Without it you get the plan (exit 2); `--dry-run` shows it and exits 0.

```bash
bxrig announce send "Backup done" --kind=custom --seconds=8
bxrig announce pull --since=12 --json
bxrig announce kinds
```

### `bxrig events` {#bxrig-events}

The event bus of the running system: what the OS reports, kept in memory and handed to your hooks.

```text
bxrig events [status] [--json]
bxrig events tail [--kind=K] [--since=ID] [--count=N] [--wait=SECONDS] [--json]
bxrig events pull [--since=ID] [--kind=K] [--json]
bxrig events last KIND [--json]
bxrig events emit KIND [TEXT] [--data=JSON] [--json]
bxrig events hook add KIND COMMAND [--yes] [--dry-run] | hook list | hook remove ID [--json]
bxrig events source list | enable NAME | disable NAME | reload [--json]
```

Changes the system: needs `--yes`. Without it you get the plan (exit 2); `--dry-run` shows it and exits 0.

```bash
bxrig events
bxrig events tail --kind=usb.*
bxrig events last window.open --json
bxrig events hook add usb.added 'notify-send Drive' --yes
bxrig events source disable dbus
```

> The bus runs inside the BoxLang scheduler service (bxrig scheduler install --yes), so there is no extra service. It listens to Hyprland (window, workspace, monitor), udev (usb, disk, power, battery, display), files (new files in Downloads, Pictures, Videos) and D-Bus (sleep, wake, network), and every announcement. Events are kept in memory only: the newest of each kind and the last 200. A hook runs COMMAND as you with the event JSON on stdin and in $BXRIG_EVENT; adding one is a plan until --yes. The socket is $XDG_RUNTIME_DIR/bxrig/events.sock (mode 0600).

### `bxrig timer` {#bxrig-timer}

A countdown, a Pomodoro cycle or a stopwatch for the island and the keyboard.

```text
bxrig timer start [DURATION] [--label=TEXT] [--dry-run] [--json]
bxrig timer pomodoro [--work=D] [--rest=D] [--label=TEXT] [--dry-run] [--json]
bxrig timer stopwatch [--label=TEXT] [--json]
bxrig timer pause | resume | lap | stop | status [--json]
```

Changes the system: needs `--yes`. Without it you get the plan (exit 2); `--dry-run` shows it and exits 0.

```bash
bxrig timer start 25m --label=Tea
bxrig timer pomodoro --work=50m --rest=10m
bxrig timer status --json
```

> One timer at a time; starting another replaces it. The state is one file with the start time, so nothing runs in the background. DURATION is 25m, 1h30m, 90s, 1:30 (minutes and seconds) or a bare number of minutes. A countdown that ends sends one notice the next time something asks for the status (the island does).

### `bxrig admin` {#bxrig-admin}

The one door for administrator actions: whether a password is needed, and running a bxrig command with the password a screen collected.

```text
bxrig admin [status] [--json]
bxrig admin run [--password-file=FILE] --do=COMMAND [--json]
```

Changes the system: needs `--yes`. Without it you get the plan (exit 2); `--dry-run` shows it and exits 0.

```bash
bxrig admin status --json
bxrig admin run --password-file=$XDG_RUNTIME_DIR/pw --do="power charge-limit 80 --yes"
```

> `admin run` runs `bxrig COMMAND` (never `admin` itself, never another program). The password is read from the first line of the file, checked with sudo, passed to the command's own sudo calls through a helper that is deleted when it ends, and the file is deleted at once. Without --password-file it runs the command directly and exits 4 when sudo would ask for a password. Exit 4 for a wrong password.

### `bxrig network` {#bxrig-network}

Wi-Fi, Ethernet, hotspot and speed through NetworkManager, for the Network panel and the bar buttons.

```text
bxrig network [status] [--json]
bxrig network list [--rescan] [--json]
bxrig network speed [--json]
bxrig network join SSID [--password-file=FILE] [--hidden] [--yes] [--dry-run] [--json]
bxrig network forget SSID [--yes] [--dry-run] [--json]
bxrig network disconnect SSID|ethernet [--yes] [--dry-run] [--json]
bxrig network auto SSID on|off [--yes] [--dry-run] [--json]
bxrig network metered SSID on|off [--yes] [--dry-run] [--json]
bxrig network radio on|off [--yes] [--dry-run] [--json]
bxrig network hotspot on|off|status|clients|qr [--ssid=NAME] [--password-file=FILE] [--yes] [--dry-run] [--json]
```

Changes the system: needs `--yes`. Without it you get the plan (exit 2); `--dry-run` shows it and exits 0.

```bash
bxrig network status --json
bxrig network list --rescan
bxrig network join Home-5G --password-file=~/.secrets/wifi --yes
```

> Read commands change nothing. join, forget, auto, metered, radio and hotspot on or off show their plan and need --yes. Status carries the band, address, gateway, DNS, the VPN in use, whether a sign-in page is waiting (captive), the Ethernet link and the hotspot. speed shows the last result of `bxrig system speedtest network`.

### `bxrig airplane` {#bxrig-airplane}

Airplane mode: block or unblock every radio (Wi-Fi, Bluetooth, mobile).

```text
bxrig airplane [status|on|off|toggle] [--yes] [--dry-run] [--json]
```

Changes the system: needs `--yes`. Without it you get the plan (exit 2); `--dry-run` shows it and exits 0.

```bash
bxrig airplane status
bxrig airplane toggle --yes
```

> Uses rfkill. A radio blocked by a hardware switch stays blocked after off; status says how many.

### `bxrig usb` {#bxrig-usb}

Removable drives: what is plugged in, and eject one safely.

```text
bxrig usb [status|eject DEVICE] [--yes] [--dry-run] [--json]
```

Changes the system: needs `--yes`. Without it you get the plan (exit 2); `--dry-run` shows it and exits 0.

```bash
bxrig usb status
bxrig usb eject sdb --yes
```

> Eject unmounts every partition and powers the drive off (udisksctl).

### `bxrig downloads` {#bxrig-downloads}

What is downloading and what just finished in your Downloads folder.

```text
bxrig downloads [status] [--dir=DIR] [--json]
```

```bash
bxrig downloads status --json
```

> Looks at file names, sizes and times only: .part, .crdownload, .download, .aria2 and .tmp files are downloads in progress.

### `bxrig cache` {#bxrig-cache}

The cache of slow lists (apps, themes, keyboard layouts) that panels ask for.

```text
bxrig cache [status] [--json]
bxrig cache get NAME [--refresh] [--json]
bxrig cache warm [NAME...] [--json]
bxrig cache clear [NAME...] [--json]
bxrig cache invalidate NAME [--json]
bxrig cache verify [--json]
bxrig cache paths [--json]
```

```bash
bxrig cache status
bxrig cache get apps
bxrig cache warm
bxrig cache paths --json
```

> A cache keeps what a BxRig command printed, with a fingerprint of the files it comes from, so installing an app, choosing keyboard layouts or adding a theme makes the next read rebuild it. The event bus (`cache` source) watches the source folders and runs `cache warm` two seconds after a change. `get` prints the data exactly as the building command does. Wallpapers and downloaded images are not part of it and clear never touches them. Files are in ~/.cache/bxrig/store.

### `bxrig strata` {#bxrig-strata}

Strata, the file manager: its integrations.

```text
bxrig strata integrations [--dry-run] [--json]
```

```bash
bxrig strata integrations --dry-run
```

### `bxrig gpu` {#bxrig-gpu}

GPU check: driver, rendering, NVIDIA specifics; the mode of a laptop with two GPUs.

```text
bxrig gpu doctor [--json]
bxrig gpu mode [status] [--json]
bxrig gpu mode hybrid|integrated [--yes] [--dry-run] [--json]
```

```bash
bxrig gpu doctor
bxrig gpu mode
bxrig gpu mode integrated --yes
```

> mode needs two GPUs (counted in /sys/bus/pci/devices) and supergfxctl (supergfxd); a switch is `supergfxctl -m Hybrid|Integrated`, then log out or reboot.

### `bxrig input` {#bxrig-input}

Input devices (Apple Magic Mouse and Trackpad, Logitech), keyboard layouts, and the system language and formats.

```text
bxrig input status [--json]
bxrig input offer [--for=detect|apple|logitech|both|none] [--yes] [--dry-run] [--json]
bxrig input apple [--scroll-speed=0..63] [--yes] [--dry-run] [--json]
bxrig input logitech [--json]
bxrig input undo [--yes] [--dry-run] [--json]
bxrig input doctor | gestures [--yes] [--dry-run] [--json]
bxrig input touchpad|touchscreen [on|off|toggle|status] [--json]
bxrig input natural-scroll [on|off|status] [--dry-run] [--json]
bxrig input layouts [ID,ID...|status] [--dry-run] [--json]
bxrig input layouts menu
bxrig input language [status | list | ID] [--yes] [--dry-run] [--json]
bxrig input locale [status | list | ID | auto] [--yes] [--dry-run] [--json]
```

Changes the system: needs `--yes`. Without it you get the plan (exit 2); `--dry-run` shows it and exits 0.

```bash
bxrig input status
bxrig input offer --dry-run
bxrig input apple --scroll-speed=48 --yes
bxrig input logitech
bxrig input touchpad off
bxrig input layouts menu
bxrig input language list
bxrig input language es_ES --yes
bxrig input locale en_GB --yes
bxrig input locale auto --yes
```

> touchpad and touchscreen switch the device off and on in a Hyprland session (hyprctl eval hl.device); a login turns it back on. The layouts menu selects any layout or variant listed by the system XKB rules. `language` sets the system language (LANG: menus, messages) and `locale` sets the formats (dates, numbers, currency, paper size, units) apart from it; `locale auto` makes the formats follow the language. Both come from the locales glibc ships (/usr/share/i18n/SUPPORTED), enable and generate the one you pick, set it with localectl, need your admin password and apply at your next login. A plan prints the commands first.

### `bxrig audio` {#bxrig-audio}

Sound: outputs, inputs, volumes, per-app mixing, the equalizer and the quality settings.

```text
bxrig audio status [--json]
bxrig audio devices|apps [--json]
bxrig audio default sink|source NAME [--yes] [--dry-run] [--json]
bxrig audio volume [sink|source] PERCENT [--yes] [--dry-run] [--json]
bxrig audio mute [sink|source] [on|off|toggle] [--yes] [--dry-run] [--json]
bxrig audio app ID volume PERCENT [--yes] [--dry-run] [--json]
bxrig audio app ID mute [on|off|toggle] [--yes] [--dry-run] [--json]
bxrig audio app ID route SINK [--yes] [--dry-run] [--json]
bxrig audio eq [status]|on|off|preset NAME [--yes] [--dry-run] [--json]
bxrig audio eq band N DB|preamp DB [--value=DB] [--yes] [--dry-run] [--json]
bxrig audio advanced [get] [--json]
bxrig audio advanced set boost|echo|mono|noise|normalize on|off [--yes] [--dry-run] [--json]
bxrig audio advanced set balance N|rate HZ|latency low|balanced|smooth [--value=N] [--yes] [--dry-run] [--json]
```

Changes the system: needs `--yes`. Without it you get the plan (exit 2); `--dry-run` shows it and exits 0.

```bash
bxrig audio status
bxrig audio devices --json
bxrig audio default sink alsa_output.pci-0000_00_1f.3.analog-stereo --yes
bxrig audio mute toggle --yes
bxrig audio eq preset bass --yes
```

> Read commands change nothing, through `pactl`. Every change shows its plan and needs --yes. PERCENT is 0 to 150. The equalizer and the quality settings are saved in ~/.config/bxrig/audio.json and written as PipeWire drop-ins in ~/.config/pipewire/pipewire.conf.d (bxrig-eq.conf, bxrig-quality.conf, bxrig-echo.conf); applying one restarts PipeWire. Presets: flat, bass, vocal, treble, movie. The Volume panel and the bar volume button use these. Exit 4 when `pactl` is missing or no sound server answers.

### `bxrig bluetooth` {#bxrig-bluetooth}

Bluetooth status (the service, the adapter and the paired devices) and the resume fix for mice that stop responding after suspend.

```text
bxrig bluetooth status [--json]
bxrig bluetooth list [--json]
bxrig bluetooth connect|disconnect|forget|pair|trust|untrust ADDRESS [--yes] [--dry-run] [--json]
bxrig bluetooth rename ADDRESS NAME [--yes] [--dry-run] [--json]
bxrig bluetooth power|scan on|off [--yes] [--dry-run] [--json]
bxrig bluetooth resume-fix [on|off|status] [--yes] [--dry-run] [--json]
```

Changes the system: needs `--yes`. Without it you get the plan (exit 2); `--dry-run` shows it and exits 0.

```bash
bxrig bluetooth status
bxrig bluetooth status --json
bxrig bluetooth resume-fix
bxrig bluetooth resume-fix on --yes
```

> status and list read only, through `bluetoothctl` and `systemctl`; list adds each device's kind, trust and battery. The changes (connect, disconnect, forget, pair, trust, rename, power, scan) show their plan and need --yes; rename sets the device alias through busctl. The Bluetooth panel and the bar button use these. Exit 4 when `bluetoothctl` is missing.

### `bxrig wifi` {#bxrig-wifi}

Wi-Fi status: the radio, the Wi-Fi devices and the network you are on; a QR code to join it.

```text
bxrig wifi status [--json]
bxrig wifi qr [--out=FILE.png] [--json]
```

```bash
bxrig wifi status
bxrig wifi status --json
bxrig wifi qr
bxrig wifi qr --out=wifi.png
```

> Read only, through `nmcli` (NetworkManager). Joining a network is in the bar panel (Super+Ctrl+N). Exit 4 when `nmcli` is missing. qr draws the network you are on as a QR code a phone camera reads to join (qrencode); the password is in the code only, never printed.

### `bxrig airplay` {#bxrig-airplay}

AirPlay receiver: on, off, status.

```text
bxrig airplay on|off|status [--json]
```

```bash
bxrig airplay on
```
