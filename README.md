<p align="center"><img src="website/docs/brand/bxos-banner.png" alt="BxOS, the AI-first developer OS." width="720"></p>

# BxOS

BxOS brings an opinionated, beautiful and efficient desktop to Linux, built for developers.

BxOS turns a fresh Linux install into a polished developer OS: a themed desktop, the languages and tools you use, and one terminal screen to manage it all.

**Supported: CachyOS, Arch Linux, openSUSE Tumbleweed and Slowroll, Ubuntu 26.04 LTS and Debian 13.** See [Distributions](website/docs/start/distributions.md) for what each one offers.

> **The AI-First Developer OS**

One command installs the toolchains, the desktop and your apps, then a setup wizard configures the rest. The desktop is BxOS's own shell, built on Hyprland and Noctalia.

BxOS is a [BoxLang](https://boxlang.io) program compiled to a native executable with [MatchBox](https://github.com/ortus-boxlang/matchbox).

Docs: <https://bxos.ai/docs/> (the site is built with bxSites from `website/`; the manual is `website/docs/`).

## Install

```bash
curl -fsSL https://downloads.ortussolutions.com/ortussolutions/bxos/install.sh | bash
```

It shows the plan, asks once, installs, puts `bxos` on your `PATH`, and starts the wizard. Until the first stable release it installs the snapshot channel (checked by SHA-256); stable releases are signed (Ed25519) and checked before anything is installed.

Unattended, with saved answers:

```bash
curl -fsSL https://downloads.ortussolutions.com/ortussolutions/bxos/install.sh | bash -s -- --yes --answers answers.json
```

The installer uses the snapshot channel until the first stable release is tagged (then `--channel stable` is the signed one). `bxos update` follows the channel you installed from. Update later with `bxos update apply --yes`.

Testing a branch (unsigned, for developers: it builds whatever that branch holds; it needs `--yes` or the typed word `unsigned`):

```bash
curl -fsSL https://downloads.ortussolutions.com/ortussolutions/bxos/install.sh | bash -s -- --source github:ortus-boxlang/BxOS@development --yes
```

The installer installs MatchBox with `mvm`: the stable release by default, the snapshot build with `--snapshot`, or a branch built here with `--matchbox-branch REF` (the prebuilt BxOS only needs MatchBox as a toolchain; compiling BxOS needs the `develop` branch for now):

```bash
curl -fsSL https://downloads.ortussolutions.com/ortussolutions/bxos/install.sh | bash -s -- --snapshot
curl -fsSL https://downloads.ortussolutions.com/ortussolutions/bxos/install.sh | bash -s -- --matchbox-branch develop
```

Details: [getting started](website/docs/start/install.md).

## What you get

| Area | What |
|---|---|
| Toolchains | Java 21, bvm, mvm, BoxLang, MatchBox, Rust. Optional: PHP, Python, Go, JavaScript runtimes |
| Desktop | The BxOS shell (Hyprland and Noctalia), one shortcut table in two styles (Traditional, classic Super-key tiling keys, or Mac, Cmd-style keys with the Alt and Win swap on a PC keyboard), xremap for the Cmd remaps, key cheat sheet |
| Control center | `bxos menu` (`Super+Space`): every command as one searchable menu on your launcher (Rofi, Walker, Wofi, Fuzzel, Vicinae), with Shortcuts and Hardware sections; `bxos menu open ROUTE` opens one section |
| Appearance and hardware | Bar, dock, windows, fonts, backgrounds, monitors, laptop power, time zone and DNS, each one command (`appearance`, `display`, `power`, `time`, `dns`) |
| Backups | BxOS setup snapshots, system snapshots (snapper), encrypted file backups (restic) to a NAS, a disk or the cloud, and **BxTimeMachine**, one screen for all of them (`bxos timemachine`) |
| NAS | Synology or any SMB or NFS share: discover, mount, automatic mounts, mirror (`bxos nas`) |
| Themes | 15 color themes in the `colors.toml` format (10 community themes, 5 of ours); follows into terminals, btop, window borders and Neovim |
| Shell and editor | zsh, fish or bash with Starship (shows the BoxLang version), Ghostty and other terminals, Neovim with LazyVim and BoxLang syntax |
| Apps | A curated catalog of about 290 apps by category, chosen in the wizard |
| Databases | PostgreSQL, MySQL, Redis, MongoDB, vector databases and more as local containers (`bxos db`) |
| Virtual machines | Windows and Linux desktops in containers, any number of each (`bxos vm`) |
| Boxy's look and voice | A name, a colour, seasonal outfits and hold-to-talk for the desktop assistant, speech off until you turn it on (`bxos boxy`) |
| Android apps | Android apps in their own windows with Waydroid, Google Play by default, only when you turn it on (`bxos android`) |
| AI | Every major coding agent (Pi, Claude Code, Codex, Gemini CLI, OpenCode, Kilo Code, Copilot, Cursor, Amp, Crush, Goose, Kiro, Qwen Code, Grok Build), local models on llama.cpp picked for your hardware (`bxos ai setup`), your own BoxLang agents with bx-agents (`bxos ai agents`) and Boxy, a desktop assistant that asks before it changes anything (`bxos ai agents setup`, `Super+Period`), BxOS's tools in any agent or editor over MCP (`bxos mcp link`), what leaves your machine with switches for a local model and telemetry (`bxos privacy`), AI on the selected text (`Super+Alt+E`), API keys in your keyring (`bxos secrets`), and agent skills (`bxos skills`) |
| Safety | Every change is a plan until `--yes`; config files go through a backup and journal service and your own edits are never overwritten |

## Everyday commands

```bash
bxos init                    # the wizard
bxos menu                    # the control center
bxos keys search screenshot  # find a shortcut by words or keys
bxos record toggle --audio=desktop   # a screen recording with desktop audio
bxos browser private         # your default browser in a private window
bxos status                  # what is set up on this machine
bxos theme set tokyo-night   # change the look
bxos appearance bar position bottom
bxos display scale DP-2 1.5
bxos time sync --yes         # after you travel
bxos timemachine             # every backup on one timeline
bxos tui                     # the Control Center: dashboard and pages
bxos tui apps                # find, install and remove software, Windows easy
bxos tui databases           # one page on its own, like an app (bxos tui list shows them all)
bxos launchers on --yes      # optional: an application-menu entry per page
bxos mail start --yes        # a local inbox for your app's mail
bxos help                    # every command, or: bxos help appearance (also bxos --help, bxos -h)
bxos vm create linux dev     # a Linux desktop in a container
bxos db start postgres --yes
bxos skills install --yes    # BxOS, BoxLang and MatchBox skills for your agents
bxos update check
```

The full list (114 commands) is in the [command reference](https://bxos.ai/docs/reference/commands/). Every command supports `--json`, and mutating commands support `--dry-run`. A command that only touches your own settings or starts a program (themes, the bar, `window quake`, `webcam toggle`) acts at once and needs no `--yes`.

## Exit codes

`0` ok, `1` a check came out negative, `2` a plan was shown (no `--yes`) or bad usage (an unknown command or flag too), `3` timeout or not available, `4` a precondition failed (a tool is missing, an unknown name), `5` the official (pacman) phase failed, `6` the AUR phase or the command you asked for failed, `7` partial success, `8` a config conflict, `9` internal error, `10` an update is available. The names are in `src/bxos/util/Exit.bx`.

## Development

```bash
scripts/setup-local.sh                       # one time: MatchBox choice, build dist/bxos, smoke test, set up this machine
bash scripts/setup-local.sh --matchbox branch --matchbox-branch develop   # no question; any other branch or fork works the same
scripts/dev-build.sh                         # rebuilds dist/bxos with that MatchBox
tests/run-all.sh                             # every test by discovery: *-test.sh with the binary, *_test.bxs with matchbox
bash tests/theme-test.sh dist/bxos        # script tests, one per area (fake tools, no root needed)
(cd src && matchbox ../tests/init_plan_test.bxs)   # unit tests (35 `.bxs` files; they need no native build)
bash tests/dry-test.sh                       # ratchet: patterns that must not come back
```

After a successful build `setup-local.sh` runs the same `bootstrap/install.sh` stages as the web installer: packages, toolchains (installing the selected MatchBox), the fresh `dist/bxos`, the core apps, then `bxos init` at a terminal. `--no-setup` builds without provisioning, `--no-wizard` skips only `init`, and `--defaults` runs the wizard with its defaults when there is no terminal.

Layout:

| Path | Contents |
|---|---|
| `src/Main.bxs` | The program MatchBox compiles: a launcher for `bxos.Entry` (a class entry leaks memory in MatchBox 0.14) |
| `src/bxos/Entry.bx` | The CLI and its routes (the flags and usage of each command come from `website/docs/reference/cli.json`, the command registry) |
| `src/bxos/` | One class per feature (`Vm`, `Theme`, `Db`, `Shortcuts`, `Skills`, ...) |
| `src/bxos/util/` | The shared helpers: `Cli` and `Out` (output and the `--json` envelope), `Exit` (exit code names), `Mutation` (plan, dry run, run), `Proc`, `Env`, `JsonStore`, `Pacman`, `Aur`, `Systemd`, `Http`, ... |
| `src/resources/catalog/apps.json` | The app catalog |
| `src/resources/templates/`, `assets/`, `skills/` | Starter configs, themes, wizard data, images, and the agent skills that ship with BxOS |
| `bootstrap/` | The one-line installer and the `gen-*.sh` scripts that embed data into generated classes |
| `docs/` | The documentation site; `website/docs/architecture/COMMAND-CONTRACT.md` is the design record |
| `tests/` | 75 script tests (`*-test.sh`, with fake tools) and 35 unit tests (`*_test.bxs`); `tests/lib/` holds the shared harness |

Data files (the catalog, templates, assets, skills, wizard pages, brand images, the release key, `cli.json`, `box.json`) are packed into the binary as MatchBox resources: `src/resources/` links to them, `bxos.util.Res` reads them, and running from source reads the same files from disk. Only `Version`, `WallpaperData` and `CommandFlagData` and `website/docs/reference/commands.md` and `command-flags.md` are still generated, by the matching `bootstrap/gen-*.sh`; CI runs each with `--check`.

Changes follow the contract in `website/docs/architecture/COMMAND-CONTRACT.md`: plan before `--yes`, `--dry-run`, the `--json` envelope, argument arrays instead of shell strings, and the exit codes above.

## Status

The version is the one in `box.json` (`bxos version` prints it). The tests run against fake tools, so features that need real hardware or a live desktop (Hyprland, Noctalia, KVM virtual machines, GPUs, the signed install from the download bucket) are marked as unverified in the contract until they have been run on a real CachyOS machine.

## License

BxOS is licensed under the [Apache License, Version 2.0](LICENSE). Copyright Ortus Solutions and Luis Majano.

Third-party material (the Omarchy icon sets and themes, Fluent UI System Icons, Phosphor Icons, gemoji and Simple Icons) keeps its own license and is listed in [NOTICE](NOTICE), next to the license files in the folders that hold it.
