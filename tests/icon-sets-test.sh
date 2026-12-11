#!/usr/bin/env bash
# `bxos appearance icons list|set|next|random|redraw|preview|install|remove`: the six collections, drawn in the theme's colours into BxOS-Icons.
# Fake gsettings, xfconf-query, pacman, sudo, id. The shipped sets are copied from assets/icons/sets into the scratch data folder, like the installer does.
# Usage: icon-sets-test.sh BINARY
. "$(dirname "$0")/lib/harness.sh"
mkdir -p "$tmp/bin" "$tmp/home" "$tmp/cfg" "$tmp/data/bxos/icon-sets" "$tmp/data/icons/Papirus-Dark"; export LOG="$tmp/log"; : > "$LOG"
stub_id; stub_sudo_log
for t in gsettings xfconf-query; do printf '#!/usr/bin/env bash\necho "%s $*" >> "$LOG"\n' "$t" > "$tmp/bin/$t"; done
printf '[Icon Theme]\nName=Papirus-Dark\nDirectories=16x16/apps\n' > "$tmp/data/icons/Papirus-Dark/index.theme"
for s in bxos bxos-tiles papercraft arcade; do cp -r "$root/assets/icons/sets/$s" "$tmp/data/bxos/icon-sets/$s"; done
mkdir -p "$tmp/cfg/gtk-3.0"; printf '[Settings]\ngtk-theme-name=adw-gtk3-dark\n' > "$tmp/cfg/gtk-3.0/settings.ini"
chmod +x "$tmp/bin"/*
run() { env HOME="$tmp/home" XDG_DATA_HOME="$tmp/data" XDG_CACHE_HOME="$tmp/cache" BXOS_CONFIG_HOME="$tmp/cfg" BXOS_STATE_HOME="$tmp/state" BXOS_SHARE_DIR="$tmp/none" BXOS_SELF=/opt/bxos/bxos XDG_CURRENT_DESKTOP=XFCE PATH="$tmp/bin:$PATH" LOG="$LOG" "$@"; }
plan() { run "$@" || true; }
out="$tmp/data/icons/BxOS-Icons"
mkdir -p "$tmp/cfg/bxos"; printf '{"name":"tokyo-night","mode":"theme"}\n' > "$tmp/cfg/bxos/theme.json"

# list: six collections, the shipped four are available, fluent is not installed
run "$binary" appearance icons list --json | jq -e '[.data.sets[].id] == ["bxos","bxos-tiles","papercraft","arcade","papirus","fluent"]' >/dev/null || fail 'list ids'
run "$binary" appearance icons list --json | jq -e '(.data.sets | map(select(.id == "arcade"))[0].available) and (.data.sets | map(select(.id == "fluent"))[0].available | not) and (.data.sets | map(select(.id == "papirus"))[0].available)' >/dev/null || fail 'list availability'
[[ "$(run "$binary" appearance icons current)" == "bxos" ]] || fail "current: $(run "$binary" appearance icons current)"

# a plan writes nothing
[[ "$(code "$binary" appearance icons papercraft)" == 2 ]] || fail 'no --yes is a plan'
[[ ! -e "$out" ]] || fail 'a plan wrote the theme'
plan "$binary" appearance icons papercraft --json | jq -e '.exit == 2 and .data.theme == "BxOS-Icons"' >/dev/null || fail 'plan json'
[[ "$(code "$binary" appearance icons fluent --yes)" == 4 ]] || fail 'fluent not installed is a precondition (4)'
[[ "$(code "$binary" appearance icons nonesuch --yes)" == 2 ]] || fail 'unknown set is usage (2)'

# set: the theme is drawn in the active theme's colours (tokyo-night blue is #7aa2f7), no placeholder left
[[ "$(code "$binary" appearance icons papercraft --yes)" == 0 ]] || fail "set papercraft: $(run "$binary" appearance icons papercraft --yes 2>&1 | tail -3)"
grep -q '^Inherits=BxOS,Papirus-Dark,hicolor$' "$out/index.theme" || fail 'index.theme inherits'
[[ "$(ls "$out/scalable/apps" | wc -l)" -ge 182 ]] || fail "icons drawn: $(ls "$out/scalable/apps" | wc -l)"
! grep -rqF '{{' "$out/scalable/apps" || fail 'a placeholder is left'
grep -qx 'gtk-icon-theme-name=BxOS-Icons' "$tmp/cfg/gtk-3.0/settings.ini" || fail 'gtk setting'
grep -qF 'gsettings set org.gnome.desktop.interface icon-theme BxOS-Icons' "$LOG" || fail 'gsettings'
[[ "$(run "$binary" appearance icons current)" == "papercraft" ]] || fail 'current after set'

# bxos has the original names as aliases (Omarchy asked for them)
[[ "$(code "$binary" appearance icons bxos --yes)" == 0 ]] || fail 'set bxos'
[[ -e "$out/scalable/apps/bxos.svg" && -e "$out/scalable/apps/omarchy-agent.svg" ]] || fail 'alias names are drawn'
before="$(cat "$out/.bxos-icon-set")"

# redraw follows the theme: another theme gives other colours and another stamp
printf '{"name":"gruvbox","mode":"theme"}\n' > "$tmp/cfg/bxos/theme.json"
run "$binary" appearance icons redraw --yes --json | jq -e '.ok and .data.redrawn' >/dev/null || fail 'redraw'
[[ "$(cat "$out/.bxos-icon-set")" != "$before" ]] || fail 'the drawing did not change with the theme'
run "$binary" appearance icons redraw --theme=tokyo-night --json | jq -e '.data.theme == "tokyo-night"' >/dev/null || fail 'redraw --theme'

# next and random choose among the available sets (fluent is not one of them)
cur="$(run "$binary" appearance icons current)"
run "$binary" appearance icons next --yes >/dev/null || fail 'next'
[[ "$(run "$binary" appearance icons current)" != "$cur" ]] || fail 'next did not move'
run "$binary" appearance icons random --yes >/dev/null || fail 'random'
[[ "$(run "$binary" appearance icons current)" != fluent ]] || fail 'random chose a set that is not installed'
[[ "$(code "$binary" appearance icons next extra)" == 2 ]] || fail 'next takes no argument'

# preview: sample icons and a contact sheet, nothing applied
run "$binary" appearance icons preview arcade --theme=nord --out="$tmp/sheet.html" --json | jq -e '.ok and (.data.files | length) == 9' >/dev/null || fail 'preview json'
grep -q 'data:image/svg+xml;base64' "$tmp/sheet.html" || fail 'contact sheet'
[[ "$(code "$binary" appearance icons preview nonesuch)" == 2 ]] || fail 'preview unknown set'
# preview of a system set: Papirus-Dark is symlinked size folders (a recursive listing misses them), and some names are symlinks
mkdir -p "$tmp/pap/Papirus/64x64/apps"; printf '<svg/>\n' > "$tmp/pap/Papirus/64x64/apps/firefox.svg"; printf '<svg id="t"/>\n' > "$tmp/pap/Papirus/64x64/apps/utilities-terminal.svg"
ln -s utilities-terminal.svg "$tmp/pap/Papirus/64x64/apps/terminal.svg"; ln -s "$tmp/pap/Papirus/64x64" "$tmp/data/icons/Papirus-Dark/64x64"
run "$binary" appearance icons preview papirus --json | jq -e '.ok and (.data.files | length) == 2' >/dev/null || fail "preview of a system set with symlinked folders: $(run "$binary" appearance icons preview papirus --json)"

# install from a folder, use it, remove it
mkdir -p "$tmp/mine"; printf '<svg xmlns="http://www.w3.org/2000/svg"><circle r="4" fill="{{ icon_main }}"/></svg>\n' > "$tmp/mine/demo.svg.tpl"
[[ "$(code "$binary" appearance icons install "$tmp/mine" --name=mine)" == 2 ]] || fail 'install is a plan without --yes'
run "$binary" appearance icons install "$tmp/mine" --name=mine --yes >/dev/null || fail 'install'
run "$binary" appearance icons list --json | jq -e '.data.sets | map(select(.id == "mine" and .kind == "user")) | length == 1' >/dev/null || fail 'installed set is listed'
run "$binary" appearance icons mine --yes >/dev/null || fail 'use the installed set'
[[ -e "$out/scalable/apps/demo.svg" ]] || fail 'the installed set was drawn'
[[ "$(code "$binary" appearance icons remove bxos --yes)" == 4 ]] || fail 'a built-in set cannot be removed'
run "$binary" appearance icons remove mine --yes >/dev/null || fail 'remove'
[[ "$(run "$binary" appearance icons current)" == "bxos" ]] || fail 'removing the set in use goes back to bxos'
# the installer copies the shipped sets (not the README) to the data folder, and a copy of the checkout is found when nothing is installed
repo="$(cd "$(dirname "$0")/.." && pwd)"
fn="$(awk '/^\tcopy_icon_sets\(\) \{/{p=1} p{print} p&&/^\t\}/{exit}' "$repo/bootstrap/install.sh")"
[[ -n "$fn" ]] || fail 'copy_icon_sets not found in install.sh'
inst="$tmp/inst"; mkdir -p "$inst"
( root="$repo"; XDG_DATA_HOME="$inst"; eval "$fn"; copy_icon_sets ) >/dev/null || fail 'copy_icon_sets failed'
for s in bxos bxos-tiles papercraft arcade; do
	[[ -n "$(ls "$inst/bxos/icon-sets/$s" 2>/dev/null)" ]] || fail "copy_icon_sets missed $s"
done
[[ ! -e "$inst/bxos/icon-sets/README.md" ]] || fail 'the README is not shipped'
( cd "$repo" && env HOME="$tmp/home" XDG_DATA_HOME="$tmp/nodata" "$binary" appearance icons list --json ) | jq -e '.data.sets | map(select(.id == "bxos" and .available)) | length == 1' >/dev/null || fail 'a source checkout finds the sets'
echo "icon sets tests passed"
