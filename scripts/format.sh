#!/usr/bin/env bash
# Formats the repository: tabs for indentation (shown 4 wide, see .editorconfig), LF, one final newline, no trailing spaces.
#   scripts/format.sh            rewrite the files that are not formatted
#   scripts/format.sh --check    list them and exit 1 (CI)
#   scripts/format.sh FILE...    only these files
# Only leading whitespace outside strings and heredocs changes; JSON gets the standard layout with tabs. See tools/format.bxs and
# tools/format/Formatter.bx. It runs under MatchBox (MATCHBOX=/path/to/matchbox overrides the binary).
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
matchbox="${MATCHBOX:-matchbox}"
arguments=()
for argument in "$@"; do
	# the formatter runs from the repository root, so a file named relative to the caller's folder is named relative to the root
	if [[ "$argument" == --* ]]; then arguments+=("$argument"); else arguments+=("$(realpath -m --relative-to="$root" "$argument")"); fi
done
cd "$root"
exec "$matchbox" tools/format.bxs ${arguments[@]+"${arguments[@]}"}
