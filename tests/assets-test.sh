#!/usr/bin/env bash
# `bxos assets list|install`: the embedded images land byte for byte. Usage: assets-test.sh [binary]
. "$(dirname "$0")/lib/harness.sh"
export BXOS_WALLPAPER_DIR="$root/assets/wallpapers" BXOS_BASE_URL=http://127.0.0.1:9   # the theme wallpapers come from the checkout, never the network
mkdir -p "$tmp/bin" "$tmp/home"
stub_id
run() { env HOME="$tmp/home" PATH="$tmp/bin:$PATH" "$@"; }
run "$binary" assets list | grep -q 'logo.png -> ' || fail 'list shows the targets'
run "$binary" assets list --json | jq -e '(.data.assets | length) == 15' >/dev/null || fail 'list --json'
[[ "$(code "$binary" assets install)" == 2 ]] || fail 'install without --yes exits 2'
[[ "$(code "$binary" assets install --dry-run)" == 0 ]] || fail 'dry run exits 0'
[[ ! -e "$tmp/home/Pictures" ]] || fail 'plan or dry run wrote files'
[[ "$(MOCK_UID=0 code "$binary" assets install --yes)" == 4 ]] || fail 'root exits 4'
# without the install bundle there is nothing to write: exit 4 with the way out
[[ "$(BXOS_ASSETS_DIR="$tmp/none" code "$binary" assets install --yes)" == 4 ]] || fail 'no bundle exits 4'
msg="$(BXOS_ASSETS_DIR="$tmp/none" run "$binary" assets install --yes 2>&1 || true)"; [[ "$msg" == *'installer again'* ]] || fail 'no bundle says how to get it'
[[ "$(code "$binary" assets install --yes)" == 0 ]] || fail 'install --yes exits 0'
[[ -f "$tmp/home/.local/share/bxos/wallpapers/manifest.json" ]] || fail 'wallpaper manifest was installed'
[[ "$(find "$tmp/home/.local/share/bxos/wallpapers" -name '*.webp' | wc -l)" == 98 ]] || fail 'the full wallpaper library was installed'
cmp "$tmp/home/.local/share/bxos/wallpapers/bxos-themes/bxos-cyan.webp" "$root/assets/wallpapers/bxos-themes/bxos-cyan.webp" || fail 'the wallpaper differs from the source image'
[[ ! -e "$tmp/home/Pictures/BxOS" ]] || fail 'wallpapers were not duplicated into Pictures'
for sz in 16 24 32 48 64 128 256; do
	cmp "$tmp/home/.local/share/icons/hicolor/${sz}x${sz}/apps/bxos.png" "$root/assets/icons/$sz.png" || fail "icon $sz differs"
done
cmp "$tmp/home/.local/share/icons/hicolor/scalable/apps/bxos.svg" "$root/assets/icons/bxos.svg" || fail 'scalable icon differs'
# the bar plates (logo button and Launchpad grid) land in ~/.local/share/bxos/plates, not in the icon theme
for f in bxos-menu.svg bxos-menu.png bxos-grid.svg bxos-grid.png bxos-boxy.svg; do
	cmp "$tmp/home/.local/share/bxos/plates/$f" "$root/assets/icons/plates/$f" || fail "plate $f differs"
done
[[ -z "$(find "$tmp/home/.local/share/icons" -name '*plate*' -o -name 'bxos-menu*' -o -name 'bxos-grid*.png')" ]] || fail 'a plate went into the icon theme'
run "$binary" appearance bar layout standard >/dev/null   # writes the dock entry through ensurePlates
cmp "$tmp/home/.local/share/icons/hicolor/scalable/apps/bxos-grid.svg" "$root/assets/icons/plates/bxos-grid.svg" || fail 'the dock Apps icon is the teal grid'
grep -qx 'Icon=bxos-grid' "$tmp/home/.local/share/applications/bxos-apps.desktop" || fail 'the dock entry uses the grid icon'
grep -qx 'Exec=bxos tour open' "$tmp/home/.local/share/applications/bxos-tour.desktop" || fail 'the launcher entry BxOS Tour opens the tour'
run "$binary" assets list | grep -q 'plates/bxos-grid.svg' || fail 'list shows the grid plate'
# a file the user replaced in the managed library is kept
echo mine > "$tmp/home/.local/share/bxos/wallpapers/bxos-themes/bxos.webp"
[[ "$(code "$binary" assets install --yes)" == 0 ]] || fail 're-run exits 0'
[[ "$(cat "$tmp/home/.local/share/bxos/wallpapers/bxos-themes/bxos.webp")" == mine ]] || fail 'a changed wallpaper was overwritten'
[[ -z "$(find "$tmp/home" -name '*.b64' -print)" ]] || fail 'temp .b64 left behind'
echo "assets tests passed"
