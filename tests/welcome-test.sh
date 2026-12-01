#!/usr/bin/env bash
# `bxrig welcome`: the first-login welcome wizard. Plan, marker and the session hook; nothing is changed. Usage: welcome-test.sh [binary]
. "$(dirname "$0")/lib/harness.sh"
export HOME="$tmp/home" XDG_STATE_HOME="$tmp/state" XDG_CONFIG_HOME="$tmp/config"
mkdir -p "$HOME" "$XDG_STATE_HOME" "$XDG_CONFIG_HOME"
run() { PATH="$tmp/bin:$PATH" "$binary" "$@"; }
marker="$XDG_STATE_HOME/bxrig/welcome-done"
run welcome status --json | jq -e '.data.done == false' >/dev/null || fail 'status: not done at first'
printf '%s\n' '{"theme_name":"nord","bar_position":"top","dock":true,"night_shift":true,"launcher":"vicinae","ai_local":["llamacpp","ollama"],"ai_agents":["claude-code"]}' > "$tmp/a.json"
# the welcome plan: its packages first, then what you see; nothing of the install
run welcome --answers="$tmp/a.json" --dry-run --json | jq -e '.data.steps[0].id == "welcome-apps" and ([.data.steps[].id] | index("theme") != null and index("bar") != null and index("ai-setup") != null and index("hyprland") == null)' >/dev/null || fail 'welcome plan'
[[ ! -e "$marker" ]] || fail 'a dry run does not mark it done'
# the install plan for the same answers leaves them out and says they wait for the first login
run init --answers="$tmp/a.json" --dry-run --json | jq -e '([.data.steps[].id] | index("theme") == null and index("ai-setup") == null and index("welcome-apps") == null) and (.data.notes | map(test("first log in")) | any)' >/dev/null || fail 'install plan leaves the welcome steps out'
# --window opens nothing once it is done
mkdir -p "$(dirname "$marker")"; echo done > "$marker"
run welcome status --json | jq -e '.data.done == true' >/dev/null || fail 'status: done after the marker'
export LOG="$tmp/term.log"; : > "$LOG"
stub ghostty 'echo "terminal started" >> "$LOG"'
[[ "$(code welcome --window)" == 0 ]] || fail '--window exits 0 when done'
sleep 1; [[ ! -s "$LOG" ]] || fail '--window opened a terminal although the welcome is done'
# the session hook: the generated Hyprland module opens it once, only while the marker is missing
out="$(run keys render hyprland)"
grep -q 'bxrig welcome --window' <<<"$out" || fail 'the session starts the welcome wizard'
grep -qF "test -e \"$marker\"" <<<"$out" || fail 'the hook checks the done marker first'
echo "welcome tests passed"
