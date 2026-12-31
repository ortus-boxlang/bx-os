#!/usr/bin/env bash
# Takes the pictures of the Noctalia panels for the website, from a running Noctalia session (sway headless with the BxOS config; see
# website/assets/capture/README.md). Run it inside the capture desktop as the desktop user, with WAYLAND_DISPLAY and XDG_RUNTIME_DIR set
# like the session's.
#
#   capture-panels.sh [NAME...]     only these pictures (default: all of them)
#
# One line per picture below: NAME, the panel id (`noctalia msg panel-toggle ID`), the seconds to wait for it to draw and, optionally, text to type into it (wtype). Each panel is
# opened, photographed with grim, and closed. The pictures land in $CAPTURE_OUT (default ~/capture) as NAME.webp.
# Exit codes: 0 done, 1 a picture failed, 4 a tool is missing.
set -uo pipefail
for tool in noctalia grim convert wtype; do
	command -v "$tool" >/dev/null || { echo "$tool is required" >&2; exit 4; }
done
out="${CAPTURE_OUT:-$HOME/capture}"; mkdir -p "$out"
base="$(mktemp --suffix=.png)"; trap 'rm -f "$base"' EXIT
# Each panel is cropped to what changed against a shot of the desktop taken just before it opened (the bar and dock strips are ignored).

list='
quick-tiles|bxos/quick:panel|3
capture-panel|bxos/capture:panel|4
clock-clocks|bxos/clock:panel|3
notifications|bxos/connect:notifications|3
notification-center|bxos/connect:notifications|3
launcher-search|bxos/launcher:panel|3
launcher-clipboard|bxos/launcher:clipboard|3
menu-panel-root|bxos/launcher:menu|3
keys-viewer-all|bxos/launcher:keys|3
emoji-picker|bxos/launcher:emoji|3
panel-agents|bxos/agents:panel|3
panel-theme-switcher|bxos/quick:themes|3
security-overview|bxos/security:panel|3
wizard-welcome|bxos/setup:panel|6
launcher-answer|bxos/launcher:panel|3|12*7
launcher-theme|bxos/launcher:panel|3|nord
launcher-ask-boxy|bxos/launcher:panel|3|what is boxlang
keys-viewer-filter|bxos/launcher:keys|3|screen
'

failed=0
while IFS='|' read -r name panel wait keys; do
	[[ -n "$name" ]] || continue
	if (( $# )); then
		wanted=0
		for candidate in "$@"; do [[ "$candidate" == "$name" ]] && wanted=1; done
		(( wanted )) || continue
	fi
	grim "$base"
	noctalia msg panel-toggle "$panel" >/dev/null 2>&1 || { echo "failed to open $panel" >&2; failed=1; continue; }
	sleep "$wait"
	if [[ -n "$keys" ]]; then wtype "$keys"; sleep 2; fi
	if grim "$out/$name.png" 2>/dev/null; then
		box="$(convert "$base" "$out/$name.png" -compose difference -composite -crop 1920x960+0+50 +repage -colorspace Gray -threshold 10% -format "%@" info: 2>/dev/null)"
		[[ "$box" =~ ^([0-9]+)x([0-9]+)\+([0-9]+)\+([0-9]+)$ ]] && convert "$out/$name.png" -crop "$(( BASH_REMATCH[1] + 32 ))x$(( BASH_REMATCH[2] + 32 ))+$(( BASH_REMATCH[3] > 16 ? BASH_REMATCH[3] - 16 : 0 ))+$(( BASH_REMATCH[4] + 50 > 16 ? BASH_REMATCH[4] + 50 - 16 : 0 ))" +repage "$out/$name.png"
		convert "$out/$name.png" -quality 88 "$out/$name.webp" 2>/dev/null && rm -f "$out/$name.png" && echo "$out/$name.webp"
	else
		echo "failed to take $name" >&2; failed=1
	fi
	noctalia msg panel-toggle "$panel" >/dev/null 2>&1
	sleep 1
done <<< "$list"
exit "$failed"
