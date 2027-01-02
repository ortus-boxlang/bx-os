#!/usr/bin/env bash
# `bxos events`: the event bus in the BoxLang scheduler service, run for real (boxlang schedule on the runner BxOS writes) with a fake Hyprland
# socket, fake udevadm and dbus-monitor, and a watched folder. Needs boxlang, nc and python3; skipped without them. Usage: events-test.sh BINARY
. "$(dirname "$0")/lib/harness.sh"
for need in boxlang nc python3 jq; do command -v "$need" >/dev/null || { echo "events-test skipped (needs $need)"; exit 0; }; done
mkdir -p "$tmp/home/.local/share/applications" "$tmp/bin" "$tmp/home/Downloads" "$tmp/run/hypr/sig1" "$tmp/cfg"
# the sources: a udev block and a dbus signal, both printed once, then the program waits like the real one
stub udevadm 'printf "UDEV  [1.0] add /devices/x/usb1/1-2 (usb)\nACTION=add\nSUBSYSTEM=usb\nDEVTYPE=usb_device\nID_VENDOR=SanDisk\nID_MODEL=Ultra_Fit\nPRODUCT=781/5581/100\n\nUDEV  [2.0] change /devices/x/BAT0 (power_supply)\nACTION=change\nSUBSYSTEM=power_supply\nPOWER_SUPPLY_TYPE=Battery\nPOWER_SUPPLY_CAPACITY=12\nPOWER_SUPPLY_STATUS=Discharging\n\n"; sleep 120'
stub dbus-monitor 'printf "signal time=1 sender=:1.1 -> destination=(null destination) serial=2 path=/org/freedesktop/login1; interface=org.freedesktop.login1.Manager; member=PrepareForSleep\n   boolean true\nsignal time=2 sender=:1.1 -> destination=(null destination) serial=3 path=/org/freedesktop/NetworkManager; interface=org.freedesktop.NetworkManager; member=StateChanged\n   uint32 70\n"; sleep 120'
cat > "$tmp/fakehypr.py" <<'P'
import os, socket, sys, time
p = sys.argv[1]
if os.path.exists(p): os.unlink(p)
s = socket.socket(socket.AF_UNIX); s.bind(p); s.listen(1)
c, _ = s.accept()
time.sleep(2)
c.sendall(b"openwindow>>80a,2,kitty,~/bx\nworkspace>>3\nmonitoradded>>DP-1\nactivewindow>>x,y\n")
time.sleep(120)
P
run() { env HOME="$tmp/home" BXOS_CONFIG_HOME="$tmp/cfg" BXOS_STATE_HOME="$tmp/state" BXOS_DATA_HOME="$tmp/data" BXOS_SELF="$binary" XDG_RUNTIME_DIR="$tmp/run" PATH="$tmp/bin:$PATH" "$@"; }
pids=""
cleanup() { for p in $pids; do kill "$p" 2>/dev/null || true; done; pkill -f "$tmp/data/scheduler" 2>/dev/null || true; rm -rf "${tmp:?}"; }
trap cleanup EXIT

# before the bus runs
run "$binary" events --json | jq -e '.ok and .data.running == false and .data.sources.hyprland == true' >/dev/null || fail 'status without a bus'
[[ "$(code "$binary" events last usb.added)" == 4 ]] || fail 'last without a bus exits 4'
[[ "$(code "$binary" events pull)" == 4 ]] || fail 'pull without a bus exits 4'
[[ "$(code "$binary" events emit usb.added)" == 4 ]] || fail 'emit without a bus exits 4'
[[ "$(code "$binary" events emit "Bad Kind")" == 2 ]] || fail 'a bad kind exits 2'

