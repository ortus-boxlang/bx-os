#!/usr/bin/env bash
# Writes WallpaperData.bx from the single WebP catalog. Wallpaper files remain outside the binary and travel in the bootstrap bundle.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
command -v boxlang >/dev/null 2>&1 || { echo 'BoxLang is required to reindex the wallpaper catalog (install it with bvm)' >&2; exit 1; }
if [[ "${1:-}" == --check ]]; then
	boxlang "$root/scripts/wallpapers.bxs" validate
else
	boxlang "$root/scripts/wallpapers.bxs" reindex
fi

# the icon theme files travel in the install bundle (bxos.models.install.Bundle), so only their generator is checked here
if [[ "${1:-}" == --check ]]; then python3 "$root/tools/gen-icon-theme.py" --check; fi
