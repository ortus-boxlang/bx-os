#!/usr/bin/env bash
# The live ISO's publish rule (try/iso/publish.sh, I7-5): an ISO goes out only when all its installs passed, except an aarch64 ISO
# before any aarch64 install has passed (published, marked untested); the layout under VERSION/ and latest.json.
# Usage: iso-publish-test.sh [binary] (not used)
. "$(dirname "$0")/lib/harness.sh"
export SETS="$tmp/sets.json"
printf '{"x86_64":["erase-plain","erase-encrypted"],"aarch64":["erase-plain","erase-encrypted"]}' > "$SETS"
lib() { (PUBLISH_LIB=1; . "$root/try/iso/publish.sh"; "$@"); }

# results DIR ARCH PLAIN ENCRYPTED: fake artifacts, each scenario's report ending pass or fail
results() {
	local d=$1 a=$2
	mkdir -p "$d/iso-image-$a" "$d/iso-install-$a-erase-plain" "$d/iso-install-$a-erase-encrypted"
	printf 'iso %s\n' "$a" > "$d/iso-image-$a/bxos-1.0.0-snapshot-$a.iso"
	(cd "$d/iso-image-$a" && sha256sum "bxos-1.0.0-snapshot-$a.iso" > "bxos-1.0.0-snapshot-$a.iso.sha256")
	printf 'install: ok\nscenario erase-plain: %s\n' "$3" > "$d/iso-install-$a-erase-plain/report.txt"
	printf 'install: ok\nscenario erase-encrypted: %s\n' "$4" > "$d/iso-install-$a-erase-encrypted/report.txt"
}

# install_result: every scenario must pass; a missing report fails
results "$tmp/r1" x86_64 pass pass
[[ "$(lib install_result "$tmp/r1" x86_64)" == pass ]] || fail 'two passes pass'
results "$tmp/r2" x86_64 pass "fail (install failed base)"
[[ "$(lib install_result "$tmp/r2" x86_64)" == fail ]] || fail 'one failed scenario fails'
rm "$tmp/r2/iso-install-x86_64-erase-encrypted/report.txt"; printf 'scenario erase-plain: pass\n' > "$tmp/r2/iso-install-x86_64-erase-plain/report.txt"
[[ "$(lib install_result "$tmp/r2" x86_64)" == fail ]] || fail 'a missing report fails'
[[ "$(lib install_result "$tmp/r1" aarch64)" == fail ]] || fail 'no reports at all fails'
# each CPU has its own set: x86_64 also needs alongside-windows here, aarch64 only erase-plain
printf '{"x86_64":["erase-plain","erase-encrypted","alongside-windows"],"aarch64":["erase-plain"]}' > "$tmp/sets2.json"
results "$tmp/r3" x86_64 pass pass; results "$tmp/r3" aarch64 pass "fail (install failed base)"
[[ "$(SETS="$tmp/sets2.json" lib install_result "$tmp/r3" x86_64)" == fail ]] || fail 'x86_64 needs every scenario in its set'
[[ "$(SETS="$tmp/sets2.json" lib install_result "$tmp/r3" aarch64)" == pass ]] || fail 'aarch64 needs only its own set'
[[ "$(SETS="$tmp/sets2.json" lib scenario_results "$tmp/r3" aarch64)" == '{"erase-plain":"pass"}' ]] || fail 'the manifest lists only the CPU set'
# the repository's sets
[[ "$(SETS= lib scenarios_for aarch64 | tr '\n' ' ')" == "erase-plain erase-encrypted " ]] || fail 'the default sets are try/iso/test/sets.json'

# decide: x86_64 only on a pass; aarch64 untested until one of its installs has passed
printf '{}' > "$tmp/none.json"
printf '{"snapshot":{"aarch64":{"install":"untested"}}}' > "$tmp/untested.json"
printf '{"snapshot":{"aarch64":{"install":"untested"}},"stable":{"aarch64":{"install":"pass"}}}' > "$tmp/passed.json"
[[ "$(lib decide pass x86_64 "$tmp/none.json")" == "publish pass" ]] || fail 'x86_64 that passed is published'
[[ "$(lib decide fail x86_64 "$tmp/none.json")" == hold ]] || fail 'x86_64 that failed is held'
[[ "$(lib decide fail aarch64 "$tmp/none.json")" == "publish untested" ]] || fail 'aarch64 before any pass is published untested'
[[ "$(lib decide fail aarch64 "$tmp/untested.json")" == "publish untested" ]] || fail 'aarch64 stays untested while none has passed'
[[ "$(lib decide fail aarch64 "$tmp/passed.json")" == hold ]] || fail 'aarch64 is held once one has passed (either channel)'
[[ "$(lib decide pass aarch64 "$tmp/passed.json")" == "publish pass" ]] || fail 'aarch64 that passed is published'

