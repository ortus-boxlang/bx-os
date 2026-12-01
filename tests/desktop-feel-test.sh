#!/usr/bin/env bash
# `bxrig appearance workspaces`, `bxrig input natural-scroll` and `bxrig input layouts`: remembered, written to theme/desktop.lua, and loaded by the
# managed Hyprland module. No Hyprland runs here, so they are "written". Usage: desktop-feel-test.sh [binary]
. "$(dirname "$0")/lib/harness.sh"
mkdir -p "$tmp/home" "$tmp/cfg"
run() { env HOME="$tmp/home" BXRIG_CONFIG_HOME="$tmp/cfg" BXRIG_STATE_HOME="$tmp/state" "$@"; }
lua="$tmp/cfg/bxrig/theme/desktop.lua"; state="$tmp/cfg/bxrig/desktop.json"

# nothing set: status says the starter decides, no file
run "$binary" appearance workspaces | grep -q 'not set here' || fail 'workspaces status: not set'
run "$binary" input natural-scroll | grep -q 'not set here' || fail 'natural scroll status: not set'
run "$binary" input layouts --json | jq -e '.data.layouts == [] and (.data.available | index("us-intl") != null)' >/dev/null || fail 'layouts status lists what is available'
[[ ! -e "$lua" ]] || fail 'status wrote a file'

# --dry-run writes nothing
run "$binary" appearance workspaces 6 --dry-run | grep -q 'would write' || fail 'dry run says what it would write'
[[ ! -e "$lua" && ! -e "$state" ]] || fail 'a dry run wrote something'

# workspaces
run "$binary" appearance workspaces 6 --json | jq -e '.ok and .data.value == "6" and .data.applied == "written"' >/dev/null || fail 'workspaces 6'
grep -q 'workspaces = 6,' "$lua" || fail "desktop.lua has the workspaces: $(cat "$lua")"
jq -e '.workspaces == 6' "$state" >/dev/null || fail 'the state remembers the workspaces'
grep -q 'input = {' "$lua" && fail 'only what was set is written'

# natural scroll, then the layouts: each keeps what the others set
run "$binary" input natural-scroll on >/dev/null || fail 'natural-scroll on'
run "$binary" input layouts us-intl,es >/dev/null || fail 'layouts us-intl,es'
grep -q 'kb_layout = "us,es"' "$lua" && grep -q 'kb_variant = "intl,"' "$lua" && grep -q 'kb_options = "grp:alt_shift_toggle"' "$lua" && grep -q 'natural_scroll = true' "$lua" && grep -q 'workspaces = 6' "$lua" || fail "desktop.lua keeps all three: $(cat "$lua")"
jq -e '.workspaces == 6 and .naturalScroll == true and .layouts == ["us-intl","es"]' "$state" >/dev/null || fail 'the state keeps all three'
run "$binary" input natural-scroll off >/dev/null; grep -q 'natural_scroll = false' "$lua" || fail 'natural-scroll off is written (it overrides a starter that has it on)'
run "$binary" input layouts us >/dev/null; grep -q 'kb_layout = "us"' "$lua" && ! grep -q 'kb_options' "$lua" || fail 'one layout has no switch key'
run "$binary" input natural-scroll status | grep -q 'off' || fail 'natural scroll status after off'
run "$binary" appearance workspaces 2 >/dev/null; grep -q 'workspaces = 2' "$lua" || fail 'fewer workspaces'

# bad values are usage errors (exit 2) and change nothing
before="$(cat "$lua")"
for bad in "appearance workspaces 0" "appearance workspaces 11" "appearance workspaces many" "input natural-scroll maybe" "input layouts klingon" "input layouts"; do
	[[ "$bad" == "input layouts" ]] && continue   # no list is the status
	[[ "$(code "$binary" $bad)" == 2 ]] || fail "'$bad' exits 2"
done
[[ "$(cat "$lua")" == "$before" ]] || fail 'a bad value changed the file'

# the managed Hyprland module loads the file after your hyprland.lua
mod="$(run "$binary" keys render hyprland)"
grep -q 'theme/desktop.lua' <<<"$mod" && grep -q 'hl.workspace_rule' <<<"$mod" && grep -q 'feel.input' <<<"$mod" || fail 'the Hyprland module loads desktop.lua'
echo "desktop feel tests passed"
