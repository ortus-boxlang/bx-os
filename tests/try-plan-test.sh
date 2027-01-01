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
[[ "$(decide schedule '23 7 1 * *' "$snap" "$same")" == *"skip=false"* ]] || fail 'the monthly run always builds (a new Arch snapshot)'
# the Mac image is aarch64 only (mac.yml): PLAN_CPUS names the CPUs the nightly compares
mac() { PLAN_CPUS=aarch64 PLAN_LIB=1 bash -c '. "$1/try/factory/plan.sh"; decide schedule "$NIGHTLY_CRON" "$snap" "$2"' _ "$root" "$1"; }
[[ "$(mac "{\"snapshot\":{\"aarch64\":{\"revision\":\"$a\"}}}")" == *"skip=true"* ]] || fail 'the Mac nightly skips when its aarch64 image has that commit'
[[ "$(mac "{\"snapshot\":{\"aarch64\":{\"revision\":\"$b\"}}}")" == *"skip=false"* ]] || fail 'the Mac nightly builds when its image is older'
[[ "$(decide schedule "$NIGHTLY_CRON" "$snap" "{\"snapshot\":{\"aarch64\":{\"revision\":\"$a\"}}}")" == *"skip=false"* ]] || fail 'the Try images nightly still needs both CPUs'
decide workflow_dispatch '' '{"version":"1.0.0-dev","revision":"'"$a"'"}' '{}' >/dev/null 2>&1 && fail 'a version that is not semver is refused'
echo 'try plan tests passed'
