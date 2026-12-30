#!/usr/bin/env bash
# Builds the command reference from the describe() of the command classes (see tools/gen_docs.bxs, BoxLang):
#   website/docs/reference/cli.json, commands.md, command-flags.md and src/bxos/CommandFlagData.bx
#   website/docs/hotkeys.md, the Hotkeys page, from the shortcut table (src/bxos/models/keys/Shortcuts.bx)
# It also fails when a command has no entry, an example names a command that does not exist, or a summary, brief or flag text breaks the rules.
# Run tools/gen-commands.sh first when a command class changed (it refreshes src/bxos/CommandIndex.bx).
#   gen-docs.sh           rewrite the files
#   gen-docs.sh --check   fail if they are out of date or the data has problems (CI)
# MATCHBOX=/path/to/matchbox overrides the binary (scripts/setup-local.sh stores it in .cache/dev.env).
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
[[ -z "${MATCHBOX:-}" && -f "$root/.cache/dev.env" ]] && source "$root/.cache/dev.env"
matchbox="${MATCHBOX:-matchbox}"
command -v "$matchbox" >/dev/null 2>&1 || [[ -x "$matchbox" ]] || { echo "gen-docs.sh needs MatchBox (run scripts/setup-local.sh, or set MATCHBOX)" >&2; exit 4; }
mode=write; [[ "${1:-}" == --check ]] && mode=check
cd "$root/src"
BXOS_DOCS_MODE="$mode" "$matchbox" ../tools/gen_docs.bxs
