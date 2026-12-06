# Build plan: the approved panel spikes

One PR (#112). Spikes are the visual spec; screenshots and the Luau spike source are in the review thread. Rules: DocBox on every function and class, `--json` on every command, tests beside every command, panels read the CLI only (no logic in Luau), CLI writes go through `bxrig admin` when they need root.

## Order

1. CLI backends (BoxLang). Each command has a fake-runner test.
2. Shared kit and the `connect` plugin (Network, Bluetooth, right click menus, bar widgets).
3. Panels on real data: Volume, Power v2, Display, Notifications, Date and time, Clipboard, Appearance, Admin prompt.
4. Island: Home, Weather, Agenda, Reminders, Record, Agents, Settings, power footer.
5. Defaults: transparent bar, smart transparent dock, bar layout, Wi-Fi bars icon.
6. Docs, `cli.json`, `git diff --check`, PR update.

## CLI shapes (all accept `--json`; exit 0 ok, 2 usage, 4 precondition, 5 needs admin)

| Command | Data |
| --- | --- |
| `network status` | `{ radio, ssid, signal, band, security, ip, gateway, dns[], vpn, captive, metered, ethernet:{ plugged, speed }, hotspot:{ on, ssid } }` |
| `network list [--rescan]` | `{ networks:[ { ssid, signal, band, security, saved, active, auto } ] }` |
| `network join SSID [--password-file=F] [--hidden]`, `forget`, `auto SSID on\|off`, `metered SSID on\|off`, `radio on\|off` | `{ ssid, state }` |
| `network hotspot on\|off\|status [--ssid= --password-file=]` | `{ on, ssid, clients }` |
| `network speed [--json]` | `{ down, up, ping, at }` (cached in `~/.cache/bxrig`) |
| `bluetooth list` / `connect` / `disconnect` / `forget` / `trust` / `rename` / `scan on\|off` / `power on\|off` | `{ powered, devices:[ { mac, name, kind, paired, connected, trusted, battery } ] }` |
| `audio devices` / `audio default sink\|source ID` / `audio volume [sink\|source] N` / `audio mute [sink\|source]` / `audio apps` / `audio app ID volume N\|mute\|route SINK` | `{ sinks:[], sources:[], apps:[] }` |
| `audio eq status\|preset NAME\|band N DB\|preamp DB\|on\|off` | `{ on, preset, bands[10], preamp }` |
| `audio advanced get\|set KEY VALUE` | boost, balance, mono, normalize, rate, latency, echo, noise |
| `time zones list\|add\|remove\|row` | `{ zones:[ { id, city, offset, abbr, now, weather, inRow } ] }` |
| `time auto-zone on\|off`, `time ntp on\|off`, `time set-zone ID`, `time set DATETIME` | needs admin |
| `clipboard list --json` adds `kind` (text, link, image, code), `pinned`, `size`, `thumb` | image thumbs in `~/.cache/bxrig/clip` |
| `clipboard pin ID`, `delete ID`, `clear`, `save ID FILE` | |
| `record start audio\|screen\|camera`, `stop`, `list`, `play ID`, `rename ID NAME`, `delete ID`, `status` | `{ recording, mode, seconds, items:[ { id, name, kind, seconds, at } ] }` |
| `weather place list\|add\|use\|remove\|search Q`, `weather units get\|set` | `{ place, units:{ temp, wind, pressure } }` |
| `power charge mode limit\|full [--to=N] [--start=N]`, `power charge once-full`, `power status` adds `input:{ volts, watts, amps }`, `toFull`, `health`, `wear`, `cycles` | |
| `appearance bar get\|set KEY VALUE` (position, height, margin, radius, opacity, density, ...), same for `island`, `dock` (`dock mode smart\|always\|off`, `dock background clear\|glass\|solid`), `theme` (mode, palette, accent, corners, anims) | `{ key: value }` |
| `admin run -- CMD` | runs CMD as root through the shared prompt (`bxrig/connect:admin`), password never stored |

## Panels (plugin `connect` unless noted)

network, bluetooth, netmenu, btmenu, volume (Output, Input, Apps, Equalizer, Advanced), power (Overview, Charging, History, Automation, Details), display, notifications, datetime (Overview, Time zones, Format), clipboard (wide), appearance (Bar, Island, Dock, Themes; More options collapsed), admin (centered, dim and blur), island (above).
Bar widgets: net (drawn Wi-Fi bars), eth, bt (plain), vol (right click mutes), upd (dot, no count).

## Risks and checks

- MatchBox is not installed in this container; the `boxlang` binary is, CI runs matchbox. Tests are written to the existing `*_test.bxs` pattern and checked by CI.
- Root actions: Noctalia may already ship a polkit prompt; check before building the `admin` panel's own sudo path.
- Blur depends on the compositor (Hyprland yes); the dim backdrop is the fallback.
- Never overwrite drifted user config: `bxrig config diff` before applying bar layout changes.
