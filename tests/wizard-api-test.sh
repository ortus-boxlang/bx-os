#!/usr/bin/env bash
# `bxos wizard spec` and `wizard apply`: the setup wizard as data and as a runner. A fake "bxos" records the steps. Usage: wizard-api-test.sh BINARY
. "$(dirname "$0")/lib/harness.sh"
export LOG="$tmp/log"; : > "$LOG"; mkdir -p "$tmp/bin" "$tmp/home"
cat > "$tmp/self" <<'FAKE'
#!/usr/bin/env bash
echo "bxos $*" >> "$LOG"
[[ -n "${FAIL_SHELL:-}" && "$1 $2" == "setup shell" ]] && { echo "boom"; exit 3; }
echo "ok $1 $2"
FAKE
chmod +x "$tmp/self"
run() { env BXOS_CONFIG_HOME="$tmp/cfg" BXOS_STATE_HOME="$tmp/state" BXOS_SELF="$tmp/self" HOME="$tmp/home" PATH="$tmp/bin:$PATH" LOG="$LOG" "$@"; }
code() { set +e; run "$@" >/dev/null 2>&1; local c=$?; set -e; echo "$c"; }
marker="$tmp/state/bxos/welcome-done"

# spec: the pages and the answers this machine gives; install has its own pages
run "$binary" wizard spec --json | jq -e '.ok and .data.stage == "welcome" and (.data.pages | length) > 5 and (.data.pages[0] | has("id") and has("questions")) and (.data.answers | type == "object")' >/dev/null || fail 'welcome spec'
run "$binary" wizard spec --stage=install --json | jq -e '.data.stage == "install" and (.data.pages | length) > 5' >/dev/null || fail 'install spec'
run "$binary" wizard spec | grep -q '^theme_page  Theme' || fail 'spec text lists the pages'
[[ "$(code "$binary" wizard spec --stage=nope)" == 2 ]] || fail 'an unknown stage exits 2'

# state: the pages with answers filled in, each question marked shown or hidden by its `when`
printf '{"ai_local":["ollama"]}' > "$tmp/s1.json"; printf '{"ai_local":["llamacpp"],"ai_local_picks":"small"}' > "$tmp/s2.json"
shown() { run "$binary" wizard state --answers="$1" --json | jq -r '[.data.pages[].questions[] | select(.id == "ai_local_picks")] | .[0].visible'; }
[[ "$(shown "$tmp/s1.json")" == false && "$(shown "$tmp/s2.json")" == true ]] || fail "state: a when condition shows and hides a question; raw output: $(run "$binary" wizard state --answers="$tmp/s1.json" --json 2>&1 | head -c 400)"
run "$binary" wizard state --answers="$tmp/s2.json" --json | jq -e '.data.answers.ai_local_picks == "small" and .data.steps > 5 and ([.data.pages[] | select(.visible)] | length) > 5 and (.data.pages[0].questions[0] | has("visible"))' >/dev/null || fail 'state: answers, steps and pages'
run "$binary" wizard state --json | jq -e '.ok and (.data.pages | length) > 5' >/dev/null || fail 'state without an answers file'
[[ "$(code "$binary" wizard state --answers="$tmp/missing.json")" == 4 ]] || fail 'state: a missing answers file exits 4'
# state: each page's chapter, the optional More pages and the closing page with its keys
run "$binary" wizard state --json > "$tmp/st.json"
jq -e '[.data.pages[] | select(.chapter == "Look and feel") | .id] == ["theme_page","desktop_feel","input_extras"] and ([.data.pages[] | select(.optional) | .id] == ["backups","machines"])' "$tmp/st.json" >/dev/null || fail "state: chapters and optional pages: $(jq -c '[.data.pages[] | [.id, .chapter, .optional]]' "$tmp/st.json")"
jq -e '.data.pages[-1] | .id == "done" and .kind == "done" and (.questions | length) == 0 and (.keys | length) >= 5 and (.keys[0] | .combo == "Super+Space" and (.label | length) > 0)' "$tmp/st.json" >/dev/null || fail "state: the closing page: $(jq -c '.data.pages[-1]' "$tmp/st.json")"
jq -e '[.data.pages[] | select(.kind != "done")] | all(.kind == "questions")' "$tmp/st.json" >/dev/null || fail 'state: the other pages are question pages'
# state starts from your saved answers (what the terminal wizard saved), under the panel's own
mkdir -p "$tmp/cfg/bxos"; printf '{"git_name":"Ada Lovelace","shell":"fish"}' > "$tmp/cfg/bxos/answers.json"
printf '{"shell":"zsh"}' > "$tmp/p.json"
run "$binary" wizard state --answers="$tmp/p.json" --json | jq -e '.data.answers.git_name == "Ada Lovelace" and .data.answers.shell == "zsh"' >/dev/null || fail 'state: saved answers fill in, the panel wins'
rm -f "$tmp/cfg/bxos/answers.json"
printf '{"theme_name":"nord"}' > "$tmp/a.json"
# the plan, a dry run, nothing run
: > "$LOG"
[[ "$(code "$binary" wizard apply --answers="$tmp/a.json")" == 2 ]] || fail 'no --yes exits 2'
run "$binary" wizard apply --answers="$tmp/a.json" --dry-run --json | jq -e '.dry_run and ([.data.steps[].id] | index("theme") != null and index("bar") == null)' >/dev/null || fail 'dry run plan'
[[ ! -s "$LOG" && ! -e "$marker" ]] || fail "the plan ran or marked something: $(cat "$LOG"; ls "$marker" 2>&1)"

