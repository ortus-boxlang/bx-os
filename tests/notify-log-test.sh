#!/usr/bin/env bash
# `bxrig notify watch --once | list | dismiss | pin | mute | open` with a fake dbus-monitor and noctalia. Usage: notify-log-test.sh BINARY
. "$(dirname "$0")/lib/harness.sh"
mkdir -p "$tmp/home" "$tmp/bin" "$tmp/state"
export LOG="$tmp/log"; : > "$LOG"
cat > "$tmp/capture.txt" <<'TXT'
method call time=1 sender=:1.723 -> destination=:1.2 serial=9 path=/org/freedesktop/Notifications; interface=org.freedesktop.Notifications; member=Notify
   string "Firefox"
   uint32 0
   string ""
   string "Download done"
   string "file.zip saved
two lines"
   array [
   ]
   array [
      dict entry(
         string "urgency"
         variant             byte 2
      )
   ]
   int32 -1
method call time=2 sender=:1.724 -> destination=:1.2 serial=9 path=/org/freedesktop/Notifications; interface=org.freedesktop.Notifications; member=Notify
   string "Slack"
   uint32 0
   string ""
   string "Maria"
   string "see you at 3"
   array [
   ]
   array [
   ]
   int32 -1
method call time=3 sender=:1.725 -> destination=:1.2 serial=9 path=/org/freedesktop/Notifications; interface=org.freedesktop.Notifications; member=Notify
   string "Slack"
   uint32 0
   string ""
   string "Joe"
   string "lunch?"
   array [
   ]
   array [
   ]
   int32 -1
TXT
stub dbus-monitor 'cat "$CAPTURE"'
stub noctalia 'echo "noctalia $*" >> "$LOG"'
run() { env HOME="$tmp/home" BXRIG_STATE_HOME="$tmp/state" PATH="$tmp/bin:$PATH" LOG="$LOG" CAPTURE="$tmp/capture.txt" "$@"; }
n() { run "$binary" notify "$@"; }

n list --json | jq -e '.data.total == 0 and (.data.groups | length) == 0' >/dev/null || fail 'an empty log lists nothing'
n watch --once --seconds=1 --json | jq -e '.data.logged == 3' >/dev/null || fail 'three notifications are logged'
n list --json | jq -e '.data.total == 3 and .data.groups[0].app == "Slack" and .data.groups[0].count == 2 and .data.groups[0].items[0].summary == "Joe" and .data.groups[1].app == "Firefox"' >/dev/null || fail "grouped by app, newest first: $(n list --json)"
n list --json | jq -e '.data.groups[1].items[0].body == "file.zip saved\ntwo lines" and .data.groups[1].items[0].urgency == "critical"' >/dev/null || fail 'a body over two lines and the urgency are kept'
id=$(n list --json | jq -r '.data.groups[0].items[0].id')
n dismiss "$id" --json | jq -e '.data.dismissed == 1' >/dev/null || fail 'one dismissed'
n list --json | jq -e '.data.total == 2 and .data.groups[0].count == 1' >/dev/null || fail 'the dismissed one is gone'
n dismiss --app=Slack --json | jq -e '.data.dismissed == 1' >/dev/null || fail 'an app dismissed'
n dismiss --all --json | jq -e '.data.dismissed == 1' >/dev/null || fail 'all dismissed'
grep -q 'notification-clear-active' "$LOG" || fail 'all also clears what Noctalia shows'
n list --json | jq -e '.data.total == 0' >/dev/null || fail 'nothing left'
[[ "$(code "$binary" notify dismiss)" == 4 ]] || fail 'dismiss with nothing named exits 4'
# ---- pin, mute, open ----
cat > "$tmp/capture2.txt" <<'TXT'
method call time=1 sender=:1.723 -> destination=:1.2 serial=9 path=/org/freedesktop/Notifications; interface=org.freedesktop.Notifications; member=Notify
   string "Mail"
   uint32 0
   string "mail-icon"
   string "New message"
   string "read it at https://example.com/m/1."
   array [
   ]
   array [
   ]
   int32 -1
