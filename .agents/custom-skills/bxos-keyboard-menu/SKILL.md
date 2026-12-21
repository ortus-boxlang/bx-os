---
name: bxos-keyboard-menu
description: Design, implement, and troubleshoot BxOS keyboard-layout management, menu integration, XKB discovery, Mac-style shortcuts, xremap, and the Noctalia shortcut viewer.
---

# BxOS Keyboard and Menu

## Ownership map

- `src/bxos/models/keys/KeyboardCatalog.bx` reads system XKB layouts and variants from `evdev.lst` or `base.lst`.
- `src/bxos/models/install/StarterOptions.bx` exposes that catalog to setup and validation.
- `src/bxos/models/input/DesktopFeel.bx` validates and writes layout state.
- `src/bxos/ui/app/MenuTree.bx` owns the `Setup > Keyboard` menu entries.
- `src/bxos/ui/app/MenuState.bx` marks current menu choices, including Mac-style keys.
- `src/bxos/models/keys/Shortcuts.bx` renders the Hyprland and xremap shortcut layers.
- `src/resources/templates/noctalia-plugins/launcher/` contains the Noctalia keyboard-layout panel when the action must stay inside the menu.

Persistent layout state is `~/.config/bxos/desktop.json`; generated Hyprland input is `~/.config/bxos/theme/desktop.lua`. Do not hand-edit the generated Lua file.

## Layout UX

The intended path is:

```text
BxOS menu → Setup → Keyboard → Keyboard layouts
```

This must open a Noctalia panel, not a terminal. Use a menu `exec` action targeting the enabled plugin panel. A `term` action is only appropriate for a true terminal workflow such as a TUI or sudo prompt.

The panel should:

- fetch `bxos input layouts status --json`;
- show readable labels from `data.catalog`, not only IDs;
- keep current layouts checked;
- allow multiple layouts and variants, including Portuguese (`pt`, `br`) and Brazilian variants;
- preserve selection order, with the first layout as default;
- prevent removing the final layout;
- apply with `bxos input layouts ID,ID...` and show loading/error/result state.

Do not hard-code a short language list when the system XKB catalog is available. Keep the existing CLI list form as a scripting fallback.

## Shortcut rules

Existing intended shortcuts are:

- Traditional style: `Super+I` next, `Super+Shift+I` previous.
- Mac style on a PC keyboard: `Super+Alt+I` next, `Super+Alt+Shift+I` previous.

`Super+I` is also the Mac-style italic remap in applications, and xremap swaps left Alt and Super on a PC keyboard. These layers can interact. Before changing a shortcut, inspect all three sources:

```bash
bxos keys show
bxos keys conflicts
hyprctl binds -j
cat ~/.config/xremap/config.yml
```

The Hyprland binding must remain a direct layout command such as:

```text
hyprctl switchxkblayout all next
hyprctl switchxkblayout all prev
```

Do not invent internal F-key translations unless a reproducible xremap bug proves they are necessary. They can make the displayed shortcut differ from the actual compositor binding and are difficult to diagnose. Preserve the existing direct binding first, then fix the exact xremap collision.

The XKB `grp:alt_shift_toggle` option is an independent layout switch. If it is enabled, Alt+Shift changes layouts before the BxOS shortcut is considered. Decide explicitly whether that legacy switch is wanted; do not silently add or remove it while debugging another shortcut.

After changing shortcut source:

```bash
scripts/dev-build.sh
install -m 755 dist/bxos ~/.local/bin/bxos
bxos keys apply --yes
systemctl --user restart xremap.service
hyprctl reload
xremap --validate-config ~/.config/xremap/config.yml
```

## Mac-style status

The Setup > Keyboard menu has separate Mac-style on/off actions. `MenuState.current()` must expose the saved `KeyStyle` state and mark only the active action. A menu with two unmarked actions is ambiguous.

## Tests and checks

Run the focused tests from the repository root:

```bash
(cd src && matchbox ../tests/desktop_feel_test.bxs)
(cd src && matchbox ../tests/keyboard_catalog_test.bxs)
(cd src && matchbox ../tests/shortcuts_test.bxs)
git diff --check
```

When a UI action appears to do nothing, verify in order: source menu tree, installed binary, installed Noctalia plugin, enabled plugin list, panel IPC name, and the effective Noctalia state layer.
