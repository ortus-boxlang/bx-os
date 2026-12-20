#!/usr/bin/env bash
# `bxos admin`: status and run with a fake sudo. Usage: admin-test.sh BINARY
. "$(dirname "$0")/lib/harness.sh"
mkdir -p "$tmp/home" "$tmp/bin" "$tmp/run"; chmod 700 "$tmp/run"
export LOG="$tmp/log"; : > "$LOG"
stub_id
# sudo: `-n true` fails (a password is needed) unless NOPW is set; `-S -p "" -v` checks the password on stdin; anything else runs the command
stub sudo '[[ "$1" == --version ]] && { echo "Sudo version 1.9"; exit 0; }
if [[ "$1" == -n ]]; then [[ -n "${NOPW:-}" ]]; exit $?; fi
if [[ "$1" == -S ]]; then read -r pw; [[ "$pw" == secret ]]; exit $?; fi
echo "sudo $*" >> "$LOG"; exec "$@"'
stub setsid 'shift; exec "$@"'
run() { env HOME="$tmp/home" XDG_RUNTIME_DIR="$tmp/run" BXOS_SELF="$tmp/bin/fakebx" PATH="$tmp/bin:$PATH" LOG="$LOG" ${NOPW:+NOPW=1} "$@"; }
stub fakebx 'echo "fakebx $*" >> "$LOG"; echo "ran $* askpass=${SUDO_ASKPASS:+yes}"'
ad() { run "$binary" admin "$@"; }

ad status --json | jq -e --arg d "$tmp/run" '.data.needed == true and .data.available == true and .data.dir == $d' >/dev/null || fail 'status: a password is needed'
NOPW=1 ad status --json | jq -e '.data.needed == false' >/dev/null || fail 'status: no password needed with NOPASSWD'
# no password file and sudo wants one: exit 4, nothing ran
[[ "$(code "$binary" admin run --do="power charge-limit 80 --yes")" == 4 ]] || fail 'run without a password when one is needed exits 4'
[[ ! -s "$LOG" ]] || fail 'nothing ran'
# a wrong password: exit 4, the file is gone
echo wrong > "$tmp/run/pw"; chmod 600 "$tmp/run/pw"
[[ "$(code "$binary" admin run --password-file="$tmp/run/pw" --do="power charge-limit 80 --yes")" == 4 ]] || fail 'a wrong password exits 4'
[[ ! -e "$tmp/run/pw" ]] || fail 'the password file is deleted after a wrong password'
# the right password: the command runs with SUDO_ASKPASS set, the file and the helper are gone
echo secret > "$tmp/run/pw"; chmod 600 "$tmp/run/pw"
ad run --password-file="$tmp/run/pw" --do="power charge-limit 80 --yes" --json | jq -e '.ok == true and (.data.output | contains("ran power charge-limit 80 --yes askpass=yes"))' >/dev/null || fail "run with the password: $(cat "$LOG")"
[[ ! -e "$tmp/run/pw" ]] || fail 'the password file is deleted'
[[ -z "$(ls "$tmp/run")" ]] || fail "the askpass helper is removed: $(ls "$tmp/run")"
# without a need for a password the command runs directly
NOPW=1 ad run --do="time auto-zone on --yes" --json | jq -e '.ok == true' >/dev/null || fail 'run without a password when none is needed'
# admin cannot run admin, and a command is required
[[ "$(code "$binary" admin run --do="admin run --do=x")" == 2 ]] || fail 'admin does not run admin'
[[ "$(code "$binary" admin run)" == 2 ]] || fail 'a command is required'
# admin check: a wrong password exits 4, the right one 0; the file is deleted either way and nothing runs
: > "$LOG"
echo wrong > "$tmp/run/pw"; chmod 600 "$tmp/run/pw"
[[ "$(code "$binary" admin check --password-file="$tmp/run/pw")" == 4 ]] || fail 'check: a wrong password exits 4'
[[ ! -e "$tmp/run/pw" ]] || fail 'check: the file is deleted after a wrong password'
echo secret > "$tmp/run/pw"; chmod 600 "$tmp/run/pw"
ad check --password-file="$tmp/run/pw" --json | jq -e '.ok == true' >/dev/null || fail 'check: the right password is accepted'
[[ ! -e "$tmp/run/pw" ]] || fail 'check: the file is deleted'
[[ -z "$(ls "$tmp/run")" ]] || fail "check: the helper is removed: $(ls "$tmp/run")"
[[ ! -s "$LOG" ]] || fail "check runs nothing: $(cat "$LOG")"
[[ "$(code "$binary" admin check)" == 2 ]] || fail 'check needs a password file'
echo "admin-test: ok"
