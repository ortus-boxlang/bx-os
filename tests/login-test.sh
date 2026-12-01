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


# ---- the root helper, on its own (its theme folder swapped for a scratch one) ----
mkdir -p "$tmp/theme"
sed "s#/usr/share/sddm/themes/bxrig#$tmp/theme#" "$root/templates/sddm/login-sync" > "$tmp/helper"; chmod +x "$tmp/helper"
good=('#12141c' '#1f2440' '#e8eaf6' '#7aa2f7' '#f7768e' false 3 10)
"$tmp/helper" "${good[@]}" < /dev/null || fail 'helper: good arguments, no wallpaper'
grep -qx 'bg1=#12141c' "$tmp/theme/theme.conf" && grep -qx 'lockMinutes=10' "$tmp/theme/theme.conf" && grep -qx 'background=' "$tmp/theme/theme.conf" || fail "helper: theme.conf: $(cat "$tmp/theme/theme.conf")"
printf '\xff\xd8\xff\xe0rest-of-a-jpeg' | "$tmp/helper" "${good[@]}" || fail 'helper: a jpeg on stdin'
[[ -s "$tmp/theme/background.jpg" ]] && grep -qx "background=$tmp/theme/background.jpg" "$tmp/theme/theme.conf" || fail 'helper: the jpeg is kept and named in theme.conf'
printf '\x89PNG\r\n\x1a\nrest' | "$tmp/helper" "${good[@]}" || fail 'helper: a png on stdin'
[[ -s "$tmp/theme/background.png" && ! -e "$tmp/theme/background.jpg" ]] || fail 'helper: the png replaces the jpeg'
"$tmp/helper" "${good[@]}" < /dev/null; [[ ! -e "$tmp/theme/background.png" ]] || fail 'helper: no stdin wallpaper removes the old one'
printf 'not an image' | "$tmp/helper" "${good[@]}" 2>/dev/null && fail 'helper: a non-image is refused'
for bad in '#12141g' 'red' "\$(touch $tmp/pwned)" '#1214' ''; do
	"$tmp/helper" "$bad" "${good[@]:1}" < /dev/null 2>/dev/null && fail "helper: colour '$bad' is refused"
done
"$tmp/helper" "${good[@]:0:5}" maybe 3 10 < /dev/null 2>/dev/null && fail 'helper: light must be true or false'
"$tmp/helper" "${good[@]:0:5}" false 3x 10 < /dev/null 2>/dev/null && fail 'helper: lock numbers are digits'
"$tmp/helper" "${good[@]:0:7}" < /dev/null 2>/dev/null && fail 'helper: wrong argument count'
[[ ! -e "$tmp/pwned" ]] || fail 'helper: an argument was run as a command'
[[ -z "$(ls -A "$tmp/theme" | grep '^\.sync')" ]] || fail 'helper: left a temporary folder'

printf '#!/bin/sh\nexit 0\n' > "$tmp/bin/sddm"; chmod +x "$tmp/bin/sddm"
# ---- enable for real (sudo is a logging stand-in that runs the command; -n is dropped; the helper's theme folder is swapped) ----
export LOG="$tmp/log"; : > "$LOG"
cp "$tmp/helper" "$tmp/helper-run"
stub sudo '[[ "$1" == --version ]] && { echo "Sudo version 1.9"; exit 0; }
[[ "$1" == -n ]] && shift
echo "sudo $*" >> "$LOG"
if [[ "$1" == "$LOGIN_HELPER" ]]; then shift; exec "$tmp_helper" "$@"; fi
exec "$@"'
stub visudo 'echo "visudo $*" >> "$LOG"'
export LOGIN_HELPER="$tmp/libexec/login-sync" tmp_helper="$tmp/helper-run"
rm -rf "$tmp/theme"
erun() { run env BXRIG_SELF="$binary" BXRIG_LOGIN_LIBEXEC="$tmp/libexec" BXRIG_SUDOERS_DIR="$tmp/sudoers.d" BXRIG_CONFIG_HOME="$tmp/cfg" BXRIG_STATE_HOME="$tmp/state" BXRIG_CACHE_HOME="$tmp/cache" \
	BXRIG_WALLPAPER_DIR="$root/assets/wallpapers" BXRIG_SESSION_INSTALL_DIR="$tmp/wl" "$@"; }
