#!/usr/bin/env bash
# `bxos about`: the files it writes, fastfetch's arguments (a stub), the fallback without fastfetch, --json, and `theme set` recolouring the
# logo. Usage: about-test.sh BINARY
. "$(dirname "$0")/lib/harness.sh"
run() { env -u NO_COLOR HOME="$tmp" PATH="$tmp/bin:/usr/bin:/bin" "$@"; }
esc=$'\e'
cfg="$tmp/.config"

# without fastfetch: the logo, version and tagline, and the hint
mkdir -p "$tmp/bin"
out="$(run "$binary" about --plain)" || fail 'about without fastfetch'
grep -q 'BXOS powered by BoxLang' <<<"$out" || fail 'the caption'
grep -q 'www.boxlang.io' <<<"$out" || fail 'the site'
grep -q '███████████  █████ █████' <<<"$out" || fail 'BX in DOS Rebel on the screen'
grep -q 'bxos install fastfetch' <<<"$out" || fail 'the install hint'
[[ "$out" != *"$esc"* ]] || fail '--plain has no colour'
[[ -s "$cfg/bxos/theme/fastfetch-logo.ans" ]] || fail 'the logo file is written'
[[ -s "$cfg/bxos/fastfetch.jsonc" ]] || fail 'the managed config is written'
grep -q "\"source\": \"$cfg/bxos/theme/fastfetch-logo.ans\"" "$cfg/bxos/fastfetch.jsonc" || fail 'the config points at the logo'
grep -q "${esc}\[38;2;" "$cfg/bxos/theme/fastfetch-logo.ans" || fail 'the logo file is in colour'
[[ "$(sed -n '17p' "$cfg/bxos/theme/fastfetch-logo.ans" | cut -c1-8)" == "        " ]] || fail 'the logo keeps its spaces (not tabs)'

# --json
run "$binary" about --json | jq -e '.ok and .data.name == "BxOS" and .data.poweredBy == "BoxLang" and .data.site == "https://www.boxlang.io" and (.data.fastfetch | not) and (.data.config | endswith("/bxos/fastfetch.jsonc"))' >/dev/null || fail '--json'

# with fastfetch: our config, colour off into a pipe (and no fastfetch logo: ours is printed plain)
stub fastfetch 'echo "ARGS $*"'
out="$(run "$binary" about)" || fail 'about with fastfetch'
grep -q "ARGS --config $cfg/bxos/fastfetch.jsonc --pipe true --logo none" <<<"$out" || fail "fastfetch arguments: $out"
grep -q 'BXOS powered by BoxLang' <<<"$out" || fail 'the plain logo after fastfetch'
run "$binary" about --json | jq -e '.data.fastfetch' >/dev/null || fail '--json sees fastfetch'

# --wait reads a line before returning
out="$(echo | run "$binary" about --plain --wait)" || fail '--wait'
grep -q 'Press Enter to close.' <<<"$out" || fail '--wait asks for Enter'

# an edited managed config is kept (written only when missing)
echo '{ "mine": true }' > "$cfg/bxos/fastfetch.jsonc"
run "$binary" about --plain >/dev/null || fail 'about with an edited config'
grep -q '"mine"' "$cfg/bxos/fastfetch.jsonc" || fail 'an existing config is not replaced'

# theme set recolours the logo
before="$(md5sum < "$cfg/bxos/theme/fastfetch-logo.ans")"
run "$binary" theme set tokyo-night >/dev/null 2>&1 || fail "theme set (raw: $(run "$binary" theme set tokyo-night 2>&1 | head -c 400); themes: $(run "$binary" theme list 2>&1 | tr '\n' ' ' | head -c 500))"
[[ "$(md5sum < "$cfg/bxos/theme/fastfetch-logo.ans")" != "$before" ]] || fail 'theme set rewrites the logo'
grep -q "${esc}\[38;2;122;162;247m" "$cfg/bxos/theme/fastfetch-logo.ans" || fail 'the logo uses the tokyo-night accent'

# the menu's About runs it
run "$binary" menu items --json 2>/dev/null | jq -e '[.. | objects | select(.label? == "About")] | any(.argv == ["about"])' >/dev/null || fail 'the menu About runs bxos about'
# the one credit line of the BxOS shell
[[ "$(run "$binary" about --plain)" == *"Built on Hyprland and Noctalia"* ]] || fail "about credits Hyprland and Noctalia"
run "$binary" about --json | jq -e '.data.credit == "Built on Hyprland and Noctalia"' >/dev/null || fail '--json carries the credit'
# full OS mode: the marker adds one line and a fullOs block; without it there is none
run "$binary" about --json | jq -e '.data.fullOs.active == false' >/dev/null || fail 'not full OS: fullOs.active is false'
printf '{ "v": 1, "edition": "try", "image": "2026.12.1", "arch": "x86_64", "snapshot": "2026-12-01" }' > "$tmp/full-os.json"
[[ "$(run env BXOS_FULL_OS_FILE="$tmp/full-os.json" "$binary" about --plain)" == *"Try BxOS image 2026.12.1, packages from 2026-12-01"* ]] || fail 'about shows the full OS line'
run env BXOS_FULL_OS_FILE="$tmp/full-os.json" "$binary" about --json | jq -e '.data.fullOs.active and .data.fullOs.edition == "try" and .data.fullOs.image == "2026.12.1" and (.data.fullOs.problems | length == 0)' >/dev/null || fail '--json fullOs'
[[ "$(run "$binary" about --plain)" != *"Try BxOS"* ]] || fail 'no full OS line without the marker'
echo "about-test: ok"
