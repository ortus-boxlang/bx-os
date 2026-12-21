#!/usr/bin/env bash
# `bxos setup player [status]`: the uosc and thumbfast files from the install bundle into ~/.config/mpv, mpv.conf once, uosc.conf in the theme's colours.
# Usage: player-test.sh BINARY
. "$(dirname "$0")/lib/harness.sh"
mkdir -p "$tmp/home" "$tmp/cfg" "$tmp/empty"
run() { env HOME="$tmp/home" BXOS_CONFIG_HOME="$tmp/cfg" BXOS_STATE_HOME="$tmp/state" PATH="$tmp/bin:$PATH" "$@"; }
mpv="$tmp/cfg/mpv"

# no bundle: a precondition (4), nothing written
[[ "$(BXOS_ASSETS_DIR="$tmp/empty" code "$binary" setup player --yes)" == 4 ]] || fail 'no bundle exits 4'
[[ ! -e "$mpv" ]] || fail 'a refused setup wrote files'

# a plan writes nothing
[[ "$(code "$binary" setup player)" == 2 ]] || fail 'no --yes is a plan (2)'
[[ ! -e "$mpv" ]] || fail 'a plan wrote files'
run "$binary" setup player --dry-run --json | jq -e '[.data.steps[].id] == ["files","mpv-conf","colors"]' >/dev/null || fail 'the plan has files, mpv-conf and colors'

# the theme the colours come from
mkdir -p "$tmp/cfg/bxos"; printf '{"name":"tokyo-night","mode":"theme"}\n' > "$tmp/cfg/bxos/theme.json"
[[ "$(code "$binary" setup player --yes)" == 0 ]] || fail 'setup player --yes exits 0'
for f in scripts/uosc/main.lua scripts/uosc/bin/ziggy-linux scripts/thumbfast.lua fonts/uosc_icons.otf mpv.conf script-opts/uosc.conf; do [[ -f "$mpv/$f" ]] || fail "missing $f"; done
[[ -x "$mpv/scripts/uosc/bin/ziggy-linux" ]] || fail 'the uosc helper is executable'
grep -q '^osc=no' "$mpv/mpv.conf" || fail 'mpv.conf turns mpv controls off for uosc'
grep -Eq '^color=(foreground|[a-z_]+)=[0-9a-f]{6}(,[a-z_]+=[0-9a-f]{6}){9}$' "$mpv/script-opts/uosc.conf" || fail "uosc colours: $(cat "$mpv/script-opts/uosc.conf")"
grep -q 'bxos theme set' "$mpv/script-opts/uosc.conf" || fail 'uosc.conf is marked as generated'

# the colours are the theme's: background in uosc is the theme background
bg="$(run "$binary" theme show tokyo-night --json | jq -r '.data.background' | tr -d '#')"
grep -q "background=$bg" "$mpv/script-opts/uosc.conf" || fail "uosc background is the theme background ($bg)"

# again: nothing to do; a mpv.conf of yours is kept
run "$binary" setup player --json | jq -e '.exit == 0 and (.data.steps | length) == 0' >/dev/null || fail 'a second run has nothing to do'
echo '# mine' > "$mpv/mpv.conf"
[[ "$(code "$binary" setup player --yes)" == 0 ]] || fail 'rerun exits 0'
[[ "$(cat "$mpv/mpv.conf")" == '# mine' ]] || fail 'your mpv.conf was overwritten'

# a changed copy is restored
echo '-- edited' >> "$mpv/scripts/thumbfast.lua"
run "$binary" setup player --dry-run --json | jq -e '[.data.steps[].id] | index("files") != null' >/dev/null || fail 'a changed script is planned for copying'
run "$binary" setup player --yes >/dev/null
cmp -s "$root/assets/mpv/scripts/thumbfast.lua" "$mpv/scripts/thumbfast.lua" || fail 'thumbfast was not restored'

# status
run "$binary" setup player status --json | jq -e '.data.uosc and .data.thumbfast and .data.ziggy and .data.config and .data.themed' >/dev/null || fail 'status after setup'

# `theme set` keeps the colours current once uosc is in place
run "$binary" theme set tokyo-night --dry-run --json | jq -e '.data.files | any(endswith("/mpv/script-opts/uosc.conf"))' >/dev/null || fail 'theme set writes uosc.conf'
rm -rf "$mpv/scripts/uosc"
run "$binary" theme set tokyo-night --dry-run --json | jq -e '.data.files | any(endswith("/mpv/script-opts/uosc.conf")) | not' >/dev/null || fail 'theme set leaves mpv alone without uosc'

# the installer puts the files in the data folder (bxos.models.install.Bundle reads them there): copy_mpv_assets from bootstrap/install.sh
fn="$(awk '/^copy_mpv_assets\(\) \{/{p=1} p{print} p&&/^\}/{exit}' "$root/bootstrap/install.sh")"
[[ -n "$fn" ]] || fail 'copy_mpv_assets not found in install.sh'
inst="$tmp/inst"
( root="$root"; XDG_DATA_HOME="$inst"; eval "$fn"; copy_mpv_assets ) >/dev/null || fail 'copy_mpv_assets failed'
for f in scripts/uosc/main.lua scripts/uosc/bin/ziggy-linux scripts/thumbfast.lua fonts/uosc_icons.otf; do [[ -f "$inst/bxos/assets/mpv/$f" ]] || fail "copy_mpv_assets missed $f"; done
echo "player-test ok"