mkdir -p "$tmp/state" "$tmp/cfg"; stub noctalia ''; stub hyprctl ''
# the wallpaper library is WebP; the root helper takes only a JPEG or PNG, so the picture is converted first (a stand-in for ImageMagick: it writes a JPEG header to its last argument)
stub magick 'printf "\xff\xd8\xff\xe0JFIF" > "${@: -1}"; echo "magick $*" >> "$LOG"'
erun "$binary" theme set catppuccin >/dev/null
out="$(erun "$binary" login sync 2>&1 || true)"; [[ "$out" == *"not installed"* ]] || fail "sync before enable says the theme is not installed: $out"
out="$(erun "$binary" login enable --dry-run 2>&1)"; [[ "$out" == *"visudo -cf"* ]] || fail "enable plan shows the visudo check: $out"
out="$(erun "$binary" login enable --yes 2>&1)" || fail "enable --yes: $out"
for f in Main.qml metadata.desktop theme.conf logo-for-dark.png logo-for-light.png; do [[ -s "$tmp/theme/$f" ]] || fail "enable did not install $f"; done
# the WebP wallpaper of the theme was converted to a JPEG (once, in the cache) and reached the login theme
grep -q '^magick .*\.webp .*-resize' "$LOG" || fail "the WebP wallpaper was converted: $(grep magick "$LOG")"
[[ -s "$tmp/theme/background.jpg" ]] && grep -q "^background=$tmp/theme/background.jpg" "$tmp/theme/theme.conf" || fail "the login theme has the wallpaper as background.jpg: $(cat "$tmp/theme/theme.conf")"
ls "$tmp/cache/login"/*.jpg >/dev/null 2>&1 || fail 'the converted picture is kept in the cache'
before="$(grep -c '^magick' "$LOG")"; erun "$binary" login sync >/dev/null 2>&1 || fail 'sync again'
[[ "$(grep -c '^magick' "$LOG")" == "$before" ]] || fail 'the converted picture is reused, not converted again'
grep -qx 'Current=bxrig' "$tmp/sddm.conf.d/10-bxrig.conf" || fail 'enable: SDDM theme drop-in'
[[ -x "$tmp/libexec/login-sync" ]] || fail 'enable: helper installed'
grep -q "dev ALL=(root) NOPASSWD: $tmp/libexec/login-sync" "$tmp/sudoers.d/bxrig-login" || fail "enable: sudoers rule: $(cat "$tmp/sudoers.d/bxrig-login")"
grep -q 'visudo -cf' "$LOG" || fail 'enable: the sudoers file was checked with visudo'
grep -qx 'light=false' "$tmp/theme/theme.conf" && grep -q '^accent=#' "$tmp/theme/theme.conf" || fail "enable: theme.conf from the active theme: $(cat "$tmp/theme/theme.conf")"
grep -qx 'lockTries=5' "$tmp/theme/theme.conf" || fail 'the lockout rule (faillock.conf deny=5) reaches theme.conf'
grep -q "Session=$tmp/wl\|bxrig.desktop" "$tmp/state.conf" || fail 'enable: the session was preselected'
# a theme change updates the login screen (a light theme flips light=true)
erun "$binary" theme set catppuccin-latte --json | jq -e '.data.login == true' >/dev/null || fail 'theme set reports the login screen updated'
grep -qx 'light=true' "$tmp/theme/theme.conf" || fail 'theme set: the login theme became light'
# sync without the rule must not hang or prompt: sudo -n fails, the command says what to do
stub sudo '[[ "$1" == --version ]] && { echo "Sudo version 1.9"; exit 0; }
[[ "$1" == -n ]] && { echo "sudo: a password is required" >&2; exit 1; }
exec "$@"'
out="$(erun "$binary" login sync 2>&1 || true)"; [[ "$out" == *"bxrig login enable"* ]] || fail "sync without the rule points at login enable: $out"
erun "$binary" theme set catppuccin --json | jq -e '.data.login == false' >/dev/null || fail 'theme set stays ok and notes the login screen was not updated'
# disable: the plan lists what goes
out="$(erun "$binary" login disable --dry-run 2>&1)"; [[ "$out" == *"bxrig-login"* ]] || fail "disable plan names the sudoers rule: $out"
# ---- automatic login: only on an encrypted root ----
rm -f "$tmp/sddm.conf.d/20-bxrig-autologin.conf"
out="$(erun "$binary" login autologin on --yes 2>&1 || true)"; [[ "$out" == *"not encrypted"* ]] || fail "autologin on, plain disk, is refused: $out"
[[ "$(erun env FAKE_LUKS=0 bash -c "'$binary' login autologin on --yes >/dev/null 2>&1; echo \$?")" == 4 ]] || fail 'autologin on, plain disk, exits 4'
[[ ! -e "$tmp/sddm.conf.d/20-bxrig-autologin.conf" ]] || fail 'a refused autologin wrote the file'
[[ "$(code "$binary" login autologin maybe)" == 2 ]] || fail 'autologin with a bad state exits 2'
out="$(FAKE_LUKS=1 erun env FAKE_LUKS=1 "$binary" login autologin on --dry-run 2>&1)"
[[ "$out" == *"keyring"* && "$out" == *"lock screen stays on"* && "$out" == *"disk password"* ]] || fail "the autologin plan warns about the keyring and keeps the lock screen: $out"
[[ ! -e "$tmp/sddm.conf.d/20-bxrig-autologin.conf" ]] || fail 'the autologin plan wrote the file'
FAKE_LUKS=1 erun env FAKE_LUKS=1 "$binary" login autologin on --yes >/dev/null 2>&1 || fail 'autologin on --yes on an encrypted root'
grep -qx 'User=dev' "$tmp/sddm.conf.d/20-bxrig-autologin.conf" && grep -qx 'Session=bxrig.desktop' "$tmp/sddm.conf.d/20-bxrig-autologin.conf" && grep -qx '\[Autologin\]' "$tmp/sddm.conf.d/20-bxrig-autologin.conf" || fail "autologin file: $(cat "$tmp/sddm.conf.d/20-bxrig-autologin.conf")"
erun "$binary" login status --json | jq -e '.data.autologin.enabled and .data.autologin.user == "dev" and .data.autologin.ours' >/dev/null || fail 'status shows automatic login on'
out="$(erun "$binary" login autologin off --dry-run 2>&1)"; [[ "$out" == *"20-bxrig-autologin.conf"* ]] || fail "autologin off plan names the file: $out"
echo "login tests passed"
