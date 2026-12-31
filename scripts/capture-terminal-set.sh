#!/usr/bin/env bash
# Takes every terminal screenshot of the website (website/assets/screenshots/*-cli.webp and the other ones that show a shell) with
# scripts/capture-terminal.sh. Run it inside the capture desktop (website/docs/developer/screenshots.md), as the desktop user.
#
#   capture-terminal-set.sh [NAME...]     only these pictures (default: all of them)
#
# One line per picture in the list below: NAME, the terminal size, then the commands (separated by " ;; ").
# The pictures land in $CAPTURE_OUT (default ~/capture). Exit codes: 0 done, 1 a picture failed.
set -uo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
capture="$here/capture-terminal.sh"
[[ -x "$capture" ]] || capture="$(command -v capture-terminal)"

list='
accessibility-cli|100x22|bxos accessibility ;; bxos accessibility reduce-motion on --dry-run ;; bxos accessibility contrast dark --dry-run ;; bxos keys show | grep -i zoom
ai-agents-cli|110x26|bxos ai agents ;; bxos ai agents setup
android-cli|110x26|bxos android ;; bxos android setup
boxlang-check|110x24|bxos boxlang check ~/ ;; bxos boxlang modules
boxy-cli|110x26|bxos boxy ;; bxos ai agents
boxy-look-cli|110x24|bxos boxy ;; bxos boxy look --help
calendar-agenda|110x24|bxos calendar agenda
devtools-catalog|110x30|bxos catalog list
devtools-doctor|110x30|bxos doctor
devtools-signing-plan|110x26|bxos git signing
fonts-cli|120x34|bxos appearance font list ;; bxos appearance ui-font list ;; bxos appearance font-rendering status ;; bxos appearance font-rendering smooth --dry-run
font-specimen|110x24|bxos appearance font list
mcp-cli|120x24|bxos mcp link ;; bxos mcp link claude-code --yes
privacy-cli|120x40|bxos privacy
remind-list|110x20|bxos remind list
scheduler-show|110x20|bxos scheduler list
servers-cli|110x26|bxos boxlang servers
launcher-status|110x24|bxos launcher
ai-bench|110x24|bxos ai bench --help
ai-discover|110x24|bxos ai discover --help
ai-recommend|110x24|bxos ai models recommend
ai-pull|110x24|bxos ai models pull --help
ai-ask|110x24|bxos ai models ;; bxos ai ask --help
'

failed=0
while IFS='|' read -r name size commands; do
	[[ -n "$name" ]] || continue
	if (( $# )); then
		wanted=0
		for candidate in "$@"; do [[ "$candidate" == "$name" ]] && wanted=1; done
		(( wanted )) || continue
	fi
	arguments=()
	while IFS= read -r piece; do arguments+=( "$piece" ); done < <(printf '%s\n' "$commands" | sed 's/ ;; /\n/g')
	"$capture" "$name" "--size=$size" "${arguments[@]}" || { echo "failed: $name" >&2; failed=1; }
done <<< "$list"
exit "$failed"
