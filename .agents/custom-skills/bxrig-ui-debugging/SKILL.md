---
name: bxrig-ui-debugging
description: Diagnose BxRig and Noctalia UI problems involving settings layers, generated files, caches, panel lifecycle, and locale.
---

# BxRig UI Debugging

## Check the effective layer first

Noctalia configuration has layers:

1. Built-in defaults.
2. `~/.config/noctalia/*.toml`.
3. `~/.local/state/noctalia/settings.toml` overrides.

If a generated config value appears ignored, inspect the state layer before changing source. Use `noctalia msg config-set` for a live persistent override and `noctalia msg config-reload` after file changes.

BxRig-generated config is managed through the config service. Check drift with:

```bash
bxrig config list
bxrig config diff NAME
```

Do not overwrite a drifted user file blindly.

## Panel lifecycle

- Noctalia panel scripts may be recreated on each open; module-local caches are not guaranteed to survive.
- Cache expensive CLI results in a BxRig state/cache file when the result should survive panel reopen.
- Invalidate caches after the command that changes the underlying data, and provide a visible refresh action or `F5`.
- Set `loading = true` before the first render. Otherwise an empty list is mistaken for “Nothing matches.”
- Use explicit image dimensions. A QR/image with only a height can render as an empty zero-width node.

## Locale and formatting

- Timezone and locale are different. Europe/Madrid can use English date names.
- `%b`, `%B`, `%a`, and `%A` are localized by `LC_TIME`.
- Inspect with `locale`; `LANG=en_US.UTF-8` does not override an explicit `LC_TIME=es_ES.UTF-8`.
- Noctalia v5 follows system locale for localized date behavior. `shell.lang` controls Noctalia language/locale behavior, while timezone belongs in the Clock Zone page.
- If a title-cased month is required, normalize the rendered month in the clock widget rather than changing the timezone.

## Useful checks

```bash
locale
bxrig config list
noctalia msg config-reload
journalctl --user -u noctalia -n 100 --no-pager
```

For a Noctalia panel issue, verify source, installed plugin, effective settings, and reload order separately.

For BxRig keyboard/menu issues, also run:

```bash
bxrig menu items
bxrig keys show
bxrig keys conflicts
hyprctl binds -j
hyprctl devices -j
cat ~/.config/bxrig/desktop.json
cat ~/.config/bxrig/theme/desktop.lua
```

`hyprctl binds -j` proves what Hyprland actually loaded; `bxrig keys show` only proves the configured/displayed shortcut. In Mac mode, inspect xremap separately because it can rewrite Super-based application shortcuts before Hyprland sees them.

GUI-launched Noctalia processes can have a smaller `PATH` than an interactive terminal. When an AI tool is installed under a user directory such as `~/.opencode/bin`, compare `command -v TOOL` in the shell with the panel's BxRig JSON result. Detection should check supported per-user executable directories as well as `PATH`, and the panel must be reopened or refreshed after updating the backend.
