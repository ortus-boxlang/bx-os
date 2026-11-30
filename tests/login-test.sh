#!/usr/bin/env bash
# `bxrig login status|enable|disable|sync` with fake sddm, findmnt, lsblk, sudo and id, and a fake faillock.conf. Usage: login-test.sh [binary]
. "$(dirname "$0")/lib/harness.sh"
mkdir -p "$tmp/bin" "$tmp/sessions" "$tmp/home" "$tmp/sddm.conf.d"
printf '[Desktop Entry]\nName=BxRig\nExec=uwsm start -e -D Hyprland hyprland.desktop\n' > "$tmp/sessions/bxrig.desktop"
printf '[Desktop Entry]\nName=GNOME\nExec=gnome-session\n' > "$tmp/sessions/gnome.desktop"
printf '[Last]\nSession=%s/bxrig.desktop\n' "$tmp/sessions" > "$tmp/state.conf"
stub_sudo
stub_id
printf '#!/bin/sh\nexit 0\n' > "$tmp/bin/sddm"
printf '#!/bin/sh\necho "${FAKE_ROOT_SRC:-/dev/nvme0n1p2}"\n' > "$tmp/bin/findmnt"
printf '#!/bin/sh\nif [ "$FAKE_LUKS" = 1 ]; then printf "part\\ncrypt\\ndisk\\n"; else printf "part\\ndisk\\n"; fi\n' > "$tmp/bin/lsblk"
chmod +x "$tmp/bin/"*
run() { env HOME="$tmp/home" USER=dev PATH="$tmp/bin:$PATH" BXRIG_SESSION_DIRS="$tmp/sessions" BXRIG_SDDM_STATE="$tmp/state.conf" \
	BXRIG_FAILLOCK_CONF="$tmp/faillock.conf" BXRIG_SDDM_CONF_DIR="$tmp/sddm.conf.d" BXRIG_LOGIN_THEME_DIR="$tmp/theme" "$@"; }

# lockout: the PAM defaults without a file, the file's numbers with one
run "$binary" login status --json | jq -e '.data.lockout.deny == 3 and .data.lockout.fail_interval == 900 and .data.lockout.unlock_time == 600' >/dev/null || fail 'status: PAM defaults'
printf '# faillock\ndeny = 5\nunlock_time = 300\n' > "$tmp/faillock.conf"
run "$binary" login status --json | jq -e '.data.lockout.deny == 5 and .data.lockout.unlock_time == 300 and .data.lockout.fail_interval == 900' >/dev/null || fail 'status: faillock.conf wins, the rest stay default'
run "$binary" login status | grep -q 'lockout: 5 wrong tries in 15 min lock the account for 5 min' || fail 'status prints the lockout in words'
# encrypted root
run "$binary" login status --json | jq -e '.data.root.known and (.data.root.encrypted | not)' >/dev/null || fail 'plain root'
FAKE_LUKS=1 run "$binary" login status --json | jq -e '.data.root.encrypted' >/dev/null || fail 'crypt in the chain means encrypted'
# sessions and the preselected one
run "$binary" login status --json | jq -e '(.data.sessions | length) == 2 and (.data.preselected | endswith("bxrig.desktop"))' >/dev/null || fail 'sessions'
# the SDDM theme in use comes from the last Current=
printf '[Theme]\nCurrent=breeze\n' > "$tmp/sddm.conf.d/00-a.conf"
printf '[Theme]\nCurrent=bxrig\n' > "$tmp/sddm.conf.d/10-bxrig.conf"
run "$binary" login status --json | jq -e '.data.theme_active == "bxrig"' >/dev/null || fail 'last drop-in wins'
# enable: a plan changes nothing, root and a missing SDDM are preconditions
[[ "$(code "$binary" login enable)" == 2 ]] || fail 'enable without --yes exits 2'
[[ "$(code "$binary" login enable --dry-run)" == 0 ]] || fail 'dry run exits 0'
run "$binary" login enable --dry-run | grep -q 'sudoers: let dev run only that helper' || fail 'the plan names the sudoers rule'
[[ ! -e "$tmp/theme" ]] || fail 'a plan created the theme folder'
[[ "$(MOCK_UID=0 code "$binary" login enable --yes)" == 4 ]] || fail 'root exits 4'
rm "$tmp/bin/sddm"
[[ "$(code "$binary" login enable --yes)" == 4 ]] || fail 'no SDDM exits 4'
[[ "$(code "$binary" login nope)" == 2 ]] || fail 'unknown verb exits 2'
[[ "$(code "$binary" login)" == 2 ]] || fail 'bare login exits 2'
echo "login tests passed"