# --page runs only that page's live steps
run "$binary" wizard apply --answers="$tmp/a.json" --page=theme_page --yes --json > "$tmp/page.out"
grep -q 'bxos theme set nord --yes' "$LOG" && ! grep -q 'appearance workspaces' "$LOG" || fail "page run: $(cat "$LOG")"
[[ ! -e "$marker" ]] || fail 'a page run does not mark the welcome done'
[[ "$(code "$binary" wizard apply --answers="$tmp/a.json" --page=nope --yes)" == 4 ]] || fail 'an unknown page exits 4'

# the full run: JSON lines per step, then the envelope; --live-done leaves the live steps out
: > "$LOG"
run "$binary" wizard apply --answers="$tmp/a.json" --yes --json > "$tmp/full.out"
jq -c 'select(.event == "step") | [.id, .status]' "$tmp/full.out" | grep -q '\["theme","start"\]' && jq -c 'select(.event == "step") | [.id, .status]' "$tmp/full.out" | grep -q '\["theme","done"\]' || fail "step lines: $(cat "$tmp/full.out")"
tail -1 "$tmp/full.out" | jq -e '.ok and (.data.done | length) >= 1' >/dev/null || fail 'the last line is the envelope'
[[ -e "$marker" ]] || fail 'a full run marks the welcome done'
rm -f "$marker"; : > "$LOG"
run "$binary" wizard apply --answers="$tmp/a.json" --live-done --yes --json >/dev/null
! grep -q 'theme set' "$LOG" && ! grep -q 'appearance workspaces' "$LOG" || fail "--live-done left live steps in: $(cat "$LOG")"

# a failing step is reported with its error and the run goes on: exit 7. (Most Setup steps are optional and are skipped instead; the shell step is not.)
printf '{"shell":"zsh","terminal":"ghostty"}' > "$tmp/i.json"
: > "$LOG"; rc=0; FAIL_SHELL=1 run "$binary" wizard apply --stage=welcome --answers="$tmp/i.json" --yes --json > "$tmp/bad.out" || rc=$?
[[ "$rc" == 7 ]] || fail "exit was $rc, wanted 7: $(head -c 600 "$tmp/bad.out")"
jq -e 'select(.event == "step" and .status == "failed") | .id == "shell" and .exit == 3 and .output == "boom"' "$tmp/bad.out" >/dev/null || fail "the failed step line: $(cat "$tmp/bad.out")"
jq -e 'select(.event == "step" and .id == "terminal" and .status == "done")' "$tmp/bad.out" >/dev/null || fail 'steps after the failure ran'
# an optional step that cannot run is a skipped line, not a failure
printf '{"theme_name":"nord"}' > "$tmp/o.json"
cat > "$tmp/self2" <<'FAKE'
#!/usr/bin/env bash
[[ "$1 $2" == "theme set" ]] && exit 3
echo ok
FAKE
chmod +x "$tmp/self2"
rc=0; run env BXOS_SELF="$tmp/self2" "$binary" wizard apply --answers="$tmp/o.json" --yes --json > "$tmp/skip.out" || rc=$?
jq -e 'select(.event == "step" and .id == "theme" and .status == "skipped")' "$tmp/skip.out" >/dev/null && [[ "$rc" == 0 ]] || fail "a skipped optional step: rc=$rc $(cat "$tmp/skip.out")"

