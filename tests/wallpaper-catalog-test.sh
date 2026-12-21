#!/usr/bin/env bash
# BoxLang wallpaper catalog tasks: add, move, defaults, remove and reindex in a temporary checkout.
# Usage: wallpaper-catalog-test.sh [binary]
. "$(dirname "$0")/lib/harness.sh"
command -v boxlang >/dev/null 2>&1 || fail 'BoxLang is required for the wallpaper catalog tasks'
fixture="$tmp/fixture"
mkdir -p "$fixture/assets" "$fixture/src/bxos/models/wallpaper" "$fixture/src/resources"
cp -a "$root/assets/wallpapers" "$fixture/assets/"
cp -a "$root/src/resources/themes" "$fixture/src/resources/"
cp "$root/src/bxos/models/wallpaper/WallpaperData.bx" "$fixture/src/bxos/models/wallpaper/"
run() { BXOS_WALLPAPER_ROOT="$fixture" boxlang "$root/scripts/wallpapers.bxs" "$@"; }
manifest="$fixture/assets/wallpapers/manifest.json"
image="$root/assets/wallpapers/bxos/bxos-tron.webp"
run validate >/dev/null
( cd "$root" && BXOS_WALLPAPER_ROOT="$fixture" box run-script wallpaper:check >/dev/null ) || fail 'CommandBox wallpaper:check alias failed'
before_manifest="$(sha256sum "$manifest")"
before_data="$(sha256sum "$fixture/src/bxos/models/wallpaper/WallpaperData.bx")"
run validate >/dev/null
[[ "$(sha256sum "$manifest")" == "$before_manifest" && "$(sha256sum "$fixture/src/bxos/models/wallpaper/WallpaperData.bx")" == "$before_data" ]] || fail 'check changed files'

cp "$image" "$tmp/new-scene.webp"
run add --file="$tmp/new-scene.webp" --collection=bxos --title='Test Scene' --theme=nord >/dev/null
[[ -f "$fixture/assets/wallpapers/bxos/new-scene.webp" ]] || fail 'add did not copy the image'
grep -q 'bxos/new-scene.webp' "$manifest" || fail 'add did not index the image'
run validate >/dev/null

run move --id=bxos/new-scene.webp --to=bxos/moved-scene.webp >/dev/null
[[ ! -e "$fixture/assets/wallpapers/bxos/new-scene.webp" && -f "$fixture/assets/wallpapers/bxos/moved-scene.webp" ]] || fail 'move did not rename the image'
grep -q 'bxos/moved-scene.webp' "$manifest" || fail 'move did not update the manifest'
run validate >/dev/null

run default --theme=nord --id=bxos/moved-scene.webp >/dev/null
jq -e '.defaults.nord == "bxos/moved-scene.webp"' "$manifest" >/dev/null || fail 'default was not assigned'
run validate >/dev/null

run remove --id=bxos/moved-scene.webp --replace=masters-of-the-sky/05-phantom-x.webp >/dev/null
[[ ! -e "$fixture/assets/wallpapers/bxos/moved-scene.webp" ]] || fail 'default image was not removed'
jq -e '.defaults.nord == "masters-of-the-sky/05-phantom-x.webp"' "$manifest" >/dev/null || fail 'default replacement was not retained'
run validate >/dev/null

run remove --id=bxos-themes/nord.webp >/dev/null
[[ ! -e "$fixture/assets/wallpapers/bxos-themes/nord.webp" ]] || fail 'ordinary image was not removed'
run validate >/dev/null

cp "$image" "$fixture/assets/wallpapers/bxos/unlisted.webp"
run reindex >/dev/null
grep -q 'bxos/unlisted.webp' "$manifest" || fail 'reindex did not discover an unlisted image'
rm "$fixture/assets/wallpapers/bxos/unlisted.webp"
run reindex >/dev/null
! grep -q 'bxos/unlisted.webp' "$manifest" || fail 'reindex did not remove a stale image'
run validate >/dev/null

# A missing default is a guarded error, not a silent catalog rewrite.
rm "$fixture/assets/wallpapers/golden-horizons/04-the-last-light.webp"
[[ "$(code reindex)" == 1 ]] || fail 'a missing default was accepted'
echo 'wallpaper catalog tests passed'
