#!/usr/bin/env bash
# `bxos plugins test` with the native executable: the plugin that `new` writes, the example, a plugin that uses everything a test can pretend, tests that
# fail, and the download of TestBox (the real one, and one that is not the right file).
# Skipped without boxlang, jq or unzip, and the parts with the real TestBox without internet. Usage: plugin-author-test.sh BINARY
. "$(dirname "$0")/lib/harness.sh"
for need in boxlang jq unzip curl; do command -v "$need" >/dev/null || { echo "plugin-author-test skipped (needs $need)"; exit 0; }; done
unset JAVA_TOOL_OPTIONS _JAVA_OPTIONS
mkdir -p "$tmp/home" "$tmp/bin" "$tmp/temporary"
run() { env HOME="$tmp/home" XDG_CACHE_HOME="$tmp/cache" TMPDIR="$tmp/temporary" PATH="$tmp/bin:$PATH" "$@"; }
plugins() { run "$binary" plugins "$@"; }
gives() { local wanted="$1" what="$2"; shift 2; local got; got="$(code "$binary" plugins "$@")"; [[ "$got" == "$wanted" ]] || fail "$what: exit $got, wanted $wanted. Again: $(plugins "$@" 2>&1 | head -c 900)"; }

plugins new first-one --folder="$tmp/first" --yes >/dev/null || fail 'new'
gives 0 'the new plugin is valid' validate "$tmp/first"
gives 2 'a folder that is not there' test "$tmp/nothing"
mkdir "$tmp/empty"; gives 6 'a folder without a plugin' test "$tmp/empty"
cp -r "$tmp/first" "$tmp/bare"; rm -r "$tmp/bare/tests"
[[ "$(plugins test "$tmp/bare")" == *"has no tests"* ]] || fail 'a plugin without tests'

# a download that is not the file BxOS knows is not used
stub curl 'while [[ $# -gt 0 ]]; do [[ "$1" == -o ]] && echo wrong > "$2"; shift; done; echo "{}"'
text="$(plugins test "$tmp/first" 2>&1 || true)"
[[ "$text" == *"is not the file BxOS knows"* ]] || fail "a wrong download: $text"
[[ ! -e "$tmp/cache/bxos/testbox" && -z "$(ls "$tmp/temporary")" ]] || fail 'a wrong download was kept'
rm "$tmp/bin/curl"

curl -fsSL --max-time 20 -o /dev/null -r 0-0 https://downloads.ortussolutions.com/ortussolutions/testbox/7.3.1/testbox-7.3.1.zip 2>/dev/null || { echo 'plugin-author-test ok (without TestBox: no internet)'; exit 0; }
plugins test "$tmp/first" > "$tmp/answer" 2>&1 || fail "the tests of a new plugin: $(cat "$tmp/answer")"
grep -q '^ *2 passed, 0 failed' "$tmp/answer" || fail "the count: $(cat "$tmp/answer")"
[[ -d "$tmp/cache/bxos/testbox/7.3.1/system" ]] || fail 'TestBox is not kept'

# the second time without the internet, at the same time
stub curl 'exit 7'
plugins test "$root/examples/plugins/todo" --json > "$tmp/todo.json" & todo=$!
plugins test "$root/tests/lib/plugins/station" --json > "$tmp/station.json" & station=$!
cat > "$tmp/first/tests/specs/BadTest.bx" <<'B'
class extends="bxos.plugins.BasePluginTest" {
	function run() {
		describe( "Bad", () => {
			it( "expects too much", () => expect( openPanel( "Main" ).click( "Add" ).find( "statistic" )[ 1 ].text ).toBe( "2" ) );
			it( "uses a wrong name", () => openPanel( "Nothing" ) );
			xit( "waits", () => fail( "no" ) );
			it( "prints", () => println( "hello from a test" ) );
		} );
	}
}
B
echo 'class extends="bxos.plugins.BasePluginTest" { function run() { describe( }' > "$tmp/first/tests/specs/BrokenTest.bx"
plugins test "$tmp/first" --json > "$tmp/bad.json" && fail 'tests that fail give exit 0'
wait "$todo" || fail "the example: $(head -c 1500 "$tmp/todo.json")"
wait "$station" || fail "everything a test can pretend: $(head -c 1500 "$tmp/station.json")"
jq -e '.data.passed >= 10 and .data.failed == 0' "$tmp/todo.json" >/dev/null || fail 'the example has fewer tests'
jq -e '.data.passed == 15' "$tmp/station.json" >/dev/null || fail 'station has fewer tests'
jq -e '.ok == false and .data.passed == 3 and .data.failed == 2 and .data.skipped == 1 and (.data.problems | length) == 1 and (.data.problems[0] | test("^tests/specs/BrokenTest.bx: "))' "$tmp/bad.json" >/dev/null || fail "tests that fail: $(head -c 1800 "$tmp/bad.json")"
jq -e '[.data.tests[] | select(.message != "" and .status != "passed") | .place] | . == ["tests/specs/BadTest.bx:4", "tests/specs/BadTest.bx:5"]' "$tmp/bad.json" >/dev/null || fail "where a test fails: $(jq -c .data.tests "$tmp/bad.json")"
text="$(plugins test "$tmp/first" || true)"
[[ "$text" == *"hello from a test"* && "$text" == *"3 passed, 3 failed, 1 skipped"* ]] || fail "as text: $text"
[[ -z "$(ls "$tmp/temporary")" ]] || fail 'temporary folders were left behind'
[[ -z "$(find "$tmp/home" -path '*bxos/plugins*')" ]] || fail 'a test wrote in the home folder'
# the tests of an author are not part of the review
[[ "$(plugins validate "$root/tests/lib/plugins/station")" != *"tests/specs"* ]] || fail 'validate reviews the tests'
echo 'plugin-author-test ok'
