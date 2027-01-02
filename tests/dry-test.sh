#!/usr/bin/env bash
# Ratchet: patterns that must not come back, each with the highest count allowed today. Lower a maximum whenever a refactor removes copies;
# Targets (new homes included in the counts): say 2 (Cli, Out), fail 2, tryExec 0, has 1 (Proc), merge 1 (Text), validName 1, home/env/self 1 each (Env), Usage 0, test fail() 0.
# never raise one. See website/docs/architecture/CODE-REVIEW.md section 8 and website/docs/developer/code-rules.md. Usage: dry-test.sh [ignored]
root="$(cd "$(dirname "$0")/.." && pwd)"
fails=0
count() { # pattern, path, max   (counts matching lines, fixed string)
	local n; n="$(grep -rF --exclude-dir=resources --include='*.bx' --include='*.sh' -- "$1" "$root/$2" 2>/dev/null | wc -l)"
	if (( n > $3 )); then echo "FAIL: '$1' in $2 is $n, allowed $3"; fails=$((fails+1)); elif (( n < $3 )); then echo "note: '$1' in $2 is $n, lower the maximum from $3"; fi
}
count 'function say('              src/bxos 5
count 'function fail('             src/bxos 5
count 'function tryExec('          src/bxos 0
count 'function has('              src/bxos 1
count 'function merge('            src/bxos 1
count 'function validName('        src/bxos 0
count 'function dataHome('         src/bxos 2
count 'function home()'            src/bxos 4
count 'function env('              src/bxos 0
count 'function self()'            src/bxos 1
count '"Usage: bxos'              src/bxos/Entry.bx 0
count '"Usage: bxos'              src/bxos 104
count 'fail() { echo "FAIL'        tests 3
count 'function check( label, ok )' tests 2
# the formatter wraps long calls and lists over lines: these checks read the code with the breaks after [ ( and , joined, and
# without // lines, so a wrapped copy counts like one written on one line
joined() { # the .bx files under src outside resources, and outside the paths matching $1 when given
	find "$root/src" -name '*.bx' ! -path '*/resources/*' ! -path "${1:-}" -exec cat {} + | sed '/^[[:space:]]*\/\//d' | sed -z 's/\([[(,]\)[[:space:]]*\n[[:space:]]*/\1 /g'
}
calls() { joined "${2:-}" | grep -oE -- "$1" | wc -l; } # pattern, paths left out
n="$(calls 'jsonDeserialize\( fileRead\(')"
(( n <= 17 )) || { echo "FAIL: 'jsonDeserialize( fileRead(' in src/bxos is $n, allowed 17 (use JsonStore)"; fails=$((fails+1)); }
# external tools have one home each (src/bxos/util): pacman, the AUR helper, systemctl and curl are only ever spelled there
for pat in '"pacman", "-' '"yay", "-' '"curl", "-' '"systemctl", "[-a-z]'; do
	n="$(calls "\[ *\"(sudo\", )?$pat" '*/util/*')"
	(( n == 0 )) || { echo "FAIL: $n argv lists start a command ($pat) outside src/bxos/util (use Pacman, Aur, Systemd or Http)"; fails=$((fails+1)); }
done
# one home each: the desktop (util/Desktop), first-party URLs (util/Urls), the version (generated util/Version)
for pat in 'XDG_CURRENT_DESKTOP' 'HYPRLAND_INSTANCE_SIGNATURE'; do
	n="$(calls "getSystemSetting\( \"$pat\"" '*/util/Desktop.bx')"
	(( n == 0 )) || { echo "FAIL: $n reads of $pat outside src/bxos/util/Desktop.bx"; fails=$((fails+1)); }
