#!/usr/bin/env bash
# The Try images plan (try/factory/plan.sh decide): the channel and image version follow the CI run's bxos version, a release run must
# carry a release version, and the nightly run skips when the snapshot images already come from that commit. Usage: try-plan-test.sh [binary]
. "$(dirname "$0")/lib/harness.sh"
PLAN_LIB=1 . "$root/try/factory/plan.sh"
a="$(printf 'a%.0s' {1..40})"; b="$(printf 'b%.0s' {1..40})"
snap="{\"version\":\"1.0.0-snapshot\",\"build_version\":\"1.0.0-snapshot+412\",\"revision\":\"$a\"}"
rel="{\"version\":\"1.0.0\",\"build_version\":\"1.0.0+413\",\"revision\":\"$b\"}"
same="{\"snapshot\":{\"x86_64\":{\"revision\":\"$a\"},\"aarch64\":{\"revision\":\"$a\"}}}"
out="$(decide workflow_dispatch '' "$snap" '{}')"
[[ "$out" == *"channel=snapshot"* && "$out" == *"image=1.0.0-snapshot"* && "$out" == *"bxos=1.0.0-snapshot+412"* && "$out" == *"skip=false"* ]] || fail "a snapshot run goes to the snapshot channel: $out"
out="$(decide workflow_run '' "$rel" '{}')"
[[ "$out" == *"channel=stable"* && "$out" == *"image=1.0.0"$'\n'* && "$out" == *"revision=$b"* ]] || fail "a release run goes to stable: $out"
decide workflow_run '' "$snap" '{}' >/dev/null 2>&1 && fail 'a release run with a snapshot version is refused'
[[ "$(decide schedule "$NIGHTLY_CRON" "$snap" "$same")" == *"skip=true"* ]] || fail 'the nightly skips when snapshot already has that commit'
[[ "$(decide schedule "$NIGHTLY_CRON" "$snap" '{}')" == *"skip=false"* ]] || fail 'the nightly builds when nothing is published'
# the live ISO's nightly (iso.yml) is another cron: NIGHTLY_CRON names it, and only that schedule skips
export snap same
iso() { NIGHTLY_CRON='17 5 * * *' PLAN_LIB=1 bash -c '. "$1/try/factory/plan.sh"; decide schedule "$2" "$snap" "$same"' _ "$root" "$1"; }
[[ "$(iso '17 5 * * *')" == *"skip=true"* ]] || fail 'the ISO nightly skips when snapshot already has that commit'
[[ "$(iso '17 4 * * *')" == *"skip=false"* ]] || fail "the Try images' schedule is not the ISO's nightly"
# the build id: the build date on the stable channel, none on the snapshot channel
[[ "$(TODAY=20270105 decide workflow_run '' "$rel" '{}')" == *"build_id=20270105"* ]] || fail 'a release build has the date as its build id'
[[ "$(TODAY=20270105 decide workflow_dispatch '' "$snap" '{}')" == *$'build_id=\n'* ]] || fail 'a snapshot build has no build id'
# the monthly stable rebuild (MONTHLY_CRON): a release run only, the first 7 days of the month, not within 7 days of a stable build
m() { TODAY=$1 decide schedule "$MONTHLY_CRON" "$2" "$3"; }
out="$(m 20270202 "$rel" '{}')"
[[ "$out" == *"channel=stable"* && "$out" == *"build_id=20270202"* && "$out" == *"monthly=true"* && "$out" == *"skip=false"* ]] || fail "the monthly rebuild builds the release again with a new build id: $out"
m 20270202 "$snap" '{}' >/dev/null 2>&1 && fail 'the monthly rebuild refuses a snapshot run'
[[ "$(m 20270209 "$rel" '{}')" == *"skip=true"* ]] || fail 'the monthly rebuild builds only in the first 7 days of the month'
[[ "$(m 20270202 "$rel" '{"stable":{"x86_64":{"buildId":"20270128"}}}')" == *"skip=true"* ]] || fail 'the monthly rebuild skips 5 days after a stable build'
[[ "$(m 20270202 "$rel" '{"stable":{"x86_64":{"buildId":"20270126"},"aarch64":{"buildId":"20270101"}}}')" == *"skip=false"* ]] || fail 'the monthly rebuild builds 7 days after a stable build'
[[ "$(m 20270202 "$rel" '{"stable":{"aarch64":{"buildId":"20270130"}}}')" == *"skip=true"* ]] || fail 'any CPU with a recent stable build skips the monthly rebuild'
[[ "$(decide schedule "$NIGHTLY_CRON" "$snap" '{}')" == *"monthly=false"* ]] || fail 'the nightly is not the monthly rebuild'
# the Mac image is aarch64 only (mac.yml): PLAN_CPUS names the CPUs the nightly compares
mac() { PLAN_CPUS=aarch64 PLAN_LIB=1 bash -c '. "$1/try/factory/plan.sh"; decide schedule "$NIGHTLY_CRON" "$snap" "$2"' _ "$root" "$1"; }
[[ "$(mac "{\"snapshot\":{\"aarch64\":{\"revision\":\"$a\"}}}")" == *"skip=true"* ]] || fail 'the Mac nightly skips when its aarch64 image has that commit'
[[ "$(mac "{\"snapshot\":{\"aarch64\":{\"revision\":\"$b\"}}}")" == *"skip=false"* ]] || fail 'the Mac nightly builds when its image is older'
[[ "$(decide schedule "$NIGHTLY_CRON" "$snap" "{\"snapshot\":{\"aarch64\":{\"revision\":\"$a\"}}}")" == *"skip=false"* ]] || fail 'the Try images nightly still needs both CPUs'
decide workflow_dispatch '' '{"version":"1.0.0-dev","revision":"'"$a"'"}' '{}' >/dev/null 2>&1 && fail 'a version that is not semver is refused'
# the mirror week: stable.json for the stable channel, latest.json otherwise, the oldest across the CPUs, a fallback when there is none
m="$tmp/mirror"; mkdir -p "$m/arch" "$m/archlinuxarm"
echo '{"date":"2027/01/11"}' > "$m/arch/latest.json"; echo '{"date":"2027/01/04"}' > "$m/archlinuxarm/latest.json"
echo '{"date":"2026/12/28"}' > "$m/arch/stable.json"; echo '{"date":"2026/12/28"}' > "$m/archlinuxarm/stable.json"
[[ "$(MIRROR="file://$m" IN_SNAP= pick_snap snapshot)" == 2027/01/04 ]] || fail 'a snapshot build reads the newest week both CPUs have'
[[ "$(MIRROR="file://$m" IN_SNAP= pick_snap stable)" == 2026/12/28 ]] || fail 'a stable build reads the stable week'
[[ "$(MIRROR="file://$m" IN_SNAP=2026/11/30 pick_snap stable)" == 2026/11/30 ]] || fail 'a week typed by hand wins'
[[ "$(MIRROR="file://$m" PLAN_CPUS=aarch64 IN_SNAP= pick_snap snapshot)" == 2027/01/04 ]] || fail 'the Mac plan reads its one CPU'
rm "$m/arch/stable.json"
[[ "$(MIRROR="file://$m" IN_SNAP= pick_snap stable)" == 2027/01/04 ]] || fail 'no stable week yet: the newest week'
[[ "$(MIRROR="file://$tmp/none" IN_SNAP= pick_snap snapshot)" == "$(date -u +%Y/%m)/01" ]] || fail 'no mirror yet: the first of the month'
echo 'try plan tests passed'
