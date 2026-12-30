#!/usr/bin/env bash
# One version source: box.json (the base version, 1.0.0). The generated Version.bx (1.0.0-snapshot for a local build), `bxos version`
# (plain and --json) and the docs must all agree with it, and no page file or constant may carry a version of its own.
# Usage: [BXOS_EXPECT_BUILD=1.0.0-snapshot+412] version-test.sh [binary]   (CI sets the build it stamped, website/docs/developer/release-and-docs.md)
. "$(dirname "$0")/lib/harness.sh"
want="$(jq -r .version "$root/box.json")"
[[ -n "$want" && "$want" != null ]] || fail 'box.json has no version'
"$root/bootstrap/gen-version.sh" --check || fail 'Version.bx is not generated from box.json'
grep -Fq "\"$want-snapshot\"" "$root/src/bxos/util/Version.bx" || fail 'Version.bx does not hold the box.json version as a snapshot'
json="$("$binary" version --json)"
got="$(jq -r .data.version <<<"$json")"
[[ "$got" == "$want" || "$got" == "$want-snapshot" ]] || fail "bxos version --json says $got, not $want or $want-snapshot"
"$binary" version | grep -Fq "$want" || fail 'bxos version differs from box.json'
if [[ -n "${BXOS_EXPECT_BUILD:-}" ]]; then
	# a CI build: the full version, the build id, the commit and the date are stamped in
	[[ "$(jq -r .data.full <<<"$json")" == "$BXOS_EXPECT_BUILD" ]] || fail "bxos version --json full is not $BXOS_EXPECT_BUILD: $json"
	jq -e '(.data.build | test("^[0-9]+$")) and (.data.commit | test("^[0-9a-f]{7}$")) and (.data.built | test("^[0-9]{4}-[0-9]{2}-[0-9]{2}T"))' <<<"$json" >/dev/null || fail "bxos version --json lacks the build stamp: $json"
	[[ "$("$binary" version)" == "BxOS $BXOS_EXPECT_BUILD" ]] || fail "bxos version without a terminal is not the one line BxOS $BXOS_EXPECT_BUILD"
else
	[[ "$("$binary" version | wc -l)" == 1 ]] || fail 'bxos version without a terminal is one line'
fi
[[ "$(jq 'has("version")' "$root/src/resources/wizard/pages-demo.json")" == false ]] || fail 'pages-demo.json carries its own version'
[[ "$(jq 'has("version")' "$root/src/resources/wizard/pages-welcome.json")" == false ]] || fail 'pages-welcome.json carries its own version'
# no other source file hard-codes the current version string
hits="$(grep -rnF "\"$want\"" "$root/src" --include='*.bx' | grep -v 'util/Version.bx' || true)"
[[ -z "$hits" ]] || fail "the version is hard-coded outside Version.bx: $hits"
grep -rnE 'v?0\.1[0-9]\.[0-9]+(-dev)?' "$root/README.md" | grep -i 'version 0\.' && fail 'README.md states a version number' || true
echo 'version tests passed'
