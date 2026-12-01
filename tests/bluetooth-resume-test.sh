#!/usr/bin/env bash
# `bxrig bluetooth resume-fix [on|off|status]`: the system-sleep hook that restarts bluetooth.service after a wake-up. The hook folder is a
# scratch folder (BXRIG_SLEEP_HOOK_DIR) and sudo is a stub, so nothing real is touched. Usage: bluetooth-resume-test.sh [binary]
. "$(dirname "$0")/lib/harness.sh"
mkdir -p "$tmp/hook" "$tmp/home"
stub_id; stub_sudo
run() { env HOME="$tmp/home" BXRIG_SLEEP_HOOK_DIR="$tmp/hook" PATH="$tmp/bin:$PATH" "$@"; }
hook="$tmp/hook/bluetooth-resume"

# not installed yet
run "$binary" bluetooth resume-fix status --json | jq -e '.data.installed == false and .data.current == false' >/dev/null || fail 'status: not installed at first'
run "$binary" bluetooth resume-fix | grep -q 'not installed' || fail 'status is the default'

# no --yes: the plan (exit 2), nothing written; --dry-run exits 0
[[ "$(code "$binary" bluetooth resume-fix on)" == 2 ]] || fail 'on without --yes exits 2'
[[ ! -e "$hook" ]] || fail 'the plan wrote the hook'
[[ "$(code "$binary" bluetooth resume-fix on --dry-run)" == 0 ]] || fail '--dry-run exits 0'
[[ ! -e "$hook" ]] || fail 'the dry run wrote the hook'
plan="$(run "$binary" bluetooth resume-fix on || true)"
grep -q 'restart bluetooth.service' <<<"$plan" || fail "the plan says what the hook does: $plan"

# on --yes: the hook is there, executable, with the guard and the restart
run "$binary" bluetooth resume-fix on --yes >/dev/null || fail 'on --yes'
[[ -x "$hook" && "$(stat -c %a "$hook")" == 755 ]] || fail "the hook is not mode 755: $(stat -c %a "$hook" 2>&1)"
grep -q '^#!/bin/bash' "$hook" && grep -q '"\$1" = "post"' "$hook" && grep -q 'systemctl is-enabled --quiet bluetooth.service' "$hook" && grep -q 'systemctl restart bluetooth.service' "$hook" && grep -q 'sleep 2' "$hook" || fail "the hook content: $(cat "$hook")"
bash -n "$hook" || fail 'the hook is valid bash'
run "$binary" bluetooth resume-fix status --json | jq -e '.data.installed and .data.current and .data.ours' >/dev/null || fail 'status after on'
# the temporary copy is gone
[[ -z "$(ls "${TMPDIR:-/tmp}" 2>/dev/null | grep '^bxrig-bluetooth-resume-' || true)" ]] || fail 'the prepared copy was left behind'

# the hook itself, against a fake systemctl: nothing before sleep, a restart after resume only while the service is enabled
stub systemctl 'if [[ "$1" == is-enabled ]]; then [[ -n "${MOCK_BT_ENABLED:-}" ]]; exit; fi
echo "systemctl $*" >> "$SLEEP_LOG"'
export SLEEP_LOG="$tmp/sleep.log"; : > "$SLEEP_LOG"
MOCK_BT_ENABLED=1 run bash "$hook" pre; [[ ! -s "$SLEEP_LOG" ]] || fail "the hook acted before sleep: $(cat "$SLEEP_LOG")"
MOCK_BT_ENABLED=1 run bash "$hook" post
[[ "$(cat "$SLEEP_LOG")" == "systemctl restart bluetooth.service" ]] || fail "after resume the service is restarted once: $(cat "$SLEEP_LOG")"
: > "$SLEEP_LOG"; run bash "$hook" post
[[ ! -s "$SLEEP_LOG" ]] || fail "a machine without the Bluetooth service enabled is left alone: $(cat "$SLEEP_LOG")"

# on again is a no-op
run "$binary" bluetooth resume-fix on --yes | grep -q 'already installed' || fail 'on twice says already installed'

# a file of the same name that is not BxRig's is never touched
printf '#!/bin/bash\necho mine\n' > "$hook"
[[ "$(code "$binary" bluetooth resume-fix on --yes)" == 4 ]] || fail 'on refuses to replace a foreign file'
[[ "$(code "$binary" bluetooth resume-fix off --yes)" == 4 ]] || fail 'off refuses to remove a foreign file'
grep -q 'echo mine' "$hook" || fail 'the foreign file was changed'

# off: the plan, then --yes removes it
rm -f "$hook"; run "$binary" bluetooth resume-fix on --yes >/dev/null
[[ "$(code "$binary" bluetooth resume-fix off)" == 2 && -e "$hook" ]] || fail 'off without --yes is a plan and keeps the hook'
run "$binary" bluetooth resume-fix off --yes >/dev/null || fail 'off --yes'
[[ ! -e "$hook" ]] || fail 'off did not remove the hook'
run "$binary" bluetooth resume-fix off --yes | grep -q 'nothing to remove' || fail 'off when it is not there'

# usage
[[ "$(code "$binary" bluetooth resume-fix sideways)" == 2 ]] || fail 'an unknown word exits 2'
echo "bluetooth resume tests passed"
