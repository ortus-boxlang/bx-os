---
title: Command reference
order: 1
summary: Every bxos command with its usage, examples and exit codes.
---

# Command reference

Every command is `bxos NAME ...`. This page is generated from the `describe()` of the command classes (`website/docs/reference/cli.json` holds the same data); it also answers `bxos help` and `bxos help NAME` in the terminal. The [command contract](../architecture/COMMAND-CONTRACT.md) has the details behind each one.

## How commands behave

| Flag | What it does |
|---|---|
| `--json` | Print one JSON object instead of text (see below). Every command takes it. |
| `--yes` | Apply a change that installs packages or edits system files. Without it you get the plan and exit code 2. |
| `--dry-run` | Print the plan or the exact commands and exit 0. Nothing is changed. |
| `--force` | Where it exists: replace a file BxOS would otherwise keep because you edited it. |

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

**Start here**: [`init`](#bxos-init), [`refresh`](#bxos-refresh), [`reinstall`](#bxos-reinstall), [`wizard`](#bxos-wizard), [`welcome`](#bxos-welcome), [`first-boot`](#bxos-first-boot), [`status`](#bxos-status), [`tour`](#bxos-tour), [`doctor`](#bxos-doctor), [`update`](#bxos-update), [`scheduler`](#bxos-scheduler), [`ascii`](#bxos-ascii), [`about`](#bxos-about), [`banner`](#bxos-banner), [`version`](#bxos-version), [`menu`](#bxos-menu), [`apps`](#bxos-apps), [`help`](#bxos-help)

**Install and remove**: [`install`](#bxos-install), [`remove`](#bxos-remove), [`pkg`](#bxos-pkg), [`catalog`](#bxos-catalog), [`plan`](#bxos-plan), [`install-plan`](#bxos-install-plan), [`optional-plan`](#bxos-optional-plan), [`profile-plan`](#bxos-profile-plan), [`profile-install-plan`](#bxos-profile-install-plan), [`profile-install`](#bxos-profile-install), [`optional-install`](#bxos-optional-install), [`profile-list`](#bxos-profile-list), [`optional-list`](#bxos-optional-list), [`desktop-list`](#bxos-desktop-list), [`tui-list`](#bxos-tui-list), [`web-list`](#bxos-web-list), [`package-status`](#bxos-package-status), [`package-source`](#bxos-package-source), [`dev-plan`](#bxos-dev-plan), [`prerequisites`](#bxos-prerequisites), [`apps-doctor`](#bxos-apps-doctor), [`web`](#bxos-web), [`toolchain`](#bxos-toolchain), [`live`](#bxos-live)

**Desktop setup**: [`setup`](#bxos-setup), [`session`](#bxos-session), [`login`](#bxos-login), [`keys`](#bxos-keys), [`runner`](#bxos-runner), [`launcher`](#bxos-launcher), [`default`](#bxos-default), [`layout`](#bxos-layout), [`assets`](#bxos-assets), [`launchers`](#bxos-launchers), [`config`](#bxos-config)

**Look and feel**: [`icons`](#bxos-icons), [`theme`](#bxos-theme), [`appearance`](#bxos-appearance), [`screensaver`](#bxos-screensaver), [`hotcorners`](#bxos-hotcorners), [`display`](#bxos-display), [`cast`](#bxos-cast), [`power`](#bxos-power), [`time`](#bxos-time), [`weather`](#bxos-weather), [`ports`](#bxos-ports), [`calendar`](#bxos-calendar), [`remind`](#bxos-remind), [`accessibility`](#bxos-accessibility), [`toggle`](#bxos-toggle), [`nightshift`](#bxos-nightshift), [`notify`](#bxos-notify)

**System and security**: [`system`](#bxos-system), [`security`](#bxos-security), [`dns`](#bxos-dns), [`kernel`](#bxos-kernel), [`ssh`](#bxos-ssh), [`git`](#bxos-git), [`secrets`](#bxos-secrets), [`vpn`](#bxos-vpn), [`quick`](#bxos-quick), [`cloud`](#bxos-cloud), [`settings`](#bxos-settings), [`dotfiles`](#bxos-dotfiles), [`nas`](#bxos-nas), [`backup`](#bxos-backup), [`timemachine`](#bxos-timemachine), [`java`](#bxos-java), [`sdk`](#bxos-sdk), [`mail`](#bxos-mail), [`tui`](#bxos-tui), [`bxtimemachine`](#bxos-bxtimemachine), [`privacy`](#bxos-privacy)

**Develop**: [`boxlang`](#bxos-boxlang), [`editor`](#bxos-editor), [`db`](#bxos-db), [`containers`](#bxos-containers), [`vm`](#bxos-vm), [`android`](#bxos-android), [`boxy`](#bxos-boxy), [`ai`](#bxos-ai), [`mcp`](#bxos-mcp), [`skills`](#bxos-skills)

**Everyday tools**: [`screenshot`](#bxos-screenshot), [`qr`](#bxos-qr), [`share`](#bxos-share), [`record`](#bxos-record), [`media`](#bxos-media), [`browser`](#bxos-browser), [`files`](#bxos-files), [`webcam`](#bxos-webcam), [`clipboard`](#bxos-clipboard), [`emoji`](#bxos-emoji), [`forcequit`](#bxos-forcequit), [`window`](#bxos-window), [`overview`](#bxos-overview), [`quicklook`](#bxos-quicklook), [`dictation`](#bxos-dictation), [`announce`](#bxos-announce), [`events`](#bxos-events), [`timer`](#bxos-timer), [`admin`](#bxos-admin), [`network`](#bxos-network), [`airplane`](#bxos-airplane), [`usb`](#bxos-usb), [`downloads`](#bxos-downloads), [`cache`](#bxos-cache), [`strata`](#bxos-strata), [`gpu`](#bxos-gpu), [`input`](#bxos-input), [`audio`](#bxos-audio), [`bluetooth`](#bxos-bluetooth), [`wifi`](#bxos-wifi), [`airplay`](#bxos-airplay), [`plugins`](#bxos-plugins)

## Start here

Set up the machine, see where it stands, keep it current.

### `bxos init` {#bxos-init}

The setup wizard: asks every Setup question ahead of time, shows a review, then installs on a progress screen (press v for the live log) and keeps a log file. The install itself asks nothing (--defaults).

```text
bxos init [--from=FILE] [--fresh | --rerun] [--plain] | init --answers=FILE [--yes [--screen]] [--dry-run] [--json] | init --print-answers [--from-system] [--json] | init --export=FILE [--force] | init --defaults [--edition=try] [--yes] [--dry-run]
```

Changes the system: needs `--yes`. Without it you get the plan (exit 2); `--dry-run` shows it and exits 0.

```bash
bxos init
bxos init --answers=answers.json --yes
bxos init --print-answers --from-system --json
```

### `bxos refresh` {#bxos-refresh}

Put a managed config back to what BxOS ships, with a backup first and without installing anything.

```text
bxos refresh hyprland|noctalia|terminals|shell|nvim|theme|all [--starter] [--force] [--yes] [--dry-run] [--json]
bxos refresh list [--json]
```

Changes the system: needs `--yes`. Without it you get the plan (exit 2); `--dry-run` shows it and exits 0.

```bash
bxos refresh list
bxos refresh terminals --dry-run
bxos refresh hyprland --yes
bxos refresh shell --yes --force
```

> A file you edited is kept and reported; --force overwrites it after a backup (see config history and config restore). --starter also rewrites the starter hyprland.lua or Noctalia config.toml, which are yours.

### `bxos reinstall` {#bxos-reinstall}

Run the setup wizard again from your saved answers (the same as init --rerun).

```text
bxos reinstall [--yes] [--dry-run] [--json]
```

```bash
bxos reinstall
```

> This is the way to install packages again. refresh only puts config files back.

### `bxos wizard` {#bxos-wizard}

The setup wizard for scripts and the setup panel: its pages and live answers (spec), a run of its steps (apply), the demo screens.

```text
bxos wizard --demo [--out=FILE] | --pages=FILE [--out=FILE] [--answers=FILE]
bxos wizard spec [--stage=welcome|install] [--json]
bxos wizard state [--stage=welcome|install] [--answers=FILE] [--json]
bxos wizard apply --answers=FILE [--stage=welcome|install] [--page=ID | --live-done] [--password-file=FILE] [--yes] [--dry-run] [--json]
```

Changes the system: needs `--yes`. Without it you get the plan (exit 2); `--dry-run` shows it and exits 0.

```bash
bxos wizard --demo
bxos wizard spec --json
bxos wizard state --answers=answers.json --json
bxos wizard apply --answers=answers.json --page=theme_page --yes --json
```

### `bxos welcome` {#bxos-welcome}

The Welcome setup for your first login, the Noctalia panel bxos/setup: theme, windows, keyboard and AI, applied on your real desktop.

```text
bxos welcome [--first-login] | welcome --answers=FILE [--yes] [--dry-run] [--json] | welcome status [--json] | welcome skip [--json]
bxos welcome handoff [status] [--json] | welcome handoff apply [--yes] [--dry-run] [--json]
bxos welcome finish-online [status] [--json] | welcome finish-online run [--yes] [--dry-run] [--password-file=FILE] [--json]
```

Changes the system: needs `--yes`. Without it you get the plan (exit 2); `--dry-run` shows it and exits 0.

```bash
bxos welcome
bxos welcome --answers=answers.json --yes
bxos welcome status
```

### `bxos first-boot` {#bxos-first-boot}

Creates your account on the first boot of a full OS image (Try BxOS): language, keyboard, time zone, then the account.

```text
bxos first-boot [--answers=FILE] [--dry-run] [--json]
```

Changes the system: needs `--yes`. Without it you get the plan (exit 2); `--dry-run` shows it and exits 0.

```bash
bxos first-boot --dry-run
bxos first-boot --answers=answers.json
```

> Runs as root from the bxos-first-boot service, once, when the machine is in full OS mode and has no account yet. Everything else is already installed in the image. An answers file under /run/ is removed after it is read. See website/docs/try/first-boot.md.

### `bxos status` {#bxos-status}

What is installed and configured on this machine, compared with what BxOS would do.

```text
bxos status [--json]
```

```bash
bxos status
bxos status --json
```

### `bxos tour` {#bxos-tour}

Where you are in the BxOS tour (the same tour on the live system and after Setup).

```text
bxos tour [status] [--json]
bxos tour open [--step=N] [--unless-done] [--demo] [--cycle=SECONDS] [--json]
bxos tour step N [--json]
bxos tour done [--json]
bxos tour reset [--json]
```

```bash
bxos tour
bxos tour open
bxos tour open --step=3
```

> open shows the tour panel (also the launcher entry BxOS Tour). The panel saves the page you are on (step), and done when you reach the end. reset starts it again. Kept in ~/.config/bxos/tour.json.

### `bxos doctor` {#bxos-doctor}

Checks every tool BxOS needs (git, curl, unzip, jq, Java 21, mvm, bvm, BoxLang, MatchBox, Rust, Cargo), one status line each. Exit 4 when one is missing. --dev adds advice on your developer setup.

```text
bxos doctor [--dev] [--json]
```

```bash
bxos doctor
bxos doctor --dev
bxos doctor --json
```

> --dev checks git name and email, an SSH key, the SSH agent, commit signing, a container engine and EDITOR. They print warn with the command that fixes them and never change the exit code.

### `bxos update` {#bxos-update}

Check for a BxOS update (the program, the images and wallpapers), apply it or roll it back, update the whole machine in one step, pick a channel, turn the daily notification on or off.

```text
bxos update check [--notify] | apply [--yes] [--only=binary|assets] | channel [stable|snapshot] | notifications on|off|status [--json]
bxos update all [--yes] [--dry-run] | rollback [--yes] [--dry-run] [--json]
```

Changes the system: needs `--yes`. Without it you get the plan (exit 2); `--dry-run` shows it and exits 0.

```bash
bxos update check
bxos update apply --yes
bxos update all --yes
bxos update rollback --yes
bxos update apply --yes --only=assets
bxos update channel snapshot
bxos update notifications on
```

> Exit 10 from `update check` means the program or the images and wallpapers can be updated. A bundle installed from a local build is never replaced. apply does both by default and keeps the replaced program as BXOS.previous for rollback. all installs yay when it is missing (Arch), takes a snapshot, updates the repository and AUR packages, then BxOS, and stops at the first step that fails.

### `bxos scheduler` {#bxos-scheduler}

One scheduler on the BoxLang JVM: the update check, backups, BoxLang checks and your own tasks, with run history.

```text
bxos scheduler [status|list] [--group=G] [--json]
bxos scheduler show NAME [--limit=N] | history NAME [--limit=N] [--json]
bxos scheduler add NAME --when=WHEN [--group=G] [--notify=failure|attention|always|never] [--timeout=SECONDS] -- COMMAND...
bxos scheduler remove NAME | enable NAME | disable NAME | pause GROUP | resume GROUP | run NAME [--json]
bxos scheduler install [--yes] [--dry-run] | uninstall [--yes] [--dry-run] | reload [--json]
```

Changes the system: needs `--yes`. Without it you get the plan (exit 2); `--dry-run` shows it and exits 0.

```bash
bxos scheduler
bxos scheduler install --yes
bxos scheduler show backup-data
bxos scheduler add photos-to-nas --when="daily 23:00" --group=sync -- rsync -a ~/Pictures nas:/photos
bxos scheduler add tidy-downloads --when="weekly sun 10:00" -- bxos files tidy
bxos scheduler pause backups
```

> WHEN is every N minutes, every N hours, hourly, daily HH:MM, weekdays HH:MM, weekly DAY HH:MM or cron M H DOM MON DOW. install writes the runner (a BoxLang scheduler class) and bxos-scheduler.service (`boxlang schedule` on it), adds the update check, the file backup and the BoxLang check as tasks, and turns off bxos-update-check.timer and bxos-backup.timer; it is a plan until --yes. Every run is recorded in ~/.local/state/bxos/scheduler/history; a failure sends a notice. Exit 10 from a task counts as "needs attention" where the task lists it as ok.

### `bxos ascii` {#bxos-ascii}

Text in large letters (FIGlet fonts) or a picture as text art, painted with a colour or a gradient.

```text
bxos ascii TEXT... [--font=dos-rebel|ansi-shadow|calvin-s] [--color=COLOR | --gradient=SPEC] [--direction=horizontal|vertical|diagonal] [--plain] [--json]
bxos ascii fonts [--json]
bxos ascii image PATH [--width=N] [--style=blocks|ascii] [--plain] [--json]
```

```bash
bxos ascii BxOS
bxos ascii "Hello" --font=ansi-shadow --gradient=sunset
bxos ascii OK --color=#00ff78
bxos ascii Rainbow --gradient=rainbow --direction=diagonal
bxos ascii Theme --gradient=theme
bxos ascii deploy --gradient=#ff5f6d,#ffc371,#00dbff
bxos ascii fonts
bxos ascii image ~/Pictures/logo.png
bxos ascii image logo.svg --width=60
bxos ascii image photo.jpg --style=ascii --width=80
```

> COLOR is #rrggbb, #rgb, theme (the accent of the theme that is on) or a name (black, white, gray, red, orange, yellow, green, cyan, blue, purple, magenta, pink, boxlang, bxos). SPEC is a preset (brand, theme, sunset, ocean, fire, forest, candy, rainbow) or two or more colours separated by commas. Without --color or --gradient the brand gradient is used in a terminal and no colour into a pipe; --plain and NO_COLOR leave colour out. With no TEXT the first line of stdin is drawn. `ascii image` draws a PNG, JPEG, GIF, WebP or SVG (read by the embedded bx-image module) WIDTH columns wide (default 48): blocks are half blocks in 24-bit colour, ascii is a brightness ramp in the picture's colours; transparent pixels stay blank.

### `bxos about` {#bxos-about}

About this machine: the BxOS logo beside the hardware, your dev stack and the look (fastfetch).

```text
bxos about [--wait] [--plain] [--json]
bxos about open [--menu] [--json]
bxos about report [--open] [--json]
```

```bash
bxos about
bxos about --json
bxos about open
bxos about report --open
```

> open shows the Help and About panel (the launcher's About entry and the start button's right click open it too); report saves a problem report with personal details replaced. --json adds the computer (model, cpu, memory, disk, graphics). Runs fastfetch with ~/.config/bxos/fastfetch.jsonc; the logo (~/.config/bxos/theme/fastfetch-logo.ans) follows the theme and is rewritten by `bxos theme set`. A missing logo or config is written first. Without fastfetch the logo, version and tagline are shown. --wait asks for Enter before returning.

### `bxos banner` {#bxos-banner}

The BXOS wordmark in block letters, painted in the colors of the current theme (the retro greeting).

```text
bxos banner [--plain] [--json]
```

```bash
bxos banner
bxos banner --plain
bxos banner --json
```

> Five rows, painted top to bottom with the theme's accent, magenta and cyan. A pipe, --plain and NO_COLOR give plain text; --json gives the lines and the three colors.

### `bxos version` {#bxos-version}

The BxOS version and build.

```text
bxos version [--json]
```

```bash
bxos version
```

### `bxos menu` {#bxos-menu}

The control center: every command as a menu on your launcher (Rofi, Walker, Wofi, Fuzzel or Vicinae).

```text
bxos menu | menu items [--json] | menu search TEXT [--json] | menu open [ROUTE] [--json]
bxos menu ids [--json] | menu file [--yes] [--dry-run] [--json]
bxos menu level [PATH] [--json]
```

```bash
bxos menu
bxos menu search 'time zone'
bxos menu open capture
bxos menu ids
bxos menu file --yes
bxos menu level "Trigger > Capture" --json
```

> Bind it to a key; the first entry, Search, lists every entry as one flat list. `menu open ROUTE` opens one submenu (system, capture, toggle, hardware, agent, shortcuts, trigger > capture); `menu open` lists the routes. A tick marks the current value (bar position, dock, window look, theme mode, power profile). Entries that do not apply here are hidden (laptop, touchpad, touchscreen, webcam, hybrid GPU, Hyprland, installed apps); Install hides apps you have. Your own ~/.config/bxos/menu.json adds entries (a program or a bxos command under a submenu id), hides and renames entries by id: `menu ids` lists the ids, `menu file --yes` writes an example, `menu file` checks yours. level lists the entries at one level (the top level, or the submenu at PATH) with a glyph and colour role for each: the data the Noctalia menu panel draws.

### `bxos apps` {#bxos-apps}

Your installed catalog apps, as a list or a launcher grid.

```text
bxos apps | apps list [--json]
```

```bash
bxos apps list
```

### `bxos help` {#bxos-help}

This list, or the usage of one command. `bxos --help` and `bxos -h` print the same list.

```text
bxos help [COMMAND]
```

```bash
bxos help
bxos help appearance
```

## Install and remove

Apps from the catalog, any package from the repositories or the AUR, and the reverse.

### `bxos install` {#bxos-install}

Install catalog apps by id (or a whole group or profile).

```text
bxos install [NAME] [--optional] [--edition=try] [--json] [--yes] [--dry-run]
```

Changes the system: needs `--yes`. Without it you get the plan (exit 2); `--dry-run` shows it and exits 0.

```bash
bxos install --dry-run
bxos install --yes
```

> With no name it installs the default set; without --yes it prints the plan and changes nothing.

### `bxos remove` {#bxos-remove}

Uninstall catalog apps (their packages or web launchers).

```text
bxos remove ID_OR_PACKAGE... [--yes] [--dry-run] [--json]
```

Changes the system: needs `--yes`. Without it you get the plan (exit 2); `--dry-run` shows it and exits 0.

```bash
bxos remove lazygit --yes
```

> Protected packages (the base system, the kernel, bxos itself) are refused.

### `bxos pkg` {#bxos-pkg}

Search, inspect, install and remove any package from the repositories and the AUR.

```text
bxos pkg search TEXT [--source=all|repo|aur] [--limit=N] | info NAME | installed [--explicit] | install NAME... [--aur] [--yes] [--dry-run] | remove NAME... [--yes] [--dry-run] [--json]
```

Changes the system: needs `--yes`. Without it you get the plan (exit 2); `--dry-run` shows it and exits 0.

```bash
bxos pkg search ripgrep
bxos pkg install ripgrep --yes
bxos pkg remove htop --yes
```

### `bxos catalog` {#bxos-catalog}

Browse the app catalog.

```text
bxos catalog list [--group=G] [--category=C] [--tier=default|optional] [--kind=K] [--source=S] [--distro=D] [--json] | show ID [--distro=D] | groups | check | coverage [--distro=D] | version
bxos catalog map suse|debian|ubuntu [--write] [--json]
```

```bash
bxos catalog coverage
bxos catalog list --distro=suse --tier=default
bxos catalog groups
bxos catalog list --group=ai --tier=default
bxos catalog show lazygit
```

### `bxos plan` {#bxos-plan}

Show what installing would do, without doing it.

```text
bxos plan [NAME] [--optional] [--edition=try] [--json]
```

```bash
bxos plan
bxos plan --json
```

### `bxos install-plan` {#bxos-install-plan}

The install plan for the selection (same as plan).

```text
bxos install-plan [NAME] [--optional] [--edition=try] [--json]
```

### `bxos optional-plan` {#bxos-optional-plan}

The plan for the optional apps.

```text
bxos optional-plan [--json]
```

### `bxos profile-plan` {#bxos-profile-plan}

The plan for one profile.

```text
bxos profile-plan NAME [--optional] [--edition=try] [--json]
```

```bash
bxos profile-plan jvm
```

### `bxos profile-install-plan` {#bxos-profile-install-plan}

The install steps for one profile.

```text
bxos profile-install-plan NAME [--optional] [--edition=try] [--json]
```

### `bxos profile-install` {#bxos-profile-install}

Install a profile (jvm, containers, terminal, editors, ...).

```text
bxos profile-install NAME [--optional] [--edition=try] [--json] [--yes] [--dry-run]
```

Changes the system: needs `--yes`. Without it you get the plan (exit 2); `--dry-run` shows it and exits 0.

```bash
bxos profile-install terminal --yes
```

### `bxos optional-install` {#bxos-optional-install}

Install the optional apps of the catalog.

```text
bxos optional-install [--json] [--yes] [--dry-run]
```

Changes the system: needs `--yes`. Without it you get the plan (exit 2); `--dry-run` shows it and exits 0.

### `bxos profile-list` {#bxos-profile-list}

List the profiles.

```text
bxos profile-list [--json]
```

### `bxos optional-list` {#bxos-optional-list}

List the optional apps.

```text
bxos optional-list [--json]
```

### `bxos desktop-list` {#bxos-desktop-list}

List the desktop apps in the catalog.

```text
bxos desktop-list [--json]
```

### `bxos tui-list` {#bxos-tui-list}

List the terminal apps in the catalog.

```text
bxos tui-list [--json]
```

### `bxos web-list` {#bxos-web-list}

List the web apps in the catalog.

```text
bxos web-list [--json]
```

### `bxos package-status` {#bxos-package-status}

Whether a catalog app is installed.

```text
bxos package-status ID
```

```bash
bxos package-status lazygit
```

### `bxos package-source` {#bxos-package-source}

Where a catalog app comes from (pacman, AUR, PKGBUILD, web).

```text
bxos package-source ID
```

```bash
bxos package-source lazygit
```

### `bxos dev-plan` {#bxos-dev-plan}

What the developer toolchain install would use: Java 21, Maven, Gradle, BVM, MVM.

```text
bxos dev-plan
```

### `bxos prerequisites` {#bxos-prerequisites}

The same check as doctor: one status line per tool BxOS needs.

```text
bxos prerequisites [--json]
```

### `bxos apps-doctor` {#bxos-apps-doctor}

Checks the catalog apps for missing or broken installs.

```text
bxos apps-doctor [--json]
```

### `bxos web` {#bxos-web}

Web apps: create one from a URL, install a set (Google, Microsoft, Apple, BoxLang).

```text
bxos web add [NAME URL] [--browser=brave|chromium|google-chrome|edge|firefox] [--yes] | list | rm NAME [--yes] | install google|microsoft|apple|boxlang|all [--yes] [--dry-run] [--json]
```

Changes the system: needs `--yes`. Without it you get the plan (exit 2); `--dry-run` shows it and exits 0.

```bash
bxos web add Notes https://notes.example.com --yes
bxos web install google --yes
bxos web rm Notes --yes
```

### `bxos toolchain` {#bxos-toolchain}

Language toolchains outside the always-installed BoxLang one (Node via nvm, Rust, Python, Go, PHP).

```text
bxos toolchain node [--yes] [--dry-run] [--json]   (Bun and Deno: bxos install bun deno)
```

Changes the system: needs `--yes`. Without it you get the plan (exit 2); `--dry-run` shows it and exits 0.

```bash
bxos toolchain node --yes
```

### `bxos live` {#bxos-live}

Whether this is the BxOS live system, whether an install is running, and the medium it started from.

```text
bxos live [status] [--json]
bxos live welcome [--boot] [--json]
bxos live install [--page=ID] [--demo] [--cycle=SECONDS] [--json]
bxos live home --target=DIR [--wallpapers=DIR] [--json]
```

```bash
bxos live
```

## Desktop setup

The BxOS shell: the session, the keys, the defaults.

### `bxos setup` {#bxos-setup}

Set up the BxOS shell (Hyprland with Noctalia), terminals, keyboards, status.

```text
bxos setup hyprland [--terminal=ghostty|kitty|alacritty|foot|konsole] [--layout=dwindle|master|columns|scrolling|monocle|floating] [--workspaces=N] [--natural-scroll] [--layouts=us-intl,es] [--theme=dark|light|auto] [--wallpaper=box|grid|aurora|minimal] | terminal [--default=ghostty] [--also=a,b] | shell [--shell=zsh|fish|bash] | windows [--style=mac|windows] | path | xremap | undo hyprland|xremap | status [--yes] [--dry-run] [--json]
bxos setup boot [status] | setup undo boot [--yes] [--dry-run] [--json]
bxos setup sounds [status | theme NAME | startup on|off | play [EVENT]] | setup undo sounds [--yes] [--dry-run] [--json]
bxos setup player [status] [--yes] [--dry-run] [--json]   (mpv with the uosc controls and thumbfast, in the theme's colours)
```

Changes the system: needs `--yes`. Without it you get the plan (exit 2); `--dry-run` shows it and exits 0.

```bash
bxos setup hyprland --yes
bxos setup terminal --default=ghostty --also=kitty --yes
bxos setup boot --yes
bxos setup sounds --yes
bxos setup player --yes
bxos setup path --yes
```

### `bxos session` {#bxos-session}

Which session the greeting screen starts: BxOS.

```text
bxos session show | set bxos [--yes] [--dry-run] [--json]
```

Changes the system: needs `--yes`. Without it you get the plan (exit 2); `--dry-run` shows it and exits 0.

```bash
bxos session show
```

### `bxos login` {#bxos-login}

The BxOS login screen: greetd and Noctalia Greeter, following your theme.

```text
bxos login status | enable | disable | sync | autologin on|off [--yes] [--dry-run] [--json]
```

Changes the system: needs `--yes`. Without it you get the plan (exit 2); `--dry-run` shows it and exits 0.

```bash
bxos login status
bxos login enable --dry-run
bxos login autologin on --dry-run
```

### `bxos keys` {#bxos-keys}

The shortcut table: show, search, run, rebind, check conflicts, apply to the BxOS shell, Traditional or Mac style.

```text
bxos keys show | search TEXT | run ID | style [traditional|mac] [--keyboard=pc|apple] [--swap=on|off] [--yes] | mac [on|off|status] [--yes] | set ID KEYS [--yes] [--force] | reset ID [--yes] | conflicts | sheet | render xremap|hyprland | check | apply [--yes] [--dry-run] [--force] [--json]
```

Changes the system: needs `--yes`. Without it you get the plan (exit 2); `--dry-run` shows it and exits 0.

```bash
bxos keys show
bxos keys search screenshot
bxos keys run color-picker
bxos keys style mac --keyboard=pc --yes
bxos keys set emoji Super+Ctrl+E --yes
bxos keys mac on --yes
bxos keys conflicts
```

> Two styles share one table: Traditional (classic Super-key tiling keys) and Mac (Cmd-style keys through xremap). The Mac style on a PC keyboard swaps Alt and Win; an Apple keyboard never swaps. `keys conflicts` checks the table, the remaps of the style that is on and your own hl.bind lines. keys sheet (Super+K) opens the shortcuts browser: groups as tabs, keycaps, a live filter; the same page is bxos tui shortcuts.

### `bxos runner` {#bxos-runner}

Which launcher and which menu program BxOS uses (Rofi, Walker, Wofi, Fuzzel, Vicinae).

```text
bxos runner list | show | doctor | launch | select JSON_ENTRIES [--prompt=TEXT] | set PROVIDER | menu-set PROVIDER | icon-theme NAME|auto | launcher-command PROVIDER JSON_ARGV | menu-command PROVIDER JSON_ARGV [--json]
```

```bash
bxos runner list
bxos runner set rofi
bxos runner icon-theme Papirus
bxos runner doctor
```

### `bxos launcher` {#bxos-launcher}

Vicinae as BxOS's launcher: the BxOS theme, BxOS's actions as script commands, and file search.

```text
bxos launcher [status] [--json]
bxos launcher setup [--yes] [--dry-run] [--json]
bxos launcher scripts [--yes] [--dry-run] | scripts remove [--yes] [--json]
bxos launcher files [QUERY]
bxos launcher search [QUERY] [--limit=N] [--json]
bxos launcher run ID [QUERY] [--dry-run] [--json]
```

Changes the system: needs `--yes`. Without it you get the plan (exit 2); `--dry-run` shows it and exits 0.

```bash
bxos launcher
bxos launcher setup --yes
bxos launcher scripts --yes
bxos launcher files invoice
bxos launcher search capture --json
bxos launcher run theme:nord
```

> setup is a plan until --yes: it makes Vicinae the launcher and the menu, writes ~/.local/share/vicinae/themes/bxos.toml (rewritten by every `bxos theme set`) and selects it with `vicinae theme set bxos`, writes the script commands to ~/.local/share/vicinae/scripts/bxos and starts `vicinae server` when it is not running. Vicinae's settings.json is never edited. files opens vicinae://launch/files/search with QUERY typed in. search gives one ranked list for what you type: a calculator answer first, then menu actions (with their path), applications and themes, then web searches. Rows you run often rise (frecency, kept in ~/.local/state/bxos/launcher.json). run does what a row says; ids come from search --json. Answer and web rows are made from the query, so pass the words after the id (launcher run web:ddg bash docs).

### `bxos default` {#bxos-default}

Default apps: browser, terminal, file manager.

```text
bxos default show | browser ID | terminal ID | filemanager ID | editor neovim|vscode|zed|kate [--yes] [--dry-run] [--json]
```

Changes the system: needs `--yes`. Without it you get the plan (exit 2); `--dry-run` shows it and exits 0.

```bash
bxos default show
bxos default browser brave --yes
bxos default editor neovim --yes
```

> editor sets the app for text files (xdg-mime) and EDITOR and VISUAL in ~/.config/environment.d/50-bxos-editor.conf (from the next login).

### `bxos layout` {#bxos-layout}

Window layout at runtime: tile or float (toggle).

```text
bxos layout [toggle|float|tile|status] [--dry-run] [--json]
```

```bash
bxos layout toggle
```

### `bxos assets` {#bxos-assets}

Brand assets (logo, icon, wallpapers): list, or install them; wallpaper packs you can download.

```text
bxos assets list | install [--yes] [--dry-run] [--json]
bxos assets wallpapers [list] | install PACK [--yes] [--dry-run] | remove PACK [--yes] [--json]
```

Changes the system: needs `--yes`. Without it you get the plan (exit 2); `--dry-run` shows it and exits 0.

```bash
bxos assets list
bxos assets wallpapers
bxos assets wallpapers install omarchy --yes
```

> A wallpaper pack is downloaded only when you ask (about 74 MB for omarchy: 101 backgrounds of the Omarchy themes, MIT licensed). It is fetched with git at a pinned release and checked against a known commit, then unpacked into ~/.local/share/bxos/wallpapers/omarchy/THEME/ with a CREDITS.md. bxos theme wallpaper next cycles the current theme's images.

### `bxos launchers` {#bxos-launchers}

A BxOS submenu in your application menu (opt-in): the setup wizard, the runner menu, the Control Center and its pages.

```text
bxos launchers on|off|status [--yes] [--dry-run] [--json]
```

Changes the system: needs `--yes`. Without it you get the plan (exit 2); `--dry-run` shows it and exits 0.

```bash
bxos launchers status
bxos launchers on --dry-run
bxos launchers on --yes
bxos launchers off --yes
```

> `on` writes one entry per page to ~/.local/share/applications (BxOS Databases, ...), each opening `bxos tui PAGE` in your terminal, and the BxOS icon (16 to 256 px PNGs and the scalable SVG) to ~/.local/share/icons/hicolor/SIZExSIZE/apps/bxos.png. An entry you edited is kept, never overwritten or removed. `off` (or `bxos remove launchers`) takes them out again. Nothing is added unless you ask.

### `bxos config` {#bxos-config}

The managed config files: list, diff, apply, restore a backup, history. A file you edited is never overwritten.

```text
bxos config list|diff NAME|apply NAME|restore NAME ID|history [NAME] [--yes] [--dry-run] [--force] [--json]
bxos config restore NAME ID --yes
```

```bash
bxos config list
bxos config diff hypr/bxos.lua
bxos config history
```

> BxOS never overwrites a file you edited; `config status` shows which ones are yours.

## Look and feel

Themes, fonts, bar, dock, windows, monitors and power.

### `bxos icons` {#bxos-icons}

Draw the BxOS icon set in the active theme's colours.

```text
bxos icons redraw [THEME] [--json]
```

Changes the system: needs `--yes`. Without it you get the plan (exit 2); `--dry-run` shows it and exits 0.

```bash
bxos icons redraw
bxos icons redraw tokyo-night
```

> theme set runs this automatically so the launcher icons follow the palette.

### `bxos theme` {#bxos-theme}

Themes: 15 bundled (10 community themes, 5 BxOS), set one, light or dark, install from git.

```text
bxos theme list | show NAME | set NAME [--mode=theme|dark|light|auto] [--keep-wallpaper] [--keep-look] | look NAME | random | next | wallpaper next|random | wallpapers | mode theme|dark|light|auto | install GIT_URL [--name=N] [--force] | import PATH [--name=N] [--force] | remove NAME | vscode [--yes] [--dry-run] | status [--dry-run] [--json]
```

```bash
bxos theme list
bxos theme set tokyo-night --mode=dark
bxos theme install https://github.com/user/theme --name=mine
bxos theme look nord
bxos theme set nord --keep-look
bxos theme mode auto
bxos theme vscode --yes
```

> A theme colours the bar, terminals, btop, Neovim, GTK and Qt apps, tmux, fzf, launchers and more. VS Code is opt-in.

### `bxos appearance` {#bxos-appearance}

Bar layout, dock, app grid, battery percentage, windows, animations, layout, fonts and backgrounds, one setting at a time.

```text
bxos appearance status|apply [--json]
bxos appearance bar show|hide|toggle
bxos appearance bar position top|bottom|left|right
bxos appearance bar style opaque|glassy|clear
bxos appearance bar mode always|autohide|smart
bxos appearance bar legibility auto|always|off|status|refresh
bxos appearance bar frost on PANEL|off PANEL|status
bxos appearance bar clock ID
bxos appearance bar battery on|off
bxos appearance bar layout minimal|standard|dense|status [--yes]
bxos appearance island [status] | set KEY VALUE | reset [--dry-run] [--json]
bxos appearance bar size auto|small|medium|large|xlarge|status [SCREEN] [--yes]
bxos appearance bar refresh [--yes]
bxos appearance dock show|hide
bxos appearance dock on|off|toggle|status [--yes]
bxos appearance dock mode always|autohide|smart
bxos appearance dock position bottom|left|right
bxos appearance dock seed
bxos appearance panels glass|solid|status [--dry-run]
bxos appearance bar get [KEY] | set KEY VALUE [--dry-run] [--json]
bxos appearance dock get [KEY] | set KEY VALUE [--dry-run] [--json]
bxos appearance dock background clear|glass|solid [--dry-run]
bxos appearance appgrid launchpad|terminal|status [--yes]
bxos appearance battery-percent on|off|status [--yes]
bxos appearance tray [status|list] | pin NAME... | unpin NAME... | drawer on|off | reset [--yes]
bxos appearance windows gaps on|off
bxos appearance windows corners theme|rounded|sharp
bxos appearance windows opacity opaque|glassy
bxos appearance windows one-window-ratio on|off
bxos appearance windows snap on|off
bxos appearance windows style tiling|master|mac|windows
bxos appearance windows size small|medium|large
bxos appearance windows chrome mac|windows|none
bxos appearance animations on|off
bxos appearance layout dwindle|master|columns|scrolling|monocle|floating
bxos appearance workspaces [N|status]
bxos appearance font list
bxos appearance font ID
bxos appearance font install ID [--yes]
bxos appearance ui-font list
bxos appearance ui-font ID
bxos appearance ui-font install ID [--yes]
bxos appearance font-rendering default|smooth|crisp|sharp|status
bxos appearance background list
bxos appearance background set NAME_OR_PATH
bxos appearance background next
bxos appearance background random
bxos appearance icons [status] | list | current [--json]
bxos appearance icons SET | set SET | next | random | redraw [--theme=NAME] [--yes]
bxos appearance icons preview [SET] [--theme=NAME] [--out=FILE.html]
bxos appearance icons install SOURCE [--name=NAME] [--yes]
bxos appearance icons remove SET [--yes]
```

```bash
bxos appearance bar position bottom
bxos appearance bar layout minimal --yes
bxos appearance bar size auto
bxos appearance bar size medium DP-1
bxos appearance bar size large --yes
bxos appearance dock off --yes
bxos appearance windows gaps off
bxos appearance layout columns
bxos appearance font install cascadia --yes
bxos appearance ui-font inter
bxos appearance font-rendering smooth
bxos appearance background random
bxos appearance icons list
bxos appearance icons papercraft --yes
bxos appearance icons next --yes
bxos appearance icons preview bxos-tiles --theme=tokyo-night --out=/tmp/tiles.html
bxos appearance icons install https://github.com/you/icons.git --name=mine --yes
```

> Settings act at once (no --yes); --dry-run shows the commands. `bar get` and `dock get` list every setting with its value, limits and tab (basic or more); `set KEY VALUE` changes one inside its limits (exit 2 outside them, 4 for an unknown key); `dock background clear|glass|solid` sets the dock opacity, blur and shadow together. What you choose is remembered, and `appearance apply` pushes it again. `bar layout`, `dock on|off|toggle`, `appgrid` and `battery-percent` rewrite ~/.config/noctalia/config.toml (backup kept; a file with changes of your own needs --yes). The `terminal` app grid style is only stored for now: nothing draws it yet. `icons` is the exception to "act at once": it writes files, so it prints a plan (exit 2) until --yes. The sets are bxos and bxos-tiles (ours), papercraft and arcade (Omarchy's), papirus and fluent (system packages: papirus is installed on request, fluent you install yourself, on Arch from the AUR) and sets you add with `install` (a folder or git URL of .svg.tpl or .svg files; `remove` deletes only those). BxOS draws the first four in the colours of the active theme into ~/.local/share/icons/BxOS-Icons and redraws them on every `theme set` (`redraw` does it by hand). `next` and `random` pick among the sets that are available; `preview` draws a few icons into ~/.cache/bxos/icon-previews and, with --out, a contact sheet. `font` is the coding font (terminals, and the shell until an interface font is set); `ui-font` is the font of the bar, panels and GTK apps; `font-rendering` writes ~/.config/fontconfig/conf.d/60-bxos-rendering.conf (`default` removes it unless you edited it).

### `bxos screensaver` {#bxos-screensaver}

The screensaver: terminal art in the theme's colours on every monitor after a while idle, then the lock.

```text
bxos screensaver [status] [--json]
bxos screensaver on|off [--yes]
bxos screensaver set screensaver=SECONDS lock=SECONDS effects=NAME,NAME [--yes]
bxos screensaver logo text TEXT|image PATH|reset [--yes]
bxos screensaver effects [--json]
bxos screensaver start [--effect=NAME] [--idle]
bxos screensaver stop
bxos screensaver preview [EFFECT]
bxos screensaver run [--effect=NAME]
```

Changes the system: needs `--yes`. Without it you get the plan (exit 2); `--dry-run` shows it and exits 0.

```bash
bxos screensaver preview clock
bxos screensaver set screensaver=300 lock=600 --yes
bxos screensaver logo text ACME --yes
bxos screensaver off --yes
```

> Effects: sweep, mark, rain, clock, stars, logo; they take turns, a minute each. Defaults: the screensaver after 150 s idle, the lock after 300 s (0 for never), both counted from the start of idle. On Hyprland, Noctalia runs them as idle behaviors (bxos screensaver start, with stop as the resume command). start opens a full-screen terminal per monitor; preview runs it in this terminal. Any key, click, scroll or mouse move closes it. Settings: ~/.config/bxos/screensaver.json.

### `bxos hotcorners` {#bxos-hotcorners}

Hot corners: an action for each screen corner (overview, notifications, show desktop, lock, launcher, agents, themes).

```text
bxos hotcorners [status] [--json]
bxos hotcorners set CORNER=ACTION... [--yes]
bxos hotcorners off [--yes]
```

Changes the system: needs `--yes`. Without it you get the plan (exit 2); `--dry-run` shows it and exits 0.

```bash
bxos hotcorners set top-left=overview bottom-right=lock --yes
bxos hotcorners off --yes
```

> CORNER is top-left, top-right, bottom-left or bottom-right. Hyprland uses Noctalia's hot corners.

### `bxos display` {#bxos-display}

Monitors: scale, rotation, mode, position, mirroring the laptop panel, turning it off, brightness.

```text
bxos display list|status [--json]
bxos display scale NAME auto|0.5..4
bxos display rotate NAME 0|90|180|270
bxos display identify [SECONDS]
bxos display mode NAME preferred|WxH[@R]
bxos display position NAME auto|XxY
bxos display vrr NAME on|off
bxos display hdr NAME auto|on|off
bxos display mirror on|off
bxos display laptop on|off
bxos display brightness [up|down|set N]
bxos display modes NAME [--json]
bxos display arrange NAME right-of|left-of|above|below OTHER
bxos display layout laptop|extend|mirror|external
bxos display apply | reset
bxos display revert
```

```bash
bxos display list
bxos display scale DP-2 1.5
bxos display mirror on
bxos display brightness set 40
bxos display layout extend
bxos display arrange DP-2 right-of eDP-1
bxos display revert
```

> On Hyprland it writes theme/monitors.lua and reloads. `vrr` writes the per-monitor VRR policy; `hdr` writes the per-monitor HDR capability policy (auto, on or off). `arrange` works out the position from the sizes (pixels divided by the scale, turned for 90 and 270 degrees); `layout` is laptop only, laptop plus monitors, the laptop mirrored, or monitors only; `revert` goes back to what was saved before the last change (again: forward). `brightness` without an argument reads the laptop panel level. The panel is `bxos/display` (Quick settings tile Display, `Super+Ctrl+D`).

### `bxos cast` {#bxos-cast}

Show your screen on a TV, play a file or page on a Chromecast or Apple TV, and let an iPhone, iPad or Mac show on this computer.

```text
bxos cast [list] [--json]
bxos cast present [--dry-run]
bxos cast play [FILE|URL] --to=NAME [--dry-run] [--json]
bxos cast stop --to=NAME [--dry-run] [--json]
bxos cast receive on|off|status [--json]
```

```bash
bxos cast
bxos cast present
bxos cast play talk.mp4 --to="Living room TV"
bxos cast stop --to="Living room TV"
bxos cast receive on
```

> TVs are found with avahi (`avahi-browse`). `present` opens GNOME Network Displays, which finds the TV and sends the whole screen to a Chromecast or Miracast TV. `play` (without a FILE it opens the file chooser) and `stop` use catt for a Chromecast and pyatv (atvremote) for an Apple TV, which plays files and music but cannot be sent the screen from Linux. `receive` is `bxos airplay` (UxPlay): your iPhone, iPad or Mac can show on this computer. Google Cast from a phone to this computer is not possible yet: no Linux program receives it. The programs and their arguments are data (`catalog/cast-backends.json`). None of this was tried on a real Chromecast or Apple TV yet.

### `bxos power` {#bxos-power}

Laptop power: battery details, profile, lid action on battery and on AC, hibernate, charge limit, setup of the power tools, doctor.

```text
bxos power status [--json]
bxos power profile [performance|balanced|saver]
bxos power lid [battery|ac] suspend|hibernate|lock|ignore [--yes]
bxos power hibernate [--yes]
bxos power charge-limit [PERCENT|off|status] [--yes]
bxos power charge-start [PERCENT|status] [--yes] [--dry-run] [--json]
bxos power charge-once [on|off|status] [--yes] [--dry-run] [--json]
bxos power history [status|sample|clear|export json|csv] [--yes] [--json]
bxos power automation [status|on|off|run|set KEY VALUE] [--yes] [--json]
bxos power setup [--yes] [--force]
bxos power doctor [--json]
```

Changes the system: needs `--yes`. Without it you get the plan (exit 2); `--dry-run` shows it and exits 0.

```bash
bxos power status --json
bxos power profile saver
bxos power lid battery hibernate --yes
bxos power lid ac lock --yes
bxos power hibernate --dry-run
bxos power charge-limit 80 --yes
bxos power doctor
```

> `power status --json` has one entry per battery (percent, state, watts, time_remaining_minutes, health_percent, cycles, charge_limit; -1 when unknown) and the lid action on battery and on AC. `power lid ACTION` without battery or ac sets both. `power hibernate` exits 4 unless disk swap (zram does not count), the kernel resume= parameter and the kernel are ready; it is a plan (exit 2) without --yes. `power charge-limit` writes the kernel attribute charge_control_end_threshold and keeps it with a small systemd unit; it exits 4 on a battery without that attribute (not verified on real hardware). `power setup` does nothing on a machine without a battery unless you add --force.

### `bxos time` {#bxos-time}

The time zone and the clock: show, set (by zone or by a place in your own words), follow your location, network time, the bar clock format, the world clock, and the time in any place.

```text
bxos time status [--json]
bxos time in PLACE [--json]
bxos time near @LAT,LON [--json]
bxos time zone [--list | ZONE | PLACE] [--yes]
bxos time sync [--yes]
bxos time auto on|off|status [--yes]
bxos time ntp on|off [--yes]
bxos time format [FORMAT | default]
bxos time world [status | set NAME,NAME... | add NAME | remove NAME | on | off] [--yes] [--json]
```

Changes the system: needs `--yes`. Without it you get the plan (exit 2); `--dry-run` shows it and exits 0.

```bash
bxos time zone Europe/Madrid --yes
bxos time sync --yes
bxos time auto on --yes
bxos time world set Europe/Madrid,America/New_York --yes
bxos time format "%a %-I:%M %p"
bxos time in Sydney
bxos time zone Madrid --yes
bxos time world add "Ciudad de México" --yes
```

> `time auto on` sends your Wi-Fi networks or IP address to a location web service; the plan says so first. `time format` sets the bar clock's text in Noctalia date format tokens (or MMM d - HH:mm patterns); it acts at once and rewrites the Noctalia config. A place is typed in your own language (`Tokio`, `Ciudad de México`): the place search (Open-Meteo) finds it, shows the first match and keeps its coordinates for the weather. `time world` keeps those places in `~/.config/bxos/worldclock.json`.

### `bxos weather` {#bxos-weather}

The weather where you are or anywhere you name, typed in your own language; your place and units.

```text
bxos weather [in] PLACE [--json]
bxos weather place [PLACE | auto] [--yes]
bxos weather place list [--json]
bxos weather place add PLACE | use NAME | remove NAME [--yes] [--json]
bxos weather units [auto|c|f] [--yes]
bxos weather units wind auto|kmh|mph|ms|kn [--yes]
bxos weather units pressure hpa|inhg|mmhg [--yes]
bxos weather search PLACE [--json]
bxos weather world [--json]
```

Changes the system: needs `--yes`. Without it you get the plan (exit 2); `--dry-run` shows it and exits 0.

```bash
bxos weather in Mexico City
bxos weather en Tokio
bxos weather place Madrid --yes
bxos weather place auto --yes
bxos weather units f --yes
```

> The weather comes from Open-Meteo (no key; only coordinates are sent). The place search takes the name in any language and answers in the language of your locale. A reading is kept 15 minutes in `~/.cache/bxos/weather`; offline, the last one shows marked as stale. `place auto` guesses your place from your IP address with ipwho.is (it sees the address); it asks first (a plan without `--yes`). Units auto: Fahrenheit for US, LR, MM, BS, BZ, KY and PW locales, Celsius elsewhere. The words of a weather code are English for now. Your place, the places you saved (up to 10: `place add`, `place use`, `place remove`) and your units are in `~/.config/bxos/weather.json`. Wind follows the temperature unit (mph for Fahrenheit) until you pick one with `units wind`; pressure shows in hPa unless you pick inHg or mmHg.

### `bxos ports` {#bxos-ports}

What listens on which port, and stopping it.

```text
bxos ports [list] [--json]
bxos ports stop TARGET [--yes] [--dry-run]
bxos ports kill TARGET [--yes] [--dry-run]
bxos ports free PORT [--yes] [--force] [--dry-run]
```

Changes the system: needs `--yes`. Without it you get the plan (exit 2); `--dry-run` shows it and exits 0.

```bash
bxos ports
bxos ports stop 3000 --yes
bxos ports free 8080 --yes
bxos ports kill pid:4102 --yes
```

> TARGET is a port (`3000` or `:3000`) or a process (`pid:4102`). `stop` sends SIGTERM (the process can still save its work), `kill` sends SIGKILL, `free` stops everything of yours that holds the port, waits 3 seconds and says whether the port is free (`--force` then kills what is left). A process that is not yours, a system service, is never stopped from here: the answer carries the line to run yourself (`sudo kill PID`). Without `--yes` it shows the plan. The Control Center Ports page and the Security center's Exposure page show the same rows.

### `bxos calendar` {#bxos-calendar}

Your calendars on this machine (iCal addresses and Google Calendar), kept in sync by vdirsyncer, and the agenda read from them.

```text
bxos calendar [list] [--json]
bxos calendar add ical NAME URL [--json]
bxos calendar add google NAME --client-id=ID --client-secret-file=FILE [--json]
bxos calendar remove NAME [--yes] [--dry-run]
bxos calendar sync [NAME] [--json]
bxos calendar agenda [--days=N] [--json]
```

Changes the system: needs `--yes`. Without it you get the plan (exit 2); `--dry-run` shows it and exits 0.

```bash
bxos calendar add ical holidays webcal://example.org/holidays.ics
bxos calendar add google work --client-id=123.apps.googleusercontent.com --client-secret-file=~/Downloads/secret.txt
bxos calendar sync
bxos calendar agenda --days=3
```

> BxOS writes its own vdirsyncer config (~/.config/bxos/vdirsyncer/config, mode 600, passed as VDIRSYNCER_CONFIG), so a vdirsyncer setup of your own is never touched. An iCal address is read only; webcal:// is fetched as https://. Google needs the CalDAV API on and an OAuth client of type Desktop app; the first sync, in a terminal, opens Google's sign-in. With the scheduler installed, adding a calendar adds the task calendar-sync (every 15 minutes). remove deletes only the local copy.

### `bxos remind` {#bxos-remind}

A reminder that pops up at a time you choose.

```text
bxos remind TEXT --at=HH:MM | --at="YYYY-MM-DD HH:MM" | --at="tomorrow HH:MM" | --in=30m|2h|1d [--json]
bxos remind [list] [--json]
bxos remind done ID | remove ID [--json]
bxos remind clear [--done] [--yes] [--json]
bxos remind due [--json]
```

Changes the system: needs `--yes`. Without it you get the plan (exit 2); `--dry-run` shows it and exits 0.

```bash
bxos remind "Call Ana" --in=30m
bxos remind "Stand up" --at=09:25
bxos remind "Renew the domain" --at="2026-12-01 10:00"
bxos remind list
bxos remind done 3
bxos remind "Send the invoice" --at="tomorrow 09:00"
bxos remind clear --done --yes
```

> Reminders are kept in ~/.config/bxos/reminders.json. An HH:MM that has passed today means tomorrow; "tomorrow HH:MM" always means tomorrow. `clear` forgets every reminder, or only the finished ones with --done; without --yes it shows what it would do. `due` shows the reminders whose time has come as notices; the scheduler task reminders runs it every minute (added with the first reminder when the scheduler is installed).

### `bxos accessibility` {#bxos-accessibility}

Zoom like a Mac, reduce motion, three high-contrast themes, larger text, a screen reader, an on-screen keyboard and a larger pointer. All off until you turn them on.

```text
bxos accessibility [status] [--json]
bxos accessibility zoom on|off|status|in|out|toggle [--dry-run] [--json]
bxos accessibility reduce-motion on|off|status [--dry-run] [--json]
bxos accessibility contrast dark|light|colorblind|off|status [--dry-run] [--json]
bxos accessibility text-size 100|125|150|status [--dry-run] [--json]
bxos accessibility screen-reader on|off|status [--dry-run] [--json]
bxos accessibility keyboard on|off|status [--dry-run] [--json]
bxos accessibility pointer-size 24|32|48|status [--dry-run] [--json]
```

Changes the system: needs `--yes`. Without it you get the plan (exit 2); `--dry-run` shows it and exits 0.

```bash
bxos accessibility
bxos accessibility zoom on
bxos accessibility reduce-motion on
bxos accessibility contrast dark
bxos accessibility text-size 125
bxos accessibility screen-reader on
```

> zoom on makes the zoom keys work: Option+Cmd+8 toggles, Option+Cmd+= zooms in, Option+Cmd+- zooms out (Option is Alt, Cmd is Super). While zoom is off the keys only say how to turn it on. Hyprland zooms around the pointer (cursor:zoom_factor). reduce-motion turns off window, bar and app animations. contrast picks bxos-contrast-dark, bxos-contrast-light or bxos-colorblind (every text colour at least 7:1, WCAG AAA); off goes back to your theme. text-size sets GTK's text-scaling-factor (GTK apps follow it; the BxOS panels do not yet), screen-reader starts Orca and keyboard starts squeekboard (each as a user unit), pointer-size sets the cursor size for GTK apps and Hyprland. Settings act at once; --dry-run shows the commands.

### `bxos toggle` {#bxos-toggle}

Quick switches. Today: stay awake (Noctalia caffeine).

```text
bxos toggle stay-awake [on|off]
```

```bash
bxos toggle stay-awake
```

### `bxos nightshift` {#bxos-nightshift}

Night light: on, off, toggle, status (sunset to sunrise from your time zone).

```text
bxos nightshift [on|off|toggle|status] [--location=LAT,LON] [--json]
bxos nightshift schedule sun|always|HH:MM-HH:MM | temp KELVIN
```

```bash
bxos nightshift toggle
bxos nightshift on --location=40.4,-3.7
```

### `bxos notify` {#bxos-notify}

Notifications through Noctalia: do not disturb, snooze, clear, and notices for the time, battery and weather.

```text
bxos notify dnd on|off|toggle|status | snooze [30m|2h|90s|off] | clear [--history] | time | battery | weather [--json]
bxos notify settings [KEY [VALUE]] [--json]
bxos notify list [--json] | dismiss ID | dismiss --app=APP | dismiss --all [--json]
bxos notify pin ID | unpin ID | mute APP | unmute APP | open ID [--json]
bxos notify watch [--start | --stop | --once [--seconds=N]] [--json]
```

```bash
bxos notify dnd toggle
bxos notify snooze 2h
bxos notify clear --history
bxos notify battery
bxos notify settings position bottom_right
bxos notify list --json
bxos notify dismiss --app=Slack
bxos notify pin 12
bxos notify mute Slack
bxos notify open 12
bxos notify watch --start
```

> time, battery and weather show one notice through notify-send. weather asks wttr.in over the network. list shows the recent notifications grouped by app; they come from a log the watcher keeps (the last 50), so it holds only what arrived while the watcher ran.

## System and security

Updates, snapshots, DNS, kernels, keys and secrets.

### `bxos system` {#bxos-system}

See what is waiting to be updated, update the system (a snapshot first), lock, suspend, log out, reboot, shut down.

```text
bxos system updates [--json]
bxos system update [--repo | --aur | --all] [--yes] [--dry-run] [--json]
bxos system lock | suspend | logout|reboot|shutdown [--yes] [--dry-run] [--json]
bxos system restart shell|audio|wifi|bluetooth [--yes] [--dry-run] [--json]
bxos system password
bxos system firmware [check] [--json] | system firmware update [--yes] [--dry-run] [--json]
bxos system speedtest network|disk|dns|last [--json]
```

Changes the system: needs `--yes`. Without it you get the plan (exit 2); `--dry-run` shows it and exits 0.

```bash
bxos system updates --json
bxos system update --yes
bxos system update --repo --dry-run
bxos system update --aur --yes
bxos system reboot --yes
bxos system restart audio --yes
bxos system firmware
bxos system speedtest disk
```

> updates only reads: repository and AUR counts and the package list, and whether a restart is needed (exit 4 without checkupdates from pacman-contrib). update takes a snapshot first, then updates the repository (--repo), the AUR (--aur, exit 4 without yay or paru) or both (--all, the default). lock and suspend act at once; logout, reboot and shutdown need --yes (the menu asks first). restart shell stops and starts Noctalia; audio restarts PipeWire and WirePlumber; wifi and bluetooth unblock the radio and turn it on. password runs passwd on your terminal. firmware asks fwupd (LVFS: BIOS/UEFI, SSDs, docks) for updates; update installs them on your terminal. speedtest network runs speedtest-cli; disk writes and reads 1 GiB in ~/.cache with direct I/O; dns is dns bench; last shows the last result of each test (only the latest is kept, in ~/.local/state/bxos/speedtest-last.json).

### `bxos security` {#bxos-security}

The Security center: firewall (firewalld), profiles, App guard (OpenSnitch), exposure, disk encryption, scans, vulnerabilities, privacy, secrets, team policy, timeline, plus fingerprint, face sign-in (login only, IR camera), security key, SSH server and sudo, with guards.

```text
bxos security status [--json]
bxos security fingerprint status | list | verify [--json]
bxos security fingerprint enroll [--finger=NAME] [--yes]
bxos security fingerprint delete --finger=NAME|--all [--yes]
bxos security fingerprint on|off [sudo|polkit|lock|all] [--yes] [--dry-run]
bxos security face status | verify [--user=NAME] [--json]
bxos security face enroll | delete [--user=NAME] [--all] [--yes]
bxos security face on|off [login] [--yes] [--dry-run]
bxos security fido2 on|off|register [--yes]
bxos security ssh-server on|off [--yes]
bxos security passwordless-sudo on|off [--yes]
bxos security overview [--json]
bxos security firewall status|on|off|list [--yes]
bxos security firewall zone [NAME] [--yes]
bxos security firewall allow|close PORT[/tcp|udp] [--zone=Z] [--for=DURATION] [--yes]
bxos security profile [list] | use NAME | map SSID NAME | unmap SSID | default NAME [--yes]
bxos security guard status|on|off|rules | mode ask|learn|block [--yes]
bxos security guard allow|block PATH [HOST] [--yes] | forget NAME [--yes]
bxos security agents [--json] | allow|block AGENT HOST [--yes]
bxos security traffic [--json]
bxos security exposure [--json] | share PORT [--for=1h] [--yes] | private PORT [--yes]
bxos security disk [status] | encrypt [--yes] [--dry-run]
bxos security scan [downloads|projects|system|all] [--yes] | results | quarantine [list] | quarantine restore|delete ID [--yes]
bxos security vulns [--json]
bxos security privacy [--json] | mac random|stable|off [--yes] | devices
bxos security secrets [--json]
bxos security baseline [--json]
bxos security report [--out=FILE]
bxos security policy status | apply FILE|URL [--yes] | export [--out=FILE] | defaults [--yes] | clear [--yes]
bxos security timeline [--since=TIME] [--count=N] [--json]
bxos security rules [list] | on|off NAME [--yes]
```

Changes the system: needs `--yes`. Without it you get the plan (exit 2); `--dry-run` shows it and exits 0.

```bash
bxos security status
bxos security fingerprint status
bxos security fingerprint on --dry-run
bxos security fingerprint enroll --finger=right-index-finger --yes
bxos security passwordless-sudo on --yes
bxos security overview --json
bxos security firewall allow 8080 --for=1h --yes
bxos security profile use travel --yes
bxos security policy apply acme-dev.bxpolicy --dry-run
```

> PAM changes are one `sufficient` line (fingerprint and keys: sudo and polkit, never login; face: the login screen only), with a backup; sudoers is checked with visudo first. `--dry-run` prints the exact line.

### `bxos dns` {#bxos-dns}

DNS servers of the active connections: Cloudflare, Google, Quad9, your own, or back to DHCP. bench times each one to pick the fastest.

```text
bxos dns [cloudflare|google|quad9|dhcp|custom IP[,IP...]] [--yes] [--dry-run]
bxos dns bench [--json]
```

Changes the system: needs `--yes`. Without it you get the plan (exit 2); `--dry-run` shows it and exits 0.

```bash
bxos dns
bxos dns bench
bxos dns cloudflare --yes
bxos dns custom 9.9.9.10 --yes
```

### `bxos kernel` {#bxos-kernel}

List, install and remove kernels. Never edits the bootloader.

```text
bxos kernel list | install NAME | remove NAME [--yes] [--dry-run] [--json]
```

Changes the system: needs `--yes`. Without it you get the plan (exit 2); `--dry-run` shows it and exits 0.

```bash
bxos kernel list
bxos kernel install linux-cachyos-lts --yes
```

### `bxos ssh` {#bxos-ssh}

Create an SSH key (ed25519; an existing one is kept).

```text
bxos ssh key [--email=ADDRESS] [--yes] [--dry-run] [--json]
```

```bash
bxos ssh key --email=me@example.com --yes
```

### `bxos git` {#bxos-git}

Sign commits and tags with your SSH key.

```text
bxos git signing [status] [--json]
bxos git signing on [--key=PATH] [--yes] [--dry-run] [--json]
bxos git signing off [--yes] [--dry-run] [--json]
```

Changes the system: needs `--yes`. Without it you get the plan (exit 2); `--dry-run` shows it and exits 0.

```bash
bxos git signing
bxos git signing on --yes
bxos git signing on --key=~/.ssh/work_ed25519 --yes
```

> on sets gpg.format ssh, user.signingkey, commit.gpgsign and tag.gpgsign, and adds your email and key to ~/.config/git/allowed_signers so git can verify. It needs the key (bxos ssh key --yes) and git user.email. off stops signing and keeps the key. Add the key to GitHub as a Signing key for the Verified badge.

### `bxos secrets` {#bxos-secrets}

API keys and tokens in the system keyring, loaded per command, exported encrypted.

```text
bxos secrets status | setup [--keyring=kwallet|gnome-keyring|none] [--yes] | list [--type=ai|other] | set NAME [--from-file=F] [--type=ai|other] [--provider=ID] | get NAME [--show] | unset NAME --yes | apply [--yes] | global on NAME --yes|off NAME|show | unlock | lock | export FILE [--plain] [--force] --yes | import FILE [--overwrite] --yes | env [NAMES...] | run [NAMES...] [--strict] -- COMMAND [ARGS...] [--json]
```

Changes the system: needs `--yes`. Without it you get the plan (exit 2); `--dry-run` shows it and exits 0.

```bash
bxos secrets set ANTHROPIC_API_KEY
bxos secrets run ANTHROPIC_API_KEY -- claude
bxos secrets list
```

### `bxos vpn` {#bxos-vpn}

VPNs in one list: saved NetworkManager profiles and the VPN apps (NordVPN, NordLayer, Tailscale, Mullvad); connect, disconnect, pick a place.

```text
bxos vpn list | status [NAME] | locations NAME [--json]
bxos vpn connect NAME [--location=PLACE] | disconnect [NAME] [--dry-run] [--json]
bxos vpn settings NAME [--json] | setting NAME KEY on|off [--dry-run]
bxos vpn tailscale machines | exit-node [NAME|none] | send [FILE...] --to=MACHINE [--dry-run] [--json]
bxos vpn set allow_several=true|false [--yes] [--dry-run] [--json]
bxos vpn nordvpn setup [--yes] [--json]
```

```bash
bxos vpn list
bxos vpn connect tailscale
bxos vpn connect nordvpn --location=Germany
bxos vpn disconnect
bxos vpn settings nordvpn
bxos vpn setting nordvpn killswitch on
bxos vpn tailscale machines
bxos vpn tailscale send report.pdf --to=laptop
bxos vpn set allow_several=true --yes
bxos vpn nordvpn setup --yes
```

> NAME is a provider from `vpn list` (nordvpn, nordlayer, tailscale, mullvad) or a saved profile as listed there (`nm:Home`). Choosing one disconnects the one that is connected first, unless `allow_several=true` (Tailscale next to another VPN; routes and DNS can clash). connect and disconnect act at once and take `--dry-run`; `set` and `nordvpn setup` need `--yes`. The providers are data (`catalog/vpn-providers.json`, extend with `~/.config/bxos/vpn-providers.json`). `list` is empty when no VPN is installed; the other verbs exit 4 then. `--location` takes a value from `vpn locations NAME` (`default` connects as it is, `none` clears a Tailscale exit node). `settings` lists the switches an app reports (kill switch, auto-connect; a switch the installed version does not report is not listed) and `setting` changes one at once. `tailscale machines` lists the tailnet, `tailscale exit-node NAME|none` picks the exit node, `tailscale send` runs Taildrop (without FILE it opens the file chooser). The VPN page of the Security center (plugin `bxos/security`, the shield in the bar) is the same list.

### `bxos quick` {#bxos-quick}

The tiles of the Quick settings panel: list them with their state, flip one, choose and order them, add your own.

```text
bxos quick [list [ID]] [--json]
bxos quick toggle ID [--dry-run] [--json]
bxos quick tiles ID,ID,... [--yes] [--dry-run] [--json]
bxos quick custom add ID --label=TEXT --glyph=NAME --on="CMD" [--off="CMD"] [--state="CMD"] [--action] [--yes] [--dry-run] [--json]
bxos quick custom rm ID [--yes] [--dry-run] [--json]
bxos quick reset [--yes] [--dry-run] [--json]
```

```bash
bxos quick
bxos quick toggle dnd
bxos quick tiles dark,dnd,zoom,wifi-qr --yes
bxos quick custom add home-vpn --label="Home VPN" --glyph=shield --on="bxos vpn connect nm:Home" --off="bxos vpn disconnect" --yes
bxos quick reset --yes
```

> The tiles are data (`catalog/quick-tiles.json`) plus your own in `~/.config/bxos/quick.json`. `toggle` acts at once (an action tile runs its command); `tiles`, `custom` and `reset` change the file and need `--yes` (without it a plan). A built-in tile runs BxOS commands; a tile of yours runs the program you name: the commands are words separated by spaces, with no quoting and no shell. `--state` exits 0 while the tile is on. Tiles that do not apply (no touchpad) are left out. The panel is the Quick settings popover of the bar (plugin `bxos/quick`).

### `bxos cloud` {#bxos-cloud}

Cloud storage with rclone: remotes, mounts as systemd user units.

```text
bxos cloud remotes | configure | mount NAME [--path=DIR] [--yes] | unmount NAME [--yes] | status [--json]
```

Changes the system: needs `--yes`. Without it you get the plan (exit 2); `--dry-run` shows it and exits 0.

```bash
bxos cloud remotes
bxos cloud mount gdrive --path=~/Drive --yes
```

### `bxos settings` {#bxos-settings}

Export and import your BxOS settings as one archive.

```text
bxos settings export FILE.tar.gz [--force] | import FILE.tar.gz [--yes] [--json]
```

Changes the system: needs `--yes`. Without it you get the plan (exit 2); `--dry-run` shows it and exits 0.

```bash
bxos settings export my-settings.tar.gz
bxos settings import my-settings.tar.gz --yes
```

### `bxos dotfiles` {#bxos-dotfiles}

Apply your dotfiles repo with chezmoi, yadm, stow or plain links, never overwriting unasked, with undo.

```text
bxos dotfiles plan REPO [--method=chezmoi|yadm|stow|links] | apply REPO [--method=M] [--overwrite] [--yes] [--dry-run] | status | undo [--yes] [--dry-run] [--json]
```

Changes the system: needs `--yes`. Without it you get the plan (exit 2); `--dry-run` shows it and exits 0.

```bash
bxos dotfiles plan https://github.com/me/dotfiles
bxos dotfiles apply https://github.com/me/dotfiles --yes
```

### `bxos nas` {#bxos-nas}

Your NAS boxes: find them, save their details, list shares, mount them (also automatically), test them, mirror folders to them, use one as a backup target.

```text
bxos nas setup [--yes]
bxos nas discover [--json]
bxos nas add NAME --host=H [--protocol=smb|nfs] [--user=U] [--vers=3.1.1] [--ask-password | --password-file=F]
bxos nas list | show NAME | remove NAME [--yes]
bxos nas shares NAME
bxos nas mount|unmount NAME SHARE [--yes]
bxos nas auto on|off NAME SHARE [--yes]
bxos nas test NAME [SHARE]
bxos nas sync NAME SRC --to=SHARE[/PATH] [--delete] [--yes]
bxos nas use NAME SHARE [--path=bxos-backup]
```

Changes the system: needs `--yes`. Without it you get the plan (exit 2); `--dry-run` shows it and exits 0.

```bash
bxos nas discover
bxos nas add synology --host=ds920.local --user=me --ask-password
bxos nas shares synology
bxos nas mount synology backups --yes
bxos nas auto on synology backups --yes
bxos nas use synology backups
```

> SMB mounts are made by root, so the password is also kept in /etc/bxos/nas/NAME.cred (mode 600); the plan says so. The SMB version is negotiated unless you give --vers. Nothing on the NAS is deleted unless you add --delete to a sync.

### `bxos backup` {#bxos-backup}

Backups of the whole machine, of your BxOS setup, of the system and of your files, and a way to move them around.

```text
bxos backup machine [--json]
bxos backup machine setup --place=FOLDER|NAME [--without=PARTS] [--passphrase-file=FILE] [--yes]
bxos backup machine now [--to=FILE] [--background] [--yes]
bxos backup machine list [--from=PLACE|FILE]
bxos backup machine restore [ID] [--from=PLACE|FILE] [--only=PARTS] [--files] [--models=all|ID,ID] [--existing=both|replace|skip] [--continue] [--yes]
bxos backup machine compare ID [LATER] [--from=PLACE]
bxos backup machine schedule daily|weekly|off [--yes]
bxos backup config now [--reason=TEXT] [--with-secrets]
bxos backup config list
bxos backup config show ID
bxos backup config diff ID
bxos backup config restore ID [--only=PATH] [--packages] [--yes] [--dry-run]
bxos backup config auto on|off|status
bxos backup config prune [--keep=N] [--yes]
bxos backup config paths
bxos backup config add PATH
bxos backup config remove PATH
bxos backup snapshots status
bxos backup snapshots list [--json]
bxos backup snapshots setup [--home] [--yes]
bxos backup snapshots create [--description=TEXT] [--yes]
bxos backup snapshots delete ID
bxos backup snapshots changes ID
bxos backup snapshots restore ID PATH [--yes]
bxos backup data status
bxos backup data places [--json]
bxos backup data connect SERVICE [--name=NAME] [--bucket=B --region=R --container=C --project=ID --credentials=FILE --endpoint=URL --host=H --user=U --path=P --port=N] [--keys-file=F]
bxos backup data sign-in SERVICE [--name=NAME] [--yes] | --status | --cancel
bxos backup data targets [--json]
bxos backup data target add NAME --type=local|sftp|rest|s3|b2|azure|gs|rclone [--path=P --host=H --user=U --url=U --bucket=B --endpoint=URL --region=R --container=C --project=ID --credentials=FILE --remote=R] [--ask-keys | --keys-file=F]
bxos backup data target remove NAME [--yes]
bxos backup data init NAME [--yes]
bxos backup data run [--target=NAME] [--background] [--yes]
bxos backup data list [--target=NAME]
bxos backup data files ID [PATH]
bxos backup data bring-back ID PATH... [--to=DIR] [--existing=both|replace|skip] [--target=NAME] [--yes]
bxos backup data restore ID --to=DIR [--include=PATH] [--yes]
bxos backup data schedule hourly|daily|off|status [--yes]
bxos backup data folders [PATH] [--hidden] [--files] [--search=TEXT] [--sizes]
bxos backup data tick|untick PATH...
bxos backup data include|exclude add|remove PATH_OR_PATTERN
bxos backup send ID|all --to=TARGET [--from=TARGET] [--yes]
bxos backup export data ID --to=FILE.tar|FILE.zip [--path=/PATH] [--target=NAME] [--yes]
bxos backup export config ID --to=FILE.tar.gz [--yes]
bxos backup cleanup [less|normal|long|custom|everything|now] [--daily=N --weekly=N --monthly=N] [--target=NAME] [--yes]
bxos backup check [all|structure|data|practice] [--target=NAME] [--monthly-reading=on|off]
bxos backup repair [--target=NAME] [--yes]
bxos backup progress [--json]
bxos backup stop
bxos backup status [--json]
bxos backup timeline [--local] [--json]
```

Changes the system: needs `--yes`. Without it you get the plan (exit 2); `--dry-run` shows it and exits 0.

```bash
bxos backup machine setup --place=/run/media/me/disk --yes
bxos backup machine restore --from=/run/media/me/disk
bxos backup status --json
bxos backup config now
bxos backup config list
bxos backup config diff 20261113T153000
bxos backup config restore 20261113T153000 --dry-run
bxos backup config restore 20261113T153000 --only=.config/hypr --yes
bxos backup snapshots setup --yes
bxos backup snapshots list
bxos backup snapshots restore 12 /home/me/projects/app --dry-run
bxos backup data target add do --type=s3 --endpoint=https://nyc3.digitaloceanspaces.com --bucket=mybackups --ask-keys
bxos backup data init do --yes
bxos backup data run --yes
bxos backup data schedule daily --yes
bxos backup data restore latest --to=~/restored --yes
bxos backup send latest --from=usb --to=do --yes
bxos backup export data latest --to=~/projects.zip --path=/home/me/Projects --yes
bxos backup export config 20261113T153000 --to=~/my-setup.tar.gz --yes
bxos backup cleanup long --yes
bxos backup check all
bxos backup repair
bxos backup timeline --local
```

> A config snapshot is taken by itself before update, system update, init, reinstall and refresh (turn it off with backup config auto off). Secrets and SSH keys are never in it unless you add --with-secrets, which stores your secrets export, encrypted with a passphrase you type.

### `bxos timemachine` {#bxos-timemachine}

BxTimeMachine: every backup of your system, setup and files on one timeline, with browse, restore, export and send.

```text
bxos timemachine [--demo] [--local]
```

```bash
bxos timemachine
bxos timemachine --local
bxos timemachine --demo
```

> It needs a terminal (also available as bxtimemachine). Restore, export, send and back up now show the plan first and change nothing until you press y. --local skips the network targets so it opens at once; --demo shows made-up data and runs nothing.

### `bxos java` {#bxos-java}

Your Java versions: jenv switches them, SDKMAN or Temurin supplies them. 21 is always there.

```text
bxos java setup [--versions=25,17] [--yes] | status | list | available | install MAJOR|IDENTIFIER [--yes] [--dry-run] | global ID|MAJOR [--yes] | local ID|MAJOR [--yes] | remove ID [--yes] [--json]
```

Changes the system: needs `--yes`. Without it you get the plan (exit 2); `--dry-run` shows it and exits 0.

```bash
bxos java setup --yes
bxos java setup --versions=25,17 --yes
bxos java install 25 --yes
bxos java global 21 --yes
bxos java local 25 --yes
```

> jenv (in ~/.jenv) only switches versions; the JDKs come from SDKMAN (when installed: bxos sdk setup) or are downloaded as Temurin from Adoptium into ~/.local/share/bxos/java. setup installs jenv, enables its export, maven and gradle plugins, installs JDK 21 plus any --versions, and makes 21 the global version. New shells load jenv through ~/.config/bxos/jenv.sh and jenv.fish (run bxos refresh shell once on an existing setup). global is `jenv global`, local is `jenv local`. The system's own JDKs are never deleted. default still works as the old name of global.

### `bxos sdk` {#bxos-sdk}

Java, Maven and Gradle through SDKMAN: install, switch, remove.

```text
bxos sdk status | setup [--yes] | list java|maven|gradle | available java|maven|gradle | install CANDIDATE VERSION [--yes] | default CANDIDATE VERSION [--yes] | remove CANDIDATE VERSION [--yes] [--dry-run] [--json]
```

Changes the system: needs `--yes`. Without it you get the plan (exit 2); `--dry-run` shows it and exits 0.

```bash
bxos sdk setup --yes
bxos sdk available maven
bxos sdk install maven 3.9.9 --yes
bxos sdk default gradle 8.10.2 --yes
```

> setup installs SDKMAN into ~/.sdkman without touching your shell files. Maven and Gradle reach your shells through ~/.config/bxos/sdk.sh and sdk.fish, which the shell starters source (bxos refresh shell on an existing setup). Version lists come from api.sdkman.io.

### `bxos mail` {#bxos-mail}

A mail catcher for development: a local inbox for the mail your apps send, in a container.

```text
bxos mail start [--keep] [--smtp-port=N] [--ui-port=N] [--yes] | stop | status | remove [--keep-data] [--yes] | list [--limit=N] | show ID | delete ID [--yes] | clear [--yes] | open [ID] | test [--to=ADDR] [--subject=TEXT] | env [--dry-run] [--json]
```

Changes the system: needs `--yes`. Without it you get the plan (exit 2); `--dry-run` shows it and exits 0.

```bash
bxos mail start --yes
bxos mail env
bxos mail test
bxos mail list
bxos mail start --keep --yes
```

> Runs Mailpit in a container (the engine bxos db engine chose). SMTP is 127.0.0.1:1025 and the web inbox is http://127.0.0.1:8025, both local only. Mail is thrown away when the catcher stops unless you start it with --keep. The Control Center has a Mail page that refreshes by itself.

### `bxos tui` {#bxos-tui}

Control Center: every BxOS screen in one terminal, or one page on its own.

```text
bxos tui [PAGE] [--sidebar|--no-sidebar] [--demo] [--icons=on|off] [--json]
bxos tui list [--json]
```

```bash
bxos tui
bxos tui databases
bxos tui apps
bxos tui list
bxos tui dashboard --json
bxos tui --demo
```

> It needs a terminal. `bxos tui` opens the Control Center with the sidebar; `bxos tui PAGE` opens that page alone with the sidebar collapsed, like an app of its own (an unknown page exits 2). The backslash key or Ctrl+b (or a click on the left strip or the breadcrumb) opens and closes the sidebar, Tab and Shift+Tab still change page, and Left opens a collapsed sidebar. --sidebar and --no-sidebar force it either way; below 90 columns it starts collapsed. Nothing is remembered. `tui list` prints the page ids and titles. Enter on a warning shows the plan of the fix before anything changes. --json prints a page's data without a terminal; --demo shows made-up data and runs nothing. Icons are Nerd Font glyphs: on when a Nerd Font is installed, or force them with --icons=on|off or BXOS_ICONS. `tui apps` is the Apps manager: Installed, Discover and Updates tabs, a search box that is always there, install and remove with a plan first (see the Apps guide).

### `bxos bxtimemachine` {#bxos-bxtimemachine}

The same as timemachine: BxTimeMachine, your backups through time.

```text
bxos bxtimemachine [--demo] [--local]
```

```bash
bxos bxtimemachine
```

### `bxos privacy` {#bxos-privacy}

What leaves this machine: which AI runs where, your keys, agent data, MCP servers, telemetry; and switches for local only and telemetry.

```text
bxos privacy [--json] | local-only [--off] [--yes] | telemetry off|on [AGENT...] [--yes] [--json]
```

Changes the system: needs `--yes`. Without it you get the plan (exit 2); `--dry-run` shows it and exits 0.

```bash
bxos privacy
bxos privacy local-only --yes
bxos privacy telemetry off --yes
```

## Develop

BoxLang, editors, databases, containers, virtual machines and AI agents.

### `bxos boxlang` {#bxos-boxlang}

BoxLang status, MatchBox home, logs and .env, modules (ForgeBox), the VS Code extension, links.

```text
bxos boxlang status | check | update [--yes] [--dry-run] | home [--open] | run FILE [ARGS...] | repl | use VERSION [--json]
bxos boxlang modules list|search TEXT|installed|outdated [--json] | install SLUG... | update [SLUG...] | remove SLUG... [--yes] [--dry-run]
bxos boxlang servers [list] | status NAME | add PATH [--name=NAME] | scan DIR [--depth=N] [--yes] | remove NAME | start|stop|restart NAME [--dry-run] | log NAME [--follow] | open NAME | folder NAME [--json]
bxos boxlang matchbox use VERSION | matchbox status | matchbox log-level LEVEL [--yes] | matchbox env list|set KEY VALUE|unset KEY [--yes] | vscode | links | welcome [--json]
```

```bash
bxos boxlang servers scan ~/code --yes
bxos boxlang servers start shop-api
bxos boxlang servers open shop-api
bxos boxlang check
bxos boxlang update --yes
bxos boxlang home --open
bxos boxlang run hello.bxs
bxos boxlang modules outdated --json
bxos boxlang modules remove bx-ftp --yes
bxos boxlang status
bxos boxlang modules list
bxos boxlang use 1.8.0
bxos boxlang matchbox status
bxos boxlang matchbox log-level debug --yes
bxos boxlang matchbox env set OPENAI_API_KEY sk-... --yes
```

> check compares the BoxLang you run (the jar next to `boxlang`) with downloads.ortussolutions.com version-latest.properties and runs `bx-module outdated`; it exits 10 when anything is behind, like `update check`. update uses bvm (`bvm install latest`, `bvm use latest`) when it is there, else the quick installer (`install-boxlang latest --non-interactive`). home is BOXLANG_HOME or ~/.boxlang. run and repl hand the terminal to the real `boxlang`. Module commands wrap bx-module; installed and outdated --json give rows. servers registers BoxLang MiniServer apps (miniserver.json) and CommandBox apps (server.json) in ~/.config/bxos/servers.json; a MiniServer runs detached with its log in ~/.local/state/bxos/servers, a CommandBox app through `box server start|stop|log directory=PATH`; running means its port is listening.

### `bxos editor` {#bxos-editor}

Neovim with LazyVim, the BoxLang plugin and themes that follow the BxOS theme.

```text
bxos editor lazyvim [--yes] | boxlang [--yes] | status | refresh [--force] [--yes] [--json]
```

Changes the system: needs `--yes`. Without it you get the plan (exit 2); `--dry-run` shows it and exits 0.

```bash
bxos editor lazyvim --yes
bxos editor status
```

### `bxos db` {#bxos-db}

Databases as containers (Podman or Docker): PostgreSQL, MySQL, Redis, MongoDB, Couchbase, vector stores.

```text
bxos db engines | list | start ENGINE [--name N] [--port P] [--password-file FILE | --ask-password] [--yes] [--dry-run] | stop|status|logs ENGINE [--name N] | remove ENGINE [--name N] [--keep-data] --yes | info ENGINE [--name N] [--show-password] | engine [podman|docker] | menu [--json]
```

Changes the system: needs `--yes`. Without it you get the plan (exit 2); `--dry-run` shows it and exits 0.

```bash
bxos db engines
bxos db start postgres --yes
bxos db info postgres
```

### `bxos containers` {#bxos-containers}

Containers on the configured engine (Podman or Docker): list, start, stop, restart, logs; Podman helpers: doctor, rootless socket, docker compatibility.

```text
bxos containers doctor | socket enable [--yes] | docker-compat [--yes] [--json]
bxos containers list [--json]
bxos containers start|stop|restart NAME [--json]
bxos containers logs NAME [--lines=N] [--json]
```

Changes the system: needs `--yes`. Without it you get the plan (exit 2); `--dry-run` shows it and exits 0.

```bash
bxos containers doctor
bxos containers list --json
bxos containers logs web --lines=100
```

### `bxos vm` {#bxos-vm}

Virtual machines in containers: Windows (dockur) and Linux desktops (webtop), with sizes and status; and BxOS as a VM guest (guest tools, shared folders).

```text
bxos vm list | status [NAME] | size [NAME] | info NAME [--show-password] | doctor | versions linux|windows | create windows [NAME] [--version=V] [--ram=8G] [--cpus=N] [--disk=64G] [--share=PATH|none] | create linux NAME [--tag=ubuntu-xfce] [--cpus=N] [--memory=4G] [--share=PATH|none] [--gpu=none|auto|intel|amd|nvidia] | start|stop|logs NAME | open NAME [--web] [--fullscreen] | remove NAME [--keep-data] [--yes] [--dry-run] [--json] | guest status|folders|session | guest setup [--yes] | guest mount NAME [--at=PATH] [--yes]
```

Changes the system: needs `--yes`. Without it you get the plan (exit 2); `--dry-run` shows it and exits 0.

```bash
bxos vm doctor
bxos vm create linux dev --tag=ubuntu-xfce --yes
bxos vm open dev
bxos vm guest status
```

### `bxos android` {#bxos-android}

Android apps on your desktop with Waydroid. Off until you set it up; Google Play by default.

```text
bxos android [--json] | setup [--vanilla] [--yes] | start | stop | apps | open [APP] | install FILE.apk [--yes] | register [--open] | remove [--data] [--yes] [--json]
```

Changes the system: needs `--yes`. Without it you get the plan (exit 2); `--dry-run` shows it and exits 0.

```bash
bxos android
bxos android setup --yes
bxos android apps
bxos android open Firefox
bxos android install ~/Downloads/app.apk --yes
```

### `bxos boxy` {#bxos-boxy}

Boxy's character and voice: name, colour, seasonal outfits, hold-to-talk with Voxtype, speech on this machine (English and Spanish) or from a server. All opt in.

```text
bxos boxy [--json] | look [--name=N] [--color=theme|#RRGGBB] [--outfit=auto|none|ID] [--holidays=LIST|none] [--birthday=MM-DD]
bxos boxy export [--dir=DIR] | state | listen start|stop|toggle | say TEXT | config
bxos boxy icon show|hide|toggle|status [--dry-run] [--yes] [--json]
bxos boxy voice [on|off|set] [--url=URL] [--model=M] [--voice=V] [--key=SECRET_NAME] [--format=wav|mp3|opus|flac] [--json]
bxos boxy voice local [--lang=auto|en|es] [--voice=NAME] [--accent=latam|castilian] [--speed=N] [--hear=auto|en|es] [--yes] | list [--lang=en|es] | test [--lang=en|es]
bxos boxy model [status] | local | cloud PROVIDER [--model=ID] [--url=URL] [--yes] [--dry-run] [--json]
bxos boxy settings AREA [get|set|restore] [--key=K --value=V] [--file=NAME] [--source=A] [--level=L] [--tail=N] [--yes] [--dry-run] [--json]
```

Changes the system: needs `--yes`. Without it you get the plan (exit 2); `--dry-run` shows it and exits 0.

```bash
bxos boxy
bxos boxy look --name=Pixel --color=#ff8800 --outfit=auto --holidays=christmas,halloween
bxos boxy voice set --url=https://api.openai.com/v1/audio/speech --model=tts-1 --voice=alloy --key=OPENAI_API_KEY
bxos boxy voice local --lang=auto --accent=latam --hear=auto --yes
bxos boxy voice test --lang=es
bxos boxy listen toggle
bxos boxy model cloud openrouter --yes
bxos boxy settings model get --json
bxos boxy settings model set --key=params.temperature --value=0.3 --yes --json
```

### `bxos ai` {#bxos-ai}

AI: local models on llama.cpp (hardware, engine, models, the server with OpenAI and Anthropic APIs), BoxLang agents (bx-agents), coding agents, tmux sessions, the pull-down AI shell.

```text
bxos ai session start [ID] [--name=N] [--dir=PATH] [--dry-run]
bxos ai session list
bxos ai session attach NAME
bxos ai session stop NAME --yes [--json]
bxos ai status [--json]
bxos ai hardware [--json]
bxos ai setup [--models=ID,ID|--picks=all] [--tune] [--yes] [--dry-run]
bxos ai engine [status|install|update] [--source=official|aur] [--yes] [--dry-run]
bxos ai models [list] [--json]
bxos ai models recommend [--all] [--json]
bxos ai models pull ID|hf:OWNER/REPO[/FILE]... [--no-test] [--background] [--yes]
bxos ai models use ID
bxos ai models test [ID]
bxos ai models tune [ID] [--yes]
bxos ai models remove ID [--yes] [--dry-run]
bxos ai serve [status|start|stop|restart] [--listen=127.0.0.1|0.0.0.0] [--port=N] [--yes] [--json]
bxos ai discover [QUERY] [--fits] [--tools] [--vision] [--embeddings] [--limit=N] [--json]
bxos ai downloads [clear | cancel ID] [--json]
bxos ai bench [ID] [--json]
bxos ai link [opencode|crush [--off] [--default] [--yes] [--dry-run]] [--json]
bxos ai text summarize|rewrite|fix|explain|translate|reply|menu|source [--lang=L] [--from=selection|clipboard] [--text=T] [--to=clipboard|notify|stdout] [--json]
bxos ai ask TEXT [--model=ID] [--json]
bxos ai agents [list] [--json]
bxos ai agents install|update [--snapshot|--stable] [--yes] [--dry-run]
bxos ai agents new NAME [bxAgents new flags]
bxos ai agents NAME VERB [bxAgents flags]
bxos ai agents start|stop|status NAME [--json]
bxos ai agents restart [NAME] [--json]
bxos ai agents open [NAME]
bxos ai agents chat [NAME] [--window]
bxos ai agents ask TEXT [--agent=NAME] [--thread=ID] [--json]
bxos ai agents approve|reject THREAD [--agent=NAME] [--session] [--json]
bxos ai agents setup [--no-start] [--yes] [--dry-run]
bxos ai agents skills [NAME] [show|approve|remove SKILL] [--all] [--yes] [--json]
bxos ai agents default [NAME]
bxos ai agents dir [PATH]
bxos ai agents add PATH
bxos ai agents forget NAME [--yes]
bxos ai agents profile [--off]
bxos ai list
bxos ai default [ID] [--yes]
bxos ai launch [ID] [--dry-run]
bxos ai running [--json]
bxos ai panel [--json]
bxos ai panel list [--json]
bxos ai panel add ID... [--yes]
bxos ai panel remove ID... [--yes]
bxos ai panel reset [--yes]
bxos ai shell [toggle|status] [--backend=hyprland|yakuake] [--dry-run] [--json]
```

Changes the system: needs `--yes`. Without it you get the plan (exit 2); `--dry-run` shows it and exits 0.

```bash
bxos ai setup --yes
bxos ai models recommend
bxos ai models pull gemma-4-e4b --yes
bxos ai discover qwen --fits
bxos ai agents install --yes
bxos ai agents Boxy chat
bxos ai agents setup --yes
bxos ai serve status
bxos ai list
bxos ai session start --name=work
```

### `bxos mcp` {#bxos-mcp}

BxOS's own tools for any coding agent or editor, as an MCP server (Boxy's tools, read-only unless --write).

```text
bxos mcp [--json] | tools | serve [--write] | link [AGENT...] [--write] [--yes] | unlink [AGENT...] [--yes] [--json]
```

Changes the system: needs `--yes`. Without it you get the plan (exit 2); `--dry-run` shows it and exits 0.

```bash
bxos mcp
bxos mcp link --yes
bxos mcp link pi-agent claude-code --write --yes
bxos mcp tools
```

### `bxos skills` {#bxos-skills}

Agent skills for BoxLang and BxOS: install, update, remove.

```text
bxos skills list [--tag=T] | search TEXT | show OWNER/REPO/SLUG | install [bxos|boxlang|matchbox|OWNER/REPO/SLUG]... [--yes] | installed | update [--yes] | remove NAME [--yes] | status | link [--json]
```

Changes the system: needs `--yes`. Without it you get the plan (exit 2); `--dry-run` shows it and exits 0.

```bash
bxos skills install --yes
bxos skills list
bxos skills status
```

## Everyday tools

Screenshots, clipboard, windows, dictation and hardware helpers.

### `bxos screenshot` {#bxos-screenshot}

Screenshots: screen, region, window, OCR text, QR codes, a color picker, or a menu.

```text
bxos screenshot screen|region|window [--edit] | ocr | qr | color | menu [--dry-run] [--json]
bxos screenshot settings [--copy=on|off] [--save=on|off] [--edit[=on|off]] [--card=on|off] [--dir=PATH] [--json]
```

```bash
bxos screenshot region
bxos screenshot screen --edit
bxos screenshot ocr
bxos screenshot color
bxos screenshot settings
bxos screenshot settings --copy=on --save=off
```

### `bxos qr` {#bxos-qr}

Make a QR code from text (printed in the terminal, or saved with --out).

```text
bxos qr TEXT [--out=FILE.png] [--json]
```

```bash
bxos qr https://boxlang.io
bxos qr 'wifi text' --out=wifi.png
```

### `bxos share` {#bxos-share}

Send files, a folder or the clipboard to a phone or computer nearby with LocalSend, or open it to receive.

```text
bxos share file [PATH...] | folder [PATH] | clipboard [--to=DEVICE] [--dry-run] [--json]
bxos share receive [--dry-run] [--json]
```

```bash
bxos share file report.pdf
bxos share folder ~/Photos/trip --to="Pixel 9"
bxos share clipboard
bxos share receive
```

> Sending uses LocalSend's command line, localsend-cli (LocalSend 1.18 and later): without --to it lists the devices it finds and you pick one, on your terminal (the menu opens one). Without a path a file chooser asks (kdialog when installed, else zenity). clipboard sends what you copied as a text file. receive opens the LocalSend app. Exit 4 when localsend-cli or LocalSend is missing.

### `bxos record` {#bxos-record}

Recording: screen, voice memos and camera videos (start, stop, list, play, rename, delete).

```text
bxos record [toggle|start|stop|status] [--region] [--audio=desktop|mic] [--webcam[=bottom-right|bottom-left|top-right|top-left]] [--webcam-size=small|medium|large] [--dry-run] [--json]
bxos record start audio|screen|camera [--audio=mic] [--dry-run] [--json]
bxos record list [--json]
bxos record play ID | rename ID NAME [--json]
bxos record delete ID [--yes] [--json]
```

```bash
bxos record toggle
bxos record start --region
bxos record toggle --audio=desktop
bxos record toggle --webcam
bxos record start --webcam=top-left --webcam-size=small --audio=mic
```

> --audio=desktop adds what the speakers play, --audio=mic the default microphone (both through pactl). Desktop and microphone together are not offered: wf-recorder takes one audio source. Exit 2 for another audio value. --webcam puts your webcam in a corner while it records (bottom-right unless you name another), so it is in the video; it ends with the recording. Hyprland pins it (the BxOS module's rules). start audio records a voice memo (pw-record, a .wav); start camera records the webcam with ffmpeg (an .mp4, add --audio=mic for sound); both need nothing else running. list gives every bxos recording as { id, name, kind (audio, screen, camera), seconds, size, at, file }, newest first; rename only sets a display name, the file keeps its name; delete needs --yes.

### `bxos media` {#bxos-media}

What is playing and its controls: play, pause, next, seek, volume, mute.

```text
bxos media [status|play-pause|play|pause|next|previous|players] [--player=NAME] [--json]
bxos media seek SECONDS|+N|back N|forward N [--player=NAME]
bxos media volume [0-100|+N|up [N]|down [N]] [--player=NAME] [--json]
bxos media mute [on|off|toggle] [--player=NAME] [--json]
```

```bash
bxos media
bxos media play-pause
bxos media seek +10
bxos media seek back 10
bxos media volume 40
bxos media volume down 10
bxos media mute
bxos media status --json
```

> Works with any MPRIS player (Spotify, Firefox, mpv, ...) through playerctl. status is the default: state (playing, paused, stopped or none), title, artist, album, cover art file (from the player, a download, a cover next to the track or the picture inside it), the app icon file, position and length in seconds, volume, muted. No player running is not an error for status (state none). volume and mute use the player's own volume; a player without one is controlled through the default output (wpctl), and volumeTarget in the JSON says which. A muted player is set to 0 and its old level is restored on unmute. The command line reads -N as an option, so decreases are words: seek back N, volume down N. The media panel and the bar widget (Super+Ctrl+M) use this command. Exit 4 when playerctl is missing or a control action finds no player, 2 for a bad value, 6 when the player refuses.

### `bxos browser` {#bxos-browser}

Your default browser in a private window.

```text
bxos browser private [URL] [--dry-run] [--json]
```

```bash
bxos browser private
bxos browser private https://example.com --dry-run
```

> Reads the default web browser (set by `default browser` or the wizard) and starts it with its private flag: Firefox --private-window, Chromium, Brave and Chrome --incognito, Edge --inprivate. Another browser exits 4.

### `bxos files` {#bxos-files}

Your default file manager in the folder of the focused window.

```text
bxos files here [DIR] [--dry-run] [--json]
```

```bash
bxos files here
bxos files here ~/Documents
```

> Without DIR it uses the working directory of the focused window's newest child process (Hyprland), else your home folder, and opens it with xdg-open, so `default filemanager` decides which file manager.

### `bxos webcam` {#bxos-webcam}

A small live webcam preview, on or off with one key.

```text
bxos webcam toggle|status [--dry-run] [--json]
```

```bash
bxos webcam toggle
bxos webcam status
```

> mpv on /dev/video0 in a window of class bxos-webcam, which the Hyprland module floats and sizes. Exit 4 without mpv or a webcam.

### `bxos clipboard` {#bxos-clipboard}

Clipboard history (cliphist): pick, list, show, copy, pin, delete, save, clear, status.

```text
bxos clipboard pick | status [--json]
bxos clipboard list [QUERY] [--limit=N] [--json]
bxos clipboard show ID | copy ID [--json]
bxos clipboard pin ID [on or off] [--json]
bxos clipboard delete ID [--yes] [--json]
bxos clipboard save ID [FILE] [--json]
bxos clipboard clear [--yes]
```

```bash
bxos clipboard pick
bxos clipboard list token --json
bxos clipboard copy 42
```

> list gives the history, pinned first then newest, as rows { id, kind (text, link, code, image), preview, chars, size, pinned, thumb } (an image has a cached file in thumb). show prints one entry in full (text up to 4000 characters). copy puts an entry back on the clipboard. pin keeps an entry at the top, delete removes one entry (needs --yes), save writes one to a file (the Downloads folder when you give none). The launcher and clipboard panels use these.

### `bxos emoji` {#bxos-emoji}

The emoji picker: rofimoji on its own, or the panel data (list, recent, copy).

```text
bxos emoji
bxos emoji list [QUERY] [--category=C] [--limit=N] [--json]
bxos emoji recent [--limit=N] [--json]
bxos emoji copy EMOJI [--json]
```

```bash
bxos emoji
bxos emoji list happy --limit=20
bxos emoji list --category=food
bxos emoji copy 🎉
```

> With no word it opens the rofimoji picker. list searches names and keywords of about 1,870 emoji (gemoji data, MIT) and gives rows { emoji, name, category, keywords } plus the category names. copy puts the emoji on the clipboard with wl-copy and remembers it for recent. The emoji panel (Super+Ctrl+E) uses these three.

### `bxos forcequit` {#bxos-forcequit}

The Force Quit window (open apps, quit one), the app list, and the click to kill.

```text
bxos forcequit
bxos forcequit list [--json]
bxos forcequit quit APP|pid:N [--yes] [--dry-run]
bxos forcequit --pick
```

Changes the system: needs `--yes`. Without it you get the plan (exit 2); `--dry-run` shows it and exits 0.

```bash
bxos forcequit
bxos forcequit list
bxos forcequit quit slack --yes
bxos forcequit --pick
```

> `forcequit` opens the Force Quit window (Super+Alt+Escape, the Noctalia panel `bxos/forcequit`): the open apps, one per window class, with their memory, and Force Quit for the selected one. It asks the app to close (SIGTERM) and kills it (SIGKILL) if it is still there after 3 seconds. An app with a process in uninterruptible sleep, stopped or defunct shows as stuck: Hyprland does not tell the window ping, so a window that does not answer is not detected from the compositor. The list needs the BxOS shell; for a window that is not in the list, `--pick` turns the pointer into a crosshair and you click the window (Hyprland `hyprctl kill`). `quit` without `--yes` shows the plan.

### `bxos window` {#bxos-window}

Minimize, restore and snap windows, and the quake console.

```text
bxos window status|minimize|restore [ADDRESS]|quake [--json]
bxos window quake send [--json]
bxos window snap left|right|top|bottom|tl|tr|bl|br|max [--json]
bxos window close-all | tiled-fullscreen [--json]
```

```bash
bxos window status
bxos window minimize
bxos window restore
bxos window quake
bxos window quake send
bxos window snap left
bxos window tiled-fullscreen
```

> status lists the windows in special:minimized for the minimized drawer and bar badge. quake shows or hides the special workspace qconsole (the default terminal starts there the first time); quake send moves the focused window onto it. snap left|right|top|bottom floats the focused window onto that half of its monitor; tl|tr|bl|br onto a quarter (a corner); max fills the usable area. Hyprland only. close-all asks every window to close (apps with unsaved work still ask), then goes to workspace 1; tiled-fullscreen makes the app full screen inside its tile (again to undo).

### `bxos overview` {#bxos-overview}

The workspace and window overview.

```text
bxos overview [setup]
```

```bash
bxos overview
```

### `bxos quicklook` {#bxos-quicklook}

Open a file in the app for its type: images in Gwenview, PDFs in Okular, video and audio in mpv.

```text
bxos quicklook [PATH] [--dry-run] [--json]
```

```bash
bxos quicklook photo.jpg
bxos quicklook movie.mkv --dry-run
```

### `bxos dictation` {#bxos-dictation}

Dictation with Superwhisper or Voxtype: setup and toggle.

```text
bxos dictation setup [superwhisper|voxtype] [--yes] | status | key [ENGINE] | toggle [--dry-run] [--json]
```

```bash
bxos dictation setup voxtype --yes
bxos dictation status
bxos dictation toggle
```

### `bxos announce` {#bxos-announce}

Tell the island pill that something happened (a screenshot, a recording, a script finishing).

```text
bxos announce send TEXT [--kind=KIND] [--glyph=NAME] [--page=PAGE] [--seconds=N] [--open=PATH] [--run=COMMAND] [--dry-run] [--json]
bxos announce pull [--since=ID] [--json]
bxos announce kinds | clear [--json]
```

Changes the system: needs `--yes`. Without it you get the plan (exit 2); `--dry-run` shows it and exits 0.

```bash
bxos announce send "Backup done" --kind=custom --seconds=8
bxos announce pull --since=12 --json
bxos announce kinds
```

### `bxos events` {#bxos-events}

The event bus of the running system: what the OS reports, kept in memory and handed to your hooks.

```text
bxos events [status] [--json]
bxos events tail [--kind=K] [--since=ID] [--count=N] [--wait=SECONDS] [--json]
bxos events pull [--since=ID] [--kind=K] [--json]
bxos events last KIND [--json]
bxos events emit KIND [TEXT] [--data=JSON] [--json]
bxos events hook add KIND COMMAND [--yes] [--dry-run] | hook list | hook remove ID [--json]
bxos events source list | enable NAME | disable NAME | reload [--json]
```

Changes the system: needs `--yes`. Without it you get the plan (exit 2); `--dry-run` shows it and exits 0.

```bash
bxos events
bxos events tail --kind=usb.*
bxos events last window.open --json
bxos events hook add usb.added 'notify-send Drive' --yes
bxos events source disable dbus
```

> The bus runs inside the BoxLang scheduler service (bxos scheduler install --yes), so there is no extra service. It listens to Hyprland (window, workspace, monitor), udev (usb, disk, power, battery, display), files (new files in Downloads, Pictures, Videos) and D-Bus (sleep, wake, network), and every announcement. Events are kept in memory only: the newest of each kind and the last 200. A hook runs COMMAND as you with the event JSON on stdin and in $BXOS_EVENT; adding one is a plan until --yes. The socket is $XDG_RUNTIME_DIR/bxos/events.sock (mode 0600).

### `bxos timer` {#bxos-timer}

A countdown, a Pomodoro cycle or a stopwatch for the island and the keyboard.

```text
bxos timer start [DURATION] [--label=TEXT] [--dry-run] [--json]
bxos timer pomodoro [--work=D] [--rest=D] [--label=TEXT] [--dry-run] [--json]
bxos timer stopwatch [--label=TEXT] [--json]
bxos timer pause | resume | lap | stop | status [--json]
```

Changes the system: needs `--yes`. Without it you get the plan (exit 2); `--dry-run` shows it and exits 0.

```bash
bxos timer start 25m --label=Tea
bxos timer pomodoro --work=50m --rest=10m
bxos timer status --json
```

> One timer at a time; starting another replaces it. The state is one file with the start time, so nothing runs in the background. DURATION is 25m, 1h30m, 90s, 1:30 (minutes and seconds) or a bare number of minutes. A countdown that ends sends one notice the next time something asks for the status (the island does).

### `bxos admin` {#bxos-admin}

The one door for administrator actions: whether a password is needed, and running a bxos command with the password a screen collected.

```text
bxos admin [status] [--json]
bxos admin run [--password-file=FILE] --do=COMMAND [--json]
bxos admin check --password-file=FILE [--json]
```

Changes the system: needs `--yes`. Without it you get the plan (exit 2); `--dry-run` shows it and exits 0.

```bash
bxos admin status --json
bxos admin run --password-file=$XDG_RUNTIME_DIR/pw --do="power charge-limit 80 --yes"
```

> `admin run` runs `bxos COMMAND` (never `admin` itself, never another program). The password is read from the first line of the file, checked with sudo, passed to the command's own sudo calls through a helper that is deleted when it ends, and the file is deleted at once. Without --password-file it runs the command directly and exits 4 when sudo would ask for a password. Exit 4 for a wrong password. `admin check` only checks the password (and deletes the file), so a screen can ask once and say at once when it is wrong.

### `bxos network` {#bxos-network}

Wi-Fi, Ethernet, hotspot and speed through NetworkManager, for the Network panel and the bar buttons.

```text
bxos network [status] [--json]
bxos network list [--rescan] [--json]
bxos network speed [--json]
bxos network join SSID [--password-file=FILE] [--hidden] [--yes] [--dry-run] [--json]
bxos network forget SSID [--yes] [--dry-run] [--json]
bxos network disconnect SSID|ethernet [--yes] [--dry-run] [--json]
bxos network auto SSID on|off [--yes] [--dry-run] [--json]
bxos network metered SSID on|off [--yes] [--dry-run] [--json]
bxos network radio on|off [--yes] [--dry-run] [--json]
bxos network hotspot on|off|status|clients|qr [--ssid=NAME] [--password-file=FILE] [--yes] [--dry-run] [--json]
```

Changes the system: needs `--yes`. Without it you get the plan (exit 2); `--dry-run` shows it and exits 0.

```bash
bxos network status --json
bxos network list --rescan
bxos network join Home-5G --password-file=~/.secrets/wifi --yes
```

> Read commands change nothing. join, forget, auto, metered, radio and hotspot on or off show their plan and need --yes. Status carries the band, address, gateway, DNS, the VPN in use, whether a sign-in page is waiting (captive), the Ethernet link and the hotspot. speed shows the last result of `bxos system speedtest network`.

### `bxos airplane` {#bxos-airplane}

Airplane mode: block or unblock every radio (Wi-Fi, Bluetooth, mobile).

```text
bxos airplane [status|on|off|toggle] [--yes] [--dry-run] [--json]
```

Changes the system: needs `--yes`. Without it you get the plan (exit 2); `--dry-run` shows it and exits 0.

```bash
bxos airplane status
bxos airplane toggle --yes
```

> Uses rfkill. A radio blocked by a hardware switch stays blocked after off; status says how many.

### `bxos usb` {#bxos-usb}

Removable drives: what is plugged in, and eject one safely.

```text
bxos usb [status|eject DEVICE] [--yes] [--dry-run] [--json]
```

Changes the system: needs `--yes`. Without it you get the plan (exit 2); `--dry-run` shows it and exits 0.

```bash
bxos usb status
bxos usb eject sdb --yes
```

> Eject unmounts every partition and powers the drive off (udisksctl).

### `bxos downloads` {#bxos-downloads}

What is downloading and what just finished in your Downloads folder.

```text
bxos downloads [status] [--dir=DIR] [--json]
```

```bash
bxos downloads status --json
```

> Looks at file names, sizes and times only: .part, .crdownload, .download, .aria2 and .tmp files are downloads in progress.

### `bxos cache` {#bxos-cache}

The cache of slow lists (apps, themes, keyboard layouts) that panels ask for.

```text
bxos cache [status] [--json]
bxos cache get NAME [--refresh] [--json]
bxos cache warm [NAME...] [--json]
bxos cache clear [NAME...] [--json]
bxos cache invalidate NAME [--json]
bxos cache verify [--json]
bxos cache paths [--json]
```

```bash
bxos cache status
bxos cache get apps
bxos cache warm
bxos cache paths --json
```

> A cache keeps what a BxOS command printed, with a fingerprint of the files it comes from, so installing an app, choosing keyboard layouts or adding a theme makes the next read rebuild it. The event bus (`cache` source) watches the source folders and runs `cache warm` two seconds after a change. `get` prints the data exactly as the building command does. Wallpapers and downloaded images are not part of it and clear never touches them. Files are in ~/.cache/bxos/store.

### `bxos strata` {#bxos-strata}

Strata, the file manager: its integrations.

```text
bxos strata integrations [--dry-run] [--json]
```

```bash
bxos strata integrations --dry-run
```

### `bxos gpu` {#bxos-gpu}

GPU check: driver, rendering, NVIDIA specifics; the mode of a laptop with two GPUs.

```text
bxos gpu doctor [--json]
bxos gpu mode [status] [--json]
bxos gpu mode hybrid|integrated [--yes] [--dry-run] [--json]
```

```bash
bxos gpu doctor
bxos gpu mode
bxos gpu mode integrated --yes
```

> mode needs two GPUs (counted in /sys/bus/pci/devices) and supergfxctl (supergfxd); a switch is `supergfxctl -m Hybrid|Integrated`, then log out or reboot.

### `bxos input` {#bxos-input}

Input devices (Apple Magic Mouse and Trackpad, Logitech), keyboard layouts, and the system language and formats.

```text
bxos input status [--json]
bxos input offer [--for=detect|apple|logitech|both|none] [--yes] [--dry-run] [--json]
bxos input apple [--scroll-speed=0..63] [--yes] [--dry-run] [--json]
bxos input logitech [--json]
bxos input undo [--yes] [--dry-run] [--json]
bxos input doctor | gestures [--yes] [--dry-run] [--json]
bxos input touchpad|touchscreen [on|off|toggle|status] [--json]
bxos input natural-scroll [on|off|status] [--dry-run] [--json]
bxos input layouts [ID,ID...|status] [--dry-run] [--json]
bxos input layouts menu
bxos input language [status | list | ID] [--yes] [--dry-run] [--json]
bxos input locale [status | list | ID | auto] [--yes] [--dry-run] [--json]
```

Changes the system: needs `--yes`. Without it you get the plan (exit 2); `--dry-run` shows it and exits 0.

```bash
bxos input status
bxos input offer --dry-run
bxos input apple --scroll-speed=48 --yes
bxos input logitech
bxos input touchpad off
bxos input layouts menu
bxos input language list
bxos input language es_ES --yes
bxos input locale en_GB --yes
bxos input locale auto --yes
```

> touchpad and touchscreen switch the device off and on in a Hyprland session (hyprctl eval hl.device); a login turns it back on. The layouts menu selects any layout or variant listed by the system XKB rules. `language` sets the system language (LANG: menus, messages) and `locale` sets the formats (dates, numbers, currency, paper size, units) apart from it; `locale auto` makes the formats follow the language. Both come from the locales glibc ships (/usr/share/i18n/SUPPORTED), enable and generate the one you pick, set it with localectl, need your admin password and apply at your next login. A plan prints the commands first.

### `bxos audio` {#bxos-audio}

Sound: outputs, inputs, volumes, per-app mixing, the equalizer and the quality settings.

```text
bxos audio status [--json]
bxos audio devices|apps [--json]
bxos audio default sink|source NAME [--yes] [--dry-run] [--json]
bxos audio volume [sink|source] PERCENT [--yes] [--dry-run] [--json]
bxos audio mute [sink|source] [on|off|toggle] [--yes] [--dry-run] [--json]
bxos audio app ID volume PERCENT [--yes] [--dry-run] [--json]
bxos audio app ID mute [on|off|toggle] [--yes] [--dry-run] [--json]
bxos audio app ID route SINK [--yes] [--dry-run] [--json]
bxos audio eq [status]|on|off|preset NAME [--yes] [--dry-run] [--json]
bxos audio eq band N DB|preamp DB [--value=DB] [--yes] [--dry-run] [--json]
bxos audio advanced [get] [--json]
bxos audio advanced set boost|echo|mono|noise|normalize on|off [--yes] [--dry-run] [--json]
bxos audio advanced set balance N|rate HZ|latency low|balanced|smooth [--value=N] [--yes] [--dry-run] [--json]
```

Changes the system: needs `--yes`. Without it you get the plan (exit 2); `--dry-run` shows it and exits 0.

```bash
bxos audio status
bxos audio devices --json
bxos audio default sink alsa_output.pci-0000_00_1f.3.analog-stereo --yes
bxos audio mute toggle --yes
bxos audio eq preset bass --yes
```

> Read commands change nothing, through `pactl`. Every change shows its plan and needs --yes. PERCENT is 0 to 150. The equalizer and the quality settings are saved in ~/.config/bxos/audio.json and written as PipeWire drop-ins in ~/.config/pipewire/pipewire.conf.d (bxos-eq.conf, bxos-quality.conf, bxos-echo.conf); applying one restarts PipeWire. Presets: flat, bass, vocal, treble, movie. The Volume panel and the bar volume button use these. Exit 4 when `pactl` is missing or no sound server answers.

### `bxos bluetooth` {#bxos-bluetooth}

Bluetooth status (the service, the adapter and the paired devices) and the resume fix for mice that stop responding after suspend.

```text
bxos bluetooth status [--json]
bxos bluetooth list [--json]
bxos bluetooth connect|disconnect|forget|pair|trust|untrust ADDRESS [--yes] [--dry-run] [--json]
bxos bluetooth rename ADDRESS NAME [--yes] [--dry-run] [--json]
bxos bluetooth power|scan on|off [--yes] [--dry-run] [--json]
bxos bluetooth resume-fix [on|off|status] [--yes] [--dry-run] [--json]
```

Changes the system: needs `--yes`. Without it you get the plan (exit 2); `--dry-run` shows it and exits 0.

```bash
bxos bluetooth status
bxos bluetooth status --json
bxos bluetooth resume-fix
bxos bluetooth resume-fix on --yes
```

> status and list read only, through `bluetoothctl` and `systemctl`; list adds each device's kind, trust and battery. The changes (connect, disconnect, forget, pair, trust, rename, power, scan) show their plan and need --yes; rename sets the device alias through busctl. The Bluetooth panel and the bar button use these. Exit 4 when `bluetoothctl` is missing.

### `bxos wifi` {#bxos-wifi}

Wi-Fi status: the radio, the Wi-Fi devices and the network you are on; a QR code to join it.

```text
bxos wifi status [--json]
bxos wifi qr [--out=FILE.png] [--json]
```

```bash
bxos wifi status
bxos wifi status --json
bxos wifi qr
bxos wifi qr --out=wifi.png
```

> Read only, through `nmcli` (NetworkManager). Joining a network is in the bar panel (Super+Ctrl+N). Exit 4 when `nmcli` is missing. qr draws the network you are on as a QR code a phone camera reads to join (qrencode); the password is in the code only, never printed.

### `bxos airplay` {#bxos-airplay}

AirPlay receiver: on, off, status.

```text
bxos airplay on|off|status [--json]
```

```bash
bxos airplay on
```

### `bxos plugins` {#bxos-plugins}

Extensions written in BoxLang: widgets, panels and answers to system events.

```text
bxos plugins list | show NAME | add ADDRESS[@VERSION] [--yes] | review NAME | checks [--ai=on|off] [--profile=NAME] [--updates=on|off] [--yes] | enable NAME [--force] [--yes] | disable NAME [--yes] | pause [--yes] | resume [--yes] | update [NAME[@VERSION]] [--check] [--yes] | versions NAME [VERSION] | keep NAME [--off] [--yes] | back NAME [--force] [--yes] | remove NAME [--settings] [--yes] | settings NAME [KEY] [VALUE] [--value=TEXT] [--reset] | log NAME [--lines=N] | run NAME [COMMAND] [WORDS] | new NAME [--folder=FOLDER] [--yes] | develop FOLDER [--wait=SECONDS] [--yes] | validate FOLDER | test FOLDER [--json]
```

```bash
bxos plugins
bxos plugins add owner/bxos-weather --yes
bxos plugins enable weather --yes
```
