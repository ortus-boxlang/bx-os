---
name: bxrig-development-workflow
description: Build, install, test, and safely deploy BxRig changes from the development checkout.
---

# BxRig Development Workflow

## Build and install

From the repository root:

```bash
scripts/dev-build.sh
bash bootstrap/install.sh binary --yes --force --binary "$PWD/dist/bxrig"
```

`scripts/setup-local.sh --local` builds, installs the binary, wipes the BxRig and Noctalia config, Noctalia's live state (`settings.toml`) and caches, refreshes the installed plates and icon theme, applies (forces) the generated noctalia bar config, re-runs the wizard and restarts the desktop. Use it to see changed SVGs, layouts and settings on this machine; it does not run the packages/toolchains/PATH/core provisioning stages.

Use the development MatchBox configured in `.cache/dev.env`. If the build reports that MatchBox is missing, run the local setup workflow rather than silently using an incompatible compiler.

## Apply generated/plugin changes

- Generated Hyprland module: `bxrig keys apply --yes`, then `hyprctl reload`.
- A specific Noctalia plugin: `bxrig config apply NAME --yes`, then `noctalia msg config-reload`.
- Find exact managed names with `bxrig config list`.
- `bxrig refresh noctalia` handles selected Noctalia starter/settings work but is not a substitute for applying every plugin entry.
- For keyboard/menu changes, also verify the installed binary with `command -v bxrig`, then inspect `bxrig menu items`, `bxrig keys show`, and the installed Noctalia plugin under `~/.local/share/noctalia/plugins/`.

## Tests

- BoxLang tests run from `src/`, for example:

```bash
matchbox ../tests/shortcuts_test.bxs
matchbox ../tests/plugin_quick_power_test.bxs
```

- Shell integration tests use `dist/bxrig`, for example:

```bash
bash tests/hyprland-setup-test.sh dist/bxrig
bash tests/menu-test.sh dist/bxrig
```

- `git diff --check` is required before finishing.
- A source MatchBox test can pass its feature assertions and then fail later on the environment's missing `resourceRead`/`resourceList` helper. Treat that as a test-environment issue unless the changed feature failed first.

## Safety

- Do not reset, discard, or overwrite unrelated user changes.
- Never force-apply a drifted config without checking `bxrig config diff NAME`.
- Never print or request API keys. Use BxRig secrets/keyring mechanisms.
- Treat files already changed in the checkout or under `~/.config` and `~/.local/share` as user work. Inspect before replacing them.
