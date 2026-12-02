# BxRig wallpapers

`manifest.json` is the single source of truth for the wallpaper library. It describes collections, titles, theme associations, defaults, dimensions and SHA-256 hashes.

## Layout

- `bxrig-themes/` contains one clearly named default WebP for every bundled theme.
- `bxrig/` contains every other BxRig-owned wallpaper, including signature artwork and generated extras.
- The other directories are themed BxRig collections.
- The bootstrap installer copies the manifest and all bundled WebP files to `~/.local/share/bxrig/wallpapers/`.

Bundled wallpapers are not duplicated into `~/Pictures`. User wallpapers may still live in `~/Pictures` and are listed by the appearance commands.

The optional Omarchy collection is not part of the bootstrap download. Install it later with:

```text
bxrig assets wallpapers install omarchy --yes
```

## Generating wallpapers

The generated BxRig scenes are drawn by code:

```bash
python3 tools/gen-wallpapers.py
python3 tools/gen-contrast-wallpapers.py
python3 tools/gen-retro-wallpaper.py
bash bootstrap/gen-assets.sh
```

The generated scenes use the palettes in `assets/themes/`. The wallpaper files are WebP and remain outside the compiled binary. `bootstrap/gen-assets.sh` runs the BoxLang reindex task and regenerates the catalog metadata and hashes.

## Catalog tasks

The `box.json` scripts provide the maintenance interface. Add, move, remove and default automatically reindex after changing the catalog:

```bash
box run-script scriptName=wallpaper:add file=/tmp/new-scene.webp collection=bxrig title="New Scene"
box run-script scriptName=wallpaper:move id=bxrig/new-scene.webp to=bxrig/renamed-scene.webp
box run-script scriptName=wallpaper:remove id=bxrig/renamed-scene.webp
box run-script scriptName=wallpaper:default theme=nord id=bxrig/bxrig-aurora.webp
```

Reconcile manual file changes and validate without changing anything:

```bash
box run-script wallpaper:reindex
box run-script wallpaper:check
```

Reindex discovers new WebP files, refreshes dimensions and hashes, and removes stale non-default records. A theme's default cannot be removed without `replace=<other-wallpaper-id>`. The optional `installed=true` remove flag also removes the installed XDG copy.

The catalog tasks run in BoxLang; no Python or JSON/hash editing is needed. Every shipped theme must have exactly one entry in the manifest's `defaults` map.
