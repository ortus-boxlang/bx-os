# Icon sets

Four sets ship with BxOS. `bxos appearance icons list` shows them.

| Set | What it is | Source |
|---|---|---|
| `bxos` | The BxOS icons over Papirus-Dark (our own style A tile and glyph) | `assets/icons/theme/` |
| `papercraft` | Flat paper cut-outs with a hard shadow, drawn in the theme's colours | Omarchy, used as is |
| `arcade` | Pixel art in the theme's colours | Omarchy, used as is |
| `glasswork` | Frosted glass tiles in the theme's colours | BxOS |

`papercraft` and `arcade` are copied unchanged from Omarchy's `icons/` folder (commit in `.upstream-commit`).
Omarchy is MIT licensed, Copyright (c) David Heinemeier Hansson; the licence text is in `LICENSE-Omarchy-MIT.txt`.
The rest of this folder is Apache 2.0, Copyright Ortus Solutions and Luis Majano.
Inspired by Omarchy's icon sets, and thank you to them for the idea and the art.

A `*.svg.tpl` file is an icon named after the `Icon=` of a desktop entry, with colour placeholders such as `{{ icon_main }}`
that `bxos appearance icons` fills from the active theme (see `IconPalette` and `IconRecolor`).
