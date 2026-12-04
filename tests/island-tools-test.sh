#!/usr/bin/env bash
# `bxrig timer`, `airplane`, `usb` and `downloads` with fake tools and a fake clock. Usage: island-tools-test.sh BINARY
. "$(dirname "$0")/lib/harness.sh"
mkdir -p "$tmp/home/Downloads" "$tmp/bin"
export LOG="$tmp/log"; : > "$LOG"
# the clock: `date +%s` answers the number in $tmp/now
echo 1000000 > "$tmp/now"
stub date 'if [[ "$1" == "+%s" ]]; then cat "'"$tmp"'/now"; else /usr/bin/date "$@"; fi'
stub notify-send 'echo "notify $*" >> "$LOG"'
run() { env HOME="$tmp/home" BXRIG_STATE_HOME="$tmp/state" BXRIG_CONFIG_HOME="$tmp/cfg" BXRIG_DOWNLOADS="$tmp/home/Downloads" PATH="$tmp/bin:$PATH" LOG="$LOG" "$@"; }
tm() { run "$binary" timer "$@"; }
at() { echo "$1" > "$tmp/now"; }

# ---- timer ----
tm status --json | jq -e '.data.active == false' >/dev/null || fail 'no timer at the start'
[[ "$(code "$binary" timer start abc)" == 2 ]] || fail 'a bad duration exits 2'
tm start 90s --label=Tea --json | jq -e '.data.remaining == 90 and .data.label == "Tea" and .data.mode == "timer"' >/dev/null || fail 'start 90s'
at 1000030; tm status --json | jq -e '.data.remaining == 60 and .data.running' >/dev/null || fail 'remaining after 30 s'
tm pause >/dev/null; at 1000100; tm status --json | jq -e '.data.remaining == 60 and .data.paused and (.data.running | not)' >/dev/null || fail 'paused time does not run'
tm resume >/dev/null; at 1000130; tm status --json | jq -e '.data.remaining == 30' >/dev/null || fail 'resume'
at 1000200; tm status --json | jq -e '.data.finished and .data.remaining == 0' >/dev/null || fail 'finished'
grep -q 'notify .*Timer done' "$LOG" || fail 'the finished countdown sends a notice'
tm status >/dev/null; [[ "$(grep -c 'Timer done' "$LOG")" == 1 ]] || fail 'the notice is sent once'
tm start 1:30 --json | jq -e '.data.duration == 90' >/dev/null || fail 'mm:ss'
tm start 2h --json | jq -e '.data.duration == 7200' >/dev/null || fail '2h'
tm start 25 --json | jq -e '.data.duration == 1500' >/dev/null || fail 'bare minutes'
tm start 1h30m --json | jq -e '.data.duration == 5400' >/dev/null || fail '1h30m'
tm start 5m --dry-run --json | jq -e '.dry_run == true' >/dev/null || fail 'dry run'

# ---- pomodoro: the next turn starts by itself ----
at 2000000; tm pomodoro --work=1:00 --rest=30s >/dev/null
at 2000070; tm status --json | jq -e '.data.phase == "rest" and .data.remaining == 20 and .data.cycle == 1' >/dev/null || fail "rest turn: $(tm status --json | jq -c .data)"
at 2000100; tm status --json | jq -e '.data.phase == "work" and .data.cycle == 2 and .data.remaining == 50' >/dev/null || fail 'back to work, cycle 2'

# ---- stopwatch ----
at 3000000; tm stopwatch >/dev/null
at 3000045; tm lap --json | jq -e '.data.laps == [45]' >/dev/null || fail 'lap'
tm status --json | jq -e '.data.mode == "stopwatch" and .data.elapsed == 45' >/dev/null || fail 'stopwatch elapsed'
tm stop --json | jq -e '.data.stopped == true' >/dev/null || fail 'stop'
tm status --json | jq -e '.data.active == false' >/dev/null || fail 'cleared'
[[ "$(code "$binary" timer lap)" == 4 ]] || fail 'lap without a stopwatch exits 4'

