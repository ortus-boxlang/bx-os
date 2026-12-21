#!/usr/bin/env bash
# Build bxos with the MatchBox chosen by scripts/setup-local.sh (saved in .cache/dev.env).
# Output: ./dist/bxos
#   MATCHBOX=/path/to/matchbox  override the compiler
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
[[ -z "${MATCHBOX:-}" && -f "$root/.cache/dev.env" ]] && source "$root/.cache/dev.env"
mb="${MATCHBOX:-}"
[[ -n "$mb" && -x "$mb" ]] || { echo "No MatchBox set up (run scripts/setup-local.sh, or set MATCHBOX)" >&2; exit 4; }
# a MatchBox without the terminal UI (stable, snapshot) cannot compile bxos: stop with the reason, never build with another one
. "$root/scripts/lib/matchbox-ref.sh"
mb_require_bxos_capable "$mb" || exit 1
mkdir -p "$root/dist"
# the command index and the CLI reference (cli.json, commands.md, command-flags.md, CommandFlagData.bx) are generated from the
# describe() of the command classes, in BoxLang with the MatchBox chosen above (a problem in a describe() stops the build here)
echo "  generating the command index and the CLI reference ..."
MATCHBOX="$mb" "$root/tools/gen-commands.sh" >/dev/null
MATCHBOX="$mb" "$root/bootstrap/gen-docs.sh" >/dev/null
echo "  generating assets and version ..."
"$root/bootstrap/gen-assets.sh" >/dev/null
"$root/bootstrap/gen-version.sh" >/dev/null
# the BoxLang modules bxos embeds (box.json toolchain.modules), passed to MatchBox with --module
echo "  resolving BoxLang modules ..."
modlist="$(MATCHBOX="$mb" "$root/scripts/get-modules.sh" "$root/.cache/modules")"
mods=()
while IFS= read -r m; do [[ -n "$m" ]] && mods+=( --module "$m" ); done <<<"$modlist"
echo "  compiling src/Main.bxs -> dist/bxos (native) ..."
# build beside the target and move it in: writing over a binary that is running fails with
# "Text file busy", and renaming over it does not
new="$root/dist/.bxos.new"
rm -f "$new"
(cd "$root" && "$mb" "${mods[@]}" --target native --output "$new" src/Main.bxs)
chmod 755 "$new"
mv -f "$new" "$root/dist/bxos"
echo "built $root/dist/bxos with $("$mb" --version 2>&1 | head -1)"
