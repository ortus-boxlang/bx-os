---
title: Your own config
order: 5
summary: Which config files BxOS writes, which ones are yours, and how to edit, include and undo without losing anything.
---

# Your own config

BxOS writes starter config files once and generated files again and again. It never overwrites a file you edited, and every change it does make can be undone.

## Try it

```bash
bxos config list                  # every managed file and its state
bxos config diff hypr/bxos.lua   # how it differs from what BxOS would write
bxos config history               # every change BxOS made, with an id
```

`config list` prints one line per file, such as `hypr/bxos.lua: clean (/home/you/.config/hypr/bxos.lua)`.

## What is yours and what is BxOS's

| Kind | Example | Rule |
|---|---|---|
| **Starter**, written once | `~/.config/hypr/hyprland.lua`, `~/.config/noctalia/config.toml`, terminal and Starship configs | Yours from the moment it is written. Edit freely. |
| **Generated**, rewritten on change | `~/.config/hypr/bxos.lua`, `~/.config/bxos/theme/look.lua`, `hypr.lua`, `monitors.lua`, `~/.config/xremap/config.yml` | BxOS's. Never edit; change the setting instead. |
| **Settings** BxOS reads | `~/.config/bxos/shortcuts.json`, `appearance.json`, `menu.json` | Yours, through the commands (`bxos keys set`, `bxos appearance`) or by hand where noted. |

Every path is listed in [Files and folders](../reference/config-files.md).

> **Note:** Moving `XDG_CONFIG_HOME` moves all of these. `BXOS_CONFIG_HOME` wins over it.

## Edit a starter file

Open it and change it. BxOS will not touch it again. If you want BxOS's current starter back, `bxos refresh hyprland --starter --yes` (or `noctalia`) rewrites it after a backup.

## Use BxOS's generated files from your own config

The starter Hyprland file already loads the generated shortcuts with `require("bxos")` at the bottom. For anything else, add one include line to your own file:

Replace `/home/you` with your home folder.

| Tool | Line to add |
|---|---|
| Ghostty | `config-file = ?/home/you/.config/bxos/theme/ghostty` |
| kitty | `include /home/you/.config/bxos/theme/kitty.conf` |
| alacritty | `import = ["/home/you/.config/bxos/theme/alacritty.toml"]` under `[general]` |
| foot | `include=/home/you/.config/bxos/theme/foot.ini` |
| tmux | `source-file /home/you/.config/bxos/theme/tmux.conf` |
| rofi | `@theme "/home/you/.config/bxos/theme/rofi.rasi"` |

`bxos theme set` prints the exact line, with your real path, for each config of yours that does not follow the theme yet.

## How a change is applied

Every file BxOS writes goes through one safe writer.

```mermaid
flowchart LR
  A["Plan"] --> B["Backup"]
  B --> C["Atomic write"]
  C --> D["Verify"]
  D --> E["Journal"]
```

- **Plan:** without `--yes` you see what would happen and nothing changes (exit 2).
- **Backup:** the old file is copied to `~/.local/state/bxos/backups/NAME/` (mode 600).
- **Atomic write:** the new text goes to a temporary file, then replaces the target in one step.
- **Journal:** one record per change in `~/.local/state/bxos/journal/`, with the file's hash before and after and the backup path. BxOS keeps the last 20 per file.

A single lock file (`~/.local/state/bxos/lock`) stops two BxOS runs from writing at once. A symlink or special file at the target is refused.

## Drift: when you edited a file

```mermaid
flowchart TD
  A["bxos config apply NAME"] --> B{"State of the file"}
  B -->|"clean"| C["Nothing to do"]
  B -->|"missing or outdated"| D["Written, backup kept"]
  B -->|"drifted"| E["Kept and reported"]
  E --> F["config diff, then --force"]
```

| State | Meaning |
|---|---|
| `clean` | the file is exactly what BxOS would write |
| `missing` | the file does not exist yet |
| `outdated` | the file is what BxOS last wrote, but BxOS would now write something newer |
| `drifted` | you changed it. BxOS keeps it and says so |
| `blocked` | the target is not a regular file (for example a symlink) |

To see what differs run `bxos config diff NAME`. To replace your version anyway, `bxos config apply NAME --force --yes`; your version is kept in the backup.

## Undo

```bash
bxos config history hypr/bxos.lua            # find the journal id
bxos config restore hypr/bxos.lua ID --yes   # put that backup back
```

A restore puts the backup back byte for byte and records itself in the journal. It refuses when there is no backup (the file did not exist before, or the backup was pruned) or when the backup no longer matches its recorded hash.

## Advanced

- `bxos config list|diff|apply|restore|history` take `--dry-run`, `--force` and `--json`.
- `bxos refresh hyprland|noctalia|terminals|shell|nvim|theme|all` puts a whole component's files back to what BxOS ships, with a backup first and without installing anything. `--force` overwrites a file you edited, `bxos refresh list` shows what each component owns.
- `bxos config apply NAME` takes the name shown by `config list`.
- Config snapshots of your whole BxOS setup are a different tool: see [Backups](../data/backups.md).

Next: [Files and folders](../reference/config-files.md), [Themes](themes.md), [Shortcuts](../desktop/shortcuts.md).