# --password-file: the steps run with the sudo helper (SUDO_ASKPASS, DISPLAY, no terminal); the file and the helper are gone after;
# a wrong password exits 4 and runs nothing. A fake sudo: `-S -p "" -v` checks the password on stdin, `-n true` says a password is needed.
mkdir -p "$tmp/run"; chmod 700 "$tmp/run"
stub_id
stub sudo 'if [[ "$1" == -n ]]; then exit 1; fi
if [[ "$1" == -S ]]; then read -r pw; [[ "$pw" == secret ]]; exit $?; fi
exec "$@"'
stub setsid 'shift; exec "$@"'
cat > "$tmp/self3" <<'FAKE'
#!/usr/bin/env bash
echo "bxos $* askpass=${SUDO_ASKPASS:+yes} display=${DISPLAY:-none}" >> "$LOG"
echo ok
FAKE
chmod +x "$tmp/self3"
pw() { run env -u DISPLAY BXOS_SELF="$tmp/self3" XDG_RUNTIME_DIR="$tmp/run" "$@"; }
rm -f "$marker"; : > "$LOG"
echo secret > "$tmp/run/pw"
pw "$binary" wizard apply --answers="$tmp/a.json" --password-file="$tmp/run/pw" --yes --json > "$tmp/pw.out"
tail -1 "$tmp/pw.out" | jq -e '.ok' >/dev/null || fail "run with a password: $(cat "$tmp/pw.out")"
grep -q 'bxos theme set nord --yes askpass=yes display=:0' "$LOG" || fail "the steps get the sudo helper and a DISPLAY: $(cat "$LOG")"
[[ ! -e "$tmp/run/pw" && -z "$(ls "$tmp/run")" ]] || fail "the password file and the helper are removed: $(ls "$tmp/run")"
: > "$LOG"; echo wrong > "$tmp/run/pw"
rc=0; pw "$binary" wizard apply --answers="$tmp/a.json" --password-file="$tmp/run/pw" --yes --json > "$tmp/pw2.out" || rc=$?
[[ "$rc" == 4 && ! -s "$LOG" && ! -e "$tmp/run/pw" ]] || fail "a wrong password exits 4 and runs nothing: rc=$rc $(cat "$LOG")"
rc=0; pw "$binary" wizard apply --answers="$tmp/a.json" --password-file="$tmp/run/none" --yes --json >/dev/null || rc=$?
[[ "$rc" == 4 ]] || fail "a missing password file exits 4: rc=$rc"
: > "$LOG"
pw "$binary" wizard apply --answers="$tmp/a.json" --yes --json >/dev/null
grep -q 'askpass= display=none' "$LOG" || fail "without the flag the steps run as before: $(cat "$LOG")"
rm -f "$tmp/bin/sudo" "$tmp/bin/setsid" "$tmp/bin/id"

# bad input
[[ "$(code "$binary" wizard apply --answers="$tmp/missing.json" --yes)" == 4 ]] || fail 'a missing answers file exits 4'
[[ "$(code "$binary" wizard apply --yes)" == 2 ]] || fail 'no --answers exits 2'
[[ ! -e "$tmp/cfg/bxos/answers.json" ]] || fail 'apply saved the answers'
echo "wizard-api-test: ok"
