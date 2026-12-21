---
name: bxos-appearance-settings
description: Work on bxos appearance bar, dock, island and theme settings, the AppearanceKeys table, hide modes, and Noctalia config keys.
---

# BxOS appearance settings

## Where things live

- `src/bxos/commands/appearance/` (one thin handler per verb, `bar`, `dock`, `windows`, `icons/...`) call `src/bxos/models/appearance/Appearance.bx`: verbs (`bar|dock get|set`, `bar|dock mode`, `bar style`, `dock background`, `position`), `applyAll` (replays `appearance.json` after a fresh state).
- `src/bxos/models/appearance/AppearanceKeys.bx`: the table of keys a panel shows. Each entry: key, path, kind (choice, bool, number), min/max/step, tab (`basic` or `more`), text.
- `src/resources/templates/noctalia-plugins/connect/appearance.luau`: the panel (Bar, Island, Dock, Themes). It renders whatever `appearance GROUP get --json` returns, so a new key needs only a table row.

## Noctalia is the source of truth

Read the current docs before adding or rejecting a key: https://docs.noctalia.dev/noctalia/bar/ and https://docs.noctalia.dev/noctalia/dock/ (rolling), and the version page for the installed release. Do not decide a feature is missing from memory or from one failed probe. Dock Smart mode exists (`smart_auto_hide`) and was missed that way.

- Hide modes: `auto_hide` (pointer reveals) and `smart_auto_hide` (hidden while the active workspace has windows). They exclude each other, smart wins. `Appearance.hideSets(prefix, mode)` writes both for `always|autohide|smart`.
- Runtime only: `noctalia msg bar-auto-hide-set on|off|smart [bar] [monitor]`, `dock-show|hide|toggle|reload`. These do not write config.
- `noctalia msg config-set PATH VALUE` validates the key ("unknown setting") and writes the state layer (`~/.local/state/noctalia/settings.toml`), not config.toml. `config-get PATH` reads the live value.
- `shell.panel.transparency_mode` takes only `solid` or `glass`.
- Bar keys live under `bar.main.*`, dock keys under `dock.*`. Names differ between bar and dock (the dock has `radius`, not `corner_radius`; `edge_margin` is `margin_edge`).
- Never `sed` config.toml blindly: a pattern can hit a `[plugin_settings."..."]` header.
- Do not leave probe values in a test session's state layer. Deleting `settings.toml` also drops enabled plugins, so check `bxos config diff` first.

## Defaults

Bar fully transparent with a legibility rule (icons keep contrast), dock transparent, bar-position changes through `appearance bar position`. Appearance settings act at once, no `--yes`. Do not overwrite a drifted config: run `bxos config diff` first.
