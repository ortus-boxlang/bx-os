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

The generated scenes use the palettes in `assets/themes/`. The wallpaper files are WebP and remain outside the compiled binary. `bootstrap/gen-assets.sh` validates the manifest and regenerates the catalog metadata and hashes.

To add a collection image, add the WebP file to its collection directory and add its complete record to `manifest.json`. Every shipped theme must have exactly one entry in the manifest's `defaults` map.
