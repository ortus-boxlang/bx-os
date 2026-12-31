#!/usr/bin/env bash
# Takes a picture of a terminal that runs BxOS commands, for the screenshots on the website. It runs inside a desktop with an X display
# (the webtop used for captures; see website/docs/developer/screenshots.md), as the desktop user.
#
#   capture-terminal.sh NAME [--size=COLSxROWS] [--wait=SECONDS] COMMAND...
#
# Opens a terminal with the BxOS colours and the prompt "you@bxos", types each COMMAND in turn (a command may be several words in one
# argument), waits for it to finish, and saves OUTDIR/NAME.webp cropped to the terminal window (OUTDIR is $CAPTURE_OUT, default ~/capture).
# Exit codes: 0 done, 2 bad usage, 4 a tool is missing or there is no display.
set -euo pipefail

name="${1:-}"; shift || true
[[ -n "$name" ]] || { echo "usage: capture-terminal.sh NAME [--size=COLSxROWS] [--wait=SECONDS] COMMAND..." >&2; exit 2; }
size="110x30"; wait_seconds=3
while [[ "${1:-}" == --* ]]; do
	case "$1" in
		--size=*) size="${1#*=}" ;;
		--wait=*) wait_seconds="${1#*=}" ;;
		*) echo "unknown option: $1" >&2; exit 2 ;;
	esac
	shift
done
for tool in xfce4-terminal xdotool import convert; do
	command -v "$tool" >/dev/null || { echo "$tool is required" >&2; exit 4; }
done
[[ -n "${DISPLAY:-}" ]] || { echo "no DISPLAY: run this inside the capture desktop" >&2; exit 4; }

out="${CAPTURE_OUT:-$HOME/capture}"; mkdir -p "$out"
home="$(mktemp -d)"
trap 'kill "${terminal_pid:-0}" 2>/dev/null || true; rm -rf "$home"' EXIT

# the BxOS dark colours (the Control Center background) and a plain prompt
cat > "$home/bashrc" <<'RC'
PS1='\[\e[1;32m\]you@bxos\[\e[0m\] ~ \$ '
printf "\033]11;#2b2f45\007\033]10;#d8dee9\007\033]12;#00ff78\007"
cd ~
RC

xfce4-terminal --disable-server --hide-menubar --hide-scrollbar --hide-borders --geometry="$size" --title="Terminal" -x bash --rcfile "$home/bashrc" -i >/dev/null 2>&1 &
terminal_pid=$!
window=""
for _ in $(seq 1 30); do
	window="$(xdotool search --pid "$terminal_pid" 2>/dev/null | tail -1 || true)"
	[[ -n "$window" ]] && break
	sleep 0.3
done
[[ -n "$window" ]] || { echo "the terminal window did not open" >&2; exit 4; }
xdotool windowmove "$window" 40 40
sleep 1
xdotool windowfocus "$window" 2>/dev/null || true

for command in "$@"; do
	xdotool type --window "$window" --delay 15 -- "$command"
	xdotool key --window "$window" Return
	sleep "$wait_seconds"
done
sleep 1
geometry="$(xdotool getwindowgeometry --shell "$window")"
eval "$geometry"
import -window root -crop "${WIDTH}x${HEIGHT}+${X}+${Y}" +repage "$out/$name.png"
convert "$out/$name.png" -quality 90 "$out/$name.webp"
rm -f "$out/$name.png"
echo "$out/$name.webp"
