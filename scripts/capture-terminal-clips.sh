#!/usr/bin/env bash
# Records the terminal and Control Center clips of the website (website/assets/clips) from a real BxOS build. Run it inside the capture
# desktop (an Arch XFCE webtop with bxos, xfce4-terminal, xdotool and ffmpeg; see
# .agents/custom-skills/bxos-site-captures/SKILL.md), as the desktop user, with DISPLAY and XAUTHORITY set.
#
#   capture-terminal-clips.sh [NAME...]     only these clips (default: all of them)
#
# One line per clip in the list below: NAME, the terminal size, the commands (separated by " ;; "), the keys to press after the last
# command (xdotool names separated by spaces, one every 1.5 seconds, for moving around a Control Center page) and "gif" when a GIF is
# made too. The terminal has the BxOS colours and the prompt "you@bxos", as in scripts/capture-terminal.sh.
# The clips land in $CAPTURE_OUT (default ~/capture) as NAME.webm (VP9) and NAME.gif.
# Exit codes: 0 done, 1 a clip failed, 4 a tool is missing or there is no display.
set -uo pipefail
for tool in xfce4-terminal xdotool ffmpeg; do
	command -v "$tool" >/dev/null || { echo "$tool is required" >&2; exit 4; }
done
[[ -n "${DISPLAY:-}" ]] || { echo "no DISPLAY: run this inside the capture desktop" >&2; exit 4; }
out="${CAPTURE_OUT:-$HOME/capture}"; mkdir -p "$out"

list='
accessibility-page|120x34|bxos tui accessibility --demo|Down Down Down Up|gif
ai-boxlang-page|120x34|bxos tui ai-boxlang --demo|Down Down Up|
boxlang-modules-page|120x34|bxos tui modules --demo|Down Down Down Down|gif
servers-page|120x34|bxos tui servers --demo|Down Down Up|gif
tasks-page|120x34|bxos tui tasks --demo|Down Down Down Up|gif
fonts-look|120x34|bxos tui look --demo|Down Down Down Up|gif
devtools-cli|120x30|bxos catalog list ;; bxos doctor||gif
launcher-cli|110x24|bxos launcher||gif
'

# Records one clip: opens the terminal, starts ffmpeg on its window, types the commands, presses the keys, stops.
record() {
	local name="$1" size="$2" commands="$3" keys="$4" gif="$5"
	local home terminal_pid window recorder
	home="$(mktemp -d)"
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
	if [[ -z "$window" ]]; then echo "the terminal window did not open" >&2; kill "$terminal_pid" 2>/dev/null; rm -rf "$home"; return 1; fi
	xdotool windowmove "$window" 40 40
	sleep 1
	xdotool windowfocus "$window" 2>/dev/null || true
	local WIDTH HEIGHT X Y
	eval "$(xdotool getwindowgeometry --shell "$window")"
	# VP9 and the GIF scaler want even sizes.
	WIDTH=$(( WIDTH / 2 * 2 )); HEIGHT=$(( HEIGHT / 2 * 2 ))
	rm -f "$out/$name.webm" "$out/$name.gif"
	ffmpeg -v error -y -f x11grab -framerate 15 -video_size "${WIDTH}x${HEIGHT}" -i "${DISPLAY}+${X},${Y}" -c:v libvpx-vp9 -crf 38 -b:v 0 -deadline realtime -cpu-used 8 "$out/$name.webm" &
	recorder=$!
	sleep 1.5
	local command key
	local IFS_BACKUP="$IFS"
	while [[ -n "$commands" ]]; do
		if [[ "$commands" == *" ;; "* ]]; then command="${commands%% ;; *}"; commands="${commands#* ;; }"; else command="$commands"; commands=""; fi
		xdotool type --window "$window" --delay 60 -- "$command"
		sleep 0.6
		xdotool key --window "$window" Return
		sleep 6
	done
	IFS="$IFS_BACKUP"
	for key in $keys; do
		xdotool key --window "$window" "$key"
		sleep 1.5
	done
	sleep 2
	kill -INT "$recorder" 2>/dev/null; wait "$recorder" 2>/dev/null
	kill "$terminal_pid" 2>/dev/null; wait "$terminal_pid" 2>/dev/null
	rm -rf "$home"
	[[ -s "$out/$name.webm" ]] || return 1
	if [[ "$gif" == "gif" ]]; then
		ffmpeg -nostdin -v error -y -i "$out/$name.webm" -vf "fps=8,scale=800:-2:flags=lanczos,split[a][b];[a]palettegen=max_colors=64[p];[b][p]paletteuse=dither=bayer:bayer_scale=4" "$out/$name.gif"
	fi
	echo "$out/$name.webm"
}

failed=0
while IFS='|' read -u 3 -r name size commands keys gif; do
	[[ -n "$name" ]] || continue
	if (( $# )); then
		wanted=0
		for candidate in "$@"; do [[ "$candidate" == "$name" ]] && wanted=1; done
		(( wanted )) || continue
	fi
	record "$name" "$size" "$commands" "$keys" "$gif" || { echo "failed to record $name" >&2; failed=1; }
done 3<<< "$list"
exit "$failed"
