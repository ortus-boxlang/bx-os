#!/usr/bin/env bash
# Starts the headless desktop the website panel pictures are taken from: Sway on the headless backend with the software renderer, then
# Noctalia with the BxOS configuration. Run it inside the capture desktop (the Arch webtop) as the desktop user, after
# `bxos setup hyprland --yes` and `bootstrap/install.sh bundle` have written the BxOS config and images.
#
#   capture-session-start.sh      stops a running session (the ones this script started), starts a fresh one, waits until it draws
#
# Why a fresh one each time: Noctalia locks the screen after a few minutes idle, and a locked session cannot be captured.
# Hyprland does not start in this container (no GPU or DRM), so Sway stands in; panels that read Hyprland show an error there.
# Exit codes: 0 session is up, 1 Noctalia did not draw, 4 a tool is missing.
set -uo pipefail
for tool in sway noctalia grim dbus-run-session; do
	command -v "$tool" >/dev/null || { echo "$tool is required" >&2; exit 4; }
done
export XDG_RUNTIME_DIR="${XDG_RUNTIME_DIR:-/tmp/xdg-$(id -un)}"
mkdir -p "$XDG_RUNTIME_DIR"; chmod 700 "$XDG_RUNTIME_DIR"

pkill -x noctalia 2>/dev/null; pkill -x sway 2>/dev/null; sleep 3
echo 'output HEADLESS-1 resolution 1920x1080 position 0 0' > /tmp/sway-capture.conf
WLR_BACKENDS=headless WLR_RENDERER=pixman WLR_LIBINPUT_NO_DEVICES=1 \
	setsid nohup dbus-run-session -- sway -c /tmp/sway-capture.conf >/tmp/sway-capture.log 2>&1 &
sleep 8
export WAYLAND_DISPLAY=wayland-1
QT_QUICK_BACKEND=software QT_QPA_PLATFORM=wayland LIBGL_ALWAYS_SOFTWARE=1 \
	setsid nohup noctalia >/tmp/noctalia-capture.log 2>&1 &
sleep 25
# A drawn desktop is not the flat red Sway shows with nothing on it.
grim /tmp/capture-session-check.png && [[ "$(convert /tmp/capture-session-check.png -resize 1x1 -format '%[hex:u]' info: 2>/dev/null)" != "FF0000" ]] \
	&& { echo "session is up (WAYLAND_DISPLAY=$WAYLAND_DISPLAY XDG_RUNTIME_DIR=$XDG_RUNTIME_DIR)"; exit 0; }
echo "Noctalia did not draw: see /tmp/noctalia-capture.log" >&2
exit 1