# ---- airplane ----
stub rfkill 'if [[ "$1" == "--json" ]]; then cat "'"$tmp"'/rfkill.json"; else echo "rfkill $*" >> "$LOG"; fi'
echo '{"rfkilldev":[{"id":0,"type":"wlan","device":"phy0","soft":"unblocked","hard":"unblocked"},{"id":1,"type":"bluetooth","device":"hci0","soft":"blocked","hard":"unblocked"}]}' > "$tmp/rfkill.json"
run "$binary" airplane status --json | jq -e '.data.state == "partial" and (.data.radios | length) == 2' >/dev/null || fail 'partial'
[[ "$(code "$binary" airplane on)" == 2 ]] || fail 'on without --yes is a plan'
: > "$LOG"; run "$binary" airplane toggle --yes >/dev/null; grep -q 'rfkill block all' "$LOG" || fail "toggle from partial blocks all: $(cat "$LOG")"
echo '{"rfkilldev":[{"id":0,"type":"wlan","device":"phy0","soft":"blocked","hard":"unblocked"}]}' > "$tmp/rfkill.json"
run "$binary" airplane status --json | jq -e '.data.state == "on"' >/dev/null || fail 'on'
: > "$LOG"; run "$binary" airplane toggle --yes >/dev/null; grep -q 'rfkill unblock all' "$LOG" || fail 'toggle from on unblocks'
run "$binary" airplane off --dry-run | grep -q 'rfkill unblock all' || fail 'dry run shows the command'

# ---- usb ----
stub lsblk 'cat "'"$tmp"'/lsblk.json"'
stub udisksctl 'echo "udisksctl $*" >> "$LOG"'
cat > "$tmp/lsblk.json" <<'JSON'
{"blockdevices":[{"name":"nvme0n1","path":"/dev/nvme0n1","size":"500G","type":"disk","rm":false,"hotplug":false,"children":[{"name":"nvme0n1p1","path":"/dev/nvme0n1p1","type":"part","mountpoint":"/"}]},
{"name":"sdb","path":"/dev/sdb","size":"14.8G","type":"disk","rm":true,"hotplug":true,"model":"Cruzer","children":[{"name":"sdb1","path":"/dev/sdb1","size":"14.8G","type":"part","label":"STICK","mountpoint":"/run/media/u/STICK"}]}]}
JSON
run "$binary" usb status --json | jq -e '.data.count == 1 and .data.drives[0].path == "/dev/sdb" and .data.drives[0].mounted and .data.drives[0].parts[0].label == "STICK"' >/dev/null || fail 'usb status'
[[ "$(code "$binary" usb eject sdb)" == 2 ]] || fail 'eject without --yes is a plan'
[[ "$(code "$binary" usb eject nvme0n1 --yes)" == 4 ]] || fail 'a fixed disk is refused'
: > "$LOG"; run "$binary" usb eject sdb --yes >/dev/null
grep -q 'udisksctl unmount -b /dev/sdb1' "$LOG" && grep -q 'udisksctl power-off -b /dev/sdb' "$LOG" || fail "eject steps: $(cat "$LOG")"

# ---- downloads ----
D="$tmp/home/Downloads"; at 4000000
: > "$D/movie.mkv.part"; : > "$D/old.crdownload"; : > "$D/report.pdf"; : > "$D/ancient.zip"
touch -d @3999990 "$D/movie.mkv.part"; touch -d @3990000 "$D/old.crdownload"; touch -d @3999900 "$D/report.pdf"; touch -d @3000000 "$D/ancient.zip"
run "$binary" downloads status --json | jq -e '(.data.active | map(.name)) == ["movie.mkv.part"] and (.data.recent | map(.name)) == ["report.pdf"]' >/dev/null || fail "downloads: $(run "$binary" downloads status --json | jq -c .data)"
# ---- island settings ----
run "$binary" appearance island --json | jq -e '.data.at_rest == "weather" and .data.rest_weather == "full" and .data.peek_seconds == 5 and (.data.sources | length) == 4 and (.data.settings | length) == 10 and (.data.ai_agents | length) == 0 and (.data.peeks | length) == 10 and .data.news_click == "open"' >/dev/null || fail 'island defaults'
run "$binary" appearance island set peek-seconds 9 >/dev/null; run "$binary" appearance island --json | jq -e '.data.peek_seconds == 9' >/dev/null || fail 'peek-seconds saved'
run "$binary" appearance island set sources media,timer >/dev/null; run "$binary" appearance island --json | jq -e '.data.sources == ["media","timer"]' >/dev/null || fail 'sources saved in order'
run "$binary" appearance island set peek-seconds 0 >/dev/null; run "$binary" appearance island --json | jq -e '.data.peek_seconds == 0' >/dev/null || fail 'peek-seconds 0 means until clicked'
run "$binary" appearance island set ai-agents claude-code >/dev/null; run "$binary" appearance island --json | jq -e '.data.ai_agents == ["claude-code"]' >/dev/null || fail 'ai-agents saved'
run "$binary" appearance island set news-click dismiss >/dev/null; run "$binary" appearance island --json | jq -e '.data.news_click == "dismiss"' >/dev/null || fail 'news-click saved'
[[ "$(code "$binary" appearance island set peek-seconds 99)" == 2 ]] || fail 'a number out of range exits 2'
[[ "$(code "$binary" appearance island set at-rest nope)" == 2 ]] || fail 'an unknown choice exits 2'
for v in weather clock last glyph hidden; do run "$binary" appearance island set at-rest $v --json | jq -e --arg v $v '.ok and .data.value == $v' >/dev/null || fail "at-rest $v"; done
for v in icon temp icon-temp full; do run "$binary" appearance island set rest-weather $v --json | jq -e --arg v $v '.ok and .data.value == $v' >/dev/null || fail "rest-weather $v"; done
[[ "$(code "$binary" appearance island set rest-weather words)" == 2 ]] || fail 'an unknown rest-weather exits 2'
run "$binary" appearance island reset >/dev/null
[[ "$(code "$binary" appearance island set nope 1)" == 2 ]] || fail 'an unknown key exits 2'
[[ "$(code "$binary" appearance island set sources media,nope)" == 2 ]] || fail 'an unknown list entry exits 2'
run "$binary" appearance island set click last --dry-run >/dev/null; run "$binary" appearance island --json | jq -e '.data.click == "card"' >/dev/null || fail 'dry run writes nothing'
run "$binary" appearance island reset >/dev/null; run "$binary" appearance island --json | jq -e '.data.peek_seconds == 5' >/dev/null || fail 'reset'

