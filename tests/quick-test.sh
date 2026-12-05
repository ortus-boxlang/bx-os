#!/usr/bin/env bash
# `bxrig quick list|toggle|tiles|custom|reset` with a fake BxRig for the state and change commands and fake programs for your own tiles.
# Usage: quick-test.sh BINARY
. "$(dirname "$0")/lib/harness.sh"
mkdir -p "$tmp/bin" "$tmp/home" "$tmp/st"; export LOG="$tmp/log" ST="$tmp/st"; : > "$LOG"
# the fake BxRig: reads and writes one file per setting in $ST, logs every call
cat > "$tmp/self" <<'FAKE'
#!/usr/bin/env bash
echo "bxrig $*" >> "$LOG"
get() { cat "$ST/$1" 2>/dev/null || echo "$2"; }
say() { printf '{"command":"x","data":%s,"dry_run":false,"exit":0,"ok":true,"schema":1,"version":"t","warnings":[]}\n' "$1"; }
case "$1 $2 $3" in
	"theme status "*) say "{\"mode\":\"$(get mode auto)\",\"name\":\"x\"}" ;;
	"theme mode "*) echo "$3" > "$ST/mode"; say '{}' ;;
	"notify dnd status") say "{\"output\":\"$(get dnd off)\"}" ;;
	"notify dnd on"|"notify dnd off") echo "$3" > "$ST/dnd"; say '{}' ;;
	"nightshift status "*) say '{"error":"noctalia was not found"}'; exit 4 ;;
	"input touchpad status") say "{\"enabled\":$(get tp true),\"kind\":\"touchpad\"}" ;;
	"input touchpad on") echo true > "$ST/tp"; say '{}' ;;
	"input touchpad off") echo false > "$ST/tp"; say '{}' ;;
	"appearance status "*) say '{"windows":{}}' ;;
	"boxy icon status") say "{\"shown\":true,\"icon\":\"$(get boxy on)\"}" ;;
	"boxy icon show"|"boxy icon hide") [[ "$3" == show ]] && echo on > "$ST/boxy" || echo hidden > "$ST/boxy"; say '{}' ;;
	"appearance dock status") say '{"dock":"on","mode":"always"}' ;;
	"screensaver status "*) say '{"enabled":true,"screensaver":300}' ;;
	"accessibility zoom status") say '{"zoom":"on","zoom_level":2}' ;;
	"accessibility reduce-motion status") say '{"reduce_motion":"off"}' ;;
	"toggle stay-awake "*) say '{}' ;;
	"display status "*) say '{"saved":{"mirror":{"on":false},"laptop":"on"}}' ;;
	*) say '{}' ;;
esac
FAKE
chmod +x "$tmp/self"
# your own tile programs: on and off write a file, state exits 0 while it holds 1
stub noctalia 'echo "noctalia $*" >> "$LOG"'
stub myon 'echo myon >> "$LOG"; echo 1 > "$ST/my"'
stub myoff 'echo myoff >> "$LOG"; echo 0 > "$ST/my"'
stub mystate '[[ "$(cat "$ST/my" 2>/dev/null)" == 1 ]]'
run() { env HOME="$tmp/home" BXRIG_SELF="$tmp/self" BXRIG_MENU_FACTS="touchpad,laptop,hyprland" LOG="$LOG" ST="$ST" PATH="$tmp/bin:$PATH" "$@"; }
J() { run "$binary" "$@" --json; }

