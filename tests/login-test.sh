#!/usr/bin/env bash
# `bxos login status|enable|disable|sync|autologin` with greetd and Noctalia Greeter: fake commands, no root, no real display manager.
# Usage: login-test.sh [binary]
. "$(dirname "$0")/lib/harness.sh"
mkdir -p "$tmp/bin" "$tmp/home" "$tmp/wl" "$tmp/sysd" "$tmp/greetd" "$tmp/greeter-state" "$tmp/state" "$tmp/cache" "$tmp/cfg"
printf '[Desktop Entry]\nName=BxOS\nExec=uwsm start -e -D Hyprland hyprland.desktop\n' > "$tmp/wl/bxos.desktop"
export LOG="$tmp/log"; : > "$LOG"
stub_sudo_log
stub_id
for p in greetd noctalia-greeter noctalia-greeter-apply-appearance polkit accountsservice; do printf '#!/bin/sh\nexit 0\n' > "$tmp/bin/$p"; done
printf '#!/bin/sh\necho "${FAKE_ROOT_SRC:-/dev/nvme0n1p2}"\n' > "$tmp/bin/findmnt"
printf '#!/bin/sh\nif [ "$FAKE_LUKS" = 1 ]; then printf "part\\ncrypt\\ndisk\\n"; else printf "part\\ndisk\\n"; fi\n' > "$tmp/bin/lsblk"
printf '#!/usr/bin/env bash\n[[ "$*" == *"/etc/systemd/system/display-manager.service"* ]] && { echo /usr/lib/systemd/system/gdm.service; exit 0; }\nexec /usr/bin/readlink "$@"\n' > "$tmp/bin/readlink"
stub systemctl 'echo "systemctl $*" >> "$LOG"; [[ "$*" == is-enabled*greetd* ]] && exit 0; exit 0'
stub noctalia 'echo "noctalia $*" >> "$LOG"; exit 0'
stub install 'a=(); skip=0; for x in "$@"; do if (( skip )); then skip=0; continue; fi; [[ $x == -o || $x == -g ]] && { skip=1; continue; }; a+=("$x"); done; echo "install ${a[*]}" >> "$LOG"; exec /usr/bin/install "${a[@]}"'
chmod +x "$tmp/bin/"*
run() { env HOME="$tmp/home" USER=dev PATH="$tmp/bin:$PATH" BXOS_GREETD_CONF="$tmp/greetd/config.toml" BXOS_GREETER_STATE="$tmp/greeter-state" \
	BXOS_SESSION_INSTALL_DIR="$tmp/wl" BXOS_SYSTEMD_RUN_DIR="$tmp/sysd" BXOS_STATE_HOME="$tmp/state" BXOS_CACHE_HOME="$tmp/cache" BXOS_CONFIG_HOME="$tmp/cfg" "$@"; }

# status: what is installed, which display manager is behind the alias, and the pinned session
run "$binary" login status --json | jq -e '.ok and .data.greetd and .data.greeter and .data.display_manager == "gdm.service" and .data.session' >/dev/null || fail "status: $(run "$binary" login status --json)"
run "$binary" login status | grep -q 'display manager: gdm.service' || fail 'status prints the display manager'

# enable: a plan changes nothing, root is a precondition, usage errors exit 2
[[ "$(code "$binary" login enable)" == 2 ]] || fail 'enable without --yes exits 2'
[[ "$(code "$binary" login enable --dry-run)" == 0 ]] || fail 'dry run exits 0'
run "$binary" login enable --dry-run | grep -q 'disable gdm.service' || fail 'the plan says the old display manager is disabled'
[[ ! -s "$tmp/greetd/config.toml" && ! -e "$tmp/greeter-state/greeter.toml" ]] || fail 'a plan wrote files'
[[ "$(MOCK_UID=0 code "$binary" login enable --yes)" == 4 ]] || fail 'root exits 4'
[[ "$(code "$binary" login nope)" == 2 ]] || fail 'unknown verb exits 2'
[[ "$(code "$binary" login)" == 2 ]] || fail 'bare login exits 2'