# ---- announce: the global queue the pill listens to ----
an() { run "$binary" announce "$@"; }
an pull --json | jq -e '.data.events == [] and .data.last == 0' >/dev/null || fail 'an empty queue'
an send "Backup done" --kind=custom --seconds=8 --json | jq -e '.data.event.id == 1 and .data.event.kind == "custom" and .data.event.glyph == "bell" and .data.event.seconds == 8 and .data.event.at == 4000000' >/dev/null || fail "send: $(an pull --json)"
an send "Shot" --kind=screenshot --open=/tmp/shots --json | jq -e '.data.event.id == 2 and .data.event.glyph == "camera" and .data.event.open == "/tmp/shots"' >/dev/null || fail 'send a kind, its glyph and open'
an pull --json | jq -e '(.data.events | length) == 2 and .data.last == 2' >/dev/null || fail 'pull lists everything'
an pull --since=1 --json | jq -e '(.data.events | map(.text)) == ["Shot"] and .data.last == 2' >/dev/null || fail 'pull --since lists only the newer events'
an pull --since=2 --json | jq -e '.data.events == [] and .data.last == 2' >/dev/null || fail 'nothing newer'
[[ "$(code "$binary" announce send)" == 2 ]] || fail 'send needs a text'
[[ "$(code "$binary" announce send hi --kind=nope)" == 2 ]] || fail 'an unknown kind exits 2'
[[ "$(code "$binary" announce send hi --seconds=99)" == 2 ]] || fail '--seconds out of range exits 2'
[[ "$(code "$binary" announce pull --since=x)" == 2 ]] || fail 'a bad --since exits 2'
an send "dry" --dry-run >/dev/null; an pull --json | jq -e '.data.last == 2' >/dev/null || fail 'a dry run stores nothing'
for i in $(seq 1 55); do an send "n$i" >/dev/null; done
an pull --json | jq -e '(.data.events | length) == 50 and .data.last == 57 and .data.events[0].text == "n6"' >/dev/null || fail "the queue keeps the newest 50: $(an pull --json | jq -c '[.data.last, (.data.events|length)]')"
an kinds --json | jq -e '.data.kinds.color == "color-picker" and .data.kinds.qr == "qrcode"' >/dev/null || fail 'kinds'
an clear >/dev/null; an pull --json | jq -e '.data.last == 0' >/dev/null || fail 'clear'

# ---- ai running: the installed agents of the catalog, counted by process name ----
stub claude 'true'; stub codex 'true'
stub pgrep 'if [[ "$2" == "claude" ]]; then echo 2; elif [[ "$2" == "codex" ]]; then echo 1; else echo 0; fi'
stub tmux 'if [[ "$1" == "list-sessions" ]]; then printf "bxrig-ai-a\nbxrig-ai-b\nother\n"; else exit 1; fi'
run "$binary" ai running --json | jq -e '(.data.agents | map(select(.id == "claude-code")) | .[0].running) == 2 and (.data.agents | map(select(.id == "codex-cli")) | .[0].running) == 1 and (.data.agents | map(.id) | index("gemini-cli")) == null' >/dev/null || fail "ai running: $(run "$binary" ai running --json | jq -c .data)"
run "$binary" ai running --json | jq -e '.data.total >= 3 and (.data.agents | last | .id) == "bxrig"' >/dev/null || fail 'ai running adds the BxRig sessions row last'
echo "island-tools-test ok"
