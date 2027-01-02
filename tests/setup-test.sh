#!/usr/bin/env bash
# `bxos setup hyprland|undo hyprland|status` end to end with fake pacman, sudo and id. Usage: setup-test.sh [binary]
. "$(dirname "$0")/lib/harness.sh"
mkdir -p "$tmp/bin" "$tmp/home"
cat > "$tmp/bin/pacman" <<'MOCK'
#!/usr/bin/env bash
case "$1" in
  -Qq) printf '%s\n' ${MOCK_INSTALLED:-git kpackage python-dbus python-gobject qt6-tools swayidle} ;;
  -S|-Rs) [[ -z "${MOCK_PACMAN_FAIL:-}" ]] || exit 1; printf 'pacman %s\n' "$*" >> "$SETUP_LOG" ;;
  --version) echo "Pacman v7.0" ;;
  *) exit 9 ;;
esac
MOCK
printf '#!/usr/bin/env bash\necho x86_64\n' > "$tmp/bin/uname"
# systemctl: is-enabled answers MOCK_BT_ENABLED (default: not enabled); everything else is logged
stub systemctl 'if [[ "$1" == is-enabled ]]; then [[ -n "${MOCK_BT_ENABLED:-}" ]]; exit; fi
printf "systemctl %s\n" "$*" >> "$SETUP_LOG"'
stub_sudo
stub_id
chmod +x "$tmp/bin/"*
export SETUP_LOG="$tmp/setup.log"
printf 'NAME="CachyOS Linux"\nID=cachyos\nID_LIKE=arch\n' > "$tmp/os-cachyos"; printf 'ID=fedora\n' > "$tmp/os-other"
mkdir -p "$tmp/sleep"   # the Bluetooth resume hook goes here instead of /usr/lib/systemd/system-sleep
mkdir -p "$tmp/sysd"   # systemd is "running" for the steps below (BXOS_SYSTEMD_RUN_DIR names /run/systemd/system)
run() { env BXOS_SLEEP_HOOK_DIR="$tmp/sleep" BXOS_SESSION_INSTALL_DIR="$tmp/sessions" BXOS_SYSTEMD_RUN_DIR="${SYSD_DIR:-$tmp/sysd}" BXOS_OS_RELEASE="${OS_FILE:-$tmp/os-cachyos}" BXOS_STATE_HOME="$tmp/state-home" HOME="$tmp/home" PATH="$tmp/bin:$PATH" XDG_CURRENT_DESKTOP=KDE XDG_SESSION_TYPE=wayland SETUP_LOG="$SETUP_LOG" MOCK_INSTALL_FAIL="${MOCK_INSTALL_FAIL:-}" "$@"; }
reset() { : > "$SETUP_LOG"; rm -rf "$tmp/home/.local" "$tmp/state-home"; }
reset

