#!/usr/bin/env bash
# Formats the repository: tabs for indentation (shown 4 wide, see .editorconfig), LF, one final newline, no trailing spaces.
#   scripts/format.sh            rewrite the files that are not formatted
#   scripts/format.sh --check    list them and exit 1 (CI)
#   scripts/format.sh FILE...    only these files
#   scripts/format.sh --changed  only the files that differ from the base branch (and files not yet tracked); the base is
#                                FORMAT_BASE (default origin/development). When the base is not there, every file is used.
# Only leading whitespace outside strings and heredocs changes; JSON gets the standard layout with tabs. See tools/format.bxs and
# tools/format/Formatter.bx. It runs under MatchBox (MATCHBOX=/path/to/matchbox overrides the binary).
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
matchbox="${MATCHBOX:-matchbox}"
arguments=()
changed=0
for argument in "$@"; do
	if [[ "$argument" == --changed ]]; then changed=1
	# the formatter runs from the repository root, so a file named relative to the caller's folder is named relative to the root
	elif [[ "$argument" == --* ]]; then arguments+=("$argument")
	else arguments+=("$(realpath -m --relative-to="$root" "$argument")"); fi
done
if (( changed )); then
	base="${FORMAT_BASE:-origin/development}"
	if git -C "$root" rev-parse --verify -q "$base^{commit}" >/dev/null; then
		# the common ancestor when the history reaches it, else the base itself (a shallow checkout of a merge commit)
		since="$(git -C "$root" merge-base "$base" HEAD 2>/dev/null || echo "$base")"
		files=()
		while IFS= read -r -d '' file; do files+=("$file"); done < <(
			{ git -C "$root" diff -z --name-only --diff-filter=ACMR "$since"; git -C "$root" ls-files -z --others --exclude-standard; } | sort -zu
		)
		if (( ${#files[@]} == 0 )); then echo "format: no changed files since $base"; exit 0; fi
		arguments+=("${files[@]}")
	else
		echo "format: $base not found, checking every file" >&2
	fi
fi
cd "$root"
exec "$matchbox" tools/format.bxs ${arguments[@]+"${arguments[@]}"}