# hooks and sources are files the bus reads
[[ "$(code "$binary" events hook add usb.added "cat > $tmp/hook-out.txt")" == 2 ]] || fail 'a hook is a plan until --yes'
[[ ! -e "$tmp/cfg/bxos/hooks.json" ]] || fail 'the plan wrote nothing'
run "$binary" events hook add 'usb.*' "cat > $tmp/hook-out.txt" --yes --json | jq -e '.ok and .data.hook.id == "h1"' >/dev/null || fail 'hook add'
run "$binary" events hook list --json | jq -e '(.data.hooks | length) == 1 and .data.hooks[0].kind == "usb.*"' >/dev/null || fail 'hook list'
[[ "$(code "$binary" events hook add 'Bad Kind' true --yes)" == 2 ]] || fail 'a bad hook kind exits 2'
run "$binary" events source disable udev --json | jq -e '.data.enabled == false' >/dev/null || fail 'source disable'
run "$binary" events source enable udev >/dev/null || fail 'source enable'
[[ "$(code "$binary" events source enable nonsense)" == 2 ]] || fail 'an unknown source exits 2'

# a bar config the reaction can refresh: written as small, then the saved size changes behind its back (so a refresh has something to write)
run "$binary" appearance bar size small >/dev/null || fail 'bar size small'
jq '.bar.size = "xlarge"' "$tmp/cfg/bxos/appearance.json" > "$tmp/appearance.new" && cp "$tmp/appearance.new" "$tmp/cfg/bxos/appearance.json"
grep -q '^thickness = 42' "$tmp/cfg/noctalia/config.toml" || fail 'the bar starts small'
[[ "$(code "$binary" appearance bar refresh --dry-run)" == 0 ]] || fail 'refresh dry run'
grep -q '^thickness = 42' "$tmp/cfg/noctalia/config.toml" || fail 'a dry run writes nothing'
# the runner: a task makes the scheduler write it, and the event bus class beside it
run "$binary" scheduler add keep --when="every 59 minutes" -- true >/dev/null || fail 'scheduler add'
[[ -f "$tmp/data/scheduler/EventBus.bx" ]] || fail 'EventBus.bx is written beside the runner'
grep -q 'new EventBus(' "$tmp/data/scheduler/Scheduler.bx" || fail 'the runner starts the bus'
diff -r "$root/src/resources/templates/events/bxos" "$tmp/data/scheduler/bxos" >&2 || fail 'the classes of the bus are written beside the runner'
python3 "$tmp/fakehypr.py" "$tmp/run/hypr/sig1/.socket2.sock" & pids="$pids $!"
run boxlang schedule "$tmp/data/scheduler/Scheduler.bx" >"$tmp/boxlang.log" 2>&1 & pids="$pids $!"
for _ in $(seq 1 60); do [[ -S "$tmp/run/bxos/events.sock" ]] && break; sleep 0.5; done
[[ -S "$tmp/run/bxos/events.sock" ]] || fail "the bus socket never appeared: $(grep -v 'Picked up' "$tmp/boxlang.log" | head -5)"
# the bus makes the socket first and closes it for others right after (its folder is closed from the start)
for _ in $(seq 1 20); do [[ "$(stat -c %a "$tmp/run/bxos/events.sock")" == 600 ]] && break; sleep 0.1; done
[[ "$(stat -c %a "$tmp/run/bxos/events.sock")" == 600 ]] || fail 'the socket is 0600'
[[ "$(stat -c %a "$tmp/run/bxos")" == 700 ]] || fail 'the socket folder is 0700'
# the bus writes its lifecycle into the shared BxOS log (names only, never a command); it writes the line just after it opens the socket
for _ in $(seq 1 20); do grep -q '^[0-9-]* [0-9]*:[0-9][0-9]:[0-9][0-9][.][0-9]* \[INFO\] \[bxos\] events: started$' "$tmp/home/.local/share/bxos/home/logs/bxos.log" 2>/dev/null && break; sleep 0.5; done
grep -q '^[0-9-]* [0-9]*:[0-9][0-9]:[0-9][0-9][.][0-9]* \[INFO\] \[bxos\] events: started$' "$tmp/home/.local/share/bxos/home/logs/bxos.log" || fail "the bus logs its start: $(cat "$tmp/home/.local/share/bxos/home/logs/bxos.log" 2>&1)"

