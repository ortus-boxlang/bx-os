---
title: Files and folders
order: 2
summary: Where BxOS keeps things.
---

# Files and folders

**Where the folders are.** One rule for every file BxOS writes: `BXOS_CONFIG_HOME`, then `XDG_CONFIG_HOME`, then `~/.config` for the config folder (the same for `BXOS_STATE_HOME`/`XDG_STATE_HOME`, `XDG_DATA_HOME`, `XDG_CACHE_HOME`). If you set `XDG_CONFIG_HOME`, everything below that says `~/.config` lives under it instead, including `bxos/`, `menus/`, `nvim/` and `strata/`. `BXOS_DATA_HOME` and `BXOS_CACHE_HOME` name BxOS's own data and cache folder directly (default `~/.local/share/bxos`, `~/.cache/bxos`). The tests use these overrides. `BXOS_APPS_DIRS` replaces the folders read for `.desktop` files.

| Path | What |
|---|---|
| `/usr/local/bin/bxos` | the system-wide program installed by the web and local installers |
| `~/.config/bxos/answers.json` | your wizard answers (mode 600, no secrets) |
| `~/.config/bxos/shortcuts.json` | your shortcut changes (`keys set`) |
| `~/.config/bxos/keystyle.json` | the shortcut style (`traditional` or `mac`), the keyboard (`pc` or `apple`) and the Alt/Win swap |
| `~/.config/xremap/config.yml` | generated xremap remaps (Cmd-style keys, and the Alt/Win swap in the Mac style on a PC keyboard); never edit |
| `~/.config/systemd/user/xremap.service` | runs xremap with that file |
| `~/.config/bxos/runner.json` | launcher and menu program |
| `~/.config/bxos/update.json` | update channel (the one you installed from; snapshot until the first stable release) and notification setting |
| `~/.config/bxos/path.sh` | managed init that puts `~/.local/bin`, the `mvm`, `bvm`, Cargo and BoxLang folders on `PATH` (bash and zsh); `bxos setup path` writes it, a changed copy is kept |
| `~/.config/fish/conf.d/bxos-path.fish` | the same for fish |
| `~/.bashrc`, `~/.zshrc` | each gets one marked block (`>>> bxos path >>>`) that loads `path.sh`; the file keeps everything else |
| `~/.bash_profile` (or `~/.bash_login`, `~/.profile`) | when the file bash reads at login does not load `~/.bashrc`, one marked block (`>>> bxos bashrc >>>`) makes it do so |
| `~/.config/bxos/skills.json` | the agent skills BxOS installed |
| `~/.config/bxos/appearance.json` | what you chose in `bxos appearance` (bar layout, dock, app grid, battery percentage, clock format, windows, font) |
| `~/.local/share/bxos/plates/` | the logo-button and Launchpad-grid plates (SVG and PNG) the Noctalia bar and dock point at |
| `~/.matchbox.env` | your MatchBox environment variables (`bxos boxlang matchbox env`, mode 600); a MatchBox with a runtime home reads it on every run |
| `~/.local/share/bxos/home/config/boxlang.json` | the BoxLang (MatchBox) runtime config of BxOS itself, apart from your own `~/.matchbox`. The `bxos` command is a launcher that sets `MATCHBOX_HOME` to this fixed home (it cannot be changed) and runs `bxos-native`. `bxos boxlang matchbox log-level` changes `logging.rootLevel` here. The home also holds `logs/bxos.log`, the one log of BxOS (commands, background jobs, programs that failed, the installer stages as `install: STAGE exit N`, and the event bus as `events: ...`; names and exit codes only, never an argument, a command or output) |
| `~/.boxlang` | BoxLang's home: modules (`bxos boxlang modules`), `config/boxlang.json` and logs; `BOXLANG_HOME` moves it (`bxos boxlang home`) |
| `~/.config/bxos/display.json` | what you chose in `bxos display` (scale, rotation, mirror, laptop panel) |
| `~/.config/bxos/theme.json` | the current theme and mode |
| `~/.config/bxos/theme/hypr.lua` | generated Hyprland border colours of the theme; never edit |
| `~/.config/bxos/theme/look.lua` | generated Hyprland window looks (gaps, corners, opacity); never edit |
| `~/.config/bxos/theme/monitors.lua` | generated Hyprland monitor settings; never edit |
| `~/.config/bxos/nas.json` | your NAS boxes (no passwords) |
| `~/.config/bxos/backup.json` | backup places, what is backed up, how many old backups stay, schedule, how the checks ended (no keys) |
| `~/.local/share/bxos/backups/config/` | your BxOS config snapshots |
| `/etc/bxos/nas/NAME.cred` | the SMB credentials of a NAS, root only (mode 600) |
| `~/.config/systemd/user/bxos-backup.{service,timer}` | the automatic file backup |
| `~/.config/bxos/vms/` | one record per virtual machine |
| `/etc/systemd/logind.conf.d/50-bxos-lid.conf` | what closing the lid does (`bxos power lid`); remove it to go back to the defaults |
| `/etc/pam.d/sudo` and `.bxos-backup` | one marked line per `bxos security fingerprint\|fido2 on`; the backup is the original |
| `/etc/sudoers.d/50-bxos-nopasswd` | passwordless sudo (`bxos security passwordless-sudo on`) |
| `/etc/systemd/system/automatic-timezoned.service`, `/etc/geoclue/conf.d/90-bxos-timezone.conf` | the automatic time zone (`bxos time auto on`) |
| `~/.config/bxos/welcome.html` | the getting-started page |
| `~/.config/bxos/plugin-checks.json` | whether Boxy reads the code of plugins, and with which model (`bxos plugins checks`) |
| `~/.config/bxos/agents.json` | BoxLang agents: each project's port, the default agent, the projects folder when you changed it, projects added by path, the agents' skills you reviewed |
| `~/.config/systemd/user/bxos-agent-NAME.service` | one BoxLang agent running in the background (`bxos ai agents start NAME`) |
| `~/Agents/` | your BoxLang agent projects (`BXOS_AGENTS_DIR` or `bxos ai agents dir PATH` moves it) |
| `~/.bxagents/Agent.yml` | bx-agents' settings for all your agents; BxOS writes only its marked `bxos` profile block (`BXAGENTS_USER_CONFIG` names another file) |
| `~/.bxagents/NAME/` | each agent's data (chats, notes, files, skills, logs): bx-agents' own default |
| `~/.config/hypr/bxos.lua` | generated Hyprland module (never edit); `hyprland.lua` is yours |
| `~/.agents/skills/` | the agent skills store, linked into each agent |
| `~/.config/systemd/user/bxos-*.service` | night shift, AirPlay, update check, cloud mounts |
| `~/.local/share/bxos/home/logs/install.log` | the web installer's transcript (a plain file of its own; the stage lines are also in `bxos.log`) |
| `~/Videos/bxos-YYYYMMDD-HHMMSS.mp4` | screen recordings (`bxos record`; `BXOS_VIDEOS` changes the folder) |

Every file BxOS writes goes through one safe writer: atomic replace, a backup, a journal, and a **drift** check. A file you changed is kept and reported as drifted. `bxos config diff NAME` shows how it differs from what BxOS would write.
