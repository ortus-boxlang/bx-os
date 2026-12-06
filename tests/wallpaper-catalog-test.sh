#!/usr/bin/env bash
# BoxLang wallpaper catalog tasks: add, move, defaults, remove and reindex in a temporary checkout.
# Usage: wallpaper-catalog-test.sh [binary]
. "$(dirname "$0")/lib/harness.sh"
command -v boxlang >/dev/null 2>&1 || fail 'BoxLang is required for the wallpaper catalog tasks'
fixture="$tmp/fixture"
mkdir -p "$fixture/assets" "$fixture/src/bxrig"
cp -a "$root/assets/wallpapers" "$fixture/assets/"
cp -a "$root/assets/themes" "$fixture/assets/"
cp "$root/src/bxrig/WallpaperData.bx" "$fixture/src/bxrig/"
run() { BXRIG_WALLPAPER_ROOT="$fixture" boxlang "$root/scripts/wallpapers.bxs" "$@"; }
manifest="$fixture/assets/wallpapers/manifest.json"
image="$root/assets/wallpapers/bxrig/bxrig-tron.webp"
run validate >/dev/null
( cd "$root" && BXRIG_WALLPAPER_ROOT="$fixture" box run-script wallpaper:check >/dev/null ) || fail 'CommandBox wallpaper:check alias failed'
before_manifest="$(sha256sum "$manifest")"
before_data="$(sha256sum "$fixture/src/bxrig/WallpaperData.bx")"
run validate >/dev/null
[[ "$(sha256sum "$manifest")" == "$before_manifest" && "$(sha256sum "$fixture/src/bxrig/WallpaperData.bx")" == "$before_data" ]] || fail 'check changed files'

cp "$image" "$tmp/new-scene.webp"
run add --file="$tmp/new-scene.webp" --collection=bxrig --title='Test Scene' --theme=nord >/dev/null
[[ -f "$fixture/assets/wallpapers/bxrig/new-scene.webp" ]] || fail 'add did not copy the image'
grep -q 'bxrig/new-scene.webp' "$manifest" || fail 'add did not index the image'
run validate >/dev/null

run move --id=bxrig/new-scene.webp --to=bxrig/moved-scene.webp >/dev/null
[[ ! -e "$fixture/assets/wallpapers/bxrig/new-scene.webp" && -f "$fixture/assets/wallpapers/bxrig/moved-scene.webp" ]] || fail 'move did not rename the image'
grep -q 'bxrig/moved-scene.webp' "$manifest" || fail 'move did not update the manifest'
run validate >/dev/null

run default --theme=nord --id=bxrig/moved-scene.webp >/dev/null
jq -e '.defaults.nord == "bxrig/moved-scene.webp"' "$manifest" >/dev/null || fail 'default was not assigned'
run validate >/dev/null

run remove --id=bxrig/moved-scene.webp --replace=masters-of-the-sky/05-phantom-x.webp >/dev/null
[[ ! -e "$fixture/assets/wallpapers/bxrig/moved-scene.webp" ]] || fail 'default image was not removed'
jq -e '.defaults.nord == "masters-of-the-sky/05-phantom-x.webp"' "$manifest" >/dev/null || fail 'default replacement was not retained'
run validate >/dev/null

run remove --id=bxrig-themes/nord.webp >/dev/null
[[ ! -e "$fixture/assets/wallpapers/bxrig-themes/nord.webp" ]] || fail 'ordinary image was not removed'
run validate >/dev/null

cp "$image" "$fixture/assets/wallpapers/bxrig/unlisted.webp"
run reindex >/dev/null
grep -q 'bxrig/unlisted.webp' "$manifest" || fail 'reindex did not discover an unlisted image'
rm "$fixture/assets/wallpapers/bxrig/unlisted.webp"
run reindex >/dev/null
! grep -q 'bxrig/unlisted.webp' "$manifest" || fail 'reindex did not remove a stale image'
run validate >/dev/null

# A missing default is a guarded error, not a silent catalog rewrite.
rm "$fixture/assets/wallpapers/bxrig-themes/bxrig.webp"
[[ "$(code reindex)" == 1 ]] || fail 'a missing default was accepted'
echo 'wallpaper catalog tests passed'