# enable for real: greetd points at the greeter session, the old DM is disabled, greetd is enabled, the BxOS session is pinned
out="$(run "$binary" login enable --yes 2>&1)" || fail "login enable --yes: $out"
grep -qx 'command = "/usr/bin/noctalia-greeter-session"' "$tmp/greetd/config.toml" || fail "greetd command: $(cat "$tmp/greetd/config.toml")"
grep -qx 'user = "greeter"' "$tmp/greetd/config.toml" || fail 'greetd greeter user'
grep -qx 'default = "BxOS"' "$tmp/greeter-state/greeter.toml" || fail "pinned session: $(cat "$tmp/greeter-state/greeter.toml")"
grep -qx 'hide_logo = true' "$tmp/greeter-state/greeter.toml" || fail 'the Noctalia brand is hidden'
grep -q 'systemctl disable --now gdm.service' "$LOG" || fail 'the old display manager was disabled'
grep -q 'systemctl enable --now greetd.service' "$LOG" || fail 'greetd was enabled'
jq -e '.display_manager == "gdm.service"' "$tmp/state/bxos/login-greeter.json" >/dev/null || fail 'the old display manager was remembered'

# sync: copies the active appearance with Noctalia IPC
: > "$LOG"; run "$binary" login sync --json | jq -e '.ok and .data.state == "applied"' >/dev/null || fail 'login sync'
grep -q 'noctalia msg greeter-sync' "$LOG" || fail "sync IPC: $(cat "$LOG")"

# session set: pins the session in the greeter config instead of SDDM's state file
out="$(run "$binary" session set bxos --yes 2>&1)" || fail "session set bxos: $out"
grep -qx 'default = "BxOS"' "$tmp/greeter-state/greeter.toml" || fail 'session set rewrote the greeter default'
[[ "$(code "$binary" session set nope --yes)" == 4 ]] || fail 'unknown session exits 4'

# automatic login: greetd's initial_session, only on an encrypted root
out="$(run "$binary" login autologin on --yes 2>&1 || true)"; [[ "$out" == *"not encrypted"* ]] || fail "autologin on a plain disk is refused: $out"
[[ "$(run env FAKE_LUKS=0 bash -c "'$binary' login autologin on --yes >/dev/null 2>&1; echo \$?")" == 4 ]] || fail 'autologin on a plain disk exits 4'
[[ ! -e "$tmp/greetd/config.toml.bxos-backup" ]] || fail 'a refused autologin changed nothing'
out="$(FAKE_LUKS=1 run env FAKE_LUKS=1 "$binary" login autologin on --dry-run 2>&1)"; [[ "$out" == *"initial_session"* || "$out" == *"without a password"* ]] || fail "autologin plan: $out"
FAKE_LUKS=1 run env FAKE_LUKS=1 "$binary" login autologin on --yes >/dev/null || fail 'autologin on an encrypted root'
grep -q '^\[initial_session\]' "$tmp/greetd/config.toml" || fail "initial_session: $(cat "$tmp/greetd/config.toml")"
grep -qx 'user = "dev"' "$tmp/greetd/config.toml" || fail 'initial_session user'
grep -qx 'command = "uwsm start -e -D Hyprland hyprland.desktop"' "$tmp/greetd/config.toml" || fail 'initial_session command'
run "$binary" login autologin off --yes >/dev/null || fail 'autologin off'
! grep -q '^\[initial_session\]' "$tmp/greetd/config.toml" || fail 'autologin off removed the section'

# disable: stops greetd and puts the old display manager back
run "$binary" login disable --yes >/dev/null || fail 'login disable --yes'
grep -q 'systemctl disable --now greetd.service' "$LOG" || fail 'greetd was disabled'
grep -q 'systemctl enable --now gdm.service' "$LOG" || fail 'the old display manager was re-enabled'
[[ ! -e "$tmp/state/bxos/login-greeter.json" ]] || fail 'the saved state was forgotten'

echo "login tests passed"
