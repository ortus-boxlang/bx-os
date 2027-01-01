---
name: bxos
description: "Use this skill when the user asks about BxOS, the developer OS: an opinionated, beautiful desktop for developers, built for CachyOS and Arch today (its own shell, built on Hyprland and Noctalia): its commands, conventions, config files, how to run it safely, or how to change something on a machine that BxOS set up."
---

# BxOS

BxOS brings an opinionated, beautiful and efficient desktop to Linux, built for developers. Supported today: CachyOS and Arch Linux (Debian, Ubuntu and Fedora are the direction, not yet supported). It turns a CachyOS or Arch install into a finished developer OS: its own desktop shell (built on Hyprland and Noctalia), BoxLang and MatchBox, apps, shell, AI agents. It is one native binary, `bxos`, written in BoxLang and compiled with MatchBox. Docs: https://bxos.ai/docs/

## Rules every command follows

- Read-only commands just run. A command that changes the system prints a **plan** and exits 2 until you add `--yes`. `--dry-run` prints the plan and exits 0.
- `--json` prints one envelope: `{ "command", "data", "exit", "ok", "schema": 1, "version", "warnings", "dry_run" }`. Use it when you parse output.
- Exit codes: 0 ok, 1 a check came out negative, 2 plan without `--yes` or bad usage (an unknown command or flag too), 3 timeout or not available, 4 a precondition failed (tool missing, bad name, unknown input), 5 the official (pacman) phase failed, 6 the AUR phase or the command you asked for failed, 7 partial success, 8 a config conflict (a file you edited, another run in progress), 9 internal error. `update check` uses 10 for "update available".
- Never edit generated files blindly: BxOS keeps a file you changed (it reports it as `drifted`) and only rewrites files it wrote itself.
- Never ask for or print API keys. Secrets live in the desktop keyring (`bxos secrets`).

## Where things live

- Settings: `~/.config/bxos/` (`answers.json` is the wizard's answers, `shortcuts.json` your key changes, `keystyle.json` the shortcut style, `runner.json`, `update.json`, `skills.json`).
- The binary: `~/.local/bin/bxos`. Logs: the installer transcript `~/.local/share/bxos/home/logs/install.log`, everything else `bxos.log` in the same folder.
- Hyprland module: `~/.config/hypr/bxos.lua` (generated; your `hyprland.lua` is yours).

## Find your way

- `bxos status`: what this machine already has. `bxos init`: the setup wizard (`--rerun`, `--fresh`, `--defaults --yes`, `--answers=FILE --yes`).
- `bxos menu`: the control center (`Super+Space`; `menu open ROUTE` opens one section, such as `capture` or `hardware`). `bxos keys sheet`: every shortcut (`Super+K`).
- `bxos doctor`, `bxos gpu doctor`, `bxos input doctor`, `bxos dolphin doctor`: checks that print a fix for each problem.
- `bxos help` lists every command by group, `bxos help NAME` shows its usage and examples (the same text as the docs site's command reference).
- More: skills `bxos-install-update`, `bxos-desktop`, `bxos-system`, `bxos-apps`, `bxos-ai`, `bxos-plugins` (write a plugin).
