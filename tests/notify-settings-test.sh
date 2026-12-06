#!/usr/bin/env bash
# `bxrig notify settings` with a fake noctalia. Usage: notify-settings-test.sh BINARY
. "$(dirname "$0")/lib/harness.sh"
mkdir -p "$tmp/home" "$tmp/bin"
export LOG="$tmp/log"; : > "$LOG"
# noctalia msg config-get answers a fixed value per key; config-set logs and fails for "max_visible 99"
stub noctalia 'echo "noctalia $*" >> "$LOG"
case "$2" in
  config-get) case "$3" in
    notification.position) echo "'"'"'top_right'"'"'";;
    notification.max_visible) echo 4;;
    notification.width) echo 380;;
    *) echo true;;
  esac;;
  config-set) exit 0;;
esac'
run() { env HOME="$tmp/home" PATH="$tmp/bin:$PATH" LOG="$LOG" "$@"; }
ns() { run "$binary" notify settings "$@"; }

ns --json | jq -e '.data.settings | length == 9 and (.[0].key == "position") and (.[0].value == "top_right") and (.[1].value == 4) and (.[3].value == true)' >/dev/null || fail 'settings lists every key with its value'
ns position bottom_left --json | jq -e '.ok == true' >/dev/null || fail 'a valid choice is accepted'
grep -q 'config-set notification.position bottom_left' "$LOG" || fail "position was set through Noctalia: $(cat "$LOG")"
ns border off --json | jq -e '.ok == true' >/dev/null || fail 'a bool takes off'
grep -q 'config-set notification.border false' "$LOG" || fail 'off becomes false'
[[ "$(code "$binary" notify settings position nowhere)" == 2 ]] || fail 'a bad choice exits 2'
[[ "$(code "$binary" notify settings max_visible 99)" == 2 ]] || fail 'a number out of range exits 2'
[[ "$(code "$binary" notify settings nope)" == 2 ]] || fail 'an unknown key exits 2'
echo ok
