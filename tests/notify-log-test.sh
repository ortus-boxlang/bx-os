#!/usr/bin/env bash
# `bxrig notify watch --once | list | dismiss` with a fake dbus-monitor and noctalia. Usage: notify-log-test.sh BINARY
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
n list --json | jq -e '.data.groups[1].items[0].body == "file.zip saved\ntwo lines" and .data.groups[1].items[0].urgency == 2' >/dev/null || fail 'a body over two lines and the urgency are kept'
id=$(n list --json | jq -r '.data.groups[0].items[0].id')
n dismiss "$id" --json | jq -e '.data.dismissed == 1' >/dev/null || fail 'one dismissed'
n list --json | jq -e '.data.total == 2 and .data.groups[0].count == 1' >/dev/null || fail 'the dismissed one is gone'
n dismiss --app=Slack --json | jq -e '.data.dismissed == 1' >/dev/null || fail 'an app dismissed'
n dismiss --all --json | jq -e '.data.dismissed == 1' >/dev/null || fail 'all dismissed'
grep -q 'notification-clear-active' "$LOG" || fail 'all also clears what Noctalia shows'
n list --json | jq -e '.data.total == 0' >/dev/null || fail 'nothing left'
[[ "$(code "$binary" notify dismiss)" == 4 ]] || fail 'dismiss with nothing named exits 4'
echo "notify-log-test: ok"
