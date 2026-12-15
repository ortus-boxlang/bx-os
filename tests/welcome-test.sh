#!/usr/bin/env bash
# `bxos welcome`: the Welcome setup (the Noctalia panel bxos/setup). Plan, marker, the panel launch and the session hook; nothing is changed. Usage: welcome-test.sh [binary]
. "$(dirname "$0")/lib/harness.sh"
export HOME="$tmp/home" XDG_STATE_HOME="$tmp/state" XDG_CONFIG_HOME="$tmp/config"
mkdir -p "$HOME" "$XDG_STATE_HOME" "$XDG_CONFIG_HOME"
run() { PATH="$tmp/bin:$PATH" "$binary" "$@"; }
marker="$XDG_STATE_HOME/bxos/welcome-done"
run welcome status --json | jq -e '.data.done == false' >/dev/null || fail 'status: not done at first'
run welcome skip --json | jq -e '.ok' >/dev/null && [[ -e "$marker" ]] || fail 'skip marks the welcome done'
run welcome status --json | jq -e '.data.done == true' >/dev/null || fail 'status after skip'
rm -f "$marker"
printf '%s\n' '{"theme_name":"nord","night_shift":true,"launcher":"vicinae","ai_local":["llamacpp","ollama"],"ai_agents":["claude-code"]}' > "$tmp/a.json"
# the welcome plan: its packages first, then what you see; nothing of the install
run welcome --answers="$tmp/a.json" --dry-run --json | jq -e '.data.steps[0].id == "welcome-apps" and ([.data.steps[].id] | index("theme") != null and index("bar") == null and index("ai-setup") != null and index("hyprland") == null)' >/dev/null || fail 'welcome plan'
[[ ! -e "$marker" ]] || fail 'a dry run does not mark it done'
# the install stage for the same answers leaves them out and says they wait for the first login
run wizard apply --stage=install --answers="$tmp/a.json" --dry-run --json | jq -e '([.data.steps[].id] | index("theme") == null and index("ai-setup") == null and index("welcome-apps") == null) and (.data.notes | map(test("first log in")) | any)' >/dev/null || fail 'install plan leaves the welcome steps out'
# init --answers runs both stages (scripted installs), so the welcome steps are in it
run init --answers="$tmp/a.json" --dry-run --json | jq -e '[.data.steps[].id] | index("theme") != null and index("welcome-apps") == 0' >/dev/null || fail 'init --answers has the welcome steps'
# Vicinae is the BxOS runner and part of the install: even an empty answers file sets it up (and the gestures), a file may still name another one, and the welcome stage has none of it
printf '{}' > "$tmp/empty.json"
run init --answers="$tmp/empty.json" --dry-run --json | jq -e '([.data.steps[] | select(.id == "launcher-setup" or .id == "launcher" or .id == "menu") | .argv | join(" ")] | any(test("runner set vicinae")) and any(test("runner menu-set vicinae")) and any(test("launcher setup"))) and ([.data.steps[] | select(.id == "runner-apps") | .argv | join(" ")] | any(test("vicinae"))) and ([.data.steps[].id] | index("gestures") != null)' >/dev/null || fail 'the install always sets up Vicinae and the gestures'
run welcome --answers="$tmp/empty.json" --dry-run --json | jq -e '[.data.steps[].id] | (index("launcher") == null and index("launcher-setup") == null and index("gestures") == null)' >/dev/null || fail 'the welcome stage has no runner or gestures step'
printf '{"launcher":"rofi"}' > "$tmp/rofi.json"
run init --answers="$tmp/rofi.json" --dry-run --json | jq -e '[.data.steps[] | select(.id == "launcher") | .argv | join(" ")] | any(test("runner set rofi"))' >/dev/null || fail 'an answers file may still name another runner'
# the session's launch (--first-login) opens nothing once it is done
mkdir -p "$(dirname "$marker")"; echo done > "$marker"
run welcome status --json | jq -e '.data.done == true' >/dev/null || fail 'status: done after the marker'
export LOG="$tmp/noctalia.log"; : > "$LOG"
stub noctalia 'echo "$*" >> "$LOG"; [[ "$*" == "msg plugins list" ]] && echo "bxos/setup [local] 1.0.0 enabled"; true'
[[ "$(code welcome --first-login)" == 0 ]] || fail '--first-login exits 0 when done'
[[ ! -s "$LOG" ]] || fail "--first-login called noctalia although the welcome is done: $(cat "$LOG")"
# plain `bxos welcome` (the Setup menu and the quick tile) opens the panel even when it is done
[[ "$(code welcome)" == 0 ]] || fail 'welcome exits 0'
grep -qx 'msg panel-open bxos/setup:panel' "$LOG" && ! grep -q 'panel-toggle' "$LOG" || fail "welcome opens the setup panel: $(cat "$LOG" 2>&1)"
run welcome --json | jq -e '.data.opened == true' >/dev/null || fail 'welcome --json says opened'
# and the session's launch while it is not done opens the panel too
rm -f "$marker"; : > "$LOG"
[[ "$(code welcome --first-login)" == 0 ]] || fail '--first-login exits 0'
grep -qx 'msg panel-open bxos/setup:panel' "$LOG" || fail "the first login opens the setup panel: $(cat "$LOG" 2>&1)"
[[ "$(head -1 "$LOG")" == 'msg plugins list' ]] || fail "the first login asks Noctalia for its plugins first: $(cat "$LOG")"
# a Noctalia that has not loaded the Setup plugin yet: the first login waits, then gives up with exit 4 and opens nothing
: > "$LOG"; stub noctalia 'echo "$*" >> "$LOG"; true'
[[ "$(BXOS_WELCOME_WAIT=0 code welcome --first-login)" == 4 ]] || fail 'the first login gives up when Noctalia never loads the plugin'
! grep -q 'panel-open' "$LOG" || fail "the first login opened the panel before Noctalia was ready: $(cat "$LOG")"
# it is ready on the second check: the panel opens
: > "$LOG"; stub noctalia 'echo "$*" >> "$LOG"; [[ "$*" == "msg plugins list" ]] && (( $(grep -c "plugins list" "$LOG") > 1 )) && echo "bxos/setup [local]"; true'
[[ "$(BXOS_WELCOME_WAIT=10 code welcome --first-login)" == 0 ]] && grep -qx 'msg panel-open bxos/setup:panel' "$LOG" || fail "the first login waits for Noctalia, then opens: $(cat "$LOG")"
# without Noctalia it is a precondition failure (exit 4)
rm -f "$tmp/bin/noctalia"
command -v noctalia >/dev/null 2>&1 || [[ "$(code welcome)" == 4 ]] || fail 'welcome without noctalia exits 4'
mkdir -p "$(dirname "$marker")"; echo done > "$marker"
# the quick action: a default tile that runs it
run quick list --json | jq -e '.data.tiles | map(select(.id == "welcome")) | .[0] | .kind == "action"' >/dev/null || fail 'Welcome setup is a quick action tile'
# the session hook: the generated Hyprland module opens it once, only while the marker is missing
out="$(run keys render hyprland)"
hook="$(grep 'bxos welcome' <<<"$out")"
! grep -q 'sleep' <<<"$hook" && grep -q 'bxos welcome --first-login' <<<"$hook" && ! grep -q -- '--window' <<<"$hook" || fail 'the session opens the Welcome setup panel'
grep -qF "test -e \"$marker\"" <<<"$out" || fail 'the hook checks the done marker first'
echo "welcome tests passed"