done
n="$(grep -rn '0\.11\.0\|"version" *=' "$root/src" --include='*.bx' | grep -v '/util/Version.bx' | wc -l)"
(( n == 0 )) || { echo "FAIL: the version string is spelled outside util/Version.bx"; fails=$((fails+1)); }
# BoxLang spells it char( ) (and ascii( )); chr( ) is CFML
n="$(grep -rnE '\bchr\(' "$root/src" "$root/tests" "$root/tools" --include='*.bx' --include='*.bxs' --include='*.bxm' | wc -l)"
(( n == 0 )) || { echo "FAIL: chr( ) is CFML, use char( )"; fails=$((fails+1)); }
# root-owned files go through util/SystemFile, unit text through util/SystemdUnit, settings JSON through util/JsonStore
n="$(calls '"install", "-Dm' '*/util/*')"
(( n == 0 )) || { echo "FAIL: $n spelled sudo install argv lists outside src/bxos/util (use SystemFile.installArgv)"; fails=$((fails+1)); }
n="$(grep -rn '"\[Unit\]"' "$root/src" --include='*.bx' | wc -l)"
(( n == 0 )) || { echo "FAIL: $n hand-built [Unit] texts (allowed 0, use SystemdUnit.render)"; fails=$((fails+1)); }
# exit codes returned by name, not by number (return 2; 3; 4;), and the id and sudo fakes of the shell tests come from tests/lib/harness.sh
n="$(grep -rnE 'return [234];' "$root/src" --include='*.bx' | grep -v 'MailProvider\|/util/Exit.bx' | wc -l)"
(( n == 0 )) || { echo "FAIL: $n bare return 2, 3 or 4 (use new bxos.util.Exit().usage(), .timeout(), .precondition())"; fails=$((fails+1)); }
n="$(grep -ln '/usr/bin/id' "$root"/tests/*-test.sh | wc -l)"
(( n <= 5 )) || { echo "FAIL: $n tests spell their own id fake (allowed 5 with their own variants; use stub_id from tests/lib/harness.sh)"; fails=$((fails+1)); }
# exit codes are named (src/bxos/util/Exit.bx): no number as the code argument of say( ) / fail( ), and no CLIExit( N ) in Entry.bx except 130 (Ctrl+C)
bare="$(grep -rhoE '(out)\.(say|fail)\( *[0-9]+ *,|(cli)\.(say|fail)\( *[^,()]+, *[0-9]+ *,' "$root/src/bxos" | wc -l)"
(( bare == 0 )) || { echo "FAIL: $bare say/fail calls pass a bare number as the exit code (use a name from Exit.bx)"; fails=$((fails+1)); }
bare="$(grep -oE 'CLIExit\( *[0-9]+ *\)' "$root/src/bxos/Entry.bx" | grep -vc '130' || true)"
(( bare == 0 )) || { echo "FAIL: $bare CLIExit( N ) calls in Entry.bx pass a bare number (use xit.NAME())"; fails=$((fails+1)); }
# plans and dry runs are worded in util/Mutation (banner, footer, show; Out.plan)
n="$(grep -rn 'Nothing was changed\. Add --yes\|"Dry run" : "Plan"' "$root/src" --include='*.bx' | grep -v '/util/Mutation.bx' | wc -l)"
(( n == 0 )) || { echo "FAIL: $n hand-written plan or dry-run footers outside src/bxos/util/Mutation.bx (use Out.plan, Mutation.banner and Mutation.footer)"; fails=$((fails+1)); }
# environment variable names are listed once (util/Env.names), page icon names once (ControlCenterPages)
n="$(grep -rn --exclude-dir=resources 'getSystemSetting(' "$root/src" --include='*.bx' | grep -v '/util/Env.bx' | wc -l)"
(( n == 0 )) || { echo "FAIL: $n getSystemSetting calls outside src/bxos/util/Env.bx (use Env.named( id ), the ids are listed in Env.names())"; fails=$((fails+1)); }
n="$(grep -rn 'function icon() { return "' "$root/src" --include='*.bx' | wc -l)"
(( n == 0 )) || { echo "FAIL: $n page icon names spelled outside ControlCenterPages (use ControlCenterPages.icon( id ))"; fails=$((fails+1)); }
# the views draw through TuiKit directly (no one-line forwarders of mix, brand, shimmer, put, fillRect, gtext)
n="$(grep -rnP '^\tfunction (put|fillRect|gtext|shimmer|mix|brand)\(' "$root"/src/bxos/*View.bx | wc -l)"
(( n == 0 )) || { echo "FAIL: $n view forwarders to TuiKit (call variables.kit directly)"; fails=$((fails+1)); }
# every test file is run by CI (a new test cannot be forgotten): named in ci.yml, or in tests/native-tests.txt, which CI job 4t runs
for t in "$root"/tests/*-test.sh "$root"/tests/*_test.bxs "$root"/tests/catalog_check.bxs; do
	[[ -f "$t" ]] || continue
	grep -q "$(basename "$t")" "$root/.github/workflows/ci.yml" "$root/tests/native-tests.txt" || { echo "FAIL: $(basename "$t") is not listed in .github/workflows/ci.yml or tests/native-tests.txt"; fails=$((fails+1)); }
done
grep -q "scripts/run-tests.bxs" "$root/.github/workflows/ci.yml" || { echo "FAIL: CI job 4t does not run tests/native-tests.txt (scripts/run-tests.bxs)"; fails=$((fails+1)); }
# every tracked shell script is syntax-checked by CI job 1: scripts/check-shell-syntax.bxs finds them with git ls-files (no list to keep)
grep -q 'scripts/check-shell-syntax.bxs' "$root/.github/workflows/ci.yml" || { echo "FAIL: CI job 1 does not run scripts/check-shell-syntax.bxs"; fails=$((fails+1)); }
# the formatting CI job 1 checks (tabs, LF, final newline, no trailing spaces): run scripts/format.sh before you commit
bash "$root/scripts/format.sh" --check >/dev/null 2>&1 || { echo "FAIL: scripts/format.sh --check lists unformatted files (run scripts/format.sh)"; fails=$((fails+1)); }
# BoxLang files are formatted by boxlang format (scripts/format-boxlang.sh); skipped when no BoxLang is installed (CI always runs it)
if command -v "${BOXLANG:-boxlang}" >/dev/null 2>&1; then
	bash "$root/scripts/format-boxlang.sh" --check --changed >/dev/null 2>&1 || { echo "FAIL: scripts/format-boxlang.sh --check lists unformatted BoxLang files (run scripts/format-boxlang.sh)"; fails=$((fails+1)); }
fi
(( fails == 0 )) || exit 1
echo "dry-test: ok"
