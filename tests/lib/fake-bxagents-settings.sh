#!/usr/bin/env bash
# A fake of `bxAgents settings list|set|unset` for tests, over a file of "KEY<tab>VALUE" lines that stands for Boxy's own Agent.yml.
# The shipped project says `profile: bxos`, and the bxos profile is listed when BXAGENTS_USER_CONFIG has it.
# Usage: FAKE_SETTINGS=file fake-bxagents-settings.sh settings list|set|unset ... (--projectRoot, --agent and --json are ignored)
set -euo pipefail
file="${FAKE_SETTINGS:?}"; touch "$file"
args=(); value=""
for a in "$@"; do
	case "$a" in --projectRoot=*|--agent=*|--json|--changed) ;; --value=*) value="${a#--value=}" ;; *) args+=("$a") ;; esac
done
drop() { awk -F'\t' -v k="$1" '$1 != k && index($1, k ".") != 1' "$file" > "$file.new"; mv "$file.new" "$file"; }
case "${args[1]:-}" in
set)
	# a quoted YAML value is listed without its quotes
	value="${value#\"}"; value="${value%\"}"
	drop "${args[2]}"; printf '%s\t%s\n' "${args[2]}" "$value" >> "$file"
	echo '{"ok":true}' ;;
unset)
	for key in "${args[@]:2}"; do drop "$key"; done
	echo '{"ok":true,"removed":[]}' ;;
list)
	local_model=""
	grep -q '^  bxos:$' "${BXAGENTS_USER_CONFIG:-/nonexistent}" 2>/dev/null && local_model=fake-local
	jq -cRn --arg local "$local_model" '
		[inputs | split("\t") | {key: .[0], value: .[1]}] | from_entries
		| (if has("profile") then . else . + {profile: "bxos"} end)
		| (if .profile == "~" then del(.profile) else . end)
		| (if $local != "" then . + {"profiles.bxos.model": $local} else . end)
		| {values: ., sources: {}}' < "$file" ;;
*) echo '{"error":"unknown action"}'; exit 1 ;;
esac
