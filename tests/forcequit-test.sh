#!/usr/bin/env bash
# `bxrig forcequit list|quit|--pick` with a fake hyprctl, ps, kill and noctalia. Usage: forcequit-test.sh BINARY
. "$(dirname "$0")/lib/harness.sh"
mkdir -p "$tmp/bin" "$tmp/home"; export LOG="$tmp/log"; : > "$LOG"; export DEAD="$tmp/dead"; : > "$DEAD"
cat > "$tmp/bin/hyprctl" <<'F'
#!/usr/bin/env bash
echo "hyprctl $*" >> "$LOG"
[[ "$1" == clients ]] && cat <<'J'
[{"address":"0x1","class":"firefox","title":"Docs","pid":100,"mapped":true},
 {"address":"0x2","class":"firefox","title":"Mail","pid":100,"mapped":true},
 {"address":"0x3","class":"Slack","title":"general","pid":200,"mapped":true},
 {"address":"0x4","class":"ghostty","title":"zsh","pid":300,"mapped":true},
 {"address":"0x5","class":"stubborn","title":"x","pid":400,"mapped":true}]
J
exit 0
F
cat > "$tmp/bin/ps" <<'F'
#!/usr/bin/env bash
if [[ "$1" == -p ]]; then grep -qx "$2" "$DEAD" && exit 1; case "$2" in 100|200|300|400) exit 0 ;; *) exit 1 ;; esac; fi
printf '100 Ssl 1153024\n200 D 204800\n300 S 51200\n400 S 10240\n'
F
cat > "$tmp/bin/kill" <<'F'
#!/usr/bin/env bash
echo "kill $*" >> "$LOG"
pid="${@: -1}"
[[ "$pid" == 400 && "$1" != -9 ]] && exit 0
echo "$pid" >> "$DEAD"
F
printf '#!/usr/bin/env bash\nexit 0\n' > "$tmp/bin/sleep"
printf '#!/usr/bin/env bash\necho "noctalia $*" >> "$LOG"\n' > "$tmp/bin/noctalia"
chmod +x "$tmp/bin"/*
run() { env HOME="$tmp/home" USER=dev HYPRLAND_INSTANCE_SIGNATURE=x BXRIG_CONFIG_HOME="$tmp/cfg" PATH="$tmp/bin:$PATH" LOG="$LOG" DEAD="$DEAD" "$@"; }
has() { grep -qF -- "$1" "$LOG"; }

run "$binary" forcequit list --json | jq -e '(.data.apps | length) == 4 and ([.data.apps[] | select(.id == "firefox")][0].windows == 2) and ([.data.apps[] | select(.id == "firefox")][0].memory_mb == 1126) and ([.data.apps[] | select(.name == "Slack")][0].state == "stuck") and ([.data.apps[] | select(.id == "ghostty")][0].state == "ok")' >/dev/null || fail 'list: one app per class, windows, memory, a process in D sleep is stuck'
run "$binary" forcequit list | grep -q 'STUCK' || fail 'the text list marks a stuck app'
set +e; env HOME="$tmp/home" USER=dev BXRIG_CONFIG_HOME="$tmp/cfg" PATH="$tmp/bin:$PATH" LOG="$LOG" "$binary" forcequit list --json >/dev/null 2>&1; c=$?; set -e
[[ "$c" == 4 ]] || fail "without Hyprland the list exits 4 ($c)"

# quit: a plan, then SIGTERM, and a process that ignores it gets SIGKILL
: > "$LOG"; [[ "$(code "$binary" forcequit quit slack)" == 2 ]] && ! has 'kill' || fail 'quit without --yes is a plan'
run "$binary" forcequit quit slack --dry-run --json | jq -e '.dry_run and .data.pids[0] == 200' >/dev/null || fail 'dry run'
run "$binary" forcequit quit slack --yes --json | jq -e '.data.closed == true and (.data.killed | length) == 0' >/dev/null && has 'kill 200' && ! has 'kill -9 200' || fail 'quit asks politely first'
run "$binary" forcequit quit stubborn --yes --json | jq -e '.data.closed == true and .data.killed[0] == 400' >/dev/null && has 'kill -9 400' || fail 'what is still there after 3 s is killed'
[[ "$(code "$binary" forcequit quit nothere --yes)" == 4 && "$(code "$binary" forcequit quit)" == 2 && "$(code "$binary" forcequit nonsense)" == 2 ]] || fail 'unknown app 4, missing 2'
: > "$DEAD"; run "$binary" forcequit quit pid:300 --yes >/dev/null && has 'kill 300' || fail 'quit pid:N'

# no words: the window when Noctalia is there, else the crosshair; --pick is the crosshair
: > "$LOG"; run "$binary" forcequit >/dev/null; has 'noctalia msg panel-toggle bxrig/forcequit:panel' || fail 'forcequit opens the panel'
: > "$LOG"; run "$binary" forcequit --pick >/dev/null; has 'hyprctl kill' && ! has 'noctalia' || fail '--pick is the crosshair'
echo "forcequit-test ok"