# the sources report: hyprland (after 2 s), udev, dbus, and a new file (the half-written .part file is not news)
# (the files source can start watching a moment after the socket appears: a.iso is made again each round until it has seen it)
touch "$tmp/home/Downloads/b.part"
for _ in $(seq 1 120); do
	files="$(run "$binary" events --json | jq -r '.data.sources.files.events // 0')"
	[[ "$files" -ge 1 ]] || { rm -f "$tmp/home/Downloads/a.iso"; touch "$tmp/home/Downloads/a.iso"; }
	n="$(run "$binary" events --json | jq -r '.data.events // 0')"; [[ "$n" -ge 8 ]] && break; sleep 0.5
done
[[ "$n" -ge 8 ]] || fail "the sources gave $n events, not 8: $(run "$binary" events --json | jq -c .data.sources)"
run "$binary" events pull --json | jq -e '.data.events == [] and .data.last >= 8' >/dev/null || fail 'pull without --since gives only the newest id'
run "$binary" events pull --since=0 --kind='usb.*' --json | jq -e '(.data.events | length) >= 1 and all(.data.events[]; .kind | startswith("usb."))' >/dev/null || fail 'pull --since with a kind prefix'
run "$binary" events --json | jq -e '.data.running == true and .data.sources.hyprland.events == 3 and .data.sources.udev.events == 2 and .data.sources.dbus.events == 2 and .data.sources.files.events == 1' >/dev/null || fail "source counts: $(run "$binary" events --json)"
# the cache source: a new .desktop file is noticed, `cache.changed` is announced once things are quiet and the built-in reaction runs `bxos cache warm`
run "$binary" events --json | jq -e '.data.sources.cache.enabled == true' >/dev/null || fail 'the cache source is listed'
printf '[Desktop Entry]\nType=Application\nName=Bus Probe\nExec=true\n' > "$tmp/home/.local/share/applications/bus-probe.desktop"
for _ in $(seq 1 40); do run "$binary" events last cache.changed --json 2>/dev/null | jq -e '.data.event.kind == "cache.changed"' >/dev/null && break; sleep 0.5; done
run "$binary" events last cache.changed --json | jq -e '.data.event.source == "cache" and (.data.event.data.dirs | map(endswith("/applications")) | any)' >/dev/null || fail "cache.changed after a new app: $(run "$binary" events --json) / $(run "$binary" events last cache.changed --json)"
for _ in $(seq 1 40); do [[ -s "$tmp/home/.cache/bxos/store/apps.json" ]] && break; sleep 0.5; done
jq -e '.data.apps | map(.name) | index("Bus Probe") != null' "$tmp/home/.cache/bxos/store/apps.json" >/dev/null || fail 'the reaction warmed the apps cache with the new app'
run "$binary" events last usb.added --json | jq -e '.data.event.text == "SanDisk Ultra Fit" and .data.event.source == "udev"' >/dev/null || fail 'udev: a usb device with its name'
run "$binary" events last battery.low --json | jq -e '.data.event.data.capacity == 12' >/dev/null || fail 'udev: battery.low at 12 percent'
# the built-in reaction: a screen added writes the bar config again (it never creates a config for a user without a BxOS bar)
for _ in $(seq 1 40); do grep -q '^thickness = 52' "$tmp/cfg/noctalia/config.toml" 2>/dev/null && break; sleep 0.5; done
grep -q '^thickness = 52' "$tmp/cfg/noctalia/config.toml" || fail 'monitor.added: the bar config was not refreshed'
run "$binary" events last window.open --json | jq -e '.data.event.data.class == "kitty" and .data.event.data.workspace == "2"' >/dev/null || fail 'hyprland: openwindow'
run "$binary" events last workspace --json | jq -e '.data.event.text == "3"' >/dev/null || fail 'hyprland: workspace'
run "$binary" events last monitor.added --json | jq -e '.data.event.text == "DP-1"' >/dev/null || fail 'hyprland: monitoradded'
run "$binary" events last sleep --json | jq -e '.data.event.kind == "sleep"' >/dev/null || fail 'dbus: sleep'
run "$binary" events last network.connected --json | jq -e '.data.event.data.state == 70' >/dev/null || fail 'dbus: network'
run "$binary" events last file.created --json | jq -e '.data.event.text == "a.iso" and (.data.event.data.path | endswith("/Downloads/a.iso"))' >/dev/null || fail 'files: a new file'
run "$binary" events last window.close --json | jq -e '.ok and .data.found == false' >/dev/null || fail 'a kind that never happened is not found'

