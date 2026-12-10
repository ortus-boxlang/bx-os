# Icon sets

Six collections ship with BxOS, and `bxos appearance icons list` shows them. The four with templates travel in the release bundle (`bootstrap/install.sh` copies this folder to `~/.local/share/bxos/icon-sets`, like the wallpapers); `papirus` and `fluent` are system packages.

| Set | What it is | Source |
|---|---|---|
| `bxos` | Our set: glass-style icons tinted from several theme colours, 182 names | `assets/icons/sets/bxos`, made by `tools/gen-icon-sets.py` |
| `bxos-tiles` | The same 182 icons on a frosted glass tile, the mark at 65% of the tile | `assets/icons/sets/bxos-tiles`, made by `tools/gen-icon-sets.py` from the `bxos` set |
| `papercraft` | Flat paper cut-outs with a hard shadow, drawn in the theme's colours | Omarchy, used as is |
| `arcade` | Pixel art in the theme's colours | Omarchy, used as is |
| `papirus` | The Papirus icon theme | System package, installed on request, not shipped |
| `fluent` | The Fluent icon theme | System package, installed on request, not shipped |

The `bxos` set has three sources: icons we draw (`tools/bxos_icon_art.py`), Microsoft's Fluent colour icons (MIT, `assets/icons/fluent-color`),
and Omarchy's Papercraft drawings restyled with our tint and soft shadows. Names carry no `omarchy-` prefix; `bxos/aliases.json` maps them
to the names other packages ask for.

`papercraft` and `arcade` are copied unchanged from Omarchy's `icons/` folder (commit in `.upstream-commit`).
Omarchy is MIT licensed, Copyright (c) David Heinemeier Hansson; the licence text is in `LICENSE-Omarchy-MIT.txt`.
The rest of this folder is Apache 2.0, Copyright Ortus Solutions and Luis Majano.
Inspired by Omarchy's icon sets, and thank you to them for the idea and the art.

A `*.svg.tpl` file is an icon named after the `Icon=` of a desktop entry, with colour placeholders such as `{{ icon_main }}`
that `bxos appearance icons` fills from the active theme (see `IconPalette` and `IconRecolor`).

Placeholders: `{{ icon_ROLE }}` with ROLE one of main, main_end, mark, paper, body, edge, ink, shadow, contrast, red, orange, yellow, green, cyan, blue
(add `_hi` to mix 45% toward white, `_lo` to mix 28% toward black), `{{ icon_body_hi }}`, `{{ icon_shadow_soft }}`, `{{ brand #hex }}` (a brand colour toned down toward the theme)
and `{{ shift #hex }}` (a hue turned to the theme's blue). A theme can set any role itself with `icon_main = "#rrggbb"` in its colors.toml.
Sets you install with `bxos appearance icons install` live in `~/.local/share/bxos/icon-sets-user`.