# ---- hyprland: packages only
ALL="hyprland noctalia uwsm hyprlock xdg-desktop-portal-hyprland hyprpolkitagent qt6ct nwg-look hyprpicker grim slurp wl-clipboard brightnessctl playerctl ghostty adw-gtk-theme papirus-icon-theme noto-fonts noto-fonts-emoji bluez bluez-utils greetd noctalia-greeter polkit accountsservice openbsd-netcat bubblewrap"
reset; [[ "$(code "$binary" setup hyprland)" == 2 ]] || fail 'hyprland without --yes exits 2'
[[ "$(code "$binary" setup hyprland --dry-run)" == 0 ]] || fail 'hyprland --dry-run exits 0'
run "$binary" setup hyprland --dry-run | grep -F 'sudo pacman -S --needed --noconfirm' >/dev/null || fail 'the plan shows the exact pacman command'
[[ ! -s "$SETUP_LOG" && ! -e "$tmp/state-home" ]] || fail 'plan or dry run changed something'
[[ "$(MOCK_UID=0 code "$binary" setup hyprland --yes)" == 4 ]] || fail 'hyprland as root exits 4'
[[ "$(OS_FILE="$tmp/os-other" code "$binary" setup hyprland --yes)" == 4 ]] || fail 'hyprland on an unsupported OS exits 4'
[[ ! -s "$SETUP_LOG" ]] || fail 'a refused run changed something'
# install: one pacman call with the missing packages; the added list is remembered
run "$binary" setup hyprland --yes >/dev/null 2>&1 || fail 'setup hyprland --yes'
call="$(grep '^pacman -S' "$SETUP_LOG")"
for p in $ALL; do grep -Fq " $p" <<<"$call" || fail "pacman call misses $p"; done
for bad in cachyos-hypr-noctalia noctalia-shell noctalia-qs; do grep -Fq "$bad" <<<"$call" && fail "$bad must not be installed"; done
[[ "$(jq -r '.packages|length' "$tmp/state-home/bxos/setup-hyprland.json")" == "$(wc -w <<<"$ALL")" ]] || fail 'the added packages are remembered'
[[ "$(stat -c %a "$tmp/state-home/bxos/setup-hyprland.json")" == 600 ]] || fail 'the state file is private'
# the Bluetooth resume hook: installed by sudo from a prepared copy (mode 755), and remembered so undo may remove it
[[ -x "$tmp/sleep/bluetooth-resume" && "$(stat -c %a "$tmp/sleep/bluetooth-resume")" == 755 ]] || fail 'the Bluetooth resume hook is installed'
grep -q 'systemctl restart bluetooth.service' "$tmp/sleep/bluetooth-resume" || fail 'the resume hook restarts the service'
jq -e '.bluetoothResume == true' "$tmp/state-home/bxos/setup-hyprland.json" >/dev/null || fail 'the resume hook is remembered'
# bluetooth.service is enabled after the packages (it is not enabled by itself); an enabled one is left alone
grep -Fxq 'systemctl enable --now bluetooth.service' "$SETUP_LOG" || fail 'the Bluetooth service is enabled'
[[ "$(grep -n '^pacman -S' "$SETUP_LOG" | cut -d: -f1)" -lt "$(grep -n '^systemctl enable' "$SETUP_LOG" | cut -d: -f1)" ]] || fail 'the service is enabled after bluez is installed'
run "$binary" setup hyprland --dry-run | grep -F 'sudo systemctl enable --now bluetooth.service' >/dev/null || fail 'the plan shows the exact systemctl command'
rm -f "$tmp/sleep/bluetooth-resume"; run "$binary" setup hyprland --dry-run | grep -F 'sudo install -m 755' >/dev/null || fail 'the plan shows the resume hook install'
[[ ! -e "$tmp/sleep/bluetooth-resume" ]] || fail 'a dry run wrote the hook'
: > "$SETUP_LOG"; MOCK_BT_ENABLED=1 MOCK_INSTALLED="git $ALL" run "$binary" setup hyprland --yes >/dev/null 2>&1 || fail 'the hook alone is installed when everything else is there'
[[ -x "$tmp/sleep/bluetooth-resume" ]] || fail 'the hook alone was not installed'
: > "$SETUP_LOG"; MOCK_BT_ENABLED=1 run "$binary" setup hyprland --yes >/dev/null 2>&1 || fail 'hyprland with the service already on'
grep -Fq 'systemctl enable' "$SETUP_LOG" && fail 'an enabled Bluetooth service is not enabled again'
reset; run "$binary" setup hyprland --yes >/dev/null 2>&1
# everything already there (packages, starter files and the Noctalia plugins of the run above): nothing to do
: > "$SETUP_LOG"; rm -rf "$tmp/state-home"; MOCK_BT_ENABLED=1 MOCK_INSTALLED="git $ALL" run "$binary" setup hyprland --yes | grep -F 'already installed' >/dev/null || fail 'already installed is reported'
[[ ! -s "$SETUP_LOG" && ! -e "$tmp/state-home" ]] || fail 'nothing to do must change nothing'
# some there: only the rest is installed and remembered
reset; MOCK_INSTALLED="git hyprland ghostty" run "$binary" setup hyprland --yes >/dev/null 2>&1 || fail 'partial install'
call="$(grep '^pacman -S' "$SETUP_LOG")"
grep -Fq ' hyprland' <<<"$call" && fail 'an installed package is not reinstalled'
jq -e '.packages|index("noctalia") and (index("ghostty")|not)' "$tmp/state-home/bxos/setup-hyprland.json" >/dev/null || fail 'only added packages are remembered'
# pacman failing: exit 5 and nothing remembered
reset; [[ "$(MOCK_PACMAN_FAIL=1 code "$binary" setup hyprland --yes)" == 5 ]] || fail 'pacman failing exits 5'
[[ ! -e "$tmp/state-home" ]] || fail 'a failed install is not remembered'
# undo removes only what setup installed
reset; [[ "$(code "$binary" setup undo hyprland --yes)" == 4 ]] || fail 'undo without a record exits 4'
rm -f "$tmp/sleep/bluetooth-resume"; run "$binary" setup hyprland --yes >/dev/null 2>&1; : > "$SETUP_LOG"
MOCK_INSTALLED="git $ALL" run "$binary" setup undo hyprland --yes >/dev/null 2>&1 || fail 'undo hyprland'
grep -Fq 'pacman -Rs --noconfirm hyprland noctalia' "$SETUP_LOG" || fail 'undo removes the remembered packages'
grep -Fxq 'systemctl disable --now bluetooth.service' "$SETUP_LOG" || fail 'undo turns the Bluetooth service off first'
[[ ! -e "$tmp/sleep/bluetooth-resume" ]] || fail 'undo removes the resume hook that setup added'
[[ ! -e "$tmp/state-home/bxos/setup-hyprland.json" ]] || fail 'undo forgets them'
[[ "$(MOCK_INSTALLED=git run "$binary" setup status --json | jq -r '.data.hyprland.installed')" == 0 ]] || fail 'status counts the hyprland packages'
echo 'setup tests passed'
