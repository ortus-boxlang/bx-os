[[ ! -e "$ihome/.matchbox" ]] || fail 'the installer and the installed"$ihome/.local/share/bxos/home/config/boxlang.json" || fail 'the installer seeded#!/usr/bin/env bash
# The bxos command (a launcher script): BxOS runs in its own BoxLang home (~/.local/share/bxos/home), never in the user's ~/.matchbox.
# Usage: bxos-home-test.sh [binary]
. "$(dirname "$0")/lib/harness.sh"
home="$tmp/home"; bin="$tmp/bin-dir"; mkdir -p "$home" "$bin"
run() { env -u MATCHBOX_HOME -u BXOS_SELF HOME="$home" "$@"; }

# the launcher text comes from the installer (the one place that writes it)
bash "$root/bootstrap/install.sh" launcher > "$tmp/launcher"; chmod 755 "$tmp/launcher"
head -n 1 "$tmp/launcher" | grep -q '^#!/bin/sh$' || fail 'the launcher is a plain sh script'

# a fake program shows what the launcher hands it
printf '#!/bin/sh\necho "home=$MATCHBOX_HOME"\necho "self=$BXOS_SELF"\necho "args=$*"\n' > "$bin/bxos-native"; chmod 755 "$bin/bxos-native"
cp "$tmp/launcher" "$bin/bxos"
out="$(run "$bin/bxos" one "two words")"
[[ "$out" == *"home=$home/.local/share/bxos/home"* ]] || fail "MATCHBOX_HOME is the BxOS home: $out"
[[ "$out" == *"self=$bin/bxos"* ]] || fail "BXOS_SELF is the launcher: $out"
[[ "$out" == *"args=one two words"* ]] || fail "the arguments pass through: $out"
ln -s "$bin/bxos" "$tmp/link-to-bxos"
out="$(run "$tmp/link-to-bxos" x)"; [[ "$out" == *"args=x"* && "$out" == *"self=$bin/bxos"* ]] || fail "a symlink to the launcher finds the program next to it: $out"
out="$(PATH="$bin:/usr/bin:/bin" run bxos y)"; [[ "$out" == *"args=y"* ]] || fail "the launcher works through PATH: $out"
[[ "$(env -u HOME "$bin/bxos" 2>&1 | head -n 1)" == *"HOME is not set"* ]] || fail 'no HOME is an error, not a guess'

# the real program: the home it reports and creates is the BxOS home, and ~/.matchbox is left alone
cp "$binary" "$bin/bxos-native"
out="$(run "$bin/bxos" boxlang matchbox status --json)"
[[ "$out" == *"$home/.local/share/bxos/home"* ]] || fail "matchbox status reports the BxOS home: $out"
[[ -d "$home/.local/share/bxos/home/config" ]] || fail 'the program created its home under ~/.local/share/bxos'
[[ ! -e "$home/.matchbox" ]] || fail 'the launcher left ~/.matchbox alone'

# the installer writes both files, upgrades a single-binary install and does nothing when it is current
ibin="$tmp/install-bin"; mkdir -p "$ibin"; cp "$binary" "$ibin/bxos"   # what an older install left: the program as bxos
stub_id   # the installer refuses to run as root; the sandbox and some CI runners are root
ihome="$tmp/ihome"; mkdir -p "$ihome"
irun() { PATH="$tmp/bin:$PATH" env HOME="$ihome" BXOS_BIN_DIR="$ibin" bash "$root/bootstrap/install.sh" binary --yes --binary "$binary" "$@"; }
irun >/dev/null 2>&1 || fail 'install.sh binary failed'
cmp -s "$ibin/bxos-native" "$binary" || fail 'the compiled program is installed as bxos-native'
head -n 1 "$ibin/bxos" | grep -q '^#!/bin/sh$' || fail 'bxos is now the launcher'
out="$(irun 2>&1)"; [[ "$out" == *"Nothing to do"* ]] || fail "a second run has nothing to do: $out"
[[ -f "$ihome/.local/share/bxos/home/config/boxlang.json" ]] && grep -q '"bxos": { "level": "INFO"' "$ihome/.local/share/bxos/home/config/boxlang.json" || fail 'the installer seeded the home config with the bxos logger at INFO'
HOME="$ihome" "$ibin/bxos" about >/dev/null 2>&1; grep -q '\[INFO\] \[bxos\] about exit 0' "$ihome/.local/share/bxos/home/logs/bxos.log" || fail "a command is written to the BxOS log: $(cat "$ihome/.local/share/bxos/home/logs/bxos.log" 2>&1)"
[[ $(grep -c '\[bxos\] about exit' "$ihome/.local/share/bxos/home/logs/bxos.log") == 1 ]] || fail 'one line per command, not two'
[[ ! -e "$ihome/.matchbox" ]] || fail 'the installer and the installed command left ~/.matchbox alone'
out="$(HOME="$ihome" "$ibin/bxos" version)"; [[ "$out" == BxOS\ * ]] || fail "the installed command runs: $out"
# the installer's stage helpers write the same log: start line, then the exit code, failures at ERROR (the two functions are cut out of install.sh and run alone)
shome="$tmp/shome"; mkdir -p "$shome"
HOME="$shome" bash -c "$(sed -n '/^bxos_log() {/,/^}/p;/^run_stage() {/,/^}/p' "$root/bootstrap/install.sh"); run_stage '3/5 the bxos binary' true; run_stage '4/5 PATH' bash -c 'exit 4'" >/dev/null || true
slog="$shome/.local/share/bxos/home/logs/bxos.log"
grep -q '\[INFO\] \[bxos\] install: 3/5 the bxos binary exit 0$' "$slog" || fail "an installer stage is logged: $(cat "$slog" 2>&1)"
grep -q '\[ERROR\] \[bxos\] install: 4/5 PATH exit 4$' "$slog" || fail "a failed installer stage is logged at ERROR: $(cat "$slog" 2>&1)"
echo "bxos home tests passed"