# whole runs
env_ok=(IMAGE=1.0.0-snapshot CHANNEL=snapshot SNAP=2026/12/01 BUILD=42 BUILT=2026-12-28T05:17:00Z REVISION=0123456789abcdef0123456789abcdef01234567
	BXOS=1.0.0-snapshot+42 CI_RUN=99 BASE=https://downloads.test/iso)
pub() { env "${env_ok[@]}" LATEST="$1" bash "$root/try/iso/publish.sh" "$2" "$3"; }
results "$tmp/a" x86_64 pass pass; results "$tmp/a" aarch64 "fail (install failed base)" pass
o=$(pub "$tmp/none.json" "$tmp/a" "$tmp/out1")
[[ "$o" == $'x86_64: publish pass\naarch64: publish untested' ]] || fail "the decisions are printed: $o"
for f in bxos-1.0.0-snapshot-x86_64.iso bxos-1.0.0-snapshot-x86_64.iso.sha256 bxos-1.0.0-snapshot-x86_64.json bxos-1.0.0-snapshot-x86_64-erase-plain.txt \
	bxos-1.0.0-snapshot-aarch64.iso bxos-1.0.0-snapshot-aarch64.json bxos-1.0.0-snapshot-aarch64-erase-encrypted.txt; do
	[[ -f "$tmp/out1/1.0.0-snapshot/$f" ]] || fail "published: 1.0.0-snapshot/$f"
done
[[ ! -s "$tmp/out1/held" ]] || fail 'nothing held'
m="$tmp/out1/1.0.0-snapshot/bxos-1.0.0-snapshot-aarch64.json"
[[ "$(jq -r '.install' "$m")" == untested && "$(jq -r '.scenarios["erase-plain"]' "$m")" == "fail (install failed base)" && "$(jq -r '.scenarios["erase-encrypted"]' "$m")" == pass ]] || fail "the aarch64 manifest: $(cat "$m")"
[[ "$(jq -r '.edition, .arch, .commit, .sha256 | tostring' "$m" | head -3 | tr '\n' ' ')" == "iso aarch64 0123456 " ]] || fail "manifest fields: $(cat "$m")"
[[ "$(jq -r '.sha256' "$m")" == "$(sha256sum "$tmp/a/iso-image-aarch64/bxos-1.0.0-snapshot-aarch64.iso" | cut -d' ' -f1)" ]] || fail 'the manifest has the sha256'
l="$tmp/out1/latest.json"
[[ "$(jq -r '.snapshot.x86_64.url' "$l")" == https://downloads.test/iso/1.0.0-snapshot/bxos-1.0.0-snapshot-x86_64.iso && "$(jq -r '.snapshot.x86_64.install' "$l")" == pass ]] || fail "latest.json snapshot x86_64: $(cat "$l")"
[[ "$(jq -r '.snapshot.aarch64.install' "$l")" == untested ]] || fail 'latest.json marks aarch64 untested'

# x86_64 failed: held, and latest.json keeps the last published one; stable entries are untouched; the old beta key is dropped
printf '{"beta":{"x86_64":{"version":"0.8.0-snapshot"}},"snapshot":{"x86_64":{"version":"0.9.0-snapshot","install":"pass"}},"stable":{"x86_64":{"version":"0.9.0"}}}' > "$tmp/old.json"
results "$tmp/b" x86_64 pass "fail (boot: multi-user reached, the graphical target not)"; results "$tmp/b" aarch64 pass pass
o=$(pub "$tmp/old.json" "$tmp/b" "$tmp/out2")
[[ "$o" == $'x86_64: hold\naarch64: publish pass' ]] || fail "x86_64 failed: $o"
[[ "$(cat "$tmp/out2/held")" == x86_64 ]] || fail 'the held CPU is written'
[[ ! -e "$tmp/out2/1.0.0-snapshot/bxos-1.0.0-snapshot-x86_64.iso" ]] || fail 'a held ISO is not laid out'
[[ "$(jq -r '.snapshot.x86_64.version, .stable.x86_64.version, .snapshot.aarch64.install' "$tmp/out2/latest.json" | tr '\n' ' ')" == "0.9.0-snapshot 0.9.0 pass " ]] || fail "latest.json keeps the old x86_64: $(cat "$tmp/out2/latest.json")"
[[ "$(jq -r 'has("beta")' "$tmp/out2/latest.json")" == false ]] || fail "latest.json drops the old beta channel: $(cat "$tmp/out2/latest.json")"

# a stable run writes the stable channel
o=$(env "${env_ok[@]}" CHANNEL=stable IMAGE=1.0.0 BUILD_ID=20270105 LATEST="$tmp/old.json" bash "$root/try/iso/publish.sh" "$tmp/b" "$tmp/out3" 2>&1) && fail 'a stable run whose ISO name does not match fails'
mkdir -p "$tmp/c"; results "$tmp/c" x86_64 pass pass; results "$tmp/c" aarch64 pass pass
for a in x86_64 aarch64; do
	(cd "$tmp/c/iso-image-$a" && mv "bxos-1.0.0-snapshot-$a.iso" "bxos-1.0.0-$a.iso" && sha256sum "bxos-1.0.0-$a.iso" > "bxos-1.0.0-$a.iso.sha256" && rm "bxos-1.0.0-snapshot-$a.iso.sha256")
done
set +e; env "${env_ok[@]}" CHANNEL=stable IMAGE=1.0.0 LATEST="$tmp/old.json" bash "$root/try/iso/publish.sh" "$tmp/c" "$tmp/out4" >/dev/null 2>&1; c=$?; set -e
[[ $c == 2 ]] || fail "a stable run without a build id exits 2, not $c"
env "${env_ok[@]}" CHANNEL=stable IMAGE=1.0.0 BUILD_ID=20270105 LATEST="$tmp/old.json" bash "$root/try/iso/publish.sh" "$tmp/c" "$tmp/out4" >/dev/null
[[ "$(jq -r '.stable.x86_64.version, .snapshot.x86_64.version' "$tmp/out4/latest.json" | tr '\n' ' ')" == "1.0.0 0.9.0-snapshot " ]] || fail "stable moves only stable: $(cat "$tmp/out4/latest.json")"
# a stable ISO goes in its build's folder, named with the build id, its .sha256 naming it, and latest.json points there
d="$tmp/out4/1.0.0/20270105"
for a in x86_64 aarch64; do
	[[ -f "$d/bxos-1.0.0-20270105-$a.iso" && -f "$d/bxos-1.0.0-20270105-$a.json" ]] || fail "the stable $a ISO is in 1.0.0/20270105: $(ls -R "$tmp/out4")"
	(cd "$d" && sha256sum -c --quiet "bxos-1.0.0-20270105-$a.iso.sha256") || fail "the stable $a .sha256 names the published file"
done
[[ "$(jq -r '.stable.x86_64 | .buildId, .file, .url' "$tmp/out4/latest.json" | tr '\n' ' ')" == "20270105 bxos-1.0.0-20270105-x86_64.iso https://downloads.test/iso/1.0.0/20270105/bxos-1.0.0-20270105-x86_64.iso " ]] || fail "latest.json names the stable build: $(jq -c .stable.x86_64 "$tmp/out4/latest.json")"
[[ "$(jq -r '.buildId' "$tmp/out1/1.0.0-snapshot/bxos-1.0.0-snapshot-x86_64.json")" == "" ]] || fail 'a snapshot ISO has no build id'

# a corrupt ISO, bad usage, a bad latest.json
results "$tmp/d" x86_64 pass pass; results "$tmp/d" aarch64 pass pass; echo tampered >> "$tmp/d/iso-image-x86_64/bxos-1.0.0-snapshot-x86_64.iso"
pub "$tmp/none.json" "$tmp/d" "$tmp/out5" >/dev/null 2>&1 && fail 'an ISO that does not match its .sha256 fails'
set +e; bash "$root/try/iso/publish.sh" "$tmp/d" >/dev/null 2>&1; c=$?; set -e
[[ $c == 2 ]] || fail "publish.sh needs RESULTS and OUTDIR (exit $c)"
set +e; env "${env_ok[@]}" CHANNEL=nightly LATEST="$tmp/none.json" bash "$root/try/iso/publish.sh" "$tmp/a" "$tmp/out6" >/dev/null 2>&1; c=$?; set -e
[[ $c == 2 ]] || fail "a bad channel exits 2, not $c"
printf '[1]' > "$tmp/bad.json"
set +e; pub "$tmp/bad.json" "$tmp/a" "$tmp/out7" >/dev/null 2>&1; c=$?; set -e
[[ $c == 1 ]] || fail "a latest.json that is not an object exits 1, not $c"
set +e; env "${env_ok[@]}" SETS="$tmp/no-sets.json" LATEST="$tmp/none.json" bash "$root/try/iso/publish.sh" "$tmp/a" "$tmp/out8" >/dev/null 2>&1; c=$?; set -e
[[ $c == 2 ]] || fail "missing scenario sets exit 2, not $c"
echo "iso-publish-test: ok"
