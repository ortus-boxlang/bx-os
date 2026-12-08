#!/usr/bin/env bash
# `bxos session show|set` with fake session directories, SDDM state file, sudo and id. Usage: session-test.sh [binary]
. "$(dirname "$0")/lib/harness.sh"
mkdir -p "$tmp/bin" "$tmp/sessions" "$tmp/home"
printf '[Desktop Entry]\nName=BxOS\nExec=uwsm start -e -D Hyprland hyprland.desktop\n' > "$tmp/sessions/bxos.desktop"
printf '[Desktop Entry]\nName=Hyprland\nExec=Hyprland\n' > "$tmp/sessions/hyprland.desktop"
printf '[Desktop Entry]\nName=GNOME\nExec=gnome-session\n' > "$tmp/sessions/gnome.desktop"
printf '[Last]\nSession=%s/gnome.desktop\nUser=dev\n' "$tmp/sessions" > "$tmp/state.conf"
stub_sudo
stub_id
chmod +x "$tmp/bin/"*
run() { env HOME="$tmp/home" PATH="$tmp/bin:$PATH" BXOS_SESSION_DIRS="$tmp/sessions" BXOS_SDDM_STATE="$tmp/state.conf" "$@"; }

run "$binary" session show | grep -q 'gnome.desktop  GNOME  (preselected)' || fail 'show marks the preselected session'
run "$binary" session show --json | jq -e '(.data.sessions | length) == 3 and (.data.preselected | endswith("gnome.desktop"))' >/dev/null || fail 'show --json'
[[ "$(code "$binary" session set bxos)" == 2 ]] || fail 'set without --yes exits 2'
grep -q gnome.desktop "$tmp/state.conf" || fail 'a plan changed the state file'
[[ "$(code "$binary" session set bxos --dry-run)" == 0 ]] || fail 'dry run exits 0'
grep -q gnome.desktop "$tmp/state.conf" || fail 'a dry run changed the state file'
[[ "$(MOCK_UID=0 code "$binary" session set bxos --yes)" == 4 ]] || fail 'root exits 4'
[[ "$(code "$binary" session set gnome --yes)" == 4 ]] || fail 'unknown target exits 4'
[[ "$(code "$binary" session set bxos --yes)" == 0 ]] || fail 'set bxos --yes exits 0'
grep -qx "Session=$tmp/sessions/bxos.desktop" "$tmp/state.conf" || fail 'state file now preselects bxos'
grep -qx 'User=dev' "$tmp/state.conf" || fail 'the other state lines were kept'
[[ "$(grep -c '^\[Last\]$' "$tmp/state.conf")" == 1 ]] || fail '[Last] appears once'
[[ -f "$tmp/state.conf.bxos.bak" ]] && grep -q gnome.desktop "$tmp/state.conf.bxos.bak" || fail 'a backup of the old state file was kept'
[[ "$(code "$binary" session set hyprland --yes)" == 4 ]] || fail 'the old hyprland target is gone'
run "$binary" session set bxos --yes --json | jq -e '.ok and (.data.done | map(.id) == ["backup","write"])' >/dev/null || fail 'set --json is one envelope'
# no state file yet (a fresh SDDM): nothing to back up, and the write creates it
rm -f "$tmp/state.conf" "$tmp/state.conf.bxos.bak"
[[ "$(code "$binary" session set bxos --yes)" == 0 ]] || fail 'no state file yet: set still works'
grep -qx "Session=$tmp/sessions/bxos.desktop" "$tmp/state.conf" || fail 'the state file was created with the session'
[[ ! -e "$tmp/state.conf.bxos.bak" ]] || fail 'there was nothing to back up'
# no SDDM state folder at all (another login manager): a precondition that says so, nothing is attempted
out="$(run env BXOS_SDDM_STATE="$tmp/no-sddm/state.conf" "$binary" session set bxos --yes 2>&1)" || true
[[ "$(code env BXOS_SDDM_STATE="$tmp/no-sddm/state.conf" "$binary" session set bxos --yes)" == 4 ]] || fail 'no SDDM folder exits 4'
[[ "$out" == *"SDDM is not your login manager"* ]] || fail "the message says why: $out"
[[ ! -e "$tmp/no-sddm" ]] || fail 'nothing was created'
[[ "$(code "$binary" session)" == 2 ]] || fail 'bare session exits 2'
echo "session tests passed"
