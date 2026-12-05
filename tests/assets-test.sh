#!/usr/bin/env bash
# `bxrig assets list|install`: the embedded images land byte for byte. Usage: assets-test.sh [binary]
. "$(dirname "$0")/lib/harness.sh"
export BXRIG_WALLPAPER_DIR="$root/assets/wallpapers" BXRIG_BASE_URL=http://127.0.0.1:9   # the theme wallpapers come from the checkout, never the network
mkdir -p "$tmp/bin" "$tmp/home"
stub_id
run() { env HOME="$tmp/home" PATH="$tmp/bin:$PATH" "$@"; }
run "$binary" assets list | grep -q 'logo.png -> ' || fail 'list shows the targets'
run "$binary" assets list --json | jq -e '(.data.assets | length) == 15' >/dev/null || fail 'list --json'
[[ "$(code "$binary" assets install)" == 2 ]] || fail 'install without --yes exits 2'
[[ "$(code "$binary" assets install --dry-run)" == 0 ]] || fail 'dry run exits 0'
[[ ! -e "$tmp/home/Pictures" ]] || fail 'plan or dry run wrote files'
[[ "$(MOCK_UID=0 code "$binary" assets install --yes)" == 4 ]] || fail 'root exits 4'
[[ "$(code "$binary" assets install --yes)" == 0 ]] || fail 'install --yes exits 0'
[[ -f "$tmp/home/.local/share/bxrig/wallpapers/manifest.json" ]] || fail 'wallpaper manifest was installed'
[[ "$(find "$tmp/home/.local/share/bxrig/wallpapers" -name '*.webp' | wc -l)" == 98 ]] || fail 'the full wallpaper library was installed'
cmp "$tmp/home/.local/share/bxrig/wallpapers/bxrig-themes/bxrig-cyan.webp" "$root/assets/wallpapers/bxrig-themes/bxrig-cyan.webp" || fail 'the wallpaper differs from the source image'
[[ ! -e "$tmp/home/Pictures/BxRig" ]] || fail 'wallpapers were not duplicated into Pictures'
for sz in 16 24 32 48 64 128 256; do
	cmp "$tmp/home/.local/share/icons/hicolor/${sz}x${sz}/apps/bxrig.png" "$root/assets/icons/$sz.png" || fail "icon $sz differs"
done
cmp "$tmp/home/.local/share/icons/hicolor/scalable/apps/bxrig.svg" "$root/assets/icons/bxrig.svg" || fail 'scalable icon differs'
# the bar plates (logo button and Launchpad grid) land in ~/.local/share/bxrig/plates, not in the icon theme
for f in bxrig-menu.svg bxrig-menu.png bxrig-grid.svg bxrig-grid.png bxrig-boxy.svg; do
	cmp "$tmp/home/.local/share/bxrig/plates/$f" "$root/assets/icons/plates/$f" || fail "plate $f differs"
done
[[ -z "$(find "$tmp/home/.local/share/icons" -name '*plate*' -o -name 'bxrig-menu*' -o -name 'bxrig-grid*.png')" ]] || fail 'a plate went into the icon theme'
run "$binary" appearance bar layout standard >/dev/null   # writes the dock entry through ensurePlates
cmp "$tmp/home/.local/share/icons/hicolor/scalable/apps/bxrig-grid.svg" "$root/assets/icons/plates/bxrig-grid.svg" || fail 'the dock Apps icon is the teal grid'
grep -qx 'Icon=bxrig-grid' "$tmp/home/.local/share/applications/bxrig-apps.desktop" || fail 'the dock entry uses the grid icon'
run "$binary" assets list | grep -q 'plates/bxrig-grid.svg' || fail 'list shows the grid plate'
# a file the user replaced in the managed library is kept
echo mine > "$tmp/home/.local/share/bxrig/wallpapers/bxrig-themes/bxrig.webp"
[[ "$(code "$binary" assets install --yes)" == 0 ]] || fail 're-run exits 0'
[[ "$(cat "$tmp/home/.local/share/bxrig/wallpapers/bxrig-themes/bxrig.webp")" == mine ]] || fail 'a changed wallpaper was overwritten'
[[ -z "$(find "$tmp/home" -name '*.b64' -print)" ]] || fail 'temp .b64 left behind'
echo "assets tests passed"