method call time=2 sender=:1.724 -> destination=:1.2 serial=9 path=/org/freedesktop/Notifications; interface=org.freedesktop.Notifications; member=Notify
   string "Zed"
   uint32 0
   string ""
   string "Build done"
   string "all green"
   array [
   ]
   array [
   ]
   int32 -1
TXT
stub xdg-open 'echo "xdg-open $*" >> "$LOG"'
stub hyprctl 'if [ "$1" = clients ]; then echo "[{\"class\":\"firefox\",\"title\":\"t\",\"address\":\"0xabc\"}]"; else echo "hyprctl $*" >> "$LOG"; fi'
stub gtk-launch 'exit 1'
n watch --once --seconds=1 >/dev/null
fid=$(n list --json | jq -r '.data.groups[] | select(.app == "Firefox") | .items[0].id')
n pin "$fid" --json | jq -e '.data.pinned == true' >/dev/null || fail 'pin'
n list --json | jq -e --argjson id "$fid" '(.data.pinned | length) == 1 and .data.pinned[0].id == $id and (.data.groups | map(.app) | index("Firefox") | not)' >/dev/null || fail "a pinned one moves to the pinned list: $(n list --json)"
n dismiss --all >/dev/null
n list --json | jq -e '(.data.pinned | length) == 1 and .data.total == 0' >/dev/null || fail 'dismiss --all keeps pinned ones'
n dismiss --app=Firefox >/dev/null
n list --json | jq -e '(.data.pinned | length) == 1' >/dev/null || fail 'dismiss --app keeps pinned ones'
[[ "$(code "$binary" notify pin 9999)" == 4 ]] || fail 'pin of an unknown id exits 4'
n unpin "$fid" --json | jq -e '.data.pinned == false' >/dev/null || fail 'unpin'
n list --json | jq -e '(.data.pinned | length) == 0 and .data.total == 1' >/dev/null || fail 'unpinned goes back to its group'
n dismiss --all >/dev/null
n mute Slack --json | jq -e '.data.muted == true' >/dev/null || fail 'mute'
n list --json | jq -e '.data.muted == ["Slack"]' >/dev/null || fail 'the muted apps are listed'
n watch --once --seconds=1 --json | jq -e '.data.logged == 1' >/dev/null || fail 'a muted app is not logged'
n unmute Slack >/dev/null
n list --json | jq -e '.data.muted == []' >/dev/null || fail 'unmute'
[[ "$(code "$binary" notify mute)" == 4 ]] || fail 'mute with no app exits 4'
n dismiss --all >/dev/null
CAPTURE="$tmp/capture2.txt"
n2() { run env CAPTURE="$tmp/capture2.txt" "$binary" notify "$@"; }
n2 watch --once --seconds=1 >/dev/null
mid=$(n list --json | jq -r '.data.groups[] | select(.app == "Mail") | .items[0].id')
zid=$(n list --json | jq -r '.data.groups[] | select(.app == "Zed") | .items[0].id')
n list --json | jq -e '.data.groups[] | select(.app == "Mail") | .items[0].urgency == "normal"' >/dev/null || fail 'urgency is a word'
: > "$LOG"; n open "$mid" --json | jq -e '.data.opened == "link"' >/dev/null || fail 'open: a link'
grep -qx 'xdg-open https://example.com/m/1' "$LOG" || fail "the link loses its trailing dot: $(cat "$LOG")"
: > "$LOG"; [[ "$(code "$binary" notify open "$zid")" == 4 ]] || fail 'open: nothing to open exits 4'
stub hyprctl 'if [ "$1" = clients ]; then echo "[{\"class\":\"zed\",\"title\":\"t\",\"address\":\"0xabc\"}]"; else echo "hyprctl $*" >> "$LOG"; fi'
: > "$LOG"; n open "$zid" --json | jq -e '.data.opened == "window"' >/dev/null || fail 'open: focus the window'
grep -q 'hyprctl dispatch focuswindow address:0xabc' "$LOG" || fail 'the window is focused'
[[ "$(code "$binary" notify open 9999)" == 4 ]] || fail 'open of an unknown id exits 4'
echo "notify-log-test: ok"
