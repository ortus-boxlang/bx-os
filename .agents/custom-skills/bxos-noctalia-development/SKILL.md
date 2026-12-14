---
name: bxos-noctalia-development
description: Develop and debug BxOS's Noctalia widgets, panels, manifests, and generated configuration.
---

# BxOS Noctalia Development

## Source and deployment

- Edit plugin sources in `src/resources/templates/noctalia-plugins/<plugin>/`.
- Plugin files are installed under `~/.local/share/noctalia/plugins/<plugin>/`.
- Build the binary before applying template changes:

```bash
scripts/dev-build.sh
bash bootstrap/install.sh binary --yes --force --binary "$PWD/dist/bxos"
```

- Apply one changed managed plugin explicitly when needed:

```bash
bxos config apply noctalia-plugin-<plugin>-<file> --yes
noctalia msg config-reload
```

- `bxos refresh noctalia` does not necessarily rewrite every plugin entry. Use `bxos config list` to find the exact managed name. Use `--force` only when the installed file is drifted and overwriting it is intentional.

## Panel conventions

- Use an attached drawer for a bar action. It opens near the clicked widget:
  `placement = "attached"`, `position = "auto"`, `open_near_click = true`. The middle island keeps its attached cards centered under the bar:
  `placement = "attached"`, `position = "top_center"`. Noctalia draws the slide-down and the frame; round only your own content inside it.
- Add a separate `panel-window` entry for detach/window mode. The same script can detect window mode with `bxos.isWindow()`.
- Add `bxos.windowButtons({ plugin = "bxos/name", panel = "panel" })` to headers so users can detach and dock.
- Use `noctalia.getSetting("...")` for effective Noctalia configuration. `noctalia.getConfig("...")` reads only declared plugin settings.
- Runtime persistent settings use `noctalia msg config-set PATH VALUE`; the settings layer in `~/.local/state/noctalia/settings.toml` overrides `~/.config/noctalia/config.toml`.
- A panel that starts an async fetch must set its loading state before the first render; otherwise an empty result can incorrectly display “Nothing matches.”

## Common fixes

- Use explicit `width` and `height` on images; a height-only QR/image node can collapse horizontally.
- Use `ui.progress` or a loading label while CLI data is being fetched.
- Keep panel caches in the CLI/state layer when Noctalia recreates the panel script on every open.
- Use `F5` or a visible Refresh button for force-refresh behavior.
- Validate bar actions against the actual Noctalia IPC command. A generic BxOS CLI picker is not the same as a Noctalia viewer panel.
- Menu actions that should stay in the shell use `exec` and a panel IPC target; `term` intentionally opens a terminal. If a menu row unexpectedly opens a terminal, inspect its `MenuTree.bx` entry kind first.
- A plugin panel target is only available when its plugin is installed and enabled. Check `noctalia msg plugins list`, then use the exact `author/plugin:panel` id from the manifest.
- Keep shared `bxos.luau`, `kit.luau`, and `framework.luau` identical between BxOS plugins when the repository tests require it.

## Validation

Run the plugin-specific MatchBox test from `src/` when one exists. Structural tests may pass before later test code reaches an unrelated MatchBox resource error such as missing `resourceRead`; report that separately from the changed plugin behavior.

## Read the current Noctalia docs

Check https://docs.noctalia.dev/noctalia/ (bar, dock, ipc/surfaces, configuration) before claiming a setting or command does not exist, and compare the installed version with the docs version. Related skills: `bxos-connect-plugin`, `bxos-appearance-settings`, `bxos-boxlang-gotchas`, `bxos-session-testing`.