# list: the default tiles that apply here (no touch screen), each with state and the text under the label
J quick list | jq -e '.ok == true and ([.data.tiles[].id] | index("touchscreen")) == null and ([.data.tiles[].id] | index("touchpad")) != null' >/dev/null || fail "list leaves out the touch screen: $(J quick list)"
J quick list | jq -e '(.data.tiles | map(select(.id=="dark"))[0] | .on == false and .line == "Auto")' >/dev/null || fail 'dark: auto is off with the text Auto'
J quick list | jq -e '(.data.tiles | map(select(.id=="gaps"))[0] | .on == true)' >/dev/null || fail 'gaps: missing value uses the default (on)'
J quick list | jq -e '(.data.tiles | map(select(.id=="screensaver"))[0] | .on == true and .line == "5 min")' >/dev/null || fail 'screensaver: 300 s is 5 min'
J quick list | jq -e '(.data.tiles | map(select(.id=="zoom"))[0] | .on == true and .line == "2x")' >/dev/null || fail 'zoom: on with 2x'
J quick list | jq -e '(.data.tiles | map(select(.id=="touchpad"))[0] | .on == true)' >/dev/null || fail 'touchpad: a JSON true is on'
J quick list | jq -e '(.data.tiles | map(select(.id=="nightlight"))[0] | .available == false and (.error | length) > 0)' >/dev/null || fail 'a failing state command makes the tile unavailable with the reason'
J quick list | jq -e '(.data.tiles | map(select(.id=="wifi-qr"))[0] | .kind == "action")' >/dev/null || fail 'Share Wi-Fi is an action tile'
J quick list | jq -e '(.data.tiles | map(select(.id=="welcome"))[0] | .kind == "action" and .label == "Welcome setup")' >/dev/null || fail 'Welcome setup is an action tile in the default grid'
J quick list | jq -e '(.data.tiles | map(select(.id=="airplane"))[0] | .kind == "toggle") and (.data.tiles | map(select(.id=="dictation"))[0] | .kind == "action")' >/dev/null || fail 'Airplane mode (toggle) and Dictation (action) are in the default grid'
J quick list | jq -e '[.data.available[].id] | index("caffeine") != null' >/dev/null || fail 'the list says what can still be added (caffeine)'
run "$binary" quick list | grep -q 'Not shown:' || fail 'the text list names what is not shown'
# power settings belong to the Power panel, not Quick Settings
J quick list | jq -e '([.data.tiles[].id] | index("battery-percent")) == null' >/dev/null || fail 'battery percentage is not a Quick Settings tile'
# no battery fact: laptop-only tiles still do not show
rm -f "$tmp/home/.cache/bxrig/quick.json"  # the list is cached; the facts changed
env HOME="$tmp/home" BXRIG_SELF="$tmp/self" BXRIG_MENU_FACTS="laptop" "$binary" quick list --json | jq -e '([.data.tiles[].id] | index("touchpad")) == null' >/dev/null || fail 'without a touchpad fact the touchpad tile is left out'
# list ID reads only that tile
: > "$LOG"; J quick list dnd >/dev/null; [[ "$(grep -c . "$LOG")" == 1 ]] && grep -q 'notify dnd status' "$LOG" || fail "list ID reads one tile: $(cat "$LOG")"

# toggle: runs the change with --yes, then answers with the new state
: > "$LOG"; J quick toggle dnd | jq -e '.ok == true and .data.on == true' >/dev/null || fail 'toggle dnd turns it on'
grep -q '^bxrig notify dnd on --yes$' "$LOG" || fail "the change runs with --yes: $(cat "$LOG")"
J quick toggle dnd | jq -e '.data.on == false' >/dev/null || fail 'toggle again turns it off'
J quick toggle dark | jq -e '.data.on == true' >/dev/null || fail 'dark: off (auto) toggles to dark'
: > "$LOG"; J quick toggle dnd --dry-run | jq -e '.dry_run == true' >/dev/null && ! grep -q 'dnd on\|dnd off' "$LOG" || fail 'toggle --dry-run runs nothing'
[[ "$(code "$binary" quick toggle nonesuch)" == 4 ]] || fail 'an unknown tile is exit 4'
[[ "$(code "$binary" quick toggle touchscreen)" == 4 ]] || fail 'a tile that does not apply here is exit 4'
J quick toggle wifi-qr | jq -e '.ok == true' >/dev/null && grep -q '^bxrig wifi qr --yes$' "$LOG" || fail 'an action tile runs its command'
: > "$LOG"; J quick toggle display | jq -e '.ok == true' >/dev/null && grep -qxF 'noctalia msg panel-open bxrig/display:panel' "$LOG" || fail "the Displays tile opens its panel: $(cat "$LOG")"
J quick list | jq -e '[.data.available[].id] | (index("mirror") != null and index("caffeine") != null)' >/dev/null || fail 'Mirror and Caffeine can be added'
# a tile that cannot report its state remembers what you set
: > "$LOG"; J quick toggle caffeine | jq -e '.data.on == true' >/dev/null || fail 'caffeine remembers on'
J quick toggle caffeine | jq -e '.data.on == false' >/dev/null && grep -q 'toggle stay-awake off --yes' "$LOG" || fail 'caffeine remembers off'

