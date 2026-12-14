---
name: bxos-connect-plugin
description: Work on the bxos/connect Noctalia plugin (Network, Bluetooth, Volume, Power, Clipboard, Appearance, Date and time, Notifications, admin prompt, bar widgets).
---

# BxOS connect plugin

Source: `src/resources/templates/noctalia-plugins/connect/`. Manifest: `plugin.toml`. The starter test (`tests/plugin_connect_test.bxs`) counts the files, so adding a file means updating its count and its manifest check.

## Shape

- Panels read the CLI only. No logic in Luau: every value comes from a `bxos ... --json` command and every change runs a `bxos` command. If a panel needs something the CLI cannot say, add the CLI action first (with `--json`, a test, `cli.json`), then the panel.
- `store.luau` is the one state module: `store.get/set/quiet`, `store.data(key, fallback)`, `store.fetch(key, args, done)` (stores the JSON under a key and bumps `rev`), `store.apply(key, args, refresh)` (coalesced write, toasts only on failure), `store.toast`, `store.admin(args, opts)`.
- Each panel renders from the store and re-renders when `rev` changes: `panel.setWantsSecondTicks(true)` in `onOpen`, a `update()` that compares `store.get("rev")`, and `panel.setWantsSecondTicks(false)` in `onClose`. Without second ticks `update()` never runs.
- `bxos.luau`, `kit.luau`, `framework.luau` are the same files in every plugin. Change one, copy it to all.
- Every panel root sets `fill = "surface", radius = 20`. Attached panels inherit the bar's `background_opacity`, so a transparent bar makes a panel see-through without it.
- Rows do not wrap. Put at most three pills in a row and stack rows in a column.
- Settings with many knobs: a few basics, then a collapsed "More options" (state key `ap_more_<group>`, `nt_more`).

## Administrator actions

Anything that needs root calls `store.admin({ "time", "ntp", "on", "--yes" }, { label, ok, glyph })`. It checks `bxos admin status`; with no password needed it runs `bxos admin run`, otherwise it opens the centered prompt (`admin.luau`). The password goes to a mode 600 file in the runtime folder, `bxos admin run --password-file=` reads and deletes it. It is never on a command line and never kept. Mark such controls with a lock glyph and "Needs admin". Never open a terminal for sudo.

## Bar widgets

`bar_net`, `bar_eth`, `bar_bt`, `bar_vol`, `bar_upd`. The icon shape carries the state; no counts, no colour change. Updates use a small dot. A right click opens a menu panel (`netmenu`, `btmenu`) or acts (volume mutes).

## Checks

`scripts/format.sh --check`, `bootstrap/gen-docs.sh --check`, `git diff --check`, the plugin test, then the real panel in a real session (see `bxos-session-testing`).
