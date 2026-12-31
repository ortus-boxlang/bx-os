#!/usr/bin/env bash
# Records the short panel clips for the website from a running Noctalia session (sway headless with the BxOS config; see
# website/assets/capture/README.md and .agents/custom-skills/bxos-site-captures/SKILL.md). Run it inside the capture desktop as the
# desktop user, with WAYLAND_DISPLAY and XDG_RUNTIME_DIR set like the session's.
#
#   capture-clips.sh [NAME...]     only these clips (default: all of them)
#
# One line per clip below: NAME, the panel id (`noctalia msg panel-toggle ID`) and, optionally, text to type into it (wtype, slowly, so it
# reads on video). The panel is opened once to find where it draws (the same difference crop as capture-panels.sh), then recorded with
# wf-recorder on that region: open, wait, type, hold, close. The clips land in $CAPTURE_OUT (default ~/capture) as NAME.webm (VP9).
# Exit codes: 0 done, 1 a clip failed, 4 a tool is missing.
set -uo pipefail
for tool in noctalia grim convert wtype wf-recorder; do
	command -v "$tool" >/dev/null || { echo "$tool is required" >&2; exit 4; }
done
out="${CAPTURE_OUT:-$HOME/capture}"; mkdir -p "$out"
base="$(mktemp --suffix=.png)"; shot="$(mktemp --suffix=.png)"; trap 'rm -f "$base" "$shot"' EXIT

list='
launcher-panel|bxos/launcher:panel|12*7
keys-viewer|bxos/launcher:keys|screen
menu-panel|bxos/launcher:menu|
quick-settings|bxos/quick:panel|
theme-switcher|bxos/quick:themes|
'

# Prints the drawn region of a panel as "WIDTHxHEIGHT+X+Y" (padded by 16 pixels), measured against a shot of the bare desktop.
region() {
	local panel="$1" box
	grim "$base"
	noctalia msg panel-toggle "$panel" >/dev/null 2>&1 || return 1
	sleep 4
	grim "$shot"
	noctalia msg panel-toggle "$panel" >/dev/null 2>&1
	sleep 1
	box="$(convert "$base" "$shot" -compose difference -composite -crop 1920x940+0+70 +repage -colorspace Gray -threshold 20% -format "%@" info: 2>/dev/null)"
	[[ "$box" =~ ^([0-9]+)x([0-9]+)\+([0-9]+)\+([0-9]+)$ ]] || return 1
	# wf-recorder wants even sizes for VP9.
	local width=$(( (BASH_REMATCH[1] + 32) / 2 * 2 )) height=$(( (BASH_REMATCH[2] + 32) / 2 * 2 ))
	local x=$(( BASH_REMATCH[3] > 16 ? BASH_REMATCH[3] - 16 : 0 )) y=$(( BASH_REMATCH[4] + 70 > 16 ? BASH_REMATCH[4] + 70 - 16 : 0 ))
	echo "${x},${y} ${width}x${height}"
}

failed=0
while IFS='|' read -r name panel keys; do
	[[ -n "$name" ]] || continue
	if (( $# )); then
		wanted=0
		for candidate in "$@"; do [[ "$candidate" == "$name" ]] && wanted=1; done
		(( wanted )) || continue
	fi
	if ! geometry="$(region "$panel")"; then echo "failed to find $panel" >&2; failed=1; continue; fi
	rm -f "$out/$name.webm"
	wf-recorder -c libvpx-vp9 -p crf=38 -p b=0 -f "$out/$name.webm" -g "$geometry" >/dev/null 2>&1 &
	recorder=$!
	sleep 2
	noctalia msg panel-toggle "$panel" >/dev/null 2>&1
	sleep 3
	if [[ -n "$keys" ]]; then wtype -d 180 "$keys"; sleep 3; fi
	sleep 1
	noctalia msg panel-toggle "$panel" >/dev/null 2>&1
	sleep 1.5
	kill -INT "$recorder" 2>/dev/null; wait "$recorder" 2>/dev/null
	if [[ -s "$out/$name.webm" ]]; then echo "$out/$name.webm ($geometry)"; else echo "failed to record $name" >&2; failed=1; fi
done <<< "$list"
exit "$failed"