# the hook ran for the usb event, with the event JSON on stdin
for _ in $(seq 1 20); do [[ -s "$tmp/hook-out.txt" ]] && break; sleep 0.25; done
jq -e '.kind == "usb.added" and .text == "SanDisk Ultra Fit"' "$tmp/hook-out.txt" >/dev/null || fail "the hook got the event on stdin: $(cat "$tmp/hook-out.txt" 2>/dev/null)"

# emit, tail (with a kind filter) and announce reaching the bus
run "$binary" events emit custom.test "hello bus" --data='{"n":1}' --json | jq -e '.ok and .data.id > 0' >/dev/null || fail 'emit'
run "$binary" events last custom.test --json | jq -e '.data.event.text == "hello bus" and .data.event.data.n == 1 and .data.event.source == "cli"' >/dev/null || fail 'emit: stored with its data'
run "$binary" events tail --since=0 --kind='usb.*' --count=1 --json | jq -e '.kind == "usb.added"' >/dev/null || fail 'tail --since=0 with a kind'
# repeat the announcement until the tail is listening (a slow start would miss a single one)
( for _ in $(seq 1 15); do sleep 1; run "$binary" announce send "Backup done" --kind=custom >/dev/null; done ) & ann=$!
run "$binary" events tail --kind=custom --count=1 --wait=20 --json | jq -e '.source == "announce" and .text == "Backup done"' >/dev/null || fail 'an announcement reaches the bus'
kill "$ann" 2>/dev/null; wait "$ann" 2>/dev/null || true
# a hook that announces cannot loop: BXOS_IN_HOOK stops the announce bridge
BXOS_IN_HOOK=1 run "$binary" announce send "Quiet" --kind=custom >/dev/null
run "$binary" events last custom --json | jq -e '.data.event.text == "Backup done"' >/dev/null || fail 'inside a hook an announcement is not given to the bus'

# a source turned off stops; turned on starts again
run "$binary" events source disable dbus >/dev/null
for _ in $(seq 1 20); do run "$binary" events source list --json | jq -e '.data.running == true' >/dev/null && break; sleep 0.25; done
run "$binary" events --json | jq -e '.data.sources.dbus.enabled == false and .data.sources.dbus.state == "off"' >/dev/null || fail 'dbus is off after disable'
run "$binary" events source enable dbus >/dev/null
run "$binary" events hook remove h1 >/dev/null || fail 'hook remove'
run "$binary" events --json | jq -e '.data.hooks == 0 and .data.sources.dbus.enabled == true' >/dev/null || fail 'reload: hooks gone, dbus on'
# the same socket speaks in channels: subscribe to `system`, then an event emitted by the command arrives as a message
mkfifo "$tmp/ask"; ( nc -U "$tmp/run/bxos/events.sock" < "$tmp/ask" > "$tmp/channel.txt" ) & pids="$pids $!"
exec 9> "$tmp/ask"; echo '{"identifier":"t1","channel":"control","type":"subscribe","data":{"channels":["system"]}}' >&9
for _ in $(seq 1 40); do grep -q subscribed "$tmp/channel.txt" && break; sleep 0.1; done
run "$binary" events emit custom.channel "over a channel" >/dev/null || fail 'emit for the channel'
for _ in $(seq 1 40); do grep -q custom.channel "$tmp/channel.txt" && break; sleep 0.1; done
exec 9>&-
jq -es 'map(select(.channel == "system" and .type == "custom.channel"))[0].data.text == "over a channel"' "$tmp/channel.txt" >/dev/null || fail "a system event on its channel: $(cat "$tmp/channel.txt")"
echo "events-test ok"