# tiles: a plan without --yes, then saved in your order
[[ "$(code "$binary" quick tiles dnd,dark)" == 2 ]] || fail 'tiles without --yes is a plan (exit 2)'
[[ ! -f "$tmp/home/.config/bxrig/quick.json" ]] || fail 'the plan wrote nothing'
J quick tiles dnd,dark,caffeine --yes | jq -e '.data.tiles == ["dnd","dark","caffeine"]' >/dev/null || fail 'tiles saves the order'
J quick list | jq -e '[.data.tiles[].id] == ["dnd","dark","caffeine"]' >/dev/null || fail "the order is kept: $(J quick list | jq -c '[.data.tiles[].id]')"
[[ "$(code "$binary" quick tiles dnd,nonesuch --yes)" == 2 ]] || fail 'an unknown id in tiles is exit 2'
[[ "$(code "$binary" quick reset)" == 2 ]] || fail 'reset without --yes is a plan'
J quick reset --yes | jq -e '.ok == true' >/dev/null || fail 'reset'
J quick list | jq -e '[.data.tiles[].id][0] == "dark" and (.data.tiles | length) == 12' >/dev/null || fail "reset brings back the default tiles that apply: $(J quick list | jq -c '[.data.tiles[].id]')"

# the Boxy icon: its tile is in the grid only while the icon is hidden (the way back), and flips it
J quick list | jq -e '([.data.tiles[].id] | index("boxy-icon")) == null' >/dev/null || fail 'no Boxy icon tile while the icon shows'
J boxy icon hide >/dev/null; echo hidden > "$ST/boxy"
J quick list | jq -e '([.data.tiles[].id] | index("boxy-icon")) != null and (.data.tiles | map(select(.id=="boxy-icon"))[0] | .on == false and .line == "Hidden")' >/dev/null || fail "the Boxy icon tile shows while hidden: $(J quick list | jq -c '[.data.tiles[] | {id,on,line}]')"
J quick toggle boxy-icon | jq -e '.ok == true' >/dev/null || fail 'the tile shows the icon again'
grep -q '^bxrig boxy icon show --yes' "$LOG" || fail "the tile runs boxy icon show: $(tail -3 "$LOG")"
J boxy icon show >/dev/null
J quick list | jq -e '([.data.tiles[].id] | index("boxy-icon")) == null' >/dev/null || fail 'the tile goes away once the icon shows'

# your own tiles: validated, saved, flipped with their own programs
[[ "$(code "$binary" quick custom add my --label=Mine --glyph=star --on=myon --off=myoff --state=mystate)" == 2 ]] || fail 'custom add without --yes is a plan'
J quick custom add my --label=Mine --glyph=star --on=myon --off=myoff --state=mystate --yes | jq -e '.ok == true' >/dev/null || fail 'custom add'
J quick list | jq -e '([.data.tiles[].id] | index("my")) != null and (.data.tiles | map(select(.id=="my"))[0] | .custom == true and .on == false)' >/dev/null || fail 'your tile shows, off while the state command fails'
: > "$LOG"; J quick toggle my | jq -e '.data.on == true' >/dev/null && grep -qx 'myon' "$LOG" || fail "your tile runs its own program: $(cat "$LOG")"
! grep -q 'bxrig' "$LOG" || fail 'a tile of yours does not run BxRig by itself'
J quick toggle my | jq -e '.data.on == false' >/dev/null && grep -qx 'myoff' "$LOG" || fail 'your tile off'
J quick custom add go --label=Go --glyph=bolt --on=myon --action --yes | jq -e '.ok == true' >/dev/null || fail 'custom action tile'
J quick toggle go | jq -e '.ok == true' >/dev/null || fail 'an action tile of yours runs'
[[ "$(code "$binary" quick custom add Bad_Id --on=myon --yes)" == 2 ]] || fail 'a bad id is exit 2'
[[ "$(code "$binary" quick custom add dnd --on=myon --yes)" == 2 ]] || fail 'a built-in id is exit 2'
[[ "$(code "$binary" quick custom add x1 --label=X --on=--help --yes)" == 2 ]] || fail 'a command that starts with an option is exit 2'
[[ "$(code "$binary" quick custom add x2 --label=X --yes)" == 2 ]] || fail 'no --on is exit 2'
[[ "$(code "$binary" quick custom add x3 --on=myon --off=myoff --action --yes)" == 2 ]] || fail 'an action with --off is exit 2'
jq -e '.custom | length == 2' "$tmp/home/.config/bxrig/quick.json" >/dev/null || fail 'the file keeps your tiles'
J quick custom rm my --yes | jq -e '.ok == true' >/dev/null || fail 'custom rm'
J quick list | jq -e '([.data.tiles[].id] | index("my")) == null' >/dev/null || fail 'a removed tile is gone from the tiles'
[[ "$(code "$binary" quick custom rm nonesuch --yes)" == 4 ]] || fail 'removing a tile you do not have is exit 4'
[[ "$(code "$binary" quick frobnicate)" == 2 ]] || fail 'an unknown verb is exit 2'
echo "quick-test ok"
