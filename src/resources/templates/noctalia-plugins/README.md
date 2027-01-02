# BxOS Noctalia plugins

Noctalia v5 plugins (author id `bxos`). Each folder is one plugin.

| Folder | Plugin id | Entries | Data source |
|---|---|---|---|
| `clock/` | `bxos/clock` | bar widget `bar` (the time as text), panel `panel` | text: `noctalia.formatTime` with the `format` setting; panel: `bxos time world --json`, every 30 s while open |
| `agents/` | `bxos/agents` | bar widget `bar`, panel `panel` | `bxos ai panel --json`, every 60 s while open; launch runs `bxos ai launch <id>` |
| `system/` | `bxos/system` | bar widget `bar` (a glyph and the number of waiting updates, hidden at 0), panel `panel` (tabs Updates and Backups) | `bxos system updates --json` every 10 min in the background and every 60 s while open; `bxos backup status --json` every 60 s while open; Update all runs `bxos update all --yes` in a terminal; a BxOS card runs `bxos update apply --yes` and `bxos update rollback --yes`; Back up now runs each row's own command in a terminal; Open Time Machine runs `bxos timemachine` in a terminal |
| `dev/` | `bxos/dev` | bar widget `bar` (a code glyph and the number running), panel `panel` (tabs Databases, Containers, VMs) | `bxos db list --json`, `bxos containers list --json`, `bxos vm list --json`; every 15 s while open, every 2 min for the badge |
| `security/` | `bxos/security` | bar widget `bar` (a shield glyph: a lock in primary while a VPN is connected, a half shield when the score is under 80), panel `panel` and its window `panel-window` (the Security center: a sidebar of 18 pages, the VPN page is the old VPN panel) | `bxos security ... --json`, one page at a time; changes are `bxos security ...` plans confirmed with `--yes` (admin steps through `bxos admin run`); the VPN page `bxos vpn list --json` every 10 s while it is open |
| `quick/` | `bxos/quick` | bar widget `bar`, panel `panel` (switches and pickers), panel `themes` (theme switcher) | the `status` of each setting on open; each control runs its bxos command with `--yes`; themes: `bxos theme list --json` on open, Enter runs `bxos theme set <name> --yes` |
| `power/` | `bxos/power` | retired: `panel` and `panel-window` only forward to `bxos/connect:power` for one release | none |
| `launcher/` | `bxos/launcher` | panel `panel` (the launcher, with a Boxy chat mode on Tab), panel `menu` (the drill-down menu), panel `clipboard` (retired: forwards to `bxos/connect:clipboard`); no bar widget | `bxos launcher search QUERY --limit=30 --json` on every keystroke, Enter runs `bxos launcher run ID QUERY`; Boxy: `bxos ai agents ask TEXT --thread=ID --json`, `ai agents approve|reject THREAD`; menu: `bxos menu level [PATH] --json`, a leaf runs `launcher run menu:ID`; clipboard: `bxos clipboard list QUERY --limit=60 --json`, `clipboard show ID --json`, `clipboard copy ID`, `clipboard clear --yes` |
| `live/` | `bxos/live` | bar widget `install` (Install BxOS, shown only on the live USB while no install runs), panel `welcome` (the live Welcome card: Try BxOS or Install BxOS, the keyboard, accessibility) | `bxos live status --json`, every 15 s; Install runs `bxos live install`; the keyboard `bxos input layouts`; accessibility `bxos accessibility ...`. Only the live ISO enables it: `bxos live home` writes its config (COMMAND-CONTRACT 13.92) |
| `connect/` | `bxos/connect` | bar widgets `net`, `eth`, `bt`, `vol`, `upd`; panels `network`, `bluetooth`, `volume`, `power`, `display`, `datetime`, `notifications`, `clipboard`, `appearance` (each with a `-window` twin: Detach and Dock), right click menus `netmenu` and `btmenu`, and `admin` (the shared admin prompt) | `bxos network`, `bluetooth`, `audio`, `power`, `display`, `nightshift`, `time`, `notify`, `clipboard` and `appearance` commands with `--json`; changes run the same commands with `--yes` |
| `capture/` | `bxos/capture` | bar widget `bar` (a red timer pill while a recording runs), panel `panel` and its window `panel-window` (Super+Shift+5 in the Mac style), panels `card` (screenshot preview), `record-card` (recording result) and `progress` | `bxos screenshot ...`, `bxos record ...`, `bxos screenshot settings` |
| `display/` | `bxos/display` | bar widget `bar`, panel `panel` and its window `panel-window` (tabs Screens and Cast) | `bxos display ...` with a 15 second "Keep these settings?" revert (`bxos display revert`), `bxos cast ...` |
| `media/` | `bxos/media` | bar widget `bar`, panels `mini` (Super+Ctrl+M) and `panel` | `bxos media status --json`, `media play-pause\|next\|previous\|seek\|volume\|mute`, `media players` |
| `island/` | `bxos/island` | bar widget `bar` (the pill in the middle of the bar), panels `card` (tabs Home, Weather, Agenda, Reminders, Record, Agents, Settings) and `settings` | one `sources` table in `bar.luau`, each source with its own bxos command |
| `forcequit/` | `bxos/forcequit` | panel `panel` (Super+Alt+Escape) | `bxos forcequit list --json`; `bxos forcequit quit APP --yes` |
| `help/` | `bxos/help` | panels `panel` (About and Help) and `menu` (the start button's right click menu) | `bxos about open`, `bxos about open --menu` |
| `tour/` | `bxos/tour` | panel `panel` (seven short pages) | `bxos tour open` |
| `setup/` | `bxos/setup` | panel `panel` (the first login setup wizard) | `bxos wizard state`, `wizard apply --page=ID`, `wizard apply --live-done`; API keys through `bxos secrets set` |
| `active/` | `bxos/active` | bar widget `bar` (the focused app's icon and name) | the focused window from Noctalia |
| `minimized/` | `bxos/minimized` | bar widget `bar` (a badge for minimized windows), panel `panel` | windows in `special:minimized`; a click opens Noctalia's window switcher |

The plugins use `plugin_api = 43`. They only draw with palette roles, so they follow the active Noctalia theme. Every file in a folder ships together. `bxos.luau` is the same helper in every plugin: it runs bxos and unwraps the `{"ok":…,"data":…}` envelope.

## Install

Noctalia finds hand-placed plugins in `~/.local/share/noctalia/plugins/<folder>/` (the built-in `local` source). Being installed does not make a plugin active: each one must also be enabled.

```sh
mkdir -p ~/.local/share/noctalia/plugins
for p in clock agents system quick dev power security launcher; do
  rm -rf ~/.local/share/noctalia/plugins/$p
  cp -r templates/noctalia-plugins/$p ~/.local/share/noctalia/plugins/$p
done
noctalia msg plugins enable bxos/clock
noctalia msg plugins enable bxos/agents
noctalia msg plugins enable bxos/system
noctalia msg plugins enable bxos/quick
noctalia msg plugins enable bxos/dev
noctalia msg plugins enable bxos/power
noctalia msg plugins enable bxos/security
noctalia msg plugins enable bxos/launcher
noctalia msg plugins list | grep bxos     # each shows "enabled"
```

Enabling adds the id to `enabled = [...]` under `[plugins]` in Noctalia's state-dir `settings.toml` (`~/.local/state/noctalia/settings.toml`). As an alternative, BxOS can write the ids into its own `config.toml`:

```toml
[plugins]
enabled = ["bxos/clock", "bxos/agents", "bxos/system", "bxos/quick", "bxos/dev", "bxos/power", "bxos/security", "bxos/launcher"]
```

To disable a plugin and keep its files: `noctalia msg plugins disable bxos/<name>`.

Noctalia hot-reloads edited `.luau` files. If you replace a whole plugin folder (`rm -rf` + `cp`), the reload is not reliable. Disable and re-enable the plugin after an upgrade.

## Open the panels (for keybinds)

```sh
noctalia msg panel-toggle bxos/connect:datetime [TAB]   # TAB: overview, zones, format, reminders
noctalia msg panel-toggle bxos/agents:panel
noctalia msg panel-toggle bxos/system:panel
noctalia msg panel-toggle bxos/dev:panel
noctalia msg panel-toggle bxos/quick:panel
noctalia msg panel-toggle bxos/quick:themes
noctalia msg panel-toggle bxos/connect:power
noctalia msg panel-toggle bxos/connect:display [TAB]    # TAB: screens, arrange, night, cast
noctalia msg panel-toggle bxos/security:panel [PAGE]   # PAGE: overview, firewall, exposure, vpn, signin, ... (panel.luau lists them)
noctalia msg panel-toggle bxos/launcher:panel
noctalia msg panel-toggle bxos/launcher:menu
noctalia msg panel-toggle bxos/connect:clipboard
```

Example Hyprland binds:

```
bind = SUPER, W, exec, noctalia msg panel-toggle bxos/connect:datetime
bind = SUPER, A, exec, noctalia msg panel-toggle bxos/agents:panel
bind = SUPER CTRL, T, exec, noctalia msg panel-toggle bxos/quick:themes
```

Opened from a key, the clock, agents and quick settings panels are attached panels and appear near the bar. The theme switcher (`bxos/quick:themes`, the second page of quick settings, opened by its Themes row) floats in the center of the screen and takes the keyboard:

- Typing filters the list.
- Up, Down, Page Up and Page Down move the selection.
- Enter applies the selected theme.
- Esc closes the panel.

## Bar widgets

A plugin widget is referenced as `<author>/<plugin>:<entry>`. Define a widget instance, then list it in a bar section:

```toml
[widget.bxos-clock]
type = "bxos/clock:bar"     # the time as text: click opens the panel, right click the calendar

[widget.bxos-agents]
type = "bxos/agents:bar"          # robot -> agents panel

[widget.bxos-system]
type = "bxos/system:bar"         # glyph + update count -> updates and backups

[widget.bxos-quick]
type = "bxos/quick:bar"           # sliders -> quick settings (the theme switcher is its second page)

[widget.bxos-dev]
type = "bxos/dev:bar"             # code glyph + number running -> developer popover

[widget.bxos-security]
type = "bxos/security:bar"        # shield (a lock while a VPN is connected) -> Security center

[bar.main]
center = ["bxos-clock", "media"]
end = ["bxos-agents", "screenshot", "bxos-system", "bxos-dev", "bxos-security", "tray", "network", "bluetooth", "volume", "battery", "notifications", "bxos-quick", "control-center"]
```

`bxos appearance bar layout minimal|standard|dense` writes the whole bar (these widgets, the built-in ones, the dock) into config.toml for you; the three layouts are in `docs/guides/appearance.md`. Caffeine is not a bar widget: it is a switch in quick settings. The power panel (`bxos/power`) has no bar widget either: the built-in battery widget opens it.

The battery widget is the built-in one (written only on a laptop). A left click opens the BxOS power panel, a right click the control center Power tab, and the separate `power_profile` widget stays off the bar (battery and power are one panel):

```toml
[widget.battery]
type = "battery"

[widget.battery.actions]
left = "panel-toggle bxos/connect:power"     # a plugin panel is addressed <author>/<plugin>:<entry>
right = "panel-toggle bxos/connect:power"
```

`noctalia config validate` checks the config without loading any plugins. It therefore warns `unrecognized widget type "bxos/…:bar"` and `no loaded plugin with this id`, but it still reports the config as valid. The running shell resolves the widget types once the plugins are enabled.

## Settings

The clock has a second plugin-level setting, `format`: the text of the bar clock in Noctalia date format tokens (https://docs.noctalia.dev/noctalia/configuration/date-format-tokens/), default `%b %-d - %H:%M` ("Nov 5 - 04:00"). `bxos time format FORMAT` writes it:

```toml
[plugin_settings."bxos/clock"]
format = "%a %-I:%M %p"
```

The bar text is redrawn on the minute (every second when the format shows seconds). The id was `bxos/world-clock` before the clock and the world clock became one widget; this is the first version, so there is nothing to migrate.

Each plugin has a plugin-level setting `command`, which defaults to `bxos`. It is the bxos executable: a name on Noctalia's PATH, an absolute path, or a `~/` path. The shell may be started without `~/.local/bin` on its PATH. In that case, BxOS should pin the path:

```toml
[plugin_settings."bxos/clock"]
command = "~/.local/bin/bxos"

[plugin_settings."bxos/agents"]
command = "~/.local/bin/bxos"

[plugin_settings."bxos/quick"]
command = "~/.local/bin/bxos"

[plugin_settings."bxos/dev"]
command = "~/.local/bin/bxos"

[plugin_settings."bxos/security"]
command = "~/.local/bin/bxos"
```

## JSON contracts

The plugins read the envelope `{"ok": true, "data": {...}}`. When `ok` is false, the panel shows `data.error` (or a top-level `error`).

- `bxos time world --json`:
  - `data.here`: `{city, time}`.
  - `data.zones[]`: `{label, tz, time, date, relative_day ("today"|"tomorrow"|"yesterday"), abbrev, offset ("+6h"; "+0h" is hidden), day_fraction (0..1 from local midnight), is_day}`.
- `bxos ai panel --json`:
  - `data.tokens_today`: a number, or null to hide the count.
  - `data.agents[]`: `{id, name, installed, accounts[]}`.
  - `accounts[]`: `{name, plan, active, meters[]}`.
  - `meters[]`: `{label, used_fraction, resets_in}`.
  - An account with no meters, or an agent with no accounts, shows "no usage data".
- `bxos system updates --json` (System, tab Updates and the bar badge):
  - `data.total`, `data.repo_count`, `data.aur_count`: the counts (the badge shows `total`, hidden at 0).
  - `data.packages[]`: `{name, old, new, repo ("repo"|"aur")}`.
  - `data.needs_reboot`, `data.reboot_pending`, `data.reboot_stale`, `data.reboot_reasons[]`: the restart banner. A pending kernel, systemd, glibc, firmware, microcode or NVIDIA driver update, or a running kernel that was already replaced.
  - `data.last_update_ago`: "3 days ago" or "" (not found in the pacman log); `data.snapshot_tool`: snapper, timeshift or "" (the snapshot-first note); `data.aur_error`: set when the AUR helper failed.
  - Exit 4 (no `checkupdates`, no network) arrives as `ok` false and `data.error`; the tab shows it, and offers to install pacman-contrib when that is the cause.
- The window `bxos/system:restore` (Restore my machine) runs `bxos backup machine restore` with `--json`, and reads `data.restore` of `bxos backup machine --json` for how far it is. Passphrases and passwords go through files (`--passphrase-file`, `--password-file`). `noctalia msg panel-open bxos/system:restore CONTEXT` takes `setup`, `backups` or `undone`.
- `bxos backup status --json` (System, tab Backups):
  - `data.rows[]` (config, system, data): `{id, label, kind, last_ago, next, size_text, health ("ok"|"warn"|"none"), note, action[]}`. `action` is the `bxos` words that back that row up now, `[]` when it cannot be done yet (the row's play button is disabled).
  - `data.warn_count` puts a warning glyph on the Backups tab.
- Quick settings page 1 reads `bxos theme status --json` (`data.mode`, `data.name`), `bxos notify dnd status --json` (`data.output`, `on` or `off`), `bxos appearance dock|appgrid|bar layout status --json` (`data.dock`, `data.appgrid`, `data.layout`) and `bxos time format status --json` (`data.format`). It writes with `bxos toggle stay-awake on|off`, `notify dnd on|off`, `theme mode theme|dark|light|auto`, `appearance dock on|off`, `appearance appgrid launchpad|terminal`, `appearance bar layout minimal|standard|dense` and `time format FORMAT`, always with `--yes`. Battery percentage is owned by the Power panel (`bxos/power`), not Quick settings. A bar config.toml with changes of your own is replaced (a backup is kept) because of that `--yes`. Caffeine has Noctalia IPC to switch it (`noctalia msg caffeine-enable|disable|toggle`) but none to read it back, so its switch shows what the panel last set (kept until Noctalia restarts). Night light has no command here: a button opens the control center Home tab.
- `bxos power status --json` (the power panel):
  - `data.battery[]`: `{name, percent, status, state ("charging"|"discharging"|"full"|"not_charging"|"unknown"), watts, time_remaining_minutes, health_percent, cycles, charge_limit, charge_limit_supported}`; a number the battery does not report is `-1`.
  - `data.on_ac`, `data.profile` (`power-saver`, `balanced`, `performance`), `data.lid_battery` and `data.lid_ac` (`suspend`, `hibernate`, `lock`, `ignore`, `default` for the systemd default), `data.charge_limit_supported`.
  - The panel greys Hibernate out with the reason when `bxos power hibernate --dry-run --json` fails (exit 4, `data.error`). The lid and charge limit commands need sudo, so the panel runs them in a terminal window, where the password is asked.
- `bxos appearance battery-percent status --json` (the Power panel's bar setting): `data.battery_percent` is `on` or `off`, and `data.battery_found` says whether the laptop battery exists. The panel writes `bxos appearance battery-percent on|off`.
- `bxos window status --json` (the minimized-window badge): `data.count` is the number of windows in `special:minimized`, and `data.windows[]` has each window's `address`, `class`, `title` and `pid`. Alt-Tab uses `noctalia msg window-switcher hold all` so the same windows can be selected there.
- `bxos theme list --json`:
  - `data.current`: the active theme's name.
  - `data.themes[]`: `{name, label, light, preview?, wallpaper?}`.
  - The preview pane uses `preview`, falls back to `wallpaper`, and shows a placeholder otherwise. Paths must be local files (absolute or `~/`).
- `bxos db list --json`:
  - `data.databases[]`: `{container, status, state ("running"|"paused"|"created"|"exited"), image, engine, name, port}`. `engine` is empty for a container that has no BxOS record; its row only offers logs.
  - The connection string comes from `bxos db info ENGINE --name=NAME --show-password --json` (`data.url`) when the copy button is clicked.
- `bxos containers list --json`:
  - `data.containers[]`: `{name, image, state, ports (host port numbers), ports_text, created, kind ("container"|"database"|"vm")}`. The Containers tab shows `kind` "container" only; databases and VMs have their own tabs.
- `bxos vm list --json`:
  - `data.vms[]`: `{name, kind ("linux"|"windows"), what, state, ports {web, rdp?}, url, size_kb}`; `state` is the engine state, or "missing" when the container is gone.

## The Developer popover

- Rows show a state dot (running, paused, stopped, missing), the name, the host ports as chips and the image.
- Start and stop run `bxos db start ENGINE --name=NAME --yes` and `db stop`, `bxos containers start|stop|restart NAME`, `bxos vm start|stop NAME`. Stop and restart ask for a second click: the button turns into "Sure?" for 4 seconds.
- Copy puts a database connection string (with its password) or a VM address on the clipboard through the shell (`noctalia.copyToClipboard`), so nothing secret is on a command line; `wl-copy` is the fallback when the shell cannot.
- Logs opens `bxos containers logs NAME --lines=500` in a terminal (`noctalia.runInTerminal`), paged with `less`. "Open Machines page" opens `bxos tui machines`.
- Without a container engine the Databases and Containers tabs say "No container engine installed" and how to install Podman; the VMs tab still lists the saved VMs.

## The Security center

- A sidebar of pages grouped Protection, Access and Company; each page reads only its own `bxos security ... --json` when it opens (Refresh or F5 reads it again). Boxy's page and its Ask Boxy card show only when `bxos ai agents --json` names a default agent.
- A change runs `bxos security ...` without `--yes` first and shows the plan's lines in a card; Confirm runs it with `--yes`. A plan with a sudo step goes through `bxos admin status` and, when sudo wants a password, `bxos admin run --password-file=FILE` (the file is mode 600 in the runtime folder and admin run deletes it).

## The VPN page of the Security center

- One pick-one list in two groups. **Network profiles** are the saved NetworkManager connections of type `vpn` or `wireguard` (`nmcli`); **VPN apps** are NordVPN, NordLayer, Tailscale and Mullvad, the ones that are installed. A row has a state dot, the name, one line of state ("Connected · Berlin, Germany", "Off", "Log in first"), a pin button where the app can pick a place, and a switch. The adapters (which command each app takes) are data in `catalog/vpn-providers.json`; see `website/docs/architecture/COMMAND-CONTRACT.md` 13.58.
- Switching one on disconnects the VPN that is connected first. The switch at the bottom, "Allow more than one at the same time" (`bxos vpn set allow_several=true --yes`), lifts that (Tailscale next to another VPN); a line then warns that two VPNs can clash on routes and DNS.
- The pin button opens a second page with a search box and the places of that app (`bxos vpn locations NAME --json`: NordVPN countries, Tailscale exit nodes, Mullvad countries and cities, NordLayer gateways); a click runs `bxos vpn connect NAME --location=VALUE`.
- The shield in the bar is a bare glyph: `shield-lock` in `primary` while a VPN is connected; otherwise `shield-check` (score 80 or more) or `shield-half`, in the common bar color. It is always shown.
- Empty list: the page (open it with `noctalia msg panel-toggle bxos/security:panel vpn`) says "No VPN is installed" and has an install button per app that runs `bxos install NAME --yes` in a terminal that waits for Enter.
- `bxos vpn list --json`: `data.providers[]`: `{id, name, group ("profiles"|"apps"), kind, state ("connected"|"connecting"|"disconnected"|"login"|"unavailable"|"unknown"), connected, location, detail, can_pick, coexist, verified, note}`, plus `data.connected[]` (ids), `data.allow_several` and `data.install[]` (`{id, name, install}`).
- The bar shield reads the VPN list every 60 s and the score every 5 minutes; the VPN page reads the list every 10 s while it is open, and the shield follows the panel through `noctalia.state`.
