#!/usr/bin/env bash
# `bxrig welcome`: the first-login welcome wizard. Plan, marker and the session hook; nothing is changed. Usage: welcome-test.sh [binary]
. "$(dirname "$0")/lib/harness.sh"
export HOME="$tmp/home" XDG_STATE_HOME="$tmp/state" XDG_CONFIG_HOME="$tmp/config"
mkdir -p "$HOME" "$XDG_STATE_HOME" "$XDG_CONFIG_HOME"
run() { PATH="$tmp/bin:$PATH" "$binary" "$@"; }
marker="$XDG_STATE_HOME/bxrig/welcome-done"
run welcome status --json | jq -e '.data.done == false' >/dev/null || fail 'status: not done at first'
run welcome skip --json | jq -e '.ok' >/dev/null && [[ -e "$marker" ]] || fail 'skip marks the welcome done'
run welcome status --json | jq -e '.data.done == true' >/dev/null || fail 'status after skip'
rm -f "$marker"
printf '%s\n' '{"theme_name":"nord","bar_position":"top","dock":true,"night_shift":true,"launcher":"vicinae","ai_local":["llamacpp","ollama"],"ai_agents":["claude-code"]}' > "$tmp/a.json"
# the welcome plan: its packages first, then what you see; nothing of the install
run welcome --answers="$tmp/a.json" --dry-run --json | jq -e '.data.steps[0].id == "welcome-apps" and ([.data.steps[].id] | index("theme") != null and index("bar") != null and index("ai-setup") != null and index("hyprland") == null)' >/dev/null || fail 'welcome plan'
[[ ! -e "$marker" ]] || fail 'a dry run does not mark it done'
# the install plan for the same answers leaves them out and says they wait for the first login
run init --answers="$tmp/a.json" --dry-run --json | jq -e '([.data.steps[].id] | index("theme") == null and index("ai-setup") == null and index("welcome-apps") == null) and (.data.notes | map(test("first log in")) | any)' >/dev/null || fail 'install plan leaves the welcome steps out'
# Vicinae is the BxRig runner and part of the install: even an empty answers file sets it up (and the gestures), a file may still name another one, and the welcome stage has none of it
printf '{}' > "$tmp/empty.json"
run init --answers="$tmp/empty.json" --dry-run --json | jq -e '([.data.steps[] | select(.id == "launcher-setup" or .id == "launcher" or .id == "menu") | .argv | join(" ")] | any(test("runner set vicinae")) and any(test("runner menu-set vicinae")) and any(test("launcher setup"))) and ([.data.steps[] | select(.id == "runner-apps") | .argv | join(" ")] | any(test("vicinae"))) and ([.data.steps[].id] | index("gestures") != null)' >/dev/null || fail 'the install always sets up Vicinae and the gestures'
run welcome --answers="$tmp/empty.json" --dry-run --json | jq -e '[.data.steps[].id] | (index("launcher") == null and index("launcher-setup") == null and index("gestures") == null)' >/dev/null || fail 'the welcome stage has no runner or gestures step'
printf '{"launcher":"rofi"}' > "$tmp/rofi.json"
run init --answers="$tmp/rofi.json" --dry-run --json | jq -e '[.data.steps[] | select(.id == "launcher") | .argv | join(" ")] | any(test("runner set rofi"))' >/dev/null || fail 'an answers file may still name another runner'
# the session's launch (--window --first-login) opens nothing once it is done
mkdir -p "$(dirname "$marker")"; echo done > "$marker"
run welcome status --json | jq -e '.data.done == true' >/dev/null || fail 'status: done after the marker'
export LOG="$tmp/term.log"; : > "$LOG"
stub ghostty 'echo "terminal started" >> "$LOG"'
[[ "$(code welcome --window --first-login)" == 0 ]] || fail '--window --first-login exits 0 when done'
sleep 1; [[ ! -s "$LOG" ]] || fail '--window --first-login opened a terminal although the welcome is done'
# --window alone (the Welcome setup quick action) opens the wizard even when it is done: plain `bxrig welcome`, no --first-login, no --force
: > "$LOG"; stub ghostty 'echo "$*" >> "$LOG"'
[[ "$(code welcome --window)" == 0 ]] || fail '--window exits 0'
for _ in 1 2 3 4 5 6 7 8 9 10; do [[ -s "$LOG" ]] && break; sleep 0.3; done
grep -q 'welcome$' "$LOG" && ! grep -q -- '--first-login\|--force' "$LOG" || fail "the window runs plain bxrig welcome: $(cat "$LOG" 2>&1)"
# and the session's launch while it is not done runs it as the first login
rm -f "$marker"; : > "$LOG"
[[ "$(code welcome --window --first-login)" == 0 ]] || fail '--window --first-login exits 0'
for _ in 1 2 3 4 5 6 7 8 9 10; do [[ -s "$LOG" ]] && break; sleep 0.3; done
grep -q 'welcome --first-login' "$LOG" || fail "the first login runs welcome --first-login: $(cat "$LOG" 2>&1)"
mkdir -p "$(dirname "$marker")"; echo done > "$marker"
# the quick action: a default tile that runs it
run quick list --json | jq -e '.data.tiles | map(select(.id == "welcome")) | .[0] | .kind == "action"' >/dev/null || fail 'Welcome setup is a quick action tile'
# the session hook: the generated Hyprland module opens it once, only while the marker is missing
out="$(run keys render hyprland)"
grep -q 'bxrig welcome --window --first-login' <<<"$out" || fail 'the session starts the welcome wizard'
grep -qF "test -e \"$marker\"" <<<"$out" || fail 'the hook checks the done marker first'
echo "welcome tests passed"
