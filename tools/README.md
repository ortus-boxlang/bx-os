# tools

Developer tools for working on BxRig. **Nothing here ships in the product or runs on a user's machine.** The installer, `bxrig` and the tests never need this folder, except the formatter and the generators that CI runs.

Do not confuse it with `scripts/`, which holds the shell scripts people run to set up, build and format the repository.

## Direction

The tools are being rewritten as BoxLang scripts (`tools/NAME.bxs`, run with `boxlang tools/NAME.bxs` or MatchBox), so the repository needs no Python. Until each one is ported it stays as it is. The terminal recorders move after the `bx-tui` module (PTY and terminal emulation for BoxLang) exists.

## Inventory

| Tool | What it does | Run it | Needs | Called by | Status |
|---|---|---|---|---|---|
| `format.py` | Formats every source file: tabs for indentation, LF, one final newline, no trailing spaces, standard JSON layout. | `bash scripts/format.sh` (write) or `bash scripts/format.sh --check` (CI) | Python 3 (standard library) | `scripts/format.sh`, `bootstrap/gen-assets.sh`, `gen-docs.sh`, `gen-version.sh`; CI job 1 on every pull request | In use. Port to BXS first (it is on the critical path). |
| `gen-icon-theme.py` | Generates the BxRig icon theme (SVGs, `index.theme`, licence, `manifest.json`) from the Phosphor glyphs in `assets/icons/phosphor/`, then renders the PNGs. | `python3 tools/gen-icon-theme.py [--no-png \| --check \| --report]` | Python 3, plus `render-icon-theme.js` for the PNGs | `bootstrap/gen-assets.sh --check`, `tests/icon-theme-assets-test.sh` | In use. Port to BXS. |
| `render-icon-theme.js` | Renders the icon theme SVGs to PNG at 16 to 256 px. | Run by `gen-icon-theme.py` (not by hand) | node, Playwright, Chrome | `gen-icon-theme.py` | In use. Replace with `bx-playwright` when `gen-icon-theme` is ported. |
| `gen-brand-pixels.py` | Turns `assets/brand/bxrig-laptop.png` into `src/bxrig/BrandPixels.bx` (the logo drawn in the terminal). | `python3 tools/gen-brand-pixels.py` | Pillow | The header of the generated `BrandPixels.bx` | In use, run when the logo changes. Port to BXS. |
| `gen-wallpapers.py` | Draws the theme wallpapers (procedural). | `python3 tools/gen-wallpapers.py`, then `bash bootstrap/gen-assets.sh` to reindex (see `assets/wallpapers/README.md`) | numpy, Pillow | `assets/wallpapers/README.md` | In use, run when a theme or wallpaper changes. Port to BXS. |
| `gen-contrast-wallpapers.py` | Plain wallpapers for the accessible themes (contrast, colourblind). | `python3 tools/gen-contrast-wallpapers.py` | Pillow | `assets/wallpapers/README.md` | In use. Port to BXS. |
| `gen-retro-wallpaper.py` | The 80s synthwave wallpaper of the retro theme. | `python3 tools/gen-retro-wallpaper.py` | numpy, Pillow | `assets/wallpapers/README.md` | In use. Port to BXS. |
| `record-term.py` | Records a terminal command to a clip for the docs and pull requests. | `python3 tools/record-term.py --help` | Pillow, pyte, ffmpeg | `docs/developer/release-and-docs.md` | In use. Moves to `bx-tui`. |
| `record-wizard.py` | Records the setup wizard. | `python3 tools/record-wizard.py --bin dist/bxrig --out /tmp/rec` | Pillow, pyte, ffmpeg | `docs/developer/wizard-pages.md` | In use. Moves to `bx-tui`. |
| `record-timemachine.py` | Records the backups timeline demo (`--demo`). | `python3 tools/record-timemachine.py --help` | Pillow, pyte, ffmpeg | `docs/architecture/COMMAND-CONTRACT.md` | In use. Moves to `bx-tui`. |
| `record-controlcenter.py` | Records the Control Center. | `python3 tools/record-controlcenter.py --help` | Pillow, pyte, ffmpeg | A comment in `record-term.py` only | Little used. The four recorders share one renderer and become one tool in `bx-tui`. |

## Removed

The one-time migration scripts `infer-command-flags.py`, `use-command-spec-usage.py`, `migrate-test-to-harness.py` and `name-exit-codes.py` did their job (items F13, F23 and F25 in `docs/architecture/CODE-REVIEW.md`) and were deleted. They are in git history.

## Python elsewhere

These also use Python and are not in `tools/`:

- `scripts/preview-login-theme.py`: previews a login theme (PySide6).
- `tests/lib/pty_ready.py` and small inline Python in a few `tests/*.sh`: drive a pseudo-terminal in tests.

## Adding a tool

1. Write it as `tools/NAME.bxs` with a DocBox block on every function (see `AGENTS.md`), reading options with `CLIGetArgs()`.
2. Add a row to the table above: what it does, the exact command, what it needs, who calls it.
3. If CI or a test calls it, list that file in the row so nobody deletes a tool that is still in use.
